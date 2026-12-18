using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using ShareSpace.Api.Community;
using ShareSpace.Api.Models;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;
using ShareSpace.Api.Tests.Auth;

namespace ShareSpace.Api.Tests.Community;

public sealed class CommunityIntegrationTests
{
    private sealed class World : IDisposable
    {
        public readonly AuthFlowTests.Factory Factory = new();
        public HttpClient Owner = null!, Renter = null!, Stranger = null!, Guest = null!;
        public Guid OwnerId, RenterId, StrangerId, Item;
        public DateOnly Start = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(DateTimeOffset.UtcNow, TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul")).DateTime).AddDays(1);
        public async Task Init()
        {
            Owner = Factory.Open(); Renter = Factory.Open(); Stranger = Factory.Open(); Guest = Factory.Open();
            OwnerId = await Register(Owner, "owner"); RenterId = await Register(Renter, "renter"); StrangerId = await Register(Stranger, "stranger");
            var response = await Owner.PostAsJsonAsync("/api/items", ItemInput());
            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            Item = (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        }
        public object ItemInput() => new { categoryId = "10000000-0000-0000-0000-000000000001", title = "Gerçek ilan", description = "Ekipman", dailyPrice = 100, depositAmount = 300, condition = "İyi", city = "Ankara", district = "Merkez", isActive = true };
        public async Task<Guid> Reserve()
        {
            var response = await Renter.PostAsJsonAsync("/api/reservations", new { itemId = Item, startDate = Start, endDate = Start.AddDays(2) });
            Assert.Equal(HttpStatusCode.Created, response.StatusCode);
            return (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        }
        public async Task<Guid> Conversation()
        {
            var response = await Owner.PostAsJsonAsync("/api/community/conversations", new { peerId = RenterId });
            Assert.Equal(HttpStatusCode.OK, response.StatusCode);
            return (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        }
        public void Dispose() { Owner?.Dispose(); Renter?.Dispose(); Stranger?.Dispose(); Guest?.Dispose(); Factory.Dispose(); }
    }
    private static async Task<Guid> Register(HttpClient client, string name)
    {
        var response = await client.PostAsJsonAsync("/api/auth/register", new { email = $"{name}@test.com", fullName = name, password = "Password123" });
        var body = await response.Content.ReadFromJsonAsync<JsonElement>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", body.GetProperty("token").GetString());
        return body.GetProperty("userId").GetGuid();
    }

    [Fact]
    public async Task MessagingUsesRealAccountsAndMembershipAndRetriesDoNotDuplicateMessages()
    {
        using var w = new World(); await w.Init();
        Assert.Equal(HttpStatusCode.Unauthorized, (await w.Guest.GetAsync("/api/community/me")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await w.Guest.PostAsync("/hubs/community/negotiate?negotiateVersion=1", null)).StatusCode);
        var people = await w.Owner.GetFromJsonAsync<JsonElement>("/api/community/people");
        Assert.Equal(2, people.GetArrayLength());
        Assert.DoesNotContain("password", people.GetRawText(), StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("email", people.GetRawText(), StringComparison.OrdinalIgnoreCase);
        var id = await w.Conversation();
        var reverse = await w.Renter.PostAsJsonAsync("/api/community/conversations", new { peerId = w.OwnerId });
        Assert.Equal(id, (await reverse.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid());
        var messageId = Guid.NewGuid();
        var body = new { messageId, body = "Özel mesaj", senderId = w.StrangerId };
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsJsonAsync($"/api/community/conversations/{id}/messages", body)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsJsonAsync($"/api/community/conversations/{id}/messages", body)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Owner.PostAsJsonAsync($"/api/community/conversations/{id}/messages", new { messageId, body = "Farklı içerik" })).StatusCode);
        var messages = await w.Renter.GetFromJsonAsync<JsonElement>($"/api/community/conversations/{id}/messages");
        Assert.Equal(w.OwnerId, Assert.Single(messages.EnumerateArray()).GetProperty("senderId").GetGuid());
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.GetAsync($"/api/community/conversations/{id}/messages")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PostAsJsonAsync($"/api/community/conversations/{id}/messages", new { body = "Sızma" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Owner.PostAsJsonAsync($"/api/community/conversations/{id}/messages", new { body = "   " })).StatusCode);
        Assert.Empty((await w.Stranger.GetFromJsonAsync<JsonElement>("/api/community/conversations")).EnumerateArray());
        var conversations = await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/conversations");
        Assert.Equal("owner", Assert.Single(conversations.EnumerateArray()).GetProperty("peerName").GetString());
        Assert.Single((await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications")).EnumerateArray());
    }

    [Fact]
    public async Task ReviewsTrustAndSustainabilityUseCompletedRealRentals()
    {
        using var w = new World(); await w.Init(); var pending = await w.Reserve();
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Renter.PostAsJsonAsync("/api/community/reviews", new { reservationId = pending, stars = 5, comment = "Erken" })).StatusCode);
        var ids = new List<Guid>();
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            for (var i = 0; i < 3; i++) {
                var rental = Reservation.Create(w.Item, w.RenterId, w.Start.AddDays(10 + i * 3), w.Start.AddDays(11 + i * 3));
                rental.Approve(); rental.StartRental(); rental.CompleteRental(); db.Add(rental); ids.Add(rental.Id);
            }
            await db.SaveChangesAsync();
        }
        Assert.Equal(3, (await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/reviews/eligible")).GetArrayLength());
        Assert.Empty((await w.Stranger.GetFromJsonAsync<JsonElement>("/api/community/reviews/eligible")).EnumerateArray());
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PostAsJsonAsync("/api/community/reviews", new { reservationId = ids[0], stars = 5 })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Renter.PostAsJsonAsync("/api/community/reviews", new { reservationId = ids[0], stars = 0 })).StatusCode);
        var review = new { reservationId = ids[0], stars = 5, comment = "İyi", recipientId = w.StrangerId, authorId = w.StrangerId };
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PostAsJsonAsync("/api/community/reviews", review)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PostAsJsonAsync("/api/community/reviews", review)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Owner.PostAsJsonAsync("/api/community/reviews", new { reservationId = ids[0], stars = 4 })).StatusCode);
        var own = await w.Owner.GetFromJsonAsync<JsonElement>("/api/community/reviews");
        Assert.Equal(2, own.GetArrayLength());
        Assert.Contains(own.EnumerateArray(), x => x.GetProperty("authorId").GetGuid() == w.RenterId && x.GetProperty("recipientId").GetGuid() == w.OwnerId);
        var trust = await w.Owner.GetFromJsonAsync<JsonElement>("/api/community/trust");
        Assert.Equal(3, trust.GetProperty("inputs").GetProperty("completed").GetInt32());
        Assert.Equal(JsonValueKind.Number, trust.GetProperty("score").ValueKind);
        Assert.Equal(JsonValueKind.Null, (await w.Stranger.GetFromJsonAsync<JsonElement>("/api/community/trust")).GetProperty("score").ValueKind);
        var sustainability = await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/sustainability");
        Assert.Equal(3, sustainability.GetProperty("completedRentals").GetInt32());
        Assert.Equal(1, sustainability.GetProperty("reusedItems").GetInt32());
        await w.Renter.GetAsync("/api/community/sustainability");
        using var check = w.Factory.Services.CreateScope(); var database = check.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
        Assert.Equal(3, await database.Set<SustainabilityRecord>().CountAsync());
        Assert.Equal(w.OwnerId, (await database.Set<TrustScore>().SingleAsync(x => x.Id == w.OwnerId)).Id);
    }

