using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Tests.Reservations;

public sealed class ReservationTests
{
    [Fact]
    public void Create_WhenEndPrecedesStart_Throws()
    {
        var action = () => Reservation.Create(
            Guid.NewGuid(), Guid.NewGuid(), new DateOnly(2026, 11, 10), new DateOnly(2026, 11, 9));

        Assert.Throws<ArgumentException>(action);
    }

    [Fact]
    public void Approve_WhenPending_ChangesStatus()
    {
        var reservation = CreateReservation();

        reservation.Approve();

        Assert.Equal(ReservationStatus.Approved, reservation.Status);
    }

    [Fact]
    public void Reject_WhenAlreadyApproved_Throws()
    {
        var reservation = CreateReservation();
        reservation.Approve();

        Assert.Throws<InvalidOperationException>(() => reservation.Reject());
    }

    [Fact]
    public void Overlaps_WhenDatesTouch_ReturnsTrue()
    {
        var reservation = CreateReservation();

        Assert.True(reservation.Overlaps(new DateOnly(2026, 11, 12), new DateOnly(2026, 11, 14)));
    }

    private static Reservation CreateReservation() => Reservation.Create(
        Guid.NewGuid(), Guid.NewGuid(), new DateOnly(2026, 11, 10), new DateOnly(2026, 11, 12));
}
