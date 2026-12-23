using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Google.Apis.Auth;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using ShareSpace.Api.Services;

namespace ShareSpace.Api.Tests.Auth;

public sealed class GoogleAuthTests
{
    private sealed class Proof : IGoogleIdentityVerifier
    {
        public GoogleIdentity Identity = new("google-subject", "google@test.com", true, "Google Test", null);
        public Task<GoogleIdentity> Verify(string token, CancellationToken ct) => token == "verified"
            ? Task.FromResult(Identity) : throw new InvalidJwtException("Invalid fixture");
    }
    private static AuthFlowTests.Factory Factory(Proof proof) => new(s =>
    {
        s.Configure<GoogleAuthOptions>(o => o.ClientId = "test-web.apps.googleusercontent.com");
        s.RemoveAll<IGoogleIdentityVerifier>(); s.AddSingleton<IGoogleIdentityVerifier>(proof);
    });
    [Fact]
    public async Task VerifiedGoogleSubjectCreatesOneNormalAccountAndRejectsInvalidProof()
    {
        var proof = new Proof(); using var f = Factory(proof); using var c = f.Open();
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PostAsJsonAsync("/api/auth/google", new { idToken = "invalid" })).StatusCode);
        var first = await c.PostAsJsonAsync("/api/auth/google", new { idToken = "verified" });
        Assert.Equal(HttpStatusCode.OK, first.StatusCode);
        var account = await first.Content.ReadFromJsonAsync<JsonElement>();
        var second = await c.PostAsJsonAsync("/api/auth/google", new { idToken = "verified" });
        Assert.Equal(account.GetProperty("userId").GetGuid(), (await second.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("userId").GetGuid());
        c.DefaultRequestHeaders.Authorization = new("Bearer", account.GetProperty("token").GetString());
        var me = await c.GetFromJsonAsync<JsonElement>("/api/me");
        Assert.True(me.GetProperty("googleLinked").GetBoolean());
        Assert.DoesNotContain("Admin", me.GetProperty("roles").GetRawText());
        proof.Identity = proof.Identity with { EmailVerified = false };
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PostAsJsonAsync("/api/auth/google", new { idToken = "verified" })).StatusCode);
    }

    [Fact]
    public async Task ExistingPasswordAccountIsLinkedOnlyAfterPasswordAndMatchingGoogleProof()
    {
        var proof = new Proof(); using var f = Factory(proof); using var c = f.Open();
        var signup = await c.PostAsJsonAsync("/api/auth/register", new { email = "google@test.com", password = "Password123", fullName = "Existing" });
        var account = await signup.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(HttpStatusCode.Conflict, (await c.PostAsJsonAsync("/api/auth/google", new { idToken = "verified" })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.PostAsJsonAsync("/api/me/google", new { idToken = "verified", currentPassword = "Password123" })).StatusCode);
        c.DefaultRequestHeaders.Authorization = new("Bearer", account.GetProperty("token").GetString());
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PostAsJsonAsync("/api/me/google", new { idToken = "verified", currentPassword = "wrong" })).StatusCode);
        proof.Identity = proof.Identity with { Email = "another@test.com" };
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PostAsJsonAsync("/api/me/google", new { idToken = "verified", currentPassword = "Password123" })).StatusCode);
        proof.Identity = proof.Identity with { Email = "google@test.com" };
        Assert.Equal(HttpStatusCode.OK, (await c.PostAsJsonAsync("/api/me/google", new { idToken = "verified", currentPassword = "Password123" })).StatusCode);
        var login = await c.PostAsJsonAsync("/api/auth/google", new { idToken = "verified" });
        Assert.Equal(account.GetProperty("userId").GetGuid(), (await login.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("userId").GetGuid());
    }

    [Fact]
    public async Task MissingConfigurationDoesNotAcceptGoogleTokens()
    {
        using var f = new AuthFlowTests.Factory(); using var c = f.Open();
        Assert.False((await c.GetFromJsonAsync<JsonElement>("/api/auth/providers")).GetProperty("googleEnabled").GetBoolean());
        Assert.Equal(HttpStatusCode.ServiceUnavailable, (await c.PostAsJsonAsync("/api/auth/google", new { idToken = "anything" })).StatusCode);
    }
}
