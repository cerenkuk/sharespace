using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Persistence;

public sealed class ShareSpaceDbContext(DbContextOptions<ShareSpaceDbContext> options) : DbContext(options)
{
    public DbSet<Reservation> Reservations => Set<Reservation>();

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
    }
}
