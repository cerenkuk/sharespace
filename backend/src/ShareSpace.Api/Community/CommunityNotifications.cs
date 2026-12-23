using System.ComponentModel.DataAnnotations;
using FirebaseAdmin;
using FirebaseAdmin.Messaging;
using Google.Apis.Auth.OAuth2;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Community;

public sealed class CommunityFirebase(IConfiguration config)
{
    private readonly Lazy<FirebaseApp?> app = new(() =>
        config["Community:Firebase:ProjectId"] is { Length: > 0 } projectId
            ? FirebaseApp.Create(new AppOptions { ProjectId = projectId, Credential = GoogleCredential.GetApplicationDefault() },
                "ShareSpaceCommunity")
            : null);

    public FirebaseMessaging? Messaging => app.Value is { } value ? FirebaseMessaging.GetMessaging(value) : null;
}

public sealed class CommunityPush(ShareSpaceDbContext db, CommunityFirebase firebase, ILogger<CommunityPush> logger)
{
    public static bool Allows(NotificationPreference? preference, string kind) => kind == "message" ? preference?.Messages ?? true : kind.EndsWith("Reminder", StringComparison.Ordinal) ? preference?.Reminders ?? true : preference?.Rentals ?? true;
    public async Task SendAsync(Notification notification, CancellationToken ct)
    {
        try
        {
            var preference = await db.Set<NotificationPreference>().AsNoTracking().SingleOrDefaultAsync(x => x.Id == notification.RecipientId, ct);
            if (!Allows(preference, notification.Kind) || firebase.Messaging is not { } messaging) return;
            var devices = await db.Set<PushDevice>().Where(x => x.UserId == notification.RecipientId)
                .Select(x => x.Id).Take(20).ToListAsync(ct);
            using var deadline = CancellationTokenSource.CreateLinkedTokenSource(ct);
            deadline.CancelAfter(TimeSpan.FromSeconds(8));
            foreach (var device in devices)
            {
                try
                {
                    await messaging.SendAsync(new FirebaseAdmin.Messaging.Message
                    {
                        // The pinned Flutter client exposes FCM registration tokens.
#pragma warning disable CS0618
                        Token = device,
#pragma warning restore CS0618
                        Notification = new FirebaseAdmin.Messaging.Notification { Title = notification.Title, Body = "ShareSpace" },
                        Data = new Dictionary<string, string> { ["notificationId"] = notification.Id.ToString() }
                    }, deadline.Token);
                }
                catch (FirebaseMessagingException e) when (e.MessagingErrorCode == MessagingErrorCode.Unregistered)
                {
                    await db.Set<PushDevice>().Where(x => x.Id == device && x.UserId == notification.RecipientId)
                        .ExecuteDeleteAsync(ct);
                }
            }
        }
        catch (Exception e)
        {
            logger.LogWarning("Push delivery failed ({ErrorType}). The in-app notification was saved.", e.GetType().Name);
        }
    }
}

public sealed class CommunityReminders(IServiceScopeFactory scopes, IConfiguration configuration, IWebHostEnvironment environment, ILogger<CommunityReminders> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (environment.IsEnvironment("Testing") || !configuration.GetValue("Community:Reminders:Enabled", true)) return;
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(Math.Clamp(configuration.GetValue("Community:Reminders:IntervalSeconds", 60), 10, 3600)));
        do {
            try {
                await using var scope = scopes.CreateAsyncScope();
                await scope.ServiceProvider.GetRequiredService<RentalReminderPublisher>().PublishDueAsync(stoppingToken);
            } catch (Exception e) when (!stoppingToken.IsCancellationRequested) { logger.LogWarning("Rental reminders failed ({ErrorType}).", e.GetType().Name); }
        } while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}

[ApiController]
[Authorize(Policy = CommunityIdentity.Policy)]
[Route("api/community")]
public sealed class CommunityNotifications(ShareSpaceDbContext db, TimeProvider clock) : ControllerBase
{
    private Guid Actor => User.UserId()!.Value;