    [Fact]
    public async Task RentalNotificationsArePrivateAndRemindersAreIdempotent()
    {
        using var w = new World(); await w.Init(); var id = await w.Reserve();
        Assert.Equal(HttpStatusCode.OK, (await w.Owner.PostAsync($"/api/owner/reservations/{id}/Approve", null)).StatusCode);
        for (var i = 0; i < 2; i++) {
            using var scope = w.Factory.Services.CreateScope();
            await scope.ServiceProvider.GetRequiredService<RentalReminderPublisher>().PublishDueAsync(default);
        }
        var renter = await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications");
        Assert.Equal(3, renter.GetArrayLength());
        Assert.Single(renter.EnumerateArray(), x => x.GetProperty("kind").GetString() == "deliveryReminder");
        var own = renter[0].GetProperty("id").GetGuid();
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PutAsync($"/api/community/notifications/{own}/read", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PutAsync($"/api/community/notifications/{own}/read", null)).StatusCode);
        var readAt = (await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications"))[0].GetProperty("readAt").GetString();
        Assert.NotNull(readAt);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PutAsync($"/api/community/notifications/{own}/read", null)).StatusCode);
        Assert.Empty((await w.Stranger.GetFromJsonAsync<JsonElement>("/api/community/notifications")).EnumerateArray());
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PutAsJsonAsync("/api/community/push-devices", new { token = "test-device-token" })).StatusCode);
        using var delete = new HttpRequestMessage(HttpMethod.Delete, "/api/community/push-devices") { Content = JsonContent.Create(new { token = "test-device-token" }) };
        await w.Stranger.SendAsync(delete);
        using var check = w.Factory.Services.CreateScope(); var db = check.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
        Assert.Equal(w.RenterId, (await db.Set<PushDevice>().SingleAsync()).UserId);
    }

    [Fact]
    public async Task AdminRoleModeratesRealListingsWithoutBreakingRentalHistory()
    {
        using var w = new World(); await w.Init(); var rental = await w.Reserve();
        Assert.Equal(HttpStatusCode.Forbidden, (await w.Renter.GetAsync("/api/community/admin")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await w.Renter.PutAsync($"/api/community/admin/listings/{w.Item}/remove", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PostAsJsonAsync("/api/community/complaints", new { targetType = "rental", targetId = rental, description = "Yetkisiz" })).StatusCode);
        var filed = await w.Renter.PostAsJsonAsync("/api/community/complaints", new { targetType = "rental", targetId = rental, description = "İncelensin", reporterId = w.OwnerId });
        Assert.Equal(HttpStatusCode.OK, filed.StatusCode);
        var complaint = await filed.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(w.RenterId, complaint.GetProperty("reporterId").GetGuid());
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>(); db.UserRoles.Add(new UserRole { UserId = w.OwnerId, Role = "Admin" }); await db.SaveChangesAsync();
        }
        var login = await w.Owner.PostAsJsonAsync("/api/auth/login", new { email = "owner@test.com", password = "Password123" });
        w.Owner.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", (await login.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString());
        var admin = await w.Owner.GetFromJsonAsync<JsonElement>("/api/community/admin");
        Assert.Equal(3, admin.GetProperty("stats").GetProperty("users").GetInt32());
        Assert.Equal(HttpStatusCode.NoContent, (await w.Owner.PutAsync($"/api/community/admin/listings/{w.Item}/remove", null)).StatusCode);
        Assert.Empty((await w.Renter.GetFromJsonAsync<JsonElement>("/api/items")).EnumerateArray());
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Owner.PutAsJsonAsync($"/api/items/{w.Item}", w.ItemInput())).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Renter.PostAsJsonAsync("/api/reservations", new { itemId = w.Item, startDate = w.Start, endDate = w.Start })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Owner.PostAsync($"/api/owner/reservations/{rental}/Approve", null)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await w.Renter.GetAsync($"/api/reservations/{rental}")).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Owner.PatchAsJsonAsync($"/api/community/admin/complaints/{complaint.GetProperty("id").GetGuid()}", new { status = "upheld", resolution = "İncelendi" })).StatusCode);
        Assert.Empty((await w.Stranger.GetFromJsonAsync<JsonElement>("/api/community/complaints")).EnumerateArray());
    }

    [Fact]
    public async Task SignalRDeliversPrivateMessagesToTheAuthenticatedRecipient()
    {
        using var w = new World(); await w.Init(); var id = await w.Conversation();
        var sockets = w.Factory.Server.CreateWebSocketClient();
        sockets.ConfigureRequest = request => request.Headers.Authorization = w.Renter.DefaultRequestHeaders.Authorization!.ToString();
        using var socket = await sockets.ConnectAsync(new Uri("ws://localhost/hubs/community"), default);
        await socket.SendAsync(Encoding.UTF8.GetBytes("{\"protocol\":\"json\",\"version\":1}\u001e"), WebSocketMessageType.Text, true, default);
        var buffer = new byte[8192];
        using var deadline = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        var handshake = await socket.ReceiveAsync(buffer, deadline.Token);
        Assert.Contains("{}", Encoding.UTF8.GetString(buffer, 0, handshake.Count));
        var response = await w.Owner.PostAsJsonAsync($"/api/community/conversations/{id}/messages", new { body = "Canlı özel mesaj", messageId = Guid.NewGuid() });
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var frame = await socket.ReceiveAsync(buffer, deadline.Token);
        var json = Encoding.UTF8.GetString(buffer, 0, frame.Count);
        Assert.Contains("MessageAdded", json);
        using var payload = JsonDocument.Parse(json.Split('\u001e', StringSplitOptions.RemoveEmptyEntries)[0]);
        Assert.Equal("Canlı özel mesaj", payload.RootElement.GetProperty("arguments")[0].GetProperty("body").GetString());
    }
}
