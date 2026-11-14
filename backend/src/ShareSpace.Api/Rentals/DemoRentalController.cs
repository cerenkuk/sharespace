using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Rentals;

[ApiController]
[Route("api/demo/rentals")]
public sealed class DemoRentalController(ShareSpaceDbContext database,
    RentalVerificationService service, IWebHostEnvironment environment) : ControllerBase
{
    private static readonly Guid Item = Guid.Parse("00000000-0000-0000-0000-000000000001");
    private static readonly Guid Renter = Guid.Parse("00000000-0000-0000-0000-000000000002");

    [HttpPost("{id:guid}/tokens/{purpose}")]
    public async Task<IActionResult> Issue(Guid id, VerificationPurpose purpose, CancellationToken ct)
    {
        if (!environment.IsDevelopment()) return NotFound();
        if (!Enum.IsDefined(purpose)) return BadRequest();
        if (!await database.Reservations.AnyAsync(x => x.Id == id && x.ItemId == Item && x.RenterId == Renter, ct))
            return NotFound();
        try
        {
            var result = await service.IssueAsync(id, Renter, purpose, ct);
            return Ok(new { verificationId = result.Id, token = result.Token, purpose = purpose.ToString(), validForSeconds = 300 });
        }
        catch (InvalidOperationException) { return Conflict(new ProblemDetails { Title = "Reservation is not ready for this operation" }); }
    }

    [HttpPost("verify")]
    public async Task<IActionResult> Verify(VerifyDemoRequest request, CancellationToken ct)
    {
        if (!environment.IsDevelopment()) return NotFound();
        if (!Enum.IsDefined(request.Purpose)) return BadRequest();
        var qr = await database.QrVerifications.AsNoTracking().SingleOrDefaultAsync(x => x.Id == request.VerificationId, ct);
        if (qr is null || qr.ReservationId != request.ReservationId ||
            !await database.Reservations.AnyAsync(x => x.Id == qr.ReservationId && x.ItemId == Item && x.RenterId == Renter, ct))
            return NotFound();
        try
        {
            await service.VerifyAsync(request.VerificationId, request.Token, Renter, request.Purpose, ct);
            return Ok(new { verified = true });
        }
        catch (InvalidOperationException) { return Conflict(new ProblemDetails { Title = "Token expired, used, invalid, or rental state changed" }); }
        catch (DbUpdateConcurrencyException) { return Conflict(); }
    }
}

public sealed record VerifyDemoRequest(Guid VerificationId, Guid ReservationId, string Token, VerificationPurpose Purpose);
