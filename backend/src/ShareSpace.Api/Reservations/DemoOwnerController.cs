using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Reservations;

// Local integration adapter until the shared listing and JWT modules arrive.
// These routes deliberately return 404 outside Development.
[ApiController]
[Route("api/demo/owner/reservations")]
public sealed class DemoOwnerController(ShareSpaceDbContext database,
    ReservationService service, IWebHostEnvironment environment) : ControllerBase
{
    private static readonly Guid DemoItem = Guid.Parse("00000000-0000-0000-0000-000000000001");

    [HttpGet]
    public async Task<IActionResult> Incoming(CancellationToken ct)
    {
        if (!environment.IsDevelopment()) return NotFound();
        var items = await database.Reservations.AsNoTracking()
            .Where(x => x.ItemId == DemoItem).ToListAsync(ct);
        return Ok(items.OrderByDescending(x => x.CreatedAtUtc).Select(ReservationResponse.From));
    }

    [HttpPost("{id:guid}/{decision}")]
    public async Task<IActionResult> Decide(Guid id, string decision, CancellationToken ct)
    {
        if (!environment.IsDevelopment()) return NotFound();
        if (decision != "Approve" && decision != "Reject") return BadRequest();
        var reservation = await database.Reservations.SingleOrDefaultAsync(x => x.Id == id, ct);
        if (reservation is null || reservation.ItemId != DemoItem) return NotFound();
        try
        {
            var action = decision == "Approve" ? ReservationAction.Approve : ReservationAction.Reject;
            return Ok(ReservationResponse.From(await service.ChangeStatusAsync(id, action, ct)));
        }
        catch (InvalidOperationException) { return Conflict(); }
        catch (DbUpdateConcurrencyException) { return Conflict(); }
    }
}
