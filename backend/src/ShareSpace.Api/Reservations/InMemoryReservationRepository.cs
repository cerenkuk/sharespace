using System.Collections.Concurrent;

namespace ShareSpace.Api.Reservations;

public sealed class InMemoryReservationRepository : IReservationRepository
{
    private readonly ConcurrentDictionary<Guid, Reservation> _reservations = new();

    public Task AddAsync(Reservation reservation, CancellationToken cancellationToken)
    {
        if (!_reservations.TryAdd(reservation.Id, reservation))
            throw new InvalidOperationException("Reservation already exists.");
        return Task.CompletedTask;
    }

    public Task<Reservation?> GetAsync(Guid id, CancellationToken cancellationToken)
    {
        _reservations.TryGetValue(id, out var reservation);
        return Task.FromResult(reservation);
    }

    public Task<IReadOnlyList<Reservation>> ListForRenterAsync(Guid renterId, CancellationToken cancellationToken)
    {
        IReadOnlyList<Reservation> reservations = _reservations.Values
            .Where(x => x.RenterId == renterId)
            .OrderByDescending(x => x.CreatedAtUtc)
            .ToList();
        return Task.FromResult(reservations);
    }

    public Task<bool> HasConflictAsync(Guid itemId, DateOnly startDate, DateOnly endDate, CancellationToken cancellationToken)
    {
        var conflict = _reservations.Values.Any(x => x.ItemId == itemId && x.Overlaps(startDate, endDate));
        return Task.FromResult(conflict);
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken) => Task.CompletedTask;
}
