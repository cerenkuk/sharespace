using ShareSpace.Api.Models;
using ShareSpace.Api.Items;
using System.ComponentModel.DataAnnotations;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Community;

public sealed class Conversation
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid FirstUserId { get; set; }
    public Guid SecondUserId { get; set; }
}

public sealed class Message
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ConversationId { get; set; }
    public Guid SenderId { get; set; }
    [MaxLength(2000)] public string Body { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
}

public sealed class Review
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ReservationId { get; set; }
    public Guid AuthorId { get; set; }
    public Guid RecipientId { get; set; }
    public int Stars { get; set; }
    [MaxLength(2000)] public string Comment { get; set; } = "";
}

public sealed class TrustScore
{
    public Guid Id { get; set; }
    public int? Score { get; set; }
    public int Completed { get; set; }
    public DateTimeOffset CalculatedAt { get; set; }
}

public sealed class Complaint
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ReporterId { get; set; }
    public Guid TargetId { get; set; }
    [MaxLength(16)] public string TargetType { get; set; } = "";
    [MaxLength(2000)] public string Description { get; set; } = "";
    [MaxLength(20)] public string Status { get; set; } = "open";
    [MaxLength(2000)] public string Resolution { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
}

public sealed class Notification
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid RecipientId { get; set; }
    [MaxLength(40)] public string Kind { get; set; } = "";
    [MaxLength(200)] public string Title { get; set; } = "";
    [MaxLength(150)] public string? EventKey { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? ReadAt { get; set; }
}

public sealed class SustainabilityRecord
{
    public Guid Id { get; set; }
    public Guid ItemId { get; set; }
    public Guid RenterId { get; set; }
    public Guid OwnerId { get; set; }
}

public sealed class ListingModeration
{
    public Guid Id { get; set; }
    public Guid ModeratorId { get; set; }
    public DateTimeOffset RemovedAt { get; set; }
}

public sealed class PushDevice
{
    [MaxLength(512)] public string Id { get; set; } = "";
    public Guid UserId { get; set; }
}

public sealed class NotificationPreference
{
    public Guid Id { get; set; }
    public bool Messages { get; set; } = true;
    public bool Rentals { get; set; } = true;
    public bool Reminders { get; set; } = true;
}

internal static class CommunityData
{
    internal static void Configure(ModelBuilder model)
    {
        model.Entity<NotificationPreference>().ToTable("NotificationPreferences");
        model.Entity<NotificationPreference>().HasOne<User>().WithOne().HasForeignKey<NotificationPreference>(x => x.Id).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Conversation>().HasOne<User>().WithMany().HasForeignKey(x => x.FirstUserId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Conversation>().HasOne<User>().WithMany().HasForeignKey(x => x.SecondUserId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Message>().HasOne<User>().WithMany().HasForeignKey(x => x.SenderId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Review>().HasOne<User>().WithMany().HasForeignKey(x => x.AuthorId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Review>().HasOne<User>().WithMany().HasForeignKey(x => x.RecipientId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<TrustScore>().HasOne<User>().WithOne().HasForeignKey<TrustScore>(x => x.Id).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Complaint>().HasOne<User>().WithMany().HasForeignKey(x => x.ReporterId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Notification>().HasOne<User>().WithMany().HasForeignKey(x => x.RecipientId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<PushDevice>().HasOne<User>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<ListingModeration>().HasOne<Item>().WithOne().HasForeignKey<ListingModeration>(x => x.Id).OnDelete(DeleteBehavior.Restrict);
        model.Entity<ListingModeration>().HasOne<User>().WithMany().HasForeignKey(x => x.ModeratorId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<SustainabilityRecord>().HasOne<Reservation>().WithOne().HasForeignKey<SustainabilityRecord>(x => x.Id).OnDelete(DeleteBehavior.Restrict);
        model.Entity<SustainabilityRecord>().HasOne<Item>().WithMany().HasForeignKey(x => x.ItemId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<SustainabilityRecord>().HasOne<User>().WithMany().HasForeignKey(x => x.RenterId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<SustainabilityRecord>().HasOne<User>().WithMany().HasForeignKey(x => x.OwnerId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Conversation>().ToTable("Conversations")
            .HasIndex(x => new { x.FirstUserId, x.SecondUserId }).IsUnique();
        model.Entity<Message>().ToTable("Messages")
            .HasIndex(x => new { x.ConversationId, x.CreatedAt });
        model.Entity<Message>().HasOne<Conversation>().WithMany().HasForeignKey(x => x.ConversationId);
        model.Entity<Review>().ToTable("Reviews", t => t.HasCheckConstraint("CK_Reviews_Stars", "\"Stars\" BETWEEN 1 AND 5"))
            .HasIndex(x => new { x.ReservationId, x.AuthorId }).IsUnique();
        model.Entity<Review>().HasIndex(x => x.RecipientId);
        model.Entity<Review>().HasOne<Reservation>().WithMany().HasForeignKey(x => x.ReservationId)
            .OnDelete(DeleteBehavior.Restrict);
        model.Entity<Complaint>().ToTable("Complaints").HasIndex(x => new { x.TargetType, x.TargetId });
        model.Entity<Notification>().ToTable("Notifications").HasIndex(x => new { x.RecipientId, x.CreatedAt });
        model.Entity<Notification>().HasIndex(x => x.EventKey).IsUnique();
        model.Entity<TrustScore>().ToTable("TrustScores");
        model.Entity<SustainabilityRecord>().ToTable("SustainabilityRecords");
        model.Entity<ListingModeration>().ToTable("ListingModerations");
        model.Entity<PushDevice>().ToTable("PushDevices").HasIndex(x => x.UserId);
    }
}