    [HttpGet("notification-preferences")]
    public async Task<IActionResult> Preferences(CancellationToken ct)
    {
        var value = await db.Set<NotificationPreference>().AsNoTracking().SingleOrDefaultAsync(x => x.Id == Actor, ct);
        return Ok(new { messages = value?.Messages ?? true, rentals = value?.Rentals ?? true, reminders = value?.Reminders ?? true });
    }
    [HttpPut("notification-preferences")]
    public async Task<IActionResult> Preferences(PreferenceInput input, CancellationToken ct)
    {
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "NotificationPreferences" ("Id", "Messages", "Rentals", "Reminders") VALUES ({Actor}, {input.Messages}, {input.Rentals}, {input.Reminders})
            ON CONFLICT ("Id") DO UPDATE SET "Messages" = EXCLUDED."Messages", "Rentals" = EXCLUDED."Rentals", "Reminders" = EXCLUDED."Reminders"
            """, ct);
        return NoContent();
    }
    public record PreferenceInput(bool Messages, bool Rentals, bool Reminders);

    [HttpGet("notifications")]
    public async Task<IActionResult> Notifications(CancellationToken ct)
    {
        var rows = await db.Set<Notification>().Where(x => x.RecipientId == Actor).OrderByDescending(x => x.CreatedAt)
            .ThenByDescending(x => x.Id).Take(100).ToListAsync(ct);
        return Ok(rows.Select(x => {
            var target = NotificationTarget.Parse(x.EventKey);
            return new { x.Id, x.Title, x.Kind, x.CreatedAt, x.ReadAt, target.ConversationId, target.MessageId, target.ReservationId };
        }));
    }

    [HttpGet("notifications/unread")]
    public async Task<IActionResult> Unread(CancellationToken ct)
    {
        var actor = Actor;
        var rows = db.Set<Notification>().Where(x => x.RecipientId == actor && x.ReadAt == null);
        var conversationIds = (await CommunityMessaging.ForUser(db.Set<Conversation>(), actor)
            .Select(x => x.Id).ToListAsync(ct)).ToHashSet();
        var messageKeys = await rows.Where(x => x.Kind == "message")
            .Select(x => x.EventKey).ToListAsync(ct);
        var messages = messageKeys.Count(key =>
            NotificationTarget.Parse(key).ConversationId is Guid id && conversationIds.Contains(id));
        return Ok(new { total = messageKeys.Count + await rows.CountAsync(x => x.Kind != "message", ct), messages });
    }

    [HttpPut("notifications/{id:guid}/read")]
    public async Task<IActionResult> Read(Guid id, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        var count = await db.Set<Notification>().Where(x => x.Id == id && x.RecipientId == Actor)
            .ExecuteUpdateAsync(update => update.SetProperty(x => x.ReadAt, x => x.ReadAt ?? now), ct);
        return count == 0 ? NotFound() : NoContent();
    }

    [HttpPut("push-devices")]
    public async Task<IActionResult> Register(PushInput input, CancellationToken ct)
    {
        var actor = Actor;
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "PushDevices" ("Id", "UserId") VALUES ({input.Token}, {actor})
            ON CONFLICT ("Id") DO UPDATE SET "UserId" = EXCLUDED."UserId"
            """, ct);
        return NoContent();
    }

    [HttpDelete("push-devices")]
    public async Task<IActionResult> Unregister(PushInput input, CancellationToken ct)
    {
        await db.Set<PushDevice>().Where(x => x.Id == input.Token && x.UserId == Actor).ExecuteDeleteAsync(ct);
        return NoContent();
    }

    public record PushInput([Required, StringLength(512)] string Token);
}

public sealed record NotificationTarget(Guid? ConversationId, Guid? MessageId, Guid? ReservationId)
{
    public static NotificationTarget Parse(string? key)
    {
        var parts = key?.Split(':');
        if (parts is { Length: 3 } && parts[0] == "conversation" && Guid.TryParse(parts[1], out var conversation) && Guid.TryParse(parts[2], out var message))
            return new(conversation, message, null);
        if (parts is { Length: 3 } && Guid.TryParse(parts[0], out var rental)) return new(null, null, rental);
        return new(null, null, null);
    }
}
