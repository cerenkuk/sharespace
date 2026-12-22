namespace ShareSpace.Api.Models;

public class User
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public string Email { get; set; } = "";
    public string PasswordHash { get; set; } = "";
    public string? GoogleSubject { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public UserProfile Profile { get; set; } = new();
    public ICollection<UserRole> Roles { get; set; } = new List<UserRole>();
    public ICollection<Favorite> Favorites { get; set; } = new List<Favorite>();
}

public class UserProfile
{
    public Guid UserId { get; set; }
    public string FullName { get; set; } = "";
    public string? Phone { get; set; }
    public string? Bio { get; set; }
    public string? PhotoUrl { get; set; }
    public User User { get; set; } = null!;
}

public class UserRole
{
    public Guid UserId { get; set; }
    public string Role { get; set; } = "User";
    public User User { get; set; } = null!;
}

public class Favorite
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public Guid ItemId { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public User User { get; set; } = null!;
}

public class PasswordResetToken
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public string TokenHash { get; set; } = "";
    public DateTime ExpiresAt { get; set; }
    public DateTime? UsedAt { get; set; }
    public User User { get; set; } = null!;
}

public record RentalHistoryItem(Guid Id, Guid ItemId, string ItemTitle, DateTime StartDate, DateTime EndDate, string Status);

public class RefreshSession
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public string TokenHash { get; set; } = "";
    public DateTime ExpiresAt { get; set; }
    public DateTime? RevokedAt { get; set; }
    public User User { get; set; } = null!;
}
