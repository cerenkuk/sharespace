using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Community;

[Authorize(Policy = CommunityIdentity.Policy)]
public sealed class CommunityHub : Hub
{
    public override async Task OnConnectedAsync()
    {
        await Groups.AddToGroupAsync(Context.ConnectionId, Context.User!.UserId()!.Value.ToString());
        await base.OnConnectedAsync();
    }
}

[ApiController]
[ServiceFilter(typeof(CommunityDirectoryFilter))]
[Authorize(Policy = CommunityIdentity.Policy)]
[Route("api/community")]
public sealed class CommunityMessaging(ShareSpaceDbContext db, CommunityDirectory directory,
    IHubContext<CommunityHub> hub, CommunityPush push, TimeProvider clock, ILogger<CommunityMessaging> logger) : ControllerBase
{
    private Guid Actor => User.UserId()!.Value;

    [HttpGet("me")]
    public IActionResult Me() => Ok(new { id = Actor, isAdmin = User.IsInRole("Admin") });

    [HttpGet("people")]
    public IActionResult People() => Ok(directory.Users.Where(x => x.Id != Actor).Select(x => new { x.Id, x.Name }));

    internal static IQueryable<Conversation> ForUser(IQueryable<Conversation> conversations, Guid userId) =>
        conversations.Where(x => x.FirstUserId == userId || x.SecondUserId == userId);

    [HttpGet("conversations")]
    public async Task<IActionResult> Conversations(CancellationToken ct)
    {
        var messages = db.Set<Message>();
        var rows = await ForUser(db.Set<Conversation>(), Actor).Select(x => new
        {
            x.Id,
            PeerId = x.FirstUserId == Actor ? x.SecondUserId : x.FirstUserId,
            LastMessage = messages.Where(m => m.ConversationId == x.Id)
                .OrderByDescending(m => m.CreatedAt).ThenByDescending(m => m.Id).FirstOrDefault()
        }).ToListAsync(ct);
        var unreadKeys = await db.Set<Notification>().Where(x => x.RecipientId == Actor && x.ReadAt == null && x.Kind == "message").Select(x => x.EventKey).ToListAsync(ct);
        var unread = unreadKeys.Select(NotificationTarget.Parse).Where(x => x.ConversationId != null).GroupBy(x => x.ConversationId!.Value).ToDictionary(x => x.Key, x => x.Count());
        return Ok(rows.OrderByDescending(x => x.LastMessage?.CreatedAt).Select(x => new
        {
            x.Id, x.PeerId, x.LastMessage, UnreadCount = unread.GetValueOrDefault(x.Id),
            PeerName = directory.Users.FirstOrDefault(u => u.Id == x.PeerId)?.Name ?? x.PeerId.ToString()
        }));
    }

    [HttpPost("conversations")]
    public async Task<IActionResult> Start(StartConversation input, CancellationToken ct)
    {
        if (Actor == input.PeerId || !directory.Users.Any(x => x.Id == input.PeerId)) return BadRequest();
        var ids = new[] { Actor, input.PeerId }.Order().ToArray();
        var conversations = db.Set<Conversation>();
        var match = conversations.Where(x => x.FirstUserId == ids[0] && x.SecondUserId == ids[1]);
        var existing = await match.SingleOrDefaultAsync(ct);
        if (existing is not null) return Ok(existing);
        var created = new Conversation { FirstUserId = ids[0], SecondUserId = ids[1] };
        conversations.Add(created);
        try { await db.SaveChangesAsync(ct); }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            db.Entry(created).State = EntityState.Detached;
            return Ok(await match.SingleAsync(ct));
        }
        return Ok(created);
    }

    [HttpGet("conversations/{id:guid}/messages")]
    public async Task<IActionResult> Messages(Guid id, [FromQuery] Guid? aroundId, [FromQuery] DateTimeOffset? before,
        [FromQuery] Guid? beforeId, CancellationToken ct)
    {
        if (!await ForUser(db.Set<Conversation>(), Actor).AnyAsync(x => x.Id == id, ct)) return NotFound();
        if (before.HasValue != beforeId.HasValue) return BadRequest();
        var query = db.Set<Message>().Where(x => x.ConversationId == id);
        if (aroundId is Guid targetId) {
            var target = await query.SingleOrDefaultAsync(x => x.Id == targetId, ct);
            if (target is null) return NotFound();
            var earlier = await query.Where(x => x.CreatedAt < target.CreatedAt || (x.CreatedAt == target.CreatedAt && x.Id.CompareTo(target.Id) < 0))
                .OrderByDescending(x => x.CreatedAt).ThenByDescending(x => x.Id).Take(24).ToListAsync(ct);
            var later = await query.Where(x => x.CreatedAt > target.CreatedAt || (x.CreatedAt == target.CreatedAt && x.Id.CompareTo(target.Id) > 0))
                .OrderBy(x => x.CreatedAt).ThenBy(x => x.Id).Take(25).ToListAsync(ct);
            earlier.Reverse(); return Ok(earlier.Append(target).Concat(later));
        }
        if (before is { } date)
        {
            var utc = date.ToUniversalTime();
            query = query.Where(x => x.CreatedAt < utc ||
                (x.CreatedAt == utc && x.Id.CompareTo(beforeId!.Value) < 0));
        }
        var page = await query.OrderByDescending(x => x.CreatedAt).ThenByDescending(x => x.Id).Take(50).ToListAsync(ct);
        page.Reverse();
        return Ok(page);
    }

    [HttpPut("conversations/{id:guid}/read")]
    public async Task<IActionResult> ReadConversation(Guid id, ReadConversationInput input, CancellationToken ct)
    {
        if (!await ForUser(db.Set<Conversation>(), Actor).AnyAsync(x => x.Id == id, ct)) return NotFound();
        var last = await db.Set<Message>().AsNoTracking().SingleOrDefaultAsync(x => x.Id == input.LastMessageId && x.ConversationId == id, ct);
        if (last is null) return NotFound();
        var prefix = $"conversation:{id}:";
        var now = clock.GetUtcNow();
        await db.Set<Notification>().Where(x => x.RecipientId == Actor && x.ReadAt == null && x.EventKey != null && x.EventKey.StartsWith(prefix) && x.CreatedAt <= last.CreatedAt)
            .ExecuteUpdateAsync(u => u.SetProperty(x => x.ReadAt, now), ct);
        return NoContent();
    }
    public record ReadConversationInput(Guid LastMessageId);

    [HttpPost("conversations/{id:guid}/messages")]
    public async Task<IActionResult> Send(Guid id, SendMessage input, CancellationToken ct)
    {
        var conversation = await ForUser(db.Set<Conversation>(), Actor).SingleOrDefaultAsync(x => x.Id == id, ct);
        if (conversation is null) return NotFound();
        var recipient = conversation.FirstUserId == Actor ? conversation.SecondUserId : conversation.FirstUserId;
        var body = input.Body.Trim();
        if (input.MessageId == Guid.Empty || string.IsNullOrWhiteSpace(body)) return BadRequest();
        if (input.MessageId is Guid messageId) {
            var existing = await db.Set<Message>().AsNoTracking().SingleOrDefaultAsync(x => x.Id == messageId, ct);
            if (existing is not null) return existing.ConversationId == id && existing.SenderId == Actor && existing.Body == body ? Ok(existing) : Conflict();
        }
        var message = new Message
        {
            Id = input.MessageId ?? Guid.NewGuid(), ConversationId = id, SenderId = Actor,
            Body = body, CreatedAt = clock.GetUtcNow()
        };
        var notification = new Notification
        {
            RecipientId = recipient, Title = "Yeni mesaj", Kind = "message", CreatedAt = message.CreatedAt,
            EventKey = $"conversation:{id}:{message.Id}"
        };
        db.AddRange(message, notification);
        try { await db.SaveChangesAsync(ct); }
        catch (DbUpdateException e) when (e.InnerException is PostgresException
            { SqlState: PostgresErrorCodes.UniqueViolation } postgres && postgres.ConstraintName is "PK_Messages" or "IX_Notifications_EventKey")
        {
            var existing = await db.Set<Message>().AsNoTracking().SingleAsync(x => x.Id == message.Id, ct);
            return existing.ConversationId == id && existing.SenderId == Actor && existing.Body == body
                ? Ok(existing) : Conflict();
        }

        try
        {
            await hub.Clients.Groups(Actor.ToString(), recipient.ToString()).SendAsync("MessageAdded", message);
        }
        catch (Exception e)
        {
            logger.LogWarning("Live message delivery failed ({ErrorType}).", e.GetType().Name);
        }
        await push.SendAsync(notification, CancellationToken.None);
        return Ok(message);
    }

    public record StartConversation(Guid PeerId);
    public record SendMessage([Required, StringLength(2000)] string Body, Guid? MessageId = null);
}
