using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Community;

[ApiController]
[ServiceFilter(typeof(CommunityDirectoryFilter))]
[Authorize(Policy = CommunityIdentity.Policy)]
[Route("api/community")]
public sealed class CommunityManagement(ShareSpaceDbContext db, CommunityDirectory directory,
    TimeProvider clock) : ControllerBase
{
    private Guid Actor => User.UserId()!.Value;

    [HttpGet("complaints")]
    public async Task<IActionResult> Complaints(CancellationToken ct) => Ok(await db.Set<Complaint>()
        .Where(x => x.ReporterId == Actor).OrderByDescending(x => x.CreatedAt).Take(100).ToListAsync(ct));

    [HttpGet("complaint-targets")]
    public async Task<IActionResult> ComplaintTargets(CancellationToken ct)
    {
        var owned = directory.Listings.Where(x => x.OwnerId == Actor).Select(x => x.Id).ToArray();
        var rentals = await db.Reservations.Where(x => x.RenterId == Actor || owned.Contains(x.ItemId))
            .OrderByDescending(x => x.CreatedAtUtc).Take(100).ToListAsync(ct);
        return Ok(new
        {
            listings = await db.Items.AsNoTracking().Where(x => x.IsActive || x.OwnerId == Actor || db.Reservations.Any(r => r.ItemId == x.Id && r.RenterId == Actor))
                .Select(x => new { x.Id, Name = x.Title }).ToListAsync(ct),
            users = directory.Users.Where(x => x.Id != Actor).Select(x => new { x.Id, x.Name }),
            rentals = rentals.Select(x => new { x.Id, name = $"{x.StartDate:dd.MM.yyyy} – {x.EndDate:dd.MM.yyyy}" })
        });
    }

    [HttpPost("complaints")]
    public async Task<IActionResult> File(ComplaintInput input, CancellationToken ct)
    {
        var owned = directory.Listings.Where(x => x.OwnerId == Actor).Select(x => x.Id).ToArray();
        var allowed = input.TargetType switch
        {
            "user" => input.TargetId != Actor && directory.Users.Any(x => x.Id == input.TargetId),
            "listing" => directory.Listings.Any(x => x.Id == input.TargetId),
            "rental" => await db.Reservations.AnyAsync(x => x.Id == input.TargetId
                && (x.RenterId == Actor || owned.Contains(x.ItemId)), ct),
            _ => false
        };
        if (!allowed) return NotFound();
        if (string.IsNullOrWhiteSpace(input.Description)) return BadRequest();
        var complaint = new Complaint { ReporterId = Actor, TargetId = input.TargetId, TargetType = input.TargetType,
            Description = input.Description.Trim(), CreatedAt = clock.GetUtcNow() };
        db.Add(complaint);
        await db.SaveChangesAsync(ct);
        return Ok(complaint);
    }

    [Authorize(Policy = CommunityIdentity.AdminPolicy)]
    [HttpGet("admin")]
    public async Task<IActionResult> Admin([FromQuery] int page = 0, CancellationToken ct = default)
    {
        if (page is < 0 or > 10000) return BadRequest();
        var removed = await db.Set<ListingModeration>().Select(x => x.Id).ToListAsync(ct);
        var complaints = db.Set<Complaint>();
        var activeListings = await db.Items.CountAsync(x => x.IsActive, ct);
        var inactiveListings = await db.Items.CountAsync(x => !x.IsActive, ct);
        var rentalStatuses = await db.Reservations.AsNoTracking()
            .GroupBy(x => x.Status)
            .Select(g => new { status = g.Key.ToString(), count = g.Count() }).ToListAsync(ct);
        return Ok(new
        {
            users = directory.Users,
            listings = await db.Items.AsNoTracking().OrderBy(x => x.Title).ThenBy(x => x.Id)
                .Select(x => new { x.Id, Name = x.Title, x.OwnerId, x.IsActive, removed = removed.Contains(x.Id) }).ToListAsync(ct),
            complaints = await complaints.OrderByDescending(x => x.CreatedAt).ThenByDescending(x => x.Id)
                .Skip(page * 50).Take(50).ToListAsync(ct),
            stats = new
            {
                users = await db.Users.CountAsync(ct),
                listings = activeListings + inactiveListings,
                activeListings,
                inactiveListings,
                rentalStatuses,
                rentals = await db.Reservations.CountAsync(ct),
                completedRentals = await db.Reservations.CountAsync(x => x.Status == ReservationStatus.Completed, ct),
                openComplaints = await complaints.CountAsync(x => x.Status == "open" || x.Status == "reviewing", ct)
            },
            categoryDistribution = await db.Categories.AsNoTracking().OrderBy(c => c.Name)
                .Select(c => new { c.Id, c.Name, count = db.Items.Count(i => i.CategoryId == c.Id) })
                .ToListAsync(ct),
            cityDistribution = await db.Items.AsNoTracking().GroupBy(i => i.City.Trim().ToLower())
                .Select(g => new { city = g.Key, count = g.Count(),
                    activeCount = g.Count(i => i.IsActive), inactiveCount = g.Count(i => !i.IsActive) })
                .OrderByDescending(g => g.count).ThenBy(g => g.city).ToListAsync(ct),
            popularListings = await db.Reservations.AsNoTracking()
                .Where(r => r.Status == ReservationStatus.Completed).GroupBy(r => r.ItemId)
                .Select(g => new { itemId = g.Key, count = g.Count() })
                .Join(db.Items, r => r.itemId, i => i.Id, (r, i) => new { r.itemId, name = i.Title, r.count })
                .OrderByDescending(x => x.count).ThenBy(x => x.name).Take(5).ToListAsync(ct)
        });
    }

    [Authorize(Policy = CommunityIdentity.AdminPolicy)]
    [HttpPatch("admin/complaints/{id:guid}")]
    public async Task<IActionResult> Resolve(Guid id, ResolveInput input, CancellationToken ct)
    {
        if (input.Status is not ("open" or "reviewing" or "upheld" or "dismissed") ||
            (input.Status is "upheld" or "dismissed" && string.IsNullOrWhiteSpace(input.Resolution)))
            return BadRequest(new { message = "Geçerli bir durum ve karar için çözüm açıklaması girin." });
        var count = await db.Set<Complaint>().Where(x => x.Id == id).ExecuteUpdateAsync(update => update
            .SetProperty(x => x.Status, input.Status).SetProperty(x => x.Resolution, input.Resolution.Trim()), ct);
        return count == 0 ? NotFound() : NoContent();
    }

    [Authorize(Policy = CommunityIdentity.AdminPolicy)]
    [HttpPut("admin/listings/{id:guid}/remove")]
    public async Task<IActionResult> Remove(Guid id, CancellationToken ct)
    {
        var item = await db.Items.SingleOrDefaultAsync(x => x.Id == id, ct);
        if (item is null) return NotFound();
        item.IsActive = false;
        item.UpdatedAtUtc = clock.GetUtcNow();
        if (!await db.Set<ListingModeration>().AnyAsync(x => x.Id == id, ct)) db.Add(new ListingModeration { Id = id, ModeratorId = Actor, RemovedAt = clock.GetUtcNow() });
        await db.SaveChangesAsync(ct);
        return NoContent();
    }

    public record ComplaintInput([Required, StringLength(16)] string TargetType, Guid TargetId,
        [Required, StringLength(2000)] string Description);
    public record ResolveInput([Required, StringLength(20)] string Status, [StringLength(2000)] string Resolution = "");
}
