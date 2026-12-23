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
        if (!TryRange(from, to, DateOnly.FromDateTime(clock.GetUtcNow().UtcDateTime), interval, out var first, out var last))
            return BadRequest(new { message = "En fazla 367 günlük geçerli tarih aralığı ve day/month seçin." });
        var start = first.ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc);
        var end = last.AddDays(1).ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc);
        var startOffset = new DateTimeOffset(start);
        var endOffset = new DateTimeOffset(end);
        // Aggregate in PostgreSQL before materializing: no user details leave this endpoint.
        var users = await AdminAnalyticsQueries.Users(db, start, end).ToListAsync(ct);
        var listings = await AdminAnalyticsQueries.Listings(db, startOffset, endOffset).ToListAsync(ct);
        var rentals = await AdminAnalyticsQueries.Rentals(db, startOffset, endOffset).ToListAsync(ct);
        var payments = await AdminAnalyticsQueries.Payments(db, startOffset, endOffset).ToListAsync(ct);
        var refunds = await AdminAnalyticsQueries.Refunds(db, startOffset, endOffset).ToListAsync(ct);
        DateOnly Bucket(DateOnly date) => interval == "month" ? new(date.Year, date.Month, 1) : date;
        var series = Enumerable.Range(0, last.DayNumber - first.DayNumber + 1)
            .Select(first.AddDays).GroupBy(Bucket).Select(g => new {
                date = g.Key,
                users = users.Where(x => Bucket(new DateOnly(x.Year, x.Month, x.Day)) == g.Key).Sum(x => x.Count),
                listings = listings.Where(x => Bucket(new DateOnly(x.Year, x.Month, x.Day)) == g.Key).Sum(x => x.Count),
                rentals = rentals.Where(x => Bucket(new DateOnly(x.Year, x.Month, x.Day)) == g.Key).Sum(x => x.Count),
                testPaymentCount = payments.Where(x => Bucket(new DateOnly(x.Year, x.Month, x.Day)) == g.Key).Sum(x => x.Count),
                testPaidAmount = payments.Where(x => Bucket(new DateOnly(x.Year, x.Month, x.Day)) == g.Key).Sum(x => x.Amount),
                testRefundedAmount = refunds.Where(x => Bucket(new DateOnly(x.Year, x.Month, x.Day)) == g.Key).Sum(x => x.Amount)
            });
        return Ok(new { from = first, to = last, interval, timezone = "UTC", series });
    }

    public static bool TryRange(DateOnly? from, DateOnly? to, DateOnly today, string interval,
        out DateOnly first, out DateOnly last)
    {
        last = to ?? today;
        first = from ?? DateOnly.FromDayNumber(Math.Max(0, last.DayNumber - 29));
        return last != DateOnly.MaxValue && last >= first && last.DayNumber - first.DayNumber <= 366
            && interval is "day" or "month";
    }
}

// Project numeric date parts rather than a DateTimeOffset-derived DateTime key.
// EF/Npgsql otherwise carries the offset type mapping into the DateTime projection.
public static class AdminAnalyticsQueries
{
    public sealed record DayCount(int Year, int Month, int Day, int Count);
    public sealed record MoneyDayCount(int Year, int Month, int Day, int Count, decimal Amount);
    public static IQueryable<DayCount> Users(ShareSpaceDbContext db, DateTime start, DateTime end) =>
        db.Users.AsNoTracking().Where(x => x.CreatedAt >= start && x.CreatedAt < end)
            .GroupBy(x => new { x.CreatedAt.Year, x.CreatedAt.Month, x.CreatedAt.Day })
            .Select(g => new DayCount(g.Key.Year, g.Key.Month, g.Key.Day, g.Count()));
    public static IQueryable<DayCount> Listings(ShareSpaceDbContext db, DateTimeOffset start, DateTimeOffset end) =>
        db.Items.AsNoTracking().Where(x => x.CreatedAtUtc >= start && x.CreatedAtUtc < end)
            .GroupBy(x => new { x.CreatedAtUtc.UtcDateTime.Year, x.CreatedAtUtc.UtcDateTime.Month, x.CreatedAtUtc.UtcDateTime.Day })
            .Select(g => new DayCount(g.Key.Year, g.Key.Month, g.Key.Day, g.Count()));
    public static IQueryable<DayCount> Rentals(ShareSpaceDbContext db, DateTimeOffset start, DateTimeOffset end) =>
        db.Reservations.AsNoTracking().Where(x => x.CreatedAtUtc >= start && x.CreatedAtUtc < end)
            .GroupBy(x => new { x.CreatedAtUtc.UtcDateTime.Year, x.CreatedAtUtc.UtcDateTime.Month, x.CreatedAtUtc.UtcDateTime.Day })
            .Select(g => new DayCount(g.Key.Year, g.Key.Month, g.Key.Day, g.Count()));
    public static IQueryable<MoneyDayCount> Payments(ShareSpaceDbContext db, DateTimeOffset start, DateTimeOffset end) =>
        db.Set<ShareSpace.Api.Payments.TestPayment>().AsNoTracking().Where(x => x.CreatedAtUtc >= start && x.CreatedAtUtc < end)
            .GroupBy(x => new { x.CreatedAtUtc.UtcDateTime.Year, x.CreatedAtUtc.UtcDateTime.Month, x.CreatedAtUtc.UtcDateTime.Day })
            .Select(g => new MoneyDayCount(g.Key.Year, g.Key.Month, g.Key.Day, g.Count(),
                g.Sum(x => x.Status != "Failed" ? x.RentalAmount + x.DepositAmount : 0)));
    public static IQueryable<MoneyDayCount> Refunds(ShareSpaceDbContext db, DateTimeOffset start, DateTimeOffset end) =>
        db.Set<ShareSpace.Api.Payments.TestPayment>().AsNoTracking().Where(x => x.RefundedAtUtc >= start && x.RefundedAtUtc < end)
            .GroupBy(x => new { x.RefundedAtUtc!.Value.UtcDateTime.Year, x.RefundedAtUtc.Value.UtcDateTime.Month, x.RefundedAtUtc.Value.UtcDateTime.Day })
            .Select(g => new MoneyDayCount(g.Key.Year, g.Key.Month, g.Key.Day, g.Count(), g.Sum(x => x.RentalAmount + x.DepositAmount)));
}
