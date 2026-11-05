using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Tests.Reservations;

public sealed class EfReservationRepositoryTests
{
    [Fact]
    public async Task AddAndGetAsync_PersistsReservation()
    {
        await using var connection = new SqliteConnection("Data Source=:memory:");
        await connection.OpenAsync();
        await using var database = CreateDatabase(connection);
        await database.Database.EnsureCreatedAsync();
        var repository = new EfReservationRepository(database);
        var reservation = Reservation.Create(
            Guid.NewGuid(), Guid.NewGuid(), new DateOnly(2026, 11, 10), new DateOnly(2026, 11, 12));

        await repository.AddAsync(reservation, default);
        await repository.SaveChangesAsync(default);
        database.ChangeTracker.Clear();

        var stored = await repository.GetAsync(reservation.Id, default);
        Assert.NotNull(stored);
        Assert.Equal(ReservationStatus.Pending, stored.Status);
    }

    [Fact]
    public async Task HasConflictAsync_WhenApprovedDatesOverlap_ReturnsTrue()
    {
        await using var connection = new SqliteConnection("Data Source=:memory:");
        await connection.OpenAsync();
        await using var database = CreateDatabase(connection);
        await database.Database.EnsureCreatedAsync();
        var repository = new EfReservationRepository(database);
        var itemId = Guid.NewGuid();
        var reservation = Reservation.Create(
            itemId, Guid.NewGuid(), new DateOnly(2026, 11, 10), new DateOnly(2026, 11, 12));
        reservation.Approve();
        await repository.AddAsync(reservation, default);
        await repository.SaveChangesAsync(default);

        var conflict = await repository.HasConflictAsync(
            itemId, new DateOnly(2026, 11, 12), new DateOnly(2026, 11, 15), default);

        Assert.True(conflict);
    }

    private static ShareSpaceDbContext CreateDatabase(SqliteConnection connection)
    {
        var options = new DbContextOptionsBuilder<ShareSpaceDbContext>()
            .UseSqlite(connection)
            .Options;
        return new ShareSpaceDbContext(options);
    }
}
