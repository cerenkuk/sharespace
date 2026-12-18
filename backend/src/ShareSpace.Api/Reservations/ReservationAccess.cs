using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Reservations;

public sealed class ReservationAccess(ShareSpaceDbContext db)
{
    public static Guid Actor(ClaimsPrincipal user) => Guid.Parse(user.FindFirstValue(ClaimTypes.NameIdentifier) ?? user.FindFirstValue("sub")!);
    public IQueryable<Reservation> Participants(Guid actor) => db.Reservations.Where(r =>
        db.Items.Any(i => i.Id == r.ItemId && (i.OwnerId == actor || r.RenterId == actor)));
    public Task<bool> IsOwner(Guid item, Guid actor, CancellationToken ct) => db.Items.AnyAsync(i => i.Id == item && i.OwnerId == actor, ct);
    public async Task<ReservationResponse> Response(Reservation r, Guid actor, CancellationToken ct) =>
        ReservationResponse.From(r, await db.Items.Where(i => i.Id == r.ItemId).Select(i => i.Title).FirstOrDefaultAsync(ct) ?? "", r.RenterId == actor);
}
