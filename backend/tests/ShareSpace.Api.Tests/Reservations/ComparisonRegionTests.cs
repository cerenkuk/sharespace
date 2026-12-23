using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using ShareSpace.Api.Items;
using ShareSpace.Api.Models;
using System.Net;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.FileProviders;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Rentals;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Tests.Reservations;

public sealed class ComparisonRegionTests
{
    [Theory]
    [InlineData(-0.1, 0, 0.5, 1)]
    [InlineData(0.6, 0, 0.5, 1)]
    [InlineData(0, 0, 0, 1)]
    [InlineData(0, 0, double.NaN, 1)]
    public void InvalidRegionsAreRejected(double x, double y, double width, double height)
        => Assert.False(new ComparisonRegion(x, y, width, height).IsValid());

    [Fact]
    public async Task Comparison_ForwardsRegionsAndRejectsStalePhotoIds()
    {
        await using var connection = new SqliteConnection("Data Source=:memory:");
        await connection.OpenAsync();
        await using var database = new ShareSpaceDbContext(
            new DbContextOptionsBuilder<ShareSpaceDbContext>().UseSqlite(connection)
                .ReplaceService<IModelCustomizer, SqliteComparisonModelCustomizer>().Options);
        await database.Database.EnsureCreatedAsync();
        var reservation = Reservation.Create(Guid.Parse("00000000-0000-0000-0000-000000000001"),
            Guid.Parse("00000000-0000-0000-0000-000000000002"), new(2026, 12, 1), new(2026, 12, 2));
        var owner = Guid.NewGuid();
        database.Users.Add(new User { Id = owner, Email = "owner@test" });
        database.Items.Add(new Item { Id = reservation.ItemId, OwnerId = owner, CategoryId = Guid.Parse("10000000-0000-0000-0000-000000000001"), Title = "Test" });
        database.Reservations.Add(reservation);
        var before = new RentalEvidence { ReservationId = reservation.Id, Purpose = VerificationPurpose.Delivery,
            StorageName = "before.png", ContentType = "image/png" };
        var after = new RentalEvidence { ReservationId = reservation.Id, Purpose = VerificationPurpose.Return,
            StorageName = "after.png", ContentType = "image/png" };
        database.RentalEvidence.AddRange(before, after);
        await database.SaveChangesAsync();
        var root = Path.Combine(Path.GetTempPath(), "sharespace-region-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(Path.Combine(root, "uploads"));
        try {
            await File.WriteAllBytesAsync(Path.Combine(root, "uploads", "before.png"), [1, 2, 3]);
            await File.WriteAllBytesAsync(Path.Combine(root, "uploads", "after.png"), [4, 5, 6]);
            var handler = new CaptureHandler();
            using var client = new HttpClient(handler) { BaseAddress = new Uri("http://comparison/") };
            var controller = new EvidenceController(database, new TestEnvironment(root), new ClientFactory(client), new ReservationAccess(database)) {
                ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext { User = new ClaimsPrincipal(new ClaimsIdentity(new[] { new Claim(ClaimTypes.NameIdentifier, owner.ToString()) }, "test")) } }
            };
            var region = new ComparisonRegion(0.2, 0.1, 0.5, 0.7);
            var request = new ComparisonRequest(before.Id, after.Id, region, region);
            var result = await controller.Compare(reservation.Id, request, default);
            Assert.IsType<ContentResult>(result);
            Assert.Contains("before_region", handler.Body);
            Assert.Contains("after_region", handler.Body);
            Assert.Contains("\"x\":0.2", handler.Body);
            Assert.Equal(1, handler.Calls);
            Assert.IsType<ConflictObjectResult>(await controller.Compare(reservation.Id,
                request with { BeforePhotoId = Guid.NewGuid() }, default));
            Assert.IsType<BadRequestObjectResult>(await controller.Compare(reservation.Id,
                request with { After = null }, default));
            Assert.Equal(1, handler.Calls);
        }
        finally {
            // This unique directory is owned entirely by this test.
            Directory.Delete(root, recursive: true);
        }
    }

    private sealed class CaptureHandler : HttpMessageHandler
    {
        public string Body { get; private set; } = "";
        public int Calls { get; private set; }
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Calls++;
            Body = await request.Content!.ReadAsStringAsync(ct);
            return new(HttpStatusCode.OK) { Content = new StringContent("{\"status\":\"review_required\"}") };
        }
    }
    private sealed class ClientFactory(HttpClient client) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => client;
    }
    private sealed class TestEnvironment(string root) : IWebHostEnvironment
    {
        public string EnvironmentName { get; set; } = "Development";
        public string ApplicationName { get; set; } = "ShareSpace.Api.Tests";
        public string ContentRootPath { get; set; } = root;
        public IFileProvider ContentRootFileProvider { get; set; } = new NullFileProvider();
        public string WebRootPath { get; set; } = root;
        public IFileProvider WebRootFileProvider { get; set; } = new NullFileProvider();
    }
}

// SQLite has no native DateTimeOffset ordering; production uses PostgreSQL.
public sealed class SqliteComparisonModelCustomizer(ModelCustomizerDependencies dependencies) : ModelCustomizer(dependencies)
{
    public override void Customize(ModelBuilder modelBuilder, DbContext context)
    {
        base.Customize(modelBuilder, context);
        modelBuilder.Entity<RentalEvidence>().Property(x => x.CreatedAtUtc)
            .HasConversion(value => value.UtcTicks, value => new DateTimeOffset(value, TimeSpan.Zero));
    }
}
