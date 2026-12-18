using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Models;

namespace ShareSpace.Api.Data;

public class ShareSpaceDbContext(DbContextOptions<ShareSpaceDbContext> options) : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<UserProfile> UserProfiles => Set<UserProfile>();
    public DbSet<UserRole> UserRoles => Set<UserRole>();
    public DbSet<Favorite> Favorites => Set<Favorite>();
    public DbSet<PasswordResetToken> PasswordResetTokens => Set<PasswordResetToken>();

    protected override void OnModelCreating(ModelBuilder b)
    {
        b.Entity<User>().HasIndex(x => x.Email).IsUnique();
        b.Entity<UserProfile>().HasKey(x => x.UserId);
        b.Entity<User>().HasOne(x => x.Profile).WithOne(x => x.User).HasForeignKey<UserProfile>(x => x.UserId);
        b.Entity<UserRole>().HasKey(x => new { x.UserId, x.Role });
        b.Entity<Favorite>().HasIndex(x => new { x.UserId, x.ItemId }).IsUnique();
        b.Entity<PasswordResetToken>().HasIndex(x => x.TokenHash).IsUnique();
        b.Entity<PasswordResetToken>().HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId);
    }
}
