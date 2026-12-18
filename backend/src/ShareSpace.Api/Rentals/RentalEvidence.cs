namespace ShareSpace.Api.Rentals;

public sealed class RentalEvidence
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ReservationId { get; set; }
    public Guid? UploadedById { get; set; }
    public VerificationPurpose Purpose { get; set; }
    public string StorageName { get; set; } = "";
    public string ContentType { get; set; } = "";
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class DamageReport
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ReservationId { get; set; }
    public Guid? ReportedById { get; set; }
    public string Description { get; set; } = "";
    public DateTimeOffset CreatedAtUtc { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class RentalTransaction
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ReservationId { get; set; }
    public DateTimeOffset StartedAtUtc { get; set; }
    public DateTimeOffset? CompletedAtUtc { get; set; }
}

public sealed class DeliveryRecord
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ReservationId { get; set; }
    public Guid VerificationId { get; set; }
    public DateTimeOffset VerifiedAtUtc { get; set; }
}

public sealed class ReturnRecord
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ReservationId { get; set; }
    public Guid VerificationId { get; set; }
    public DateTimeOffset VerifiedAtUtc { get; set; }
}
