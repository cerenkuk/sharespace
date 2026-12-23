using ShareSpace.Api.Community;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Rentals;

// Invoked by the authenticated integration layer. Actor identity must come from
// verified claims, never from an untrusted request body.
public sealed class RentalVerificationService(ShareSpaceDbContext database, TimeProvider clock, CommunityEvents? events = null)
{
    public async Task<(Guid Id, string Token)> IssueAsync(Guid reservationId, Guid actorId,
        VerificationPurpose purpose, CancellationToken cancellationToken = default)
    {
        var reservation = await database.Reservations.SingleAsync(x => x.Id == reservationId, cancellationToken);
        if (actorId != reservation.RenterId) throw new UnauthorizedAccessException();
        var expected = purpose == VerificationPurpose.Delivery ? ReservationStatus.Approved : ReservationStatus.Active;
        if (reservation.Status != expected) throw new InvalidOperationException("Reservation is not ready for this operation.");
        var ownerId = await database.Items.Where(x => x.Id == reservation.ItemId).Select(x => (Guid?)x.OwnerId).SingleOrDefaultAsync(cancellationToken)
            ?? throw new UnauthorizedAccessException();
        if (ownerId == actorId) throw new UnauthorizedAccessException();
        if (!await database.RentalEvidence.AnyAsync(x => x.ReservationId == reservationId && x.Purpose == purpose, cancellationToken))
            throw new InvalidOperationException("A photo for this operation is required.");
        var (verification, token) = QrVerification.Issue(reservationId, ownerId, purpose, clock.GetUtcNow());
        database.QrVerifications.Add(verification);
        await database.SaveChangesAsync(cancellationToken);
        return (verification.Id, token);
    }

    public async Task VerifyAsync(Guid verificationId, string token, Guid actorId,
        VerificationPurpose purpose, CancellationToken cancellationToken = default)
    {
        await using var transaction = await database.Database.BeginTransactionAsync(cancellationToken);
        var qr = await database.QrVerifications.SingleAsync(x => x.Id == verificationId, cancellationToken);
        var reservation = await database.Reservations.SingleAsync(x => x.Id == qr.ReservationId, cancellationToken);
        if (!await database.Items.AnyAsync(x => x.Id == reservation.ItemId && x.OwnerId == actorId, cancellationToken)) throw new UnauthorizedAccessException();
        if (!await database.RentalEvidence.AnyAsync(x => x.ReservationId == reservation.Id && x.Purpose == purpose, cancellationToken)) throw new InvalidOperationException("A photo is required.");
        qr.Consume(token, actorId, purpose, clock.GetUtcNow());
        var now = clock.GetUtcNow();
        if (purpose == VerificationPurpose.Delivery) {
            reservation.StartRental();
            database.RentalTransactions.Add(new RentalTransaction { ReservationId = reservation.Id, StartedAtUtc = now });
            database.DeliveryRecords.Add(new DeliveryRecord { ReservationId = reservation.Id, VerificationId = qr.Id, VerifiedAtUtc = now });
        }
        else {
            reservation.CompleteRental();
            var rental = await database.RentalTransactions.SingleAsync(x => x.ReservationId == reservation.Id, cancellationToken);
            rental.CompletedAtUtc = now;
            database.ReturnRecords.Add(new ReturnRecord { ReservationId = reservation.Id, VerificationId = qr.Id, VerifiedAtUtc = now });
        }
        if (events is not null) await events.StageRentalAsync(reservation, purpose == VerificationPurpose.Delivery ? "deliveryVerified" : "returnVerified", cancellationToken);
        await database.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        if (events is not null) await events.PublishAsync(CancellationToken.None);
    }
}
