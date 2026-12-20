using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Tests.Auth;

public sealed class PersistentSessionTests
{
    [Fact]
    public async Task RefreshRotatesAndLogoutRevokesOnlyThatSession()
    {
        using var factory = new AuthFlowTests.Factory(); using var client = factory.Open();
        var signup = await client.PostAsJsonAsync("/api/auth/register", new { email = "session@test.com", password = "Password123", fullName = "Session" });
        var original = await signup.Content.ReadFromJsonAsync<JsonElement>();
        var oldRefresh = original.GetProperty("refreshToken").GetString();
        var other = await client.PostAsJsonAsync("/api/auth/login", new { email = "session@test.com", password = "Password123" });
        var otherRefresh = (await other.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("refreshToken").GetString();
        var renewed = await client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = oldRefresh });
        Assert.Equal(HttpStatusCode.OK, renewed.StatusCode);
        var current = await renewed.Content.ReadFromJsonAsync<JsonElement>();
        Assert.NotEqual(oldRefresh, current.GetProperty("refreshToken").GetString());
        Assert.Equal(original.GetProperty("userId").GetGuid(), current.GetProperty("userId").GetGuid());
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", current.GetProperty("token").GetString());
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/me")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = oldRefresh })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync("/api/auth/logout", new { refreshToken = current.GetProperty("refreshToken").GetString() })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = current.GetProperty("refreshToken").GetString() })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = otherRefresh })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = "invalid" })).StatusCode);
    }
    [Fact]
    public async Task ExpiredSessionCannotBeRefreshedAndRawTokenIsNotStored()
    {
        using var factory = new AuthFlowTests.Factory(); using var client = factory.Open();
        var response = await client.PostAsJsonAsync("/api/auth/register", new { email = "expired@test.com", password = "Password123", fullName = "Expired" });
        var token = (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("refreshToken").GetString();
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            var saved = await db.RefreshSessions.SingleAsync();
            Assert.NotEqual(token, saved.TokenHash);
            saved.ExpiresAt = DateTime.UtcNow.AddDays(-1);
            await db.SaveChangesAsync();
        }
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = token })).StatusCode);
    }
}
