using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Models;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Payments;

public sealed class TestPayment
{
    public Guid Id { get; set; }
    public Guid ReservationId { get; set; }
    public Guid PayerId { get; set; }
    public decimal RentalAmount { get; set; }
    public decimal DepositAmount { get; set; }
    public string Status { get; set; } = "Failed";
    public string Scenario { get; set; } = "decline";
    public DateTimeOffset CreatedAtUtc { get; set; }
    public DateTimeOffset? RefundedAtUtc { get; set; }

    public static void Configure(ModelBuilder model)
    {
        var payment = model.Entity<TestPayment>();
        payment.Property(x => x.RentalAmount).HasPrecision(20, 2);
        payment.Property(x => x.DepositAmount).HasPrecision(12, 2);
        payment.Property(x => x.Status).HasMaxLength(16);
        payment.Property(x => x.Scenario).HasMaxLength(16);
        payment.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
        payment.HasOne<User>().WithMany().HasForeignKey(x => x.PayerId).OnDelete(DeleteBehavior.Restrict);
        payment.HasIndex(x => x.ReservationId).IsUnique().HasFilter("\"Status\" IN ('Succeeded', 'Refunded')");
        payment.HasIndex(x => new { x.PayerId, x.CreatedAtUtc });
    }
}
