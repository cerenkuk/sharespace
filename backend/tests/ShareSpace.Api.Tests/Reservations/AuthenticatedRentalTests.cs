using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using ShareSpace.Api.Items;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Tests.Auth;

namespace ShareSpace.Api.Tests.Reservations;

public sealed class AuthenticatedRentalTests
{
    private sealed class ImageHandler : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct) =>
            Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("{\"status\":\"review_required\",\"boxes\":[]}", System.Text.Encoding.UTF8, "application/json") });
    }
    private sealed class World : IDisposable
    {
        public readonly AuthFlowTests.Factory Factory = new(s => s.AddHttpClient("image-comparison").ConfigurePrimaryHttpMessageHandler(() => new ImageHandler()));
        public HttpClient Owner = null!, Renter = null!, Stranger = null!, Guest = null!;
        public Guid OwnerId, RenterId, Item;
        public DateOnly Start = DateOnly.FromDateTime(DateTime.UtcNow).AddDays(10);
        public object Dates => new { itemId = Item, renterId = OwnerId, startDate = Start, endDate = Start.AddDays(2) };
        public async Task Init()
        {
            Owner = Factory.Open(); Renter = Factory.Open(); Stranger = Factory.Open(); Guest = Factory.Open();
            OwnerId = await Login(Owner, "owner"); RenterId = await Login(Renter, "renter"); await Login(Stranger, "stranger");
            var response = await Owner.PostAsJsonAsync("/api/items", new { categoryId = "10000000-0000-0000-0000-000000000001", title = "Gerçek çadır", description = "Test", dailyPrice = 125.5m, depositAmount = 400, condition = "İyi", city = "Ankara", district = "Merkez" });
            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            Item = (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        }
        public async Task<Guid> Reserve()
        {
            var response = await Renter.PostAsJsonAsync("/api/reservations", Dates);
            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            var body = await response.Content.ReadFromJsonAsync<JsonElement>();
            Assert.Equal(RenterId, body.GetProperty("renterId").GetGuid());
            Assert.Equal(376.5m, body.GetProperty("totalPrice").GetDecimal());
            return body.GetProperty("id").GetGuid();
        }
        public void Dispose() { Owner?.Dispose(); Renter?.Dispose(); Stranger?.Dispose(); Guest?.Dispose(); Factory.Dispose(); }
    }
    private static async Task<Guid> Login(HttpClient client, string name)
    {
        var response = await client.PostAsJsonAsync("/api/auth/register", new { email = $"{name}@test.com", password = "Password123", fullName = name });
        var auth = await response.Content.ReadFromJsonAsync<JsonElement>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", auth.GetProperty("token").GetString());
        return auth.GetProperty("userId").GetGuid();
    }
    private static async Task<HttpResponseMessage> Photo(HttpClient client, Guid id, string purpose)
    {
        using var content = new MultipartFormDataContent();
        content.Add(new ByteArrayContent(Convert.FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a34kAAAAASUVORK5CYII=")), "file", "photo.png");
        return await client.PostAsync($"/api/evidence/{id}/photos/{purpose}", content);
    }
    private static async Task<JsonElement> Token(HttpClient renter, Guid id, string purpose)
    {
        var response = await renter.PostAsync($"/api/rentals/{id}/tokens/{purpose}", null);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return await response.Content.ReadFromJsonAsync<JsonElement>();
    }
    private static object Verify(Guid id, JsonElement token, int purpose, string? value = null) => new {
        reservationId = id, verificationId = token.GetProperty("verificationId").GetGuid(), token = value ?? token.GetProperty("token").GetString(), purpose };

    [Fact]
    public async Task TwoAccountsCompletePhotoAndQrLifecycleWhileOthersCannotAccessIt()
    {
        using var w = new World(); await w.Init(); var id = await w.Reserve();
        Assert.Equal(HttpStatusCode.Unauthorized, (await w.Guest.GetAsync($"/api/reservations/{id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.GetAsync($"/api/reservations/{id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.GetAsync($"/api/evidence/{id}")).StatusCode);
        Assert.Empty((await w.Stranger.GetFromJsonAsync<JsonElement>($"/api/reservations?renterId={w.RenterId}")).EnumerateArray());
        Assert.Single((await w.Owner.GetFromJsonAsync<JsonElement>("/api/owner/reservations")).EnumerateArray());
        Assert.False(Assert.Single((await w.Owner.GetFromJsonAsync<JsonElement>("/api/reservations")).EnumerateArray()).GetProperty("isRenter").GetBoolean());
        Assert.Equal(HttpStatusCode.NotFound, (await w.Renter.PostAsync($"/api/owner/reservations/{id}/Approve", null)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Renter.PostAsync($"/api/reservations/{id}/actions/Approve", null)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsync($"/api/owner/reservations/{id}/Approve", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PostAsync($"/api/rentals/{id}/tokens/Delivery", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await Photo(w.Owner, id, "Delivery")).StatusCode);
        var photo = await Photo(w.Renter, id, "Delivery"); Assert.Equal(HttpStatusCode.OK, photo.StatusCode);
        var photoId = (await photo.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.GetAsync($"/api/evidence/{id}/photos/{photoId}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.GetAsync($"/api/evidence/{id}/photos/{photoId}")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await w.Guest.GetAsync($"/api/evidence/{id}/photos/{photoId}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Owner.PostAsync($"/api/rentals/{id}/tokens/Delivery", null)).StatusCode);
        var delivery = await Token(w.Renter, id, "Delivery");
        Assert.Equal(HttpStatusCode.NotFound, (await w.Renter.PostAsJsonAsync("/api/rentals/verify", Verify(id, delivery, 0))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PostAsJsonAsync("/api/rentals/verify", Verify(id, delivery, 0))).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Owner.PostAsJsonAsync("/api/rentals/verify", Verify(id, delivery, 0, new string('0', 64)))).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsJsonAsync("/api/rentals/verify", Verify(id, delivery, 0))).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Owner.PostAsJsonAsync("/api/rentals/verify", Verify(id, delivery, 0))).StatusCode);
        Assert.Equal("Active", (await w.Renter.GetFromJsonAsync<JsonElement>($"/api/reservations/{id}")).GetProperty("status").GetString());
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PostAsync($"/api/reservations/{id}/actions/Cancel", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await Photo(w.Renter, id, "Delivery")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await Photo(w.Renter, id, "Return")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsJsonAsync($"/api/evidence/{id}/damage", new { description = "İade notu" })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PostAsJsonAsync($"/api/evidence/{id}/damage", new { description = "Sahte not" })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsync($"/api/evidence/{id}/compare", null)).StatusCode);
        var returned = await Token(w.Renter, id, "Return");
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsJsonAsync("/api/rentals/verify", Verify(id, returned, 1))).StatusCode);
        var done = await w.Renter.GetFromJsonAsync<JsonElement>($"/api/reservations/{id}");
        Assert.Equal("Completed", done.GetProperty("status").GetString());
        var ownerHistory = await w.Owner.GetFromJsonAsync<JsonElement>("/api/reservations");
        Assert.Contains(ownerHistory.EnumerateArray(), x => x.GetProperty("id").GetGuid() == id && x.GetProperty("status").GetString() == "Completed" && !x.GetProperty("isRenter").GetBoolean());
        var renterHistory = await w.Renter.GetFromJsonAsync<JsonElement>("/api/reservations");
        Assert.Contains(renterHistory.EnumerateArray(), x => x.GetProperty("id").GetGuid() == id && x.GetProperty("status").GetString() == "Completed");
        Assert.Empty((await w.Stranger.GetFromJsonAsync<JsonElement>("/api/reservations")).EnumerateArray());
        Assert.True(done.GetProperty("isRenter").GetBoolean());
        Assert.False((await w.Owner.GetFromJsonAsync<JsonElement>($"/api/reservations/{id}")).GetProperty("isRenter").GetBoolean());
        using var scope = w.Factory.Services.CreateScope(); var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
        Assert.Equal(2, await db.RentalEvidence.CountAsync(x => x.ReservationId == id && x.UploadedById == w.RenterId));
        Assert.Single(await db.DeliveryRecords.Where(x => x.ReservationId == id).ToListAsync());
        Assert.Single(await db.ReturnRecords.Where(x => x.ReservationId == id).ToListAsync());
    }
    [Fact]
    public async Task AvailabilityCancellationAndFrozenPricesUseRealListingAndActor()
    {
        using var w = new World(); await w.Init();
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Owner.PostAsJsonAsync("/api/reservations", w.Dates)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Renter.PostAsJsonAsync("/api/reservations", new { itemId = w.Item, startDate = "2000-01-01", endDate = "2000-01-02" })).StatusCode);
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            db.ItemAvailability.Add(new ItemAvailability { ItemId = w.Item, StartDate = w.Start, EndDate = w.Start, IsBlocked = true }); await db.SaveChangesAsync();
        }
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PostAsJsonAsync("/api/reservations", w.Dates)).StatusCode);
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            db.ItemAvailability.RemoveRange(db.ItemAvailability); await db.SaveChangesAsync();
        }
        var id = await w.Reserve();
        Assert.Equal(HttpStatusCode.Conflict, (await w.Stranger.PostAsJsonAsync("/api/reservations", w.Dates)).StatusCode);
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>(); var item = await db.Items.FindAsync(w.Item); item!.DailyPrice = 900; await db.SaveChangesAsync();
        }
        var frozen = await w.Renter.GetFromJsonAsync<JsonElement>($"/api/reservations/{id}");
        Assert.Equal(125.5m, frozen.GetProperty("agreedDailyPrice").GetDecimal());
        Assert.Equal(400m, frozen.GetProperty("agreedDepositAmount").GetDecimal());
        Assert.Equal(HttpStatusCode.NotFound, (await w.Owner.PostAsync($"/api/reservations/{id}/actions/Cancel", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PostAsync($"/api/reservations/{id}/actions/Cancel", null)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Renter.PostAsync($"/api/reservations/{id}/actions/Cancel", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Owner.DeleteAsync($"/api/items/{w.Item}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Renter.PostAsJsonAsync("/api/reservations", w.Dates)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.GetAsync($"/api/reservations/{id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Owner.GetAsync("/api/demo/owner/reservations")).StatusCode);
    }
}
