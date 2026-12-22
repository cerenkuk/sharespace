using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using ShareSpace.Api.Models;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Tests.Auth;

namespace ShareSpace.Api.Tests.Payments;

public sealed class TestPaymentTests
{
    private sealed class World : IDisposable
    {
        public readonly AuthFlowTests.Factory Factory = new();
        public HttpClient Owner = null!, Renter = null!, Other = null!, Admin = null!;
        public Guid Rental, Item;
        public string Path => $"/api/reservations/{Rental}/test-payments";
        public async Task Init()
        {
            Owner = Factory.Open(); Renter = Factory.Open(); Other = Factory.Open(); Admin = Factory.Open();
            await Register(Owner, "owner"); await Register(Renter, "renter"); await Register(Other, "other");
            var adminId = await Register(Admin, "admin");
            using (var scope = Factory.Services.CreateScope())
            {
                var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
                db.UserRoles.Add(new UserRole { UserId = adminId, Role = "Admin" });
                await db.SaveChangesAsync();
            }
            var login = await Admin.PostAsJsonAsync("/api/auth/login", new { email = "pay-admin@test.com", password = "Password123" });
            Admin.DefaultRequestHeaders.Authorization = new("Bearer", (await login.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString());
            var item = await Owner.PostAsJsonAsync("/api/items", new { categoryId = "10000000-0000-0000-0000-000000000001", title = "Test ekipmanı", description = "Fixture", dailyPrice = 100, depositAmount = 250, condition = "İyi", city = "Ankara", district = "Merkez", isActive = true });
            Assert.Equal(HttpStatusCode.Created, item.StatusCode);
            Item = (await item.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
            var day = DateOnly.FromDateTime(TimeZoneInfo.ConvertTimeBySystemTimeZoneId(DateTime.UtcNow, "Europe/Istanbul")).AddDays(1);
            var rental = await Renter.PostAsJsonAsync("/api/reservations", new { itemId = Item, startDate = day, endDate = day.AddDays(2) });
            Assert.Equal(HttpStatusCode.Created, rental.StatusCode);
            Rental = (await rental.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        }
        public async Task Approve() => Assert.Equal(HttpStatusCode.OK, (await Owner.PostAsync($"/api/owner/reservations/{Rental}/Approve", null)).StatusCode);
        private static async Task<Guid> Register(HttpClient c, string name)
        {
            var r = await c.PostAsJsonAsync("/api/auth/register", new { email = $"pay-{name}@test.com", password = "Password123", fullName = name });
            var j = await r.Content.ReadFromJsonAsync<JsonElement>();
            c.DefaultRequestHeaders.Authorization = new("Bearer", j.GetProperty("token").GetString());
            return j.GetProperty("userId").GetGuid();
        }
        public void Dispose() { Owner?.Dispose(); Renter?.Dispose(); Other?.Dispose(); Admin?.Dispose(); Factory.Dispose(); }
    }

    [Fact]
    public async Task PaymentRequiresApprovalAndRenterAndUsesFrozenAmounts()
    {
        using var w = new World(); await w.Init();
        var input = new { attemptId = Guid.NewGuid(), scenario = "success", totalAmount = 1 };
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PostAsJsonAsync(w.Path, input)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Owner.PostAsJsonAsync(w.Path, input)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Other.GetAsync(w.Path)).StatusCode);
        await w.Approve();
        using (var scope = w.Factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            (await db.Items.SingleAsync(x => x.Id == w.Item)).DailyPrice = 999;
            await db.SaveChangesAsync();
        }
        var response = await w.Renter.PostAsJsonAsync(w.Path, input);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var payment = await response.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(550, payment.GetProperty("totalAmount").GetDecimal());
        Assert.True(payment.GetProperty("isTest").GetBoolean());
        Assert.False(payment.TryGetProperty("cardNumber", out _));
        Assert.Equal(HttpStatusCode.OK, (await w.Renter.PostAsJsonAsync(w.Path, input)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PostAsJsonAsync(w.Path, new { attemptId = input.attemptId, scenario = "decline" })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PostAsJsonAsync(w.Path, new { attemptId = Guid.NewGuid(), scenario = "success" })).StatusCode);
        var history = await w.Owner.GetFromJsonAsync<JsonElement>(w.Path);
        Assert.Single(history.GetProperty("payments").EnumerateArray());
    }

    [Fact]
    public async Task DeclinesCanBeRetriedAndAdminCanInspectAndRefundIdempotently()
    {
        using var w = new World(); await w.Init(); await w.Approve();
        var failed = await w.Renter.PostAsJsonAsync(w.Path, new { attemptId = Guid.NewGuid(), scenario = "decline" });
        Assert.Equal("Failed", (await failed.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("status").GetString());
        var successful = await w.Renter.PostAsJsonAsync(w.Path, new { attemptId = Guid.NewGuid(), scenario = "success" });
        var id = (await successful.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        Assert.Equal(HttpStatusCode.Forbidden, (await w.Renter.GetAsync("/api/community/admin/test-payments")).StatusCode);
        var records = await w.Admin.GetFromJsonAsync<JsonElement>("/api/community/admin/test-payments");
        Assert.Equal(2, records.GetProperty("totalCount").GetInt32());
        Assert.Equal(550, records.GetProperty("testPaidAmount").GetDecimal());
        Assert.Equal(HttpStatusCode.Conflict, (await w.Renter.PutAsync($"{w.Path}/{id}/refund", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Admin.PutAsync($"/api/community/admin/test-payments/{id}/refund", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Admin.PutAsync($"/api/community/admin/test-payments/{id}/refund", null)).StatusCode);
        var refunded = await w.Admin.GetFromJsonAsync<JsonElement>("/api/community/admin/test-payments?status=Refunded");
        Assert.Equal(1, refunded.GetProperty("refundedCount").GetInt32());
        Assert.Equal(550, refunded.GetProperty("testRefundedAmount").GetDecimal());
        Assert.Equal(HttpStatusCode.BadRequest, (await w.Admin.GetAsync("/api/community/admin/test-payments?page=-1")).StatusCode);
    }

    [Fact]
    public async Task RenterCanRefundCancelledRentalButOwnerAndOutsiderCannot()
    {
        using var w = new World(); await w.Init(); await w.Approve();
        var successful = await w.Renter.PostAsJsonAsync(w.Path, new { attemptId = Guid.NewGuid(), scenario = "success" });
        var id = (await successful.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        Assert.Equal(HttpStatusCode.OK, (await w.Renter.PostAsync($"/api/reservations/{w.Rental}/actions/Cancel", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Owner.PutAsync($"{w.Path}/{id}/refund", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await w.Other.PutAsync($"{w.Path}/{id}/refund", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PutAsync($"{w.Path}/{id}/refund", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await w.Renter.PutAsync($"{w.Path}/{id}/refund", null)).StatusCode);
    }
}
