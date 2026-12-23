using ShareSpace.Api.Community;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
namespace ShareSpace.Api.Reservations;

[ApiController, Authorize, Route("api/owner/reservations")]
public sealed class OwnerReservationsController(ShareSpaceDbContext db, ReservationService service, ReservationAccess access) : ControllerBase
{
    private Guid Actor => ReservationAccess.Actor(User);
    [HttpGet]
    public async Task<IActionResult> Incoming(CancellationToken ct)
    {
        var rows = await access.Participants(Actor).Where(x => x.RenterId != Actor).AsNoTracking().ToListAsync(ct);
        var result = new List<ReservationResponse>();
        foreach (var r in rows.OrderByDescending(x => x.CreatedAtUtc)) result.Add(await access.Response(r, Actor, ct));
        return Ok(result);
    }
    [HttpPost("{id:guid}/{decision}")]
    public async Task<IActionResult> Decide(Guid id, string decision, CancellationToken ct)
    {
        if (decision is not ("Approve" or "Reject")) return BadRequest();
        var r = await access.Participants(Actor).SingleOrDefaultAsync(x => x.Id == id && x.RenterId != Actor, ct);
        if (r is null) return NotFound();
        if (decision == "Approve" && (!await db.Items.AnyAsync(i => i.Id == r.ItemId && i.IsActive && i.DeletedAtUtc == null && !db.Set<ListingModeration>().Any(m => m.Id == i.Id), ct) ||
            await db.ItemAvailability.AnyAsync(x => x.ItemId == r.ItemId && x.IsBlocked && x.StartDate <= r.EndDate && r.StartDate <= x.EndDate, ct))) return Conflict();
        try { return Ok(await access.Response(await service.ChangeStatusAsync(id, decision == "Approve" ? ReservationAction.Approve : ReservationAction.Reject, ct), Actor, ct)); }
        catch (InvalidOperationException) { return Conflict(); }
        catch (DbUpdateConcurrencyException) { return Conflict(); }
    }
}
