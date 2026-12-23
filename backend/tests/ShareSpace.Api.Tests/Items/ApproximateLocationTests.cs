using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using ShareSpace.Api.Items;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Tests.Auth;

namespace ShareSpace.Api.Tests.Items;

public sealed class ApproximateLocationTests
{
    [Theory]
    [InlineData(39.904213, 41.273911)]
    [InlineData(-33.91234, -70.61111)]
    [InlineData(90, 180)]
    public void PublicLocationIsCoarseBoundedAndStable(double latitude, double longitude)
    {
        var cell = ApproximateLocation.Cell(latitude, longitude);
        Assert.Equal(cell, ApproximateLocation.Cell(cell.Latitude, cell.Longitude));
        Assert.InRange(Math.Abs(cell.Latitude!.Value - latitude), 0, .011);
        Assert.InRange(Math.Abs(cell.Longitude!.Value - longitude), 0, .011);
        Assert.NotEqual(latitude, cell.Latitude.Value);
    }

    [Fact]
    public async Task OnlyOwnerCanSetRegionAndPublicSearchNeverExposesLegacyPreciseLocation()
    {
        using var factory = new AuthFlowTests.Factory(); using var owner = factory.Open();
        var signup = await owner.PostAsJsonAsync("/api/auth/register", new { email = "map-owner@example.invalid", password = "Password123", fullName = "Map owner" });
        var credentials = await signup.Content.ReadFromJsonAsync<JsonElement>();
        owner.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", credentials.GetProperty("token").GetString());
        var itemResponse = await owner.PostAsJsonAsync("/api/items", new { categoryId = "10000000-0000-0000-0000-000000000001", title = "Region test", description = "Fixture", dailyPrice = 100, depositAmount = 50, condition = "Good", city = "Erzurum", district = "Yakutiye", latitude = 39.904213, longitude = 41.273911 });
        Assert.Equal(HttpStatusCode.Created, itemResponse.StatusCode);
        var item = await itemResponse.Content.ReadFromJsonAsync<JsonElement>();
        var id = item.GetProperty("id").GetGuid();
        Assert.Equal(39.91, item.GetProperty("latitude").GetDouble());
        using var other = factory.Open();
        var outsider = await other.PostAsJsonAsync("/api/auth/register", new { email = "map-other@example.invalid", password = "Password123", fullName = "Other" });
        other.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", (await outsider.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString());
        Assert.Equal(HttpStatusCode.NotFound, (await other.PutAsJsonAsync($"/api/items/{id}/location", new { latitude = 41, longitude = 29 })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PutAsJsonAsync($"/api/items/{id}/location", new { latitude = 99, longitude = 29 })).StatusCode);
        using (var scope = factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            var legacy = await db.Items.SingleAsync(x => x.Id == id);
            legacy.Latitude = 39.904213; legacy.Longitude = 41.273911;
            await db.SaveChangesAsync();
        }
        var first = await other.GetFromJsonAsync<JsonElement>("/api/items?latitude=39.902&longitude=41.272&radiusKm=5&sortBy=distance");
        var second = await other.GetFromJsonAsync<JsonElement>("/api/items?latitude=39.908&longitude=41.278&radiusKm=5&sortBy=distance");
        Assert.Equal(39.91, first[0].GetProperty("latitude").GetDouble());
        Assert.Equal(first[0].GetProperty("distanceKm").GetDouble(), second[0].GetProperty("distanceKm").GetDouble());
        var detail = await other.GetFromJsonAsync<JsonElement>($"/api/items/{id}");
        Assert.Equal(39.91, detail.GetProperty("latitude").GetDouble());
        Assert.Equal(HttpStatusCode.NoContent, (await owner.PutAsJsonAsync($"/api/items/{id}/location", new { latitude = (double?)null, longitude = (double?)null })).StatusCode);
        Assert.Empty((await other.GetFromJsonAsync<JsonElement>("/api/items?latitude=39.9&longitude=41.2&radiusKm=50")).EnumerateArray());
    }
}
