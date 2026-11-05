using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Reservations;

public sealed class EfReservationRepository(ShareSpaceDbContext database) : IReservationRepository
{
    public async Task AddAsync(Reservation reservation, CancellationToken cancellationToken) =>
        await database.Reservations.AddAsync(reservation, cancellationToken);

    public Task<Reservation?> GetAsync(Guid id, CancellationToken cancellationToken) =>
        database.Reservations.SingleOrDefaultAsync(x => x.Id == id, cancellationToken);

    public async Task<IReadOnlyList<Reservation>> ListForRenterAsync(
        Guid renterId,
        CancellationToken cancellationToken)
    {
        var reservations = await database.Reservations
            .AsNoTracking()
            .Where(x => x.RenterId == renterId)
            .ToListAsync(cancellationToken);
        return reservations.OrderByDescending(x => x.CreatedAtUtc).ToList();
    }

    public Task<bool> HasConflictAsync(
        Guid itemId,
        DateOnly startDate,
        DateOnly endDate,
        CancellationToken cancellationToken) =>
        database.Reservations.AnyAsync(
            x => x.ItemId == itemId
                 && (x.Status == ReservationStatus.Pending
                     || x.Status == ReservationStatus.Approved
                     || x.Status == ReservationStatus.Active)
                 && x.StartDate <= endDate
                 && startDate <= x.EndDate,
            cancellationToken);

    public Task SaveChangesAsync(CancellationToken cancellationToken) =>
        database.SaveChangesAsync(cancellationToken);
}
