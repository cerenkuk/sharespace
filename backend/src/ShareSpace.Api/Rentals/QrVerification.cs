using System.Security.Cryptography;
using System.Text;

namespace ShareSpace.Api.Rentals;

public enum VerificationPurpose { Delivery, Return }

public sealed class QrVerification
{
    private QrVerification() { }
    public Guid Id { get; private init; }
    public Guid ReservationId { get; private init; }
    public Guid VerifierId { get; private init; }
    public VerificationPurpose Purpose { get; private init; }
    public string TokenHash { get; private init; } = "";
    public DateTimeOffset ExpiresAtUtc { get; private init; }
    public DateTimeOffset? UsedAtUtc { get; private set; }

    public static (QrVerification Verification, string Token) Issue(
        Guid reservationId, Guid verifierId, VerificationPurpose purpose, DateTimeOffset now)
    {
        if (reservationId == Guid.Empty || verifierId == Guid.Empty)
            throw new ArgumentException("Reservation and verifier are required.");
        if (!Enum.IsDefined(purpose)) throw new ArgumentOutOfRangeException(nameof(purpose));
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        return (new QrVerification
        {
            Id = Guid.NewGuid(), ReservationId = reservationId, VerifierId = verifierId,
            Purpose = purpose, TokenHash = Hash(token), ExpiresAtUtc = now.AddMinutes(5)
        }, token);
    }

    public void Consume(string token, Guid verifierId, VerificationPurpose purpose, DateTimeOffset now)
    {
        if (UsedAtUtc != null) throw new InvalidOperationException("QR has already been used.");
        if (now >= ExpiresAtUtc) throw new InvalidOperationException("QR has expired.");
        if (verifierId != VerifierId || purpose != Purpose)
            throw new InvalidOperationException("QR does not belong to this operation.");
        if (string.IsNullOrWhiteSpace(token) || token.Length != 64 ||
            !CryptographicOperations.FixedTimeEquals(
                Encoding.ASCII.GetBytes(Hash(token)), Encoding.ASCII.GetBytes(TokenHash)))
            throw new InvalidOperationException("Invalid QR token.");
        UsedAtUtc = now;
    }

    private static string Hash(string token) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));
}
