using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Persistence;

public sealed class ShareSpaceDbContext(DbContextOptions<ShareSpaceDbContext> options) : DbContext(options)
{
    public DbSet<Reservation> Reservations => Set<Reservation>();
    public DbSet<ShareSpace.Api.Rentals.RentalEvidence> RentalEvidence => Set<ShareSpace.Api.Rentals.RentalEvidence>();
    public DbSet<ShareSpace.Api.Rentals.DamageReport> DamageReports => Set<ShareSpace.Api.Rentals.DamageReport>();
    public DbSet<ShareSpace.Api.Rentals.RentalTransaction> RentalTransactions => Set<ShareSpace.Api.Rentals.RentalTransaction>();
    public DbSet<ShareSpace.Api.Rentals.DeliveryRecord> DeliveryRecords => Set<ShareSpace.Api.Rentals.DeliveryRecord>();
    public DbSet<ShareSpace.Api.Rentals.ReturnRecord> ReturnRecords => Set<ShareSpace.Api.Rentals.ReturnRecord>();
    public DbSet<ShareSpace.Api.Rentals.QrVerification> QrVerifications => Set<ShareSpace.Api.Rentals.QrVerification>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        var reservation = modelBuilder.Entity<Reservation>();
        reservation.ToTable("Reservations");
        reservation.HasKey(x => x.Id);
        reservation.Property(x => x.ItemId).IsRequired();
        reservation.Property(x => x.RenterId).IsRequired();
        reservation.Property(x => x.StartDate).IsRequired();
        reservation.Property(x => x.EndDate).IsRequired();
        reservation.Property(x => x.Status).HasConversion<string>().HasMaxLength(24).IsRequired().IsConcurrencyToken();
        reservation.Property(x => x.CreatedAtUtc).IsRequired();
        reservation.HasIndex(x => new { x.ItemId, x.StartDate, x.EndDate });
        reservation.HasIndex(x => new { x.RenterId, x.CreatedAtUtc });

        var qr = modelBuilder.Entity<ShareSpace.Api.Rentals.QrVerification>();
        var transaction = modelBuilder.Entity<ShareSpace.Api.Rentals.RentalTransaction>();
        transaction.HasIndex(x => x.ReservationId).IsUnique();
        transaction.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
        transaction.Property(x => x.CompletedAtUtc).IsConcurrencyToken();
        var delivery = modelBuilder.Entity<ShareSpace.Api.Rentals.DeliveryRecord>();
        delivery.HasIndex(x => x.ReservationId).IsUnique();
        delivery.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
        var returned = modelBuilder.Entity<ShareSpace.Api.Rentals.ReturnRecord>();
        returned.HasIndex(x => x.ReservationId).IsUnique();
        returned.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
        var evidence = modelBuilder.Entity<ShareSpace.Api.Rentals.RentalEvidence>();
        evidence.Property(x => x.StorageName).HasMaxLength(80);
        evidence.Property(x => x.ContentType).HasMaxLength(30);
        evidence.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
        var damage = modelBuilder.Entity<ShareSpace.Api.Rentals.DamageReport>();
        damage.Property(x => x.Description).HasMaxLength(2000);
        damage.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
        qr.ToTable("QRVerifications");
        qr.HasKey(x => x.Id);
        qr.Property(x => x.TokenHash).HasMaxLength(64).IsRequired();
        qr.Property(x => x.UsedAtUtc).IsConcurrencyToken();
        qr.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
    }
}
