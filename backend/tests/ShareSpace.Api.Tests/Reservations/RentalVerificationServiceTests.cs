using ShareSpace.Api.Items;
using ShareSpace.Api.Models;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Rentals;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Tests.Reservations;

public sealed class RentalVerificationServiceTests
{
    [Fact]
    public async Task DeliveryAndReturn_PersistLifecycleAndRejectReplay()
    {
        await using var connection = new SqliteConnection("Data Source=:memory:");
        await connection.OpenAsync();
        var options = new DbContextOptionsBuilder<ShareSpaceDbContext>().UseSqlite(connection).Options;
        await using var database = new ShareSpaceDbContext(options);
        await database.Database.EnsureCreatedAsync();
        var renter = Guid.NewGuid();
        var owner = Guid.NewGuid();
        database.Users.AddRange(new User { Id = owner, Email = "owner@test" }, new User { Id = renter, Email = "renter@test" });
        var item = new Item { OwnerId = owner, CategoryId = Guid.Parse("10000000-0000-0000-0000-000000000001"), Title = "Test", DailyPrice = 100 };
        database.Items.Add(item);
        var reservation = Reservation.Create(item.Id, renter, new(2026, 11, 10), new(2026, 11, 12));
        reservation.Approve();
        database.Reservations.Add(reservation);
        database.RentalEvidence.AddRange(new RentalEvidence { ReservationId = reservation.Id, Purpose = VerificationPurpose.Delivery }, new RentalEvidence { ReservationId = reservation.Id, Purpose = VerificationPurpose.Return });
        await database.SaveChangesAsync();
        var service = new RentalVerificationService(database, TimeProvider.System);
        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => service.IssueAsync(reservation.Id, Guid.NewGuid(), VerificationPurpose.Delivery));
        var delivery = await service.IssueAsync(reservation.Id, renter, VerificationPurpose.Delivery);
        await service.VerifyAsync(delivery.Id, delivery.Token, owner, VerificationPurpose.Delivery);
        database.ChangeTracker.Clear();
        Assert.Equal(ReservationStatus.Active, (await database.Reservations.SingleAsync()).Status);
        await Assert.ThrowsAsync<InvalidOperationException>(() => service.VerifyAsync(delivery.Id, delivery.Token, owner, VerificationPurpose.Delivery));
        database.ChangeTracker.Clear();
        var returned = await service.IssueAsync(reservation.Id, renter, VerificationPurpose.Return);
        await service.VerifyAsync(returned.Id, returned.Token, owner, VerificationPurpose.Return);
        database.ChangeTracker.Clear();
        Assert.Equal(ReservationStatus.Completed, (await database.Reservations.SingleAsync()).Status);
        Assert.Single(await database.DeliveryRecords.ToListAsync());
        Assert.Single(await database.ReturnRecords.ToListAsync());
        Assert.NotNull((await database.RentalTransactions.SingleAsync()).CompletedAtUtc);
    }
}
