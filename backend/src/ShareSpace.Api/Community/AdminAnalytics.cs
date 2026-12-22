using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Community;

[ApiController]
[Authorize(Policy = CommunityIdentity.AdminPolicy)]
[Route("api/community/admin/analytics")]
public sealed class AdminAnalytics(ShareSpaceDbContext db, TimeProvider clock) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get([FromQuery] DateOnly? from, [FromQuery] DateOnly? to,
        [FromQuery] string interval = "day", CancellationToken ct = default)
    {
        var last = to ?? DateOnly.FromDateTime(clock.GetUtcNow().UtcDateTime);
        var first = from ?? last.AddDays(-29);
        if (last < first || last.DayNumber - first.DayNumber > 366 || interval is not ("day" or "month"))
            return BadRequest(new { message = "En fazla 367 günlük geçerli tarih aralığı ve day/month seçin." });
        var start = first.ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc);
        // Use an exclusive upper bound without overflowing DateOnly.MaxValue.
        if (last == DateOnly.MaxValue) return BadRequest();
        var end = last.AddDays(1).ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc);
        var startOffset = new DateTimeOffset(start);
        var endOffset = new DateTimeOffset(end);
        // Aggregate in PostgreSQL before materializing: no user details leave this endpoint.
        var users = await db.Users.AsNoTracking().Where(x => x.CreatedAt >= start && x.CreatedAt < end)
            .GroupBy(x => x.CreatedAt.Date).Select(g => new { day = g.Key, count = g.Count() }).ToListAsync(ct);
        var listings = await db.Items.AsNoTracking().Where(x => x.CreatedAtUtc >= startOffset && x.CreatedAtUtc < endOffset)
            .GroupBy(x => x.CreatedAtUtc.UtcDateTime.Date).Select(g => new { day = g.Key, count = g.Count() }).ToListAsync(ct);
        var rentals = await db.Reservations.AsNoTracking().Where(x => x.CreatedAtUtc >= startOffset && x.CreatedAtUtc < endOffset)
            .GroupBy(x => x.CreatedAtUtc.UtcDateTime.Date).Select(g => new { day = g.Key, count = g.Count() }).ToListAsync(ct);
        DateOnly Bucket(DateOnly date) => interval == "month" ? new(date.Year, date.Month, 1) : date;
        var series = Enumerable.Range(0, last.DayNumber - first.DayNumber + 1)
            .Select(first.AddDays).GroupBy(Bucket).Select(g => new {
                date = g.Key,
                users = users.Where(x => Bucket(DateOnly.FromDateTime(x.day)) == g.Key).Sum(x => x.count),
                listings = listings.Where(x => Bucket(DateOnly.FromDateTime(x.day)) == g.Key).Sum(x => x.count),
                rentals = rentals.Where(x => Bucket(DateOnly.FromDateTime(x.day)) == g.Key).Sum(x => x.count)
            });
        return Ok(new { from = first, to = last, interval, timezone = "UTC", series });
    }
}
