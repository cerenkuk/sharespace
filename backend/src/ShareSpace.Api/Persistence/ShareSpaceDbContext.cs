using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Persistence;

public sealed class ShareSpaceDbContext(DbContextOptions<ShareSpaceDbContext> options) : DbContext(options)
{
    public DbSet<Reservation> Reservations => Set<Reservation>();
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
        reservation.Property(x => x.Status).HasConversion<string>().HasMaxLength(24).IsRequired();
        reservation.Property(x => x.CreatedAtUtc).IsRequired();
        reservation.HasIndex(x => new { x.ItemId, x.StartDate, x.EndDate });
        reservation.HasIndex(x => new { x.RenterId, x.CreatedAtUtc });

        var qr = modelBuilder.Entity<ShareSpace.Api.Rentals.QrVerification>();
        qr.ToTable("QRVerifications");
        qr.HasKey(x => x.Id);
        qr.Property(x => x.TokenHash).HasMaxLength(64).IsRequired();
        qr.Property(x => x.UsedAtUtc).IsConcurrencyToken();
        qr.HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId).OnDelete(DeleteBehavior.Restrict);
    }
}
