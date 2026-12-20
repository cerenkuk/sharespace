using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Rentals;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Community;

public sealed class TrustWeights
{
    public double OnTime { get; set; } = 30;
    public double Completed { get; set; } = 25;
    public double Reviews { get; set; } = 20;
    public double IncidentFree { get; set; } = 15;
    public double Verified { get; set; } = 10;
    public int MinimumCompleted { get; set; } = 3;

    public bool IsValid() => MinimumCompleted > 0 && new[] { OnTime, Completed, Reviews, IncidentFree, Verified }
        .All(x => double.IsFinite(x) && x >= 0) && double.IsFinite(Sum) && Sum > 0;
    internal double Sum => OnTime + Completed + Reviews + IncidentFree + Verified;
}

public record TrustInputs(int Completed, int Cancelled, int Disputed, int Returns, int OnTime,
    double? AverageStars, int Verified);

public static class TrustCalculator
{
    public static int? Calculate(TrustInputs inputs, TrustWeights weights)
    {
        if (inputs.Completed < weights.MinimumCompleted) return null;
        double Ratio(int count, int total) => total == 0 ? 0.5 : (double)count / total;
        var attempted = inputs.Completed + inputs.Cancelled;
        var weighted = weights.OnTime * Ratio(inputs.OnTime, inputs.Returns)
            + weights.Completed * Ratio(inputs.Completed, attempted)
            + weights.Reviews * ((inputs.AverageStars - 1) / 4 ?? 0.5)
            + weights.IncidentFree * (1 - Ratio(inputs.Cancelled + inputs.Disputed, attempted))
            + weights.Verified * Ratio(inputs.Verified, inputs.Completed);
        return (int)Math.Round(Math.Clamp(100 * weighted / weights.Sum, 0, 100), MidpointRounding.AwayFromZero);
    }

    public static string Label(int? score) => score switch
    {
        null => "Yetersiz veri",
        >= 90 => "Yüksek güven",
        >= 70 => "İyi",
        >= 50 => "Orta",
        _ => "Düşük"
    };
}

