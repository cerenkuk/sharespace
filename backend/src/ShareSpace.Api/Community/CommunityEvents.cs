using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;
namespace ShareSpace.Api.Community;

public sealed class CommunityEvents(ShareSpaceDbContext db, CommunityPush push, IHubContext<CommunityHub> hub, TimeProvider clock, ILogger<CommunityEvents> logger)
{
    private readonly List<Notification> pending = [];
    public async Task StageRentalAsync(Reservation rental, string kind, CancellationToken ct)
    {
        var owner = await db.Items.Where(i => i.Id == rental.ItemId).Select(i => (Guid?)i.OwnerId).SingleOrDefaultAsync(ct);
        if (owner is null) return;
        foreach (var recipient in new[] { rental.RenterId, owner.Value }.Distinct()) {
            var key = $"{rental.Id}:{kind}:{recipient}";
            if (!await db.Users.AnyAsync(x => x.Id == recipient, ct) || pending.Any(x => x.EventKey == key) || await db.Set<Notification>().AnyAsync(x => x.EventKey == key, ct)) continue;
            var notification = new Notification { RecipientId = recipient, Kind = kind, EventKey = key, CreatedAt = clock.GetUtcNow(), Title = kind switch {
                "reservationCreated" => "Yeni kiralama talebi", "reservationApproved" => "Kiralama talebi onaylandı", "reservationRejected" => "Kiralama talebi reddedildi", "reservationCancelled" => "Kiralama talebi iptal edildi",
                "deliveryVerified" => "Teslim doğrulandı", "returnVerified" => "İade doğrulandı", "deliveryReminder" => "Teslim alma tarihi yaklaşıyor", "returnReminder" => "İade tarihi yaklaşıyor", _ => "Kiralama güncellendi" } };
            db.Add(notification); pending.Add(notification);
        }
    }
    // Called only after the state/notification transaction has committed.
    public async Task PublishAsync(CancellationToken ct)
    {
        foreach (var notification in pending) {
            try { await hub.Clients.Group(notification.RecipientId.ToString()).SendAsync("NotificationAdded", new { notification.Id, notification.Kind }, ct); }
            catch (Exception e) { logger.LogWarning("Live notification failed ({ErrorType}).", e.GetType().Name); }
            await push.SendAsync(notification, ct);
        }
        pending.Clear();
    }
}
public sealed class RentalReminderPublisher(ShareSpaceDbContext db, CommunityEvents events, TimeProvider clock)
{
    public async Task PublishDueAsync(CancellationToken ct)
    {
        var today = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul")).DateTime);
        var tomorrow = today.AddDays(1);
        var rentals = await db.Reservations.Where(r => db.Items.Any(i => i.Id == r.ItemId) &&
            ((r.Status == ReservationStatus.Approved && r.StartDate >= today && r.StartDate <= tomorrow) ||
             (r.Status == ReservationStatus.Active && r.EndDate >= today && r.EndDate <= tomorrow))).ToListAsync(ct);
        foreach (var rental in rentals) await events.StageRentalAsync(rental, rental.Status == ReservationStatus.Approved ? "deliveryReminder" : "returnReminder", ct);
        await db.SaveChangesAsync(ct);
        await events.PublishAsync(ct);
    }
}
