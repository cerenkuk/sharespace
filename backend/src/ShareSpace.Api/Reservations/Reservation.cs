namespace ShareSpace.Api.Reservations;

public sealed class Reservation
{
    private Reservation() { }

    public Guid Id { get; private init; }
    public Guid ItemId { get; private init; }
    public Guid RenterId { get; private init; }
    public DateOnly StartDate { get; private init; }
    public DateOnly EndDate { get; private init; }
    public decimal? AgreedDailyPrice { get; private init; }
    public decimal? AgreedDepositAmount { get; private init; }
    public decimal? TotalPrice { get; private init; }
    public ReservationStatus Status { get; private set; }
    public DateTimeOffset CreatedAtUtc { get; private init; }

    public static Reservation Create(Guid itemId, Guid renterId, DateOnly startDate, DateOnly endDate, decimal? dailyPrice = null, decimal? deposit = null)
    {
        if (itemId == Guid.Empty) throw new ArgumentException("Item is required.", nameof(itemId));
        if (renterId == Guid.Empty) throw new ArgumentException("Renter is required.", nameof(renterId));
        if (endDate < startDate) throw new ArgumentException("End date cannot be before start date.");

        return new Reservation
        {
            Id = Guid.NewGuid(),
            ItemId = itemId,
            RenterId = renterId,
            StartDate = startDate,
            EndDate = endDate,
            AgreedDailyPrice = dailyPrice,
            AgreedDepositAmount = deposit,
            TotalPrice = dailyPrice * (endDate.DayNumber - startDate.DayNumber + 1),
            Status = ReservationStatus.Pending,
            CreatedAtUtc = DateTimeOffset.UtcNow
        };
    }

    public bool Overlaps(DateOnly startDate, DateOnly endDate) =>
        Status is ReservationStatus.Pending or ReservationStatus.Approved or ReservationStatus.Active
        && StartDate <= endDate && startDate <= EndDate;

    public void Approve()
    {
        EnsureStatus(ReservationStatus.Pending, "Only pending reservations can be approved.");
        Status = ReservationStatus.Approved;
    }

    public void Reject()
    {
        EnsureStatus(ReservationStatus.Pending, "Only pending reservations can be rejected.");
        Status = ReservationStatus.Rejected;
    }

    public void Cancel()
    {
        if (Status is not (ReservationStatus.Pending or ReservationStatus.Approved))
            throw new InvalidOperationException("Only pending or approved reservations can be cancelled.");
        Status = ReservationStatus.Cancelled;
    }

    public void StartRental()
    {
        EnsureStatus(ReservationStatus.Approved, "Only approved reservations can start.");
        Status = ReservationStatus.Active;
    }

    public void CompleteRental()
    {
        EnsureStatus(ReservationStatus.Active, "Only active rentals can be completed.");
        Status = ReservationStatus.Completed;
    }

    private void EnsureStatus(ReservationStatus expected, string message)
    {
        if (Status != expected) throw new InvalidOperationException(message);
    }
}
