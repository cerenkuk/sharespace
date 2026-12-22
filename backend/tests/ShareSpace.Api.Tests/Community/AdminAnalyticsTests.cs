using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Community;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Tests.Auth;

namespace ShareSpace.Api.Tests.Community;

public sealed class AdminAnalyticsTests
{
    [Fact]
    public void UtcDateAggregationCompilesForPostgreSql()
    {
        using var db = new ShareSpaceDbContext(new DbContextOptionsBuilder<ShareSpaceDbContext>()
            .UseNpgsql("Host=localhost;Database=review;Username=review").Options);
        var end = DateTimeOffset.UtcNow;
        Assert.Contains("GROUP BY", AdminAnalyticsQueries.Users(db, end.UtcDateTime.AddDays(-30), end.UtcDateTime).ToQueryString());
        Assert.Contains("GROUP BY", AdminAnalyticsQueries.Listings(db, end.AddDays(-30), end).ToQueryString());
        Assert.Contains("GROUP BY", AdminAnalyticsQueries.Rentals(db, end.AddDays(-30), end).ToQueryString());
        Assert.Contains("GROUP BY", AdminAnalyticsQueries.Payments(db, end.AddDays(-30), end).ToQueryString());
        Assert.Contains("GROUP BY", AdminAnalyticsQueries.Refunds(db, end.AddDays(-30), end).ToQueryString());
    }

    [Fact]
    public void DateDefaultsAreBoundedAndInvalidRangesAreRejected()
    {
        Assert.True(AdminAnalytics.TryRange(null, DateOnly.MinValue, new(2026, 12, 22), "day", out var first, out var last));
        Assert.Equal(DateOnly.MinValue, first);
        Assert.Equal(first, last);
        Assert.False(AdminAnalytics.TryRange(null, DateOnly.MaxValue, new(2026, 12, 22), "day", out _, out _));
        Assert.False(AdminAnalytics.TryRange(new(2026, 12, 2), new(2026, 12, 1), new(2026, 12, 22), "day", out _, out _));
        Assert.False(AdminAnalytics.TryRange(new(2025, 1, 1), new(2026, 12, 1), new(2026, 12, 22), "day", out _, out _));
        Assert.False(AdminAnalytics.TryRange(null, null, new(2026, 12, 22), "unknown", out _, out _));
    }

    [Fact]
    public async Task AnalyticsDoesNotExposeDataToGuestsOrMembers()
    {
        using var factory = new AuthFlowTests.Factory(); using var client = factory.Open();
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/community/admin/analytics")).StatusCode);
        var signup = await client.PostAsJsonAsync("/api/auth/register", new { email = "analytics-member@test.com", password = "Password123", fullName = "Member" });
        var session = await signup.Content.ReadFromJsonAsync<JsonElement>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", session.GetProperty("token").GetString());
        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync("/api/community/admin/analytics")).StatusCode);
    }
}
