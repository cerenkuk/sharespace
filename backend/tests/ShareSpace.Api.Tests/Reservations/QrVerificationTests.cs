using ShareSpace.Api.Rentals;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Tests.Reservations;

public sealed class QrVerificationTests
{
    [Fact]
    public void Consume_CannotReplayToken()
    {
        var now = DateTimeOffset.UtcNow;
        var user = Guid.NewGuid();
        var (qr, token) = QrVerification.Issue(Guid.NewGuid(), user, VerificationPurpose.Delivery, now);
        Assert.NotEqual(token, qr.TokenHash);
        qr.Consume(token, user, VerificationPurpose.Delivery, now);
        Assert.Throws<InvalidOperationException>(() => qr.Consume(token, user, VerificationPurpose.Delivery, now));
    }

    [Fact]
    public void Consume_ExpiredTokenIsRejected()
    {
        var now = DateTimeOffset.UtcNow;
        var user = Guid.NewGuid();
        var (qr, token) = QrVerification.Issue(Guid.NewGuid(), user, VerificationPurpose.Return, now);
        Assert.Throws<InvalidOperationException>(() => qr.Consume(token, user, VerificationPurpose.Return, now.AddMinutes(5)));
        Assert.Null(qr.UsedAtUtc);
    }

    [Fact]
    public void Consume_WrongUserPurposeAndTokenAreRejected()
    {
        var now = DateTimeOffset.UtcNow;
        var user = Guid.NewGuid();
        var (qr, token) = QrVerification.Issue(Guid.NewGuid(), user, VerificationPurpose.Delivery, now);
        Assert.Throws<InvalidOperationException>(() => qr.Consume(token, Guid.NewGuid(), VerificationPurpose.Delivery, now));
        Assert.Throws<InvalidOperationException>(() => qr.Consume(token, user, VerificationPurpose.Return, now));
        Assert.Throws<InvalidOperationException>(() => qr.Consume(new string('0', 64), user, VerificationPurpose.Delivery, now));
        Assert.Null(qr.UsedAtUtc);
    }

    [Fact]
    public void Rental_FollowsApprovedActiveCompletedSequence()
    {
        var reservation = Reservation.Create(Guid.NewGuid(), Guid.NewGuid(), new(2026, 11, 10), new(2026, 11, 12));
        Assert.Throws<InvalidOperationException>(() => reservation.StartRental());
        reservation.Approve();
        reservation.StartRental();
        Assert.Equal(ReservationStatus.Active, reservation.Status);
        reservation.CompleteRental();
        Assert.Equal(ReservationStatus.Completed, reservation.Status);
        Assert.Throws<InvalidOperationException>(() => reservation.CompleteRental());
    }
}
