using ShareSpace.Api.Community;
using Microsoft.EntityFrameworkCore.Infrastructure;
using System.Net;
using Microsoft.Extensions.Logging;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Tests.Auth;
public sealed class AuthFlowTests
{
    internal sealed class Factory : WebApplicationFactory<Program>
    {
        private readonly SqliteConnection connection = new("Data Source=:memory:");
        private readonly Action<IServiceCollection>? customize;
        public Factory(Action<IServiceCollection>? customize = null) { this.customize = customize; connection.Open(); }
        protected override void ConfigureWebHost(IWebHostBuilder builder)
        {
            builder.UseEnvironment("Testing");
            builder.ConfigureLogging(l => l.ClearProviders());
            builder.ConfigureAppConfiguration((_, c) => c.AddInMemoryCollection(new Dictionary<string,string?> {
                ["Jwt:Key"] = "test-only-signing-key-at-least-32-bytes-long",
                ["Jwt:Issuer"] = "ShareSpace", ["Jwt:Audience"] = "ShareSpace.Mobile" }));
            builder.ConfigureServices(s => {
                s.RemoveAll<ShareSpaceDbContext>();
                s.RemoveAll<DbContextOptions<ShareSpaceDbContext>>();
                s.RemoveAll<Microsoft.EntityFrameworkCore.Infrastructure.IDbContextOptionsConfiguration<ShareSpaceDbContext>>();
                s.AddDbContext<ShareSpaceDbContext>(o => o.UseSqlite(connection).ReplaceService<IModelCustomizer, SqliteCommunityModelCustomizer>());
                customize?.Invoke(s);
            });
        }
        public HttpClient Open()
        {
            var client = CreateClient(new WebApplicationFactoryClientOptions { BaseAddress = new Uri("https://localhost") });
            using var scope = Services.CreateScope();
            scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>().Database.EnsureCreated();
            return client;
        }
        protected override void Dispose(bool disposing) { base.Dispose(disposing); if(disposing) connection.Dispose(); }
    }
    [Fact]
    public async Task RegisterLoginAndProfileAreAuthenticatedAndIsolated()
    {
        using var factory = new Factory(); using var client = factory.Open();
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/me")).StatusCode);
        var signup = await client.PostAsJsonAsync("/api/auth/register", new { email=" FIRST@example.com ", password="Password123", fullName="First User" });
        Assert.Equal(HttpStatusCode.OK, signup.StatusCode);
        var auth = await signup.Content.ReadFromJsonAsync<JsonElement>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", auth.GetProperty("token").GetString());
        Assert.Equal(HttpStatusCode.NoContent, (await client.PutAsJsonAsync("/api/me", new { fullName="Updated", phone="123", bio="Hello" })).StatusCode);
        var profile = await client.GetFromJsonAsync<JsonElement>("/api/me");
        Assert.Equal("Updated", profile.GetProperty("fullName").GetString());
        Assert.Equal("first@example.com", profile.GetProperty("email").GetString());
        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync("/api/admin-check")).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await client.PostAsJsonAsync("/api/auth/register", new { email="first@example.com", password="Password123", fullName="Duplicate" })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("/api/auth/login", new {email="first@example.com", password="wrong"})).StatusCode);
        var login = await client.PostAsJsonAsync("/api/auth/login", new {email="FIRST@example.com", password="Password123"});
        Assert.Equal(HttpStatusCode.OK, login.StatusCode);
        var second = await client.PostAsJsonAsync("/api/auth/register", new {email="second@example.com", password="Password123", fullName="Second"});
        var token = await second.Content.ReadFromJsonAsync<JsonElement>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token.GetProperty("token").GetString());
        Assert.Equal("Second", (await client.GetFromJsonAsync<JsonElement>("/api/me")).GetProperty("fullName").GetString());
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "invalid");
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/me")).StatusCode);
    }
    [Fact]
    public async Task WeakPasswordsAndEmptyProfileNamesAreRejected()
    {
        using var factory = new Factory(); using var client = factory.Open();
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("/api/auth/register", new {email="x@example.com", password="weak", fullName="User"})).StatusCode);
        var response = await client.PostAsJsonAsync("/api/auth/register", new {email="x@example.com", password="Password123", fullName="User"});
        var token = await response.Content.ReadFromJsonAsync<JsonElement>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token.GetProperty("token").GetString());
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PutAsJsonAsync("/api/me", new {fullName=" "})).StatusCode);
    }
}


// The production model uses PostgreSQL timestamps. SQLite tests store ordered
// community timestamps as UTC ticks so cursor/paging queries remain executable.
public sealed class SqliteCommunityModelCustomizer(ModelCustomizerDependencies dependencies) : ModelCustomizer(dependencies)
{
    public override void Customize(ModelBuilder modelBuilder, DbContext context)
    {
        base.Customize(modelBuilder, context);
        modelBuilder.Entity<ShareSpace.Api.Payments.TestPayment>().Property(x => x.CreatedAtUtc).HasConversion(x => x.UtcTicks, x => new DateTimeOffset(x, TimeSpan.Zero));
        modelBuilder.Entity<ShareSpace.Api.Payments.TestPayment>().Property(x => x.RefundedAtUtc).HasConversion(x => x.HasValue ? x.Value.UtcTicks : (long?)null, x => x.HasValue ? new DateTimeOffset(x.Value, TimeSpan.Zero) : (DateTimeOffset?)null);

        modelBuilder.Entity<Message>().Property(x => x.CreatedAt).HasConversion(x => x.UtcTicks, x => new DateTimeOffset(x, TimeSpan.Zero));
        modelBuilder.Entity<Notification>().Property(x => x.CreatedAt).HasConversion(x => x.UtcTicks, x => new DateTimeOffset(x, TimeSpan.Zero));
        modelBuilder.Entity<Complaint>().Property(x => x.CreatedAt).HasConversion(x => x.UtcTicks, x => new DateTimeOffset(x, TimeSpan.Zero));
    }
}
