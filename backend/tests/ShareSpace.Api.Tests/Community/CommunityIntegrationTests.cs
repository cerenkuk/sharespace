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
    public async Task OtherUsersCanReadTrustSummaryWithoutPrivateInputs()
    {
        using var w = new World(); await w.Init();
        var response = await w.Renter.GetAsync($"/api/community/users/{w.OwnerId}/trust");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var body = await response.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(w.OwnerId, body.GetProperty("userId").GetGuid());
        Assert.Equal(JsonValueKind.Null, body.GetProperty("score").ValueKind);
        Assert.Equal(0, body.GetProperty("completedRentals").GetInt32());
        Assert.False(body.TryGetProperty("inputs", out _));
        Assert.False(body.TryGetProperty("email", out _));
        Assert.False(body.TryGetProperty("phone", out _));
        Assert.Equal(HttpStatusCode.NotFound, (await w.Renter.GetAsync($"/api/community/users/{Guid.NewGuid()}/trust")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await w.Guest.GetAsync($"/api/community/users/{w.OwnerId}/trust")).StatusCode);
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
    public async Task NotificationTargetsAndConversationReadAreScopedToTheRecipientAndConversation()
    {
        using var w = new World(); await w.Init();
        var conversation = await w.Conversation();
        var messageId = Guid.NewGuid();
        await w.Owner.PostAsJsonAsync($"/api/community/conversations/{conversation}/messages", new { messageId, body = "Hedef mesaj" });
        var notifications = await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications");
        var notification = Assert.Single(notifications.EnumerateArray());
        Assert.Equal(conversation, notification.GetProperty("conversationId").GetGuid());
        Assert.Equal(messageId, notification.GetProperty("messageId").GetGuid());
        Assert.Equal(1, (await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications/unread")).GetProperty("messages").GetInt32());
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            var target = await db.Set<Message>().SingleAsync(x => x.Id == messageId);
            db.Add(new Notification { RecipientId = w.RenterId, Kind = "message", Title = "Eski bildirim" });
            db.Add(new Notification { RecipientId = w.RenterId, Kind = "message", Title = "Sohbeti olmayan bildirim",
                EventKey = $"conversation:{Guid.NewGuid()}:{Guid.NewGuid()}" });
            for (var i = 1; i <= 60; i++) db.Add(new Message { ConversationId = conversation, SenderId = w.OwnerId, Body = $"Sonraki {i}", CreatedAt = target.CreatedAt.AddSeconds(i) });
            await db.SaveChangesAsync();
        }
        var recent = await w.Renter.GetFromJsonAsync<JsonElement>($"/api/community/conversations/{conversation}/messages");
        Assert.DoesNotContain(recent.EnumerateArray(), x => x.GetProperty("id").GetGuid() == messageId);
        var page = await w.Renter.GetFromJsonAsync<JsonElement>($"/api/community/conversations/{conversation}/messages?aroundId={messageId}");
        Assert.Contains(page.EnumerateArray(), x => x.GetProperty("id").GetGuid() == messageId);
        Assert.InRange(page.GetArrayLength(), 1, 50);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.GetAsync($"/api/community/conversations/{conversation}/messages?aroundId={messageId}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Stranger.PutAsJsonAsync($"/api/community/conversations/{conversation}/read", new { lastMessageId = messageId })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PutAsJsonAsync($"/api/community/conversations/{conversation}/read", new { lastMessageId = messageId })).StatusCode);
        var unread = await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications/unread");
        Assert.Equal(0, unread.GetProperty("messages").GetInt32());
        Assert.Equal(2, unread.GetProperty("total").GetInt32());
        var rental = await w.Reserve();
        var rentalRows = await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications");
        Assert.Contains(rentalRows.EnumerateArray(), x => x.GetProperty("reservationId").ValueKind == JsonValueKind.String && x.GetProperty("reservationId").GetGuid() == rental);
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
    public async Task ListingReviewsShowOnlyRentersOfCompletedRentals()
    {
        using var w = new World(); await w.Init(); var pendingId = await w.Reserve();
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            var completed = Reservation.Create(w.Item, w.RenterId, w.Start, w.Start.AddDays(1));
            completed.Approve(); completed.StartRental(); completed.CompleteRental(); db.Add(completed);
            db.Add(new Review { ReservationId = completed.Id, AuthorId = w.RenterId, RecipientId = w.OwnerId, Stars = 5, Comment = "Bu ilana ait kiracı yorumu" });
            db.Add(new Review { ReservationId = completed.Id, AuthorId = w.OwnerId, RecipientId = w.RenterId, Stars = 2, Comment = "Kiracının değerlendirmesi, ilan yorumu değil" });
            db.Add(new Review { ReservationId = pendingId, AuthorId = w.RenterId, RecipientId = w.OwnerId, Stars = 1, Comment = "Tamamlanmamış eski kayıt" });
            await db.SaveChangesAsync();
        }
        Assert.Equal(HttpStatusCode.Unauthorized, (await w.Guest.GetAsync($"/api/items/{w.Item}/reviews")).StatusCode);
        var data = await w.Stranger.GetFromJsonAsync<JsonElement>($"/api/items/{w.Item}/reviews");
        Assert.Equal(1, data.GetProperty("count").GetInt32());
        Assert.Equal(5, data.GetProperty("averageStars").GetDouble());
        Assert.Equal("Bu ilana ait kiracı yorumu", Assert.Single(data.GetProperty("reviews").EnumerateArray()).GetProperty("comment").GetString());
        Assert.DoesNotContain("@test.com", data.GetRawText());
        Assert.False(data.GetProperty("hasMore").GetBoolean());
        Assert.Equal(HttpStatusCode.NotFound, (await w.Renter.GetAsync($"/api/items/{Guid.NewGuid()}/reviews")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Renter.GetAsync($"/api/items/{w.Item}/reviews?page=-1")).StatusCode);
    }

    [Fact]
    public async Task PhonePreferencesArePrivateAndDoNotDeleteInAppNotifications()
    {
        using var w = new World(); await w.Init();
        Assert.Equal(HttpStatusCode.Unauthorized, (await w.Guest.GetAsync("/api/community/notification-preferences")).StatusCode);
        Assert.True((await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notification-preferences")).GetProperty("messages").GetBoolean());
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PutAsJsonAsync("/api/community/notification-preferences", new { messages = false, rentals = true, reminders = false })).StatusCode);
        var saved = await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notification-preferences");
        Assert.False(saved.GetProperty("messages").GetBoolean());
        Assert.False(saved.GetProperty("reminders").GetBoolean());
        Assert.True((await w.Owner.GetFromJsonAsync<JsonElement>("/api/community/notification-preferences")).GetProperty("messages").GetBoolean());
        var id = await w.Conversation(); await w.Owner.PostAsJsonAsync($"/api/community/conversations/{id}/messages", new { body = "Kayıt korunur" });
        Assert.Single((await w.Renter.GetFromJsonAsync<JsonElement>("/api/community/notifications")).EnumerateArray());
        var preference = new NotificationPreference { Messages = false, Rentals = true, Reminders = false };
        Assert.False(CommunityPush.Allows(preference, "message"));
        Assert.False(CommunityPush.Allows(preference, "returnReminder"));
        Assert.True(CommunityPush.Allows(preference, "returnVerified"));
    }

    [Fact]
    public async Task SharedListingPageEscapesTextAndHidesInactiveItems()
    {
        using var w = new World(); await w.Init();
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            (await db.Items.SingleAsync(x => x.Id == w.Item)).Title = "<script>alert(1)</script> & Fare";
            await db.SaveChangesAsync();
        }
        var response = await w.Guest.GetAsync($"/ilan/{w.Item}");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var html = await response.Content.ReadAsStringAsync();
        Assert.Contains("&lt;script&gt;", html); Assert.DoesNotContain("<script>", html);
        Assert.Contains($"sharespace://ilan/{w.Item}", html);
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            (await db.Items.SingleAsync(x => x.Id == w.Item)).IsActive = false;
            await db.SaveChangesAsync();
        }
        Assert.Equal(HttpStatusCode.NotFound, (await w.Guest.GetAsync($"/ilan/{w.Item}")).StatusCode);
    }

    [Fact]
    public async Task AChangedQuoteCannotCreateAReservationAtAnUnconfirmedPrice()
    {
        using var w = new World(); await w.Init();
        var response = await w.Renter.PostAsJsonAsync("/api/reservations", new { itemId = w.Item, startDate = w.Start, endDate = w.Start.AddDays(1), expectedDailyPrice = 99, expectedDepositAmount = 300 });
        Assert.Equal(HttpStatusCode.Conflict, response.StatusCode);
        Assert.Empty((await w.Renter.GetFromJsonAsync<JsonElement>("/api/reservations")).EnumerateArray());
        response = await w.Renter.PostAsJsonAsync("/api/reservations", new { itemId = w.Item, startDate = w.Start, endDate = w.Start.AddDays(1), expectedDailyPrice = 100, expectedDepositAmount = 300 });
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        Assert.Equal(200, (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("totalPrice").GetDecimal());
    }

    [Fact]
    public async Task BookingStatusSeparatesOwnershipCalendarAndPublication()
    {
        using var w = new World(); await w.Init();
        var owner = await w.Owner.GetFromJsonAsync<JsonElement>($"/api/items/{w.Item}");
        Assert.Equal("owner", owner.GetProperty("bookingStatus").GetString());
        Assert.False(owner.GetProperty("canReserve").GetBoolean());
        Assert.True(owner.GetProperty("isActive").GetBoolean());
        var renter = await w.Renter.GetFromJsonAsync<JsonElement>($"/api/items/{w.Item}");
        Assert.Equal("available", renter.GetProperty("bookingStatus").GetString());
        Assert.True(renter.GetProperty("canReserve").GetBoolean());
        var guest = await w.Guest.GetFromJsonAsync<JsonElement>($"/api/items/{w.Item}");
        Assert.Equal("loginRequired", guest.GetProperty("bookingStatus").GetString());
        using (var scope = w.Factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            (await db.Items.SingleAsync(x => x.Id == w.Item)).IsActive = false;
            await db.SaveChangesAsync();
        }
        owner = await w.Owner.GetFromJsonAsync<JsonElement>($"/api/items/{w.Item}");
        Assert.Equal("inactive", owner.GetProperty("bookingStatus").GetString());
        Assert.False(owner.GetProperty("isActive").GetBoolean());
        Assert.Equal(HttpStatusCode.NotFound, (await w.Renter.GetAsync($"/api/items/{w.Item}")).StatusCode);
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
        Assert.Equal(admin.GetProperty("stats").GetProperty("listings").GetInt32(),
            admin.GetProperty("categoryDistribution").EnumerateArray().Sum(x => x.GetProperty("count").GetInt32()));
        Assert.Equal(admin.GetProperty("stats").GetProperty("listings").GetInt32(),
            admin.GetProperty("cityDistribution").EnumerateArray().Sum(x => x.GetProperty("count").GetInt32()));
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
