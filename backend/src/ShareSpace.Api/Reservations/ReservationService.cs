namespace ShareSpace.Api.Reservations;

public sealed class ReservationService(IReservationRepository repository)
{
    public async Task<Reservation> CreateAsync(
        Guid itemId,
        Guid renterId,
        DateOnly startDate,
        DateOnly endDate,
        CancellationToken cancellationToken, decimal? dailyPrice = null, decimal? deposit = null)
    {
        if (endDate < startDate) throw new ArgumentException("End date cannot be before start date.");
        if (await repository.HasConflictAsync(itemId, startDate, endDate, cancellationToken))
            throw new ReservationConflictException("The item is unavailable for the selected dates.");

        var reservation = Reservation.Create(itemId, renterId, startDate, endDate, dailyPrice, deposit);
        await repository.AddAsync(reservation, cancellationToken);
        try { await repository.SaveChangesAsync(cancellationToken); }
        catch (Microsoft.EntityFrameworkCore.DbUpdateException exception)
            when (exception.InnerException is Npgsql.PostgresException { SqlState: "23P01" })
        {
            throw new ReservationConflictException("The item is unavailable for the selected dates.");
        }
        return reservation;
    }

    public async Task<Reservation> ChangeStatusAsync(
        Guid id,
        ReservationAction action,
        CancellationToken cancellationToken)
    {
        var reservation = await repository.GetAsync(id, cancellationToken)
            ?? throw new KeyNotFoundException("Reservation was not found.");

        switch (action)
        {
            case ReservationAction.Approve: reservation.Approve(); break;
            case ReservationAction.Reject: reservation.Reject(); break;
            case ReservationAction.Cancel: reservation.Cancel(); break;
            default: throw new ArgumentOutOfRangeException(nameof(action));
        }

        await repository.SaveChangesAsync(cancellationToken);
        return reservation;
    }
}

public enum ReservationAction { Approve, Reject, Cancel }

public sealed class ReservationConflictException(string message) : Exception(message);
