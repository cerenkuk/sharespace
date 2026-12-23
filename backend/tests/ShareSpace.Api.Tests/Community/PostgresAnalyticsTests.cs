using System.Text.Json;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Community;
using ShareSpace.Api.Items;
using ShareSpace.Api.Models;
using ShareSpace.Api.Payments;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Tests.Community;

public sealed class PostgresFactAttribute : FactAttribute
{
    public PostgresFactAttribute()
    {
        if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("SHARESPACE_TEST_POSTGRES")))
            Skip = "Run scripts/verify_postgresql_migrations.py for isolated PostgreSQL acceptance tests.";
    }
}

public sealed class PostgresAnalyticsTests
{
    [PostgresFact]
    public async Task DayAndMonthChartsExecuteInPostgreSqlAndIncludeZeroDaysAndRefundDate()
    {
        var connection = Environment.GetEnvironmentVariable("SHARESPACE_TEST_POSTGRES")!;
        await using var db = new ShareSpaceDbContext(new DbContextOptionsBuilder<ShareSpaceDbContext>().UseNpgsql(connection).Options);
        var jan = new DateTime(2026, 1, 31, 23, 30, 0, DateTimeKind.Utc);
        var feb = jan.AddHours(1);
        var owner = new User { Email = $"owner-{Guid.NewGuid():N}@example.invalid", PasswordHash = "fixture", CreatedAt = jan };
        var renter = new User { Email = $"renter-{Guid.NewGuid():N}@example.invalid", PasswordHash = "fixture", CreatedAt = feb };
        var item = new Item { OwnerId = owner.Id, CategoryId = Guid.Parse("10000000-0000-0000-0000-000000000001"),
            Title = "Analytics fixture", Description = "Fixture", City = "Test", District = "Test", Condition = "Good", DailyPrice = 100, DepositAmount = 50, CreatedAtUtc = new(jan) };
        var rental = Reservation.Create(item.Id, renter.Id, new(2026, 2, 5), new(2026, 2, 6), 100, 50);
        db.AddRange(owner, renter, item, rental);
        db.Entry(rental).Property(x => x.CreatedAtUtc).CurrentValue = new DateTimeOffset(feb);
        db.Add(new TestPayment { Id = Guid.NewGuid(), ReservationId = rental.Id, PayerId = renter.Id,
            RentalAmount = 200, DepositAmount = 50, Status = "Refunded", Scenario = "success", CreatedAtUtc = new(jan), RefundedAtUtc = new(feb) });
        await db.SaveChangesAsync();
        var controller = new AdminAnalytics(db, TimeProvider.System);
        var daily = Assert.IsType<OkObjectResult>(await controller.Get(new(2026, 1, 31), new(2026, 2, 2), "day"));
        var days = JsonSerializer.SerializeToElement(daily.Value).GetProperty("series");
        Assert.Equal(3, days.GetArrayLength());
        Assert.Equal(1, days[0].GetProperty("users").GetInt32());
        Assert.Equal(250, days[0].GetProperty("testPaidAmount").GetDecimal());
        Assert.Equal(0, days[0].GetProperty("testRefundedAmount").GetDecimal());
        Assert.Equal(1, days[1].GetProperty("rentals").GetInt32());
        Assert.Equal(250, days[1].GetProperty("testRefundedAmount").GetDecimal());
        Assert.Equal(0, days[2].GetProperty("users").GetInt32());
        var monthly = Assert.IsType<OkObjectResult>(await controller.Get(new(2026, 1, 31), new(2026, 2, 2), "month"));
        Assert.Equal(2, JsonSerializer.SerializeToElement(monthly.Value).GetProperty("series").GetArrayLength());
        Assert.IsType<BadRequestObjectResult>(await controller.Get(null, DateOnly.MaxValue));
    }
}
