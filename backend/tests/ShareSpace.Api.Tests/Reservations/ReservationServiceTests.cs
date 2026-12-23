using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Tests.Reservations;

public sealed class ReservationServiceTests
{
    [Fact]
    public async Task CreateAsync_WhenItemHasOverlappingReservation_ThrowsConflict()
    {
        var repository = new InMemoryReservationRepository();
        var service = new ReservationService(repository);
        var itemId = Guid.NewGuid();
        await service.CreateAsync(itemId, Guid.NewGuid(),
            new DateOnly(2026, 11, 10), new DateOnly(2026, 11, 12), default);

        var action = () => service.CreateAsync(itemId, Guid.NewGuid(),
            new DateOnly(2026, 11, 12), new DateOnly(2026, 11, 14), default);

        await Assert.ThrowsAsync<ReservationConflictException>(action);
    }

    [Fact]
    public async Task CreateAsync_WhenDatesDoNotOverlap_CreatesReservation()
    {
        var repository = new InMemoryReservationRepository();
        var service = new ReservationService(repository);
        var itemId = Guid.NewGuid();
        await service.CreateAsync(itemId, Guid.NewGuid(),
            new DateOnly(2026, 11, 10), new DateOnly(2026, 11, 12), default);

        var reservation = await service.CreateAsync(itemId, Guid.NewGuid(),
            new DateOnly(2026, 11, 13), new DateOnly(2026, 11, 14), default);

        Assert.Equal(ReservationStatus.Pending, reservation.Status);
    }
}
