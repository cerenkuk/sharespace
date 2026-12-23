using ShareSpace.Api.Community;
using ShareSpace.Api.Items;
using ShareSpace.Api.Models;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Persistence;

public sealed class ShareSpaceDbContext(DbContextOptions<ShareSpaceDbContext> options) : DbContext(options)
{
    public DbSet<RefreshSession> RefreshSessions => Set<RefreshSession>();
    public DbSet<User> Users => Set<User>();
    public DbSet<UserProfile> UserProfiles => Set<UserProfile>();
    public DbSet<UserRole> UserRoles => Set<UserRole>();
    public DbSet<Favorite> Favorites => Set<Favorite>();
    public DbSet<PasswordResetToken> PasswordResetTokens => Set<PasswordResetToken>();

    public DbSet<Category> Categories => Set<Category>();
    public DbSet<Item> Items => Set<Item>();
    public DbSet<ItemImage> ItemImages => Set<ItemImage>();
    public DbSet<ItemAvailability> ItemAvailability => Set<ItemAvailability>();
    public DbSet<PriceSuggestion> PriceSuggestions => Set<PriceSuggestion>();
    public DbSet<Reservation> Reservations => Set<Reservation>();
    public DbSet<ShareSpace.Api.Rentals.RentalEvidence> RentalEvidence => Set<ShareSpace.Api.Rentals.RentalEvidence>();
    public DbSet<ShareSpace.Api.Rentals.DamageReport> DamageReports => Set<ShareSpace.Api.Rentals.DamageReport>();
    public DbSet<ShareSpace.Api.Rentals.RentalTransaction> RentalTransactions => Set<ShareSpace.Api.Rentals.RentalTransaction>();
    public DbSet<ShareSpace.Api.Rentals.DeliveryRecord> DeliveryRecords => Set<ShareSpace.Api.Rentals.DeliveryRecord>();
    public DbSet<ShareSpace.Api.Rentals.ReturnRecord> ReturnRecords => Set<ShareSpace.Api.Rentals.ReturnRecord>();
    public DbSet<ShareSpace.Api.Rentals.QrVerification> QrVerifications => Set<ShareSpace.Api.Rentals.QrVerification>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        ShareSpace.Api.Payments.TestPayment.Configure(modelBuilder);
        modelBuilder.Entity<RefreshSession>().HasIndex(x => x.TokenHash).IsUnique();
        modelBuilder.Entity<RefreshSession>().HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId);
        modelBuilder.Entity<RefreshSession>().HasIndex(x => x.UserId);
        modelBuilder.Entity<User>().HasIndex(x => x.Email).IsUnique();
        modelBuilder.Entity<User>().Property(x => x.GoogleSubject).HasMaxLength(255);
        modelBuilder.Entity<User>().HasIndex(x => x.GoogleSubject).IsUnique();
        modelBuilder.Entity<UserProfile>().HasKey(x => x.UserId);
        modelBuilder.Entity<User>().HasOne(x => x.Profile).WithOne(x => x.User).HasForeignKey<UserProfile>(x => x.UserId);
        modelBuilder.Entity<UserRole>().HasKey(x => new { x.UserId, x.Role });
        modelBuilder.Entity<Favorite>().HasIndex(x => new { x.UserId, x.ItemId }).IsUnique();
        modelBuilder.Entity<PasswordResetToken>().HasIndex(x => x.TokenHash).IsUnique();
        modelBuilder.Entity<PasswordResetToken>().HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId);

        modelBuilder.Entity<Category>().HasIndex(x => x.Slug).IsUnique();
        modelBuilder.Entity<Item>().HasOne(x => x.Category).WithMany(x => x.Items).HasForeignKey(x => x.CategoryId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<Item>().HasOne<User>().WithMany().HasForeignKey(x => x.OwnerId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<Item>().HasMany(x => x.Images).WithOne(x => x.Item).HasForeignKey(x => x.ItemId);
        modelBuilder.Entity<Item>().HasMany(x => x.Availabilities).WithOne(x => x.Item).HasForeignKey(x => x.ItemId);
        modelBuilder.Entity<Item>().Property(x => x.DailyPrice).HasPrecision(12, 2);
        modelBuilder.Entity<Item>().Property(x => x.DepositAmount).HasPrecision(12, 2);
        modelBuilder.Entity<Favorite>().HasOne<Item>().WithMany().HasForeignKey(x => x.ItemId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PriceSuggestion>().HasOne<Category>().WithMany().HasForeignKey(x => x.CategoryId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PriceSuggestion>().HasOne<Item>().WithMany().HasForeignKey(x => x.ItemId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PriceSuggestion>().Property(x => x.SuggestedDailyPrice).HasPrecision(12, 2);
        modelBuilder.Entity<PriceSuggestion>().Property(x => x.MinDailyPrice).HasPrecision(12, 2);
        modelBuilder.Entity<PriceSuggestion>().Property(x => x.MaxDailyPrice).HasPrecision(12, 2);
        CategoryCatalog.Configure(modelBuilder);
        CommunityData.Configure(modelBuilder);
        var reservation = modelBuilder.Entity<Reservation>();
        reservation.ToTable("Reservations");
        reservation.HasKey(x => x.Id);
        reservation.Property(x => x.AgreedDailyPrice).HasPrecision(12, 2);
        reservation.Property(x => x.AgreedDepositAmount).HasPrecision(12, 2);
        reservation.Property(x => x.TotalPrice).HasPrecision(20, 2);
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
