using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;

namespace ShareSpace.Api.Tests.Auth;

public sealed class PasswordChangeTests
{
    [Fact]
    public async Task PasswordChangeRequiresCurrentProofAndReplacesRefreshSession()
    {
        using var f = new AuthFlowTests.Factory(); using var c = f.Open();
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PutAsJsonAsync("/api/me/password", new { currentPassword = "Password123", newPassword = "Updated123" })).StatusCode);
        var signup = await c.PostAsJsonAsync("/api/auth/register", new { email = "pw-change@test.com", password = "Password123", fullName = "Test" });
        var original = await signup.Content.ReadFromJsonAsync<JsonElement>();
        c.DefaultRequestHeaders.Authorization = new("Bearer", original.GetProperty("token").GetString());
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync("/api/me/password", new { currentPassword = "wrong", newPassword = "Updated123" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync("/api/me/password", new { currentPassword = "Password123", newPassword = "weak" })).StatusCode);
        var updated = await c.PutAsJsonAsync("/api/me/password", new { currentPassword = "Password123", newPassword = "Updated123" });
        Assert.Equal(HttpStatusCode.OK, updated.StatusCode);
        var current = await updated.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(original.GetProperty("userId").GetGuid(), current.GetProperty("userId").GetGuid());
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PostAsJsonAsync("/api/auth/login", new { email = "pw-change@test.com", password = "Password123" })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await c.PostAsJsonAsync("/api/auth/login", new { email = "pw-change@test.com", password = "Updated123" })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = original.GetProperty("refreshToken").GetString() })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await c.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = current.GetProperty("refreshToken").GetString() })).StatusCode);
    }
}
