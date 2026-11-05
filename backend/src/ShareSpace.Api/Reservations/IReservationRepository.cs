namespace ShareSpace.Api.Reservations;

public interface IReservationRepository
{
    Task AddAsync(Reservation reservation, CancellationToken cancellationToken);
    Task<Reservation?> GetAsync(Guid id, CancellationToken cancellationToken);
    Task<IReadOnlyList<Reservation>> ListForRenterAsync(Guid renterId, CancellationToken cancellationToken);
    Task<bool> HasConflictAsync(Guid itemId, DateOnly startDate, DateOnly endDate, CancellationToken cancellationToken);
    Task SaveChangesAsync(CancellationToken cancellationToken);
}
