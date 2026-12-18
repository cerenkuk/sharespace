using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;
namespace ShareSpace.Api.Rentals;

[ApiController, Authorize, Route("api/rentals")]
public sealed class RentalsController(ShareSpaceDbContext db, RentalVerificationService service, ReservationAccess access) : ControllerBase
{
    private Guid Actor => ReservationAccess.Actor(User);
    [HttpPost("{id:guid}/tokens/{purpose}")]
    public async Task<IActionResult> Issue(Guid id, VerificationPurpose purpose, CancellationToken ct)
    {
        if (!Enum.IsDefined(purpose)) return BadRequest();
        if (!await access.Participants(Actor).AnyAsync(x => x.Id == id && x.RenterId == Actor, ct)) return NotFound();
        try {
            var result = await service.IssueAsync(id, Actor, purpose, ct);
            return Ok(new { verificationId = result.Id, token = result.Token, purpose = purpose.ToString(), validForSeconds = 300 });
        } catch (InvalidOperationException) { return Conflict(new ProblemDetails { Title = "Photo required or reservation is not ready" }); }
        catch (UnauthorizedAccessException) { return NotFound(); }
    }
    [HttpPost("verify")]
    public async Task<IActionResult> Verify(VerifyRentalRequest request, CancellationToken ct)
    {
        if (!Enum.IsDefined(request.Purpose)) return BadRequest();
        var r = await access.Participants(Actor).AsNoTracking().SingleOrDefaultAsync(x => x.Id == request.ReservationId && x.RenterId != Actor, ct);
        if (r is null || !await db.QrVerifications.AnyAsync(x => x.Id == request.VerificationId && x.ReservationId == r.Id, ct)) return NotFound();
        try {
            await service.VerifyAsync(request.VerificationId, request.Token, Actor, request.Purpose, ct);
            return Ok(new { verified = true });
        } catch (InvalidOperationException) { return Conflict(new ProblemDetails { Title = "Token expired, used, invalid, or rental state changed" }); }
        catch (DbUpdateConcurrencyException) { return Conflict(); }
        catch (UnauthorizedAccessException) { return NotFound(); }
    }
}
public sealed record VerifyRentalRequest(Guid VerificationId, Guid ReservationId, string Token, VerificationPurpose Purpose);