[ApiController]
[ServiceFilter(typeof(CommunityDirectoryFilter))]
[Authorize(Policy = CommunityIdentity.Policy)]
[Route("api/community")]
public sealed class CommunityTrust(ShareSpaceDbContext db, CommunityDirectory directory, TimeProvider clock,
    Microsoft.Extensions.Options.IOptions<TrustWeights> options) : ControllerBase
{
    private Guid Actor => User.UserId()!.Value;
    private Guid? Owner(Guid itemId) => directory.Listings.FirstOrDefault(x => x.Id == itemId)?.OwnerId;

    private IQueryable<Reservation> Rentals(Guid userId)
    {
        var ownItems = directory.Listings.Where(x => x.OwnerId == userId).Select(x => x.Id).ToArray();
        return db.Reservations.Where(x => x.RenterId == userId || ownItems.Contains(x.ItemId));
    }

    [HttpGet("reviews/eligible")]
    public async Task<IActionResult> Eligible(CancellationToken ct)
    {
        var submitted = db.Set<Review>().Where(x => x.AuthorId == Actor).Select(x => x.ReservationId);
        var rows = await Rentals(Actor).Where(x => x.Status == ReservationStatus.Completed && !submitted.Contains(x.Id))
            .OrderByDescending(x => x.EndDate).ToListAsync(ct);
        return Ok(rows.Where(x => Owner(x.ItemId) is Guid owner && owner != x.RenterId).Select(x => new
        {
            x.Id, x.EndDate,
            ItemName = directory.Listings.First(listing => listing.Id == x.ItemId).Name
        }));
    }

    [HttpGet("reviews")]
    public async Task<IActionResult> Reviews(CancellationToken ct) => Ok(await db.Set<Review>()
        .Where(x => x.AuthorId == Actor || x.RecipientId == Actor).OrderByDescending(x => x.Id).Take(100).ToListAsync(ct));

    [HttpPost("reviews")]
    public async Task<IActionResult> Review(ReviewInput input, CancellationToken ct)
    {
        var rental = await Rentals(Actor).SingleOrDefaultAsync(x => x.Id == input.ReservationId, ct);
        if (rental is null) return NotFound();
        var owner = Owner(rental.ItemId);
        if (rental.Status != ReservationStatus.Completed || owner is null || owner == rental.RenterId)
            return BadRequest(new { message = "Yalnızca tamamlanmış kiralamalar değerlendirilebilir." });
        if (await db.Set<Review>().AnyAsync(x => x.ReservationId == rental.Id && x.AuthorId == Actor, ct)) return Conflict();
        db.Add(new Review { ReservationId = rental.Id, AuthorId = Actor,
            RecipientId = Actor == rental.RenterId ? owner.Value : rental.RenterId,
            Stars = input.Stars, Comment = input.Comment?.Trim() ?? "" });
        try { await db.SaveChangesAsync(ct); }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            return Conflict(new { message = "Bu kiralamayı zaten değerlendirdiniz." });
        }
        return NoContent();
    }

    [HttpGet("trust")]
    public async Task<IActionResult> Trust(CancellationToken ct)
    {
        var inputs = await Inputs(Actor, ct);
        var score = TrustCalculator.Calculate(inputs, options.Value);
        var now = clock.GetUtcNow();
        var actor = Actor;
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "TrustScores" ("Id", "Score", "Completed", "CalculatedAt")
            VALUES ({actor}, {score}, {inputs.Completed}, {now})
            ON CONFLICT ("Id") DO UPDATE SET "Score" = EXCLUDED."Score", "Completed" = EXCLUDED."Completed",
                "CalculatedAt" = EXCLUDED."CalculatedAt"
            WHERE "TrustScores"."CalculatedAt" <= EXCLUDED."CalculatedAt"
            """, ct);
        return Ok(new { score, label = TrustCalculator.Label(score), inputs, weights = options.Value });
    }

    [HttpGet("users/{userId:guid}/trust")]
    public async Task<IActionResult> PublicTrust(Guid userId, CancellationToken ct)
    {
        if (!await db.Users.AnyAsync(x => x.Id == userId, ct)) return NotFound();
        var inputs = await Inputs(userId, ct);
        var score = TrustCalculator.Calculate(inputs, options.Value);
        var name = await db.UserProfiles.Where(x => x.UserId == userId).Select(x => x.FullName).SingleAsync(ct);
        return Ok(new { userId, name, score, label = TrustCalculator.Label(score), completedRentals = inputs.Completed, minimumCompleted = options.Value.MinimumCompleted });
    }

    private async Task<TrustInputs> Inputs(Guid userId, CancellationToken ct)
    {
        var rentals = Rentals(userId);
        var completed = rentals.Where(x => x.Status == ReservationStatus.Completed);
        var ids = completed.Select(x => x.Id);
        var returns = await db.ReturnRecords.Where(x => ids.Contains(x.ReservationId))
            .Join(completed, x => x.ReservationId, x => x.Id, (record, rental) => new
            {
                record.VerifiedAtUtc, rental.EndDate,
                Delivered = db.DeliveryRecords.Any(d => d.ReservationId == rental.Id)
            }).ToListAsync(ct);
        var timeZone = TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul");
        return new TrustInputs(
            await completed.CountAsync(ct),
            await rentals.CountAsync(x => x.Status == ReservationStatus.Cancelled && x.RenterId == userId, ct),
            await db.Set<Complaint>().Where(x => x.TargetType == "rental" && x.Status == "upheld"
                && x.ReporterId != userId && ids.Contains(x.TargetId)).Select(x => x.TargetId).Distinct().CountAsync(ct),
            returns.Count,
            returns.Count(x => DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(x.VerifiedAtUtc, timeZone).DateTime) <= x.EndDate),
            await db.Set<Review>().Where(x => x.RecipientId == userId).AverageAsync(x => (double?)x.Stars, ct),
            returns.Count(x => x.Delivered));
    }

    [HttpGet("sustainability")]
    public async Task<IActionResult> Sustainability(CancellationToken ct)
    {
        var completed = await Rentals(Actor).Where(x => x.Status == ReservationStatus.Completed).ToListAsync(ct);
        var nowKnown = completed.Where(x => Owner(x.ItemId).HasValue).ToList();
        foreach (var rental in nowKnown)
        {
            var owner = Owner(rental.ItemId)!.Value;
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT INTO "SustainabilityRecords" ("Id", "ItemId", "RenterId", "OwnerId")
                VALUES ({rental.Id}, {rental.ItemId}, {rental.RenterId}, {owner})
                ON CONFLICT ("Id") DO NOTHING
                """, ct);
        }
        return Ok(new
        {
            completedRentals = completed.Count,
            reusedItems = completed.Select(x => x.ItemId).Distinct().Count(),
            methodology = "Her tamamlanan kiralama bir kullanım sayılır. Aynı eşya bir kez sayılır. Çevresel tasarruf ölçülmedi."
        });
    }

    public record ReviewInput(Guid ReservationId, [Range(1, 5)] int Stars, [StringLength(2000)] string? Comment);
}
