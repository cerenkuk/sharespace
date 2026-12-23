using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Tests.Auth;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;
using ShareSpace.Api.Items;

namespace ShareSpace.Api.Tests.Items;
public sealed class ItemIntegrationTests
{
    private const string Category = "10000000-0000-0000-0000-000000000001";
    private static async Task<Guid> Login(HttpClient client, string name)
    {
        client.DefaultRequestHeaders.Authorization = null;
        var r = await client.PostAsJsonAsync("/api/auth/register", new { email = $"{name}@example.com", password = "Password123", fullName = name });
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var data = await r.Content.ReadFromJsonAsync<JsonElement>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", data.GetProperty("token").GetString());
        return data.GetProperty("userId").GetGuid();
    }
    private static object Input(string title = "Kamp çadırı", decimal price = 150, Guid? owner = null, string? category = null, bool active = true) => new {
        ownerId = owner ?? Guid.NewGuid(), categoryId = category ?? Category, title, description = "Kiralık ekipman", dailyPrice = price,
        depositAmount = 300, condition = "İyi", ageInMonths = 3, city = "Ankara", district = "Çankaya", latitude = 39.9, longitude = 32.8, isActive = active };
    private static async Task<Guid> Create(HttpClient client, object? input = null)
    {
        var r = await client.PostAsJsonAsync("/api/items", input ?? Input());
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
    }
    [Fact]
    public async Task OwnershipComesFromJwtAndOtherUsersCannotMutateOrUpload()
    {
        using var factory = new AuthFlowTests.Factory(); using var owner = factory.Open(); using var other = factory.Open();
        var ownerId = await Login(owner, "owner"); var otherId = await Login(other, "other");
        var id = await Create(owner, Input(owner: otherId));
        var detail = await owner.GetFromJsonAsync<JsonElement>($"/api/items/{id}");
        Assert.Equal(ownerId, detail.GetProperty("ownerId").GetGuid());
        Assert.Equal(HttpStatusCode.NotFound, (await other.PutAsJsonAsync($"/api/items/{id}", Input("Stolen", owner: otherId))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await other.DeleteAsync($"/api/items/{id}")).StatusCode);
        using var files = new MultipartFormDataContent(); files.Add(new ByteArrayContent([1,2,3]), "files", "photo.png");
        Assert.Equal(HttpStatusCode.NotFound, (await other.PostAsync($"/api/items/{id}/images", files)).StatusCode);
        Assert.Empty((await other.GetFromJsonAsync<JsonElement>("/api/items/mine")).EnumerateArray());
        Assert.Single((await owner.GetFromJsonAsync<JsonElement>("/api/items/mine")).EnumerateArray());
        Assert.Equal(HttpStatusCode.OK, (await owner.PutAsJsonAsync($"/api/items/{id}", Input("Updated", 200, otherId))).StatusCode);
        detail = await owner.GetFromJsonAsync<JsonElement>($"/api/items/{id}");
        Assert.Equal("Updated", detail.GetProperty("title").GetString());
        Assert.Equal(ownerId, detail.GetProperty("ownerId").GetGuid());
    }
    [Fact]
    public async Task PrivateMutationsRequireLoginAndDeletionPreservesOwnersHistory()
    {
        using var factory = new AuthFlowTests.Factory(); using var owner = factory.Open(); using var guest = factory.Open();
        await Login(owner, "owner"); var id = await Create(owner);
        Assert.Equal(HttpStatusCode.Unauthorized, (await guest.PostAsJsonAsync("/api/items", Input())).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await guest.PutAsJsonAsync($"/api/items/{id}", Input())).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await guest.DeleteAsync($"/api/items/{id}")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await guest.GetAsync("/api/items/mine")).StatusCode);
        var paused = await Create(owner, Input("Pasif ama silinmemiş"));
        Assert.Equal(HttpStatusCode.OK, (await owner.PutAsJsonAsync($"/api/items/{paused}", Input(active: false))).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/items/{id}")).StatusCode);
        Assert.Empty((await guest.GetFromJsonAsync<JsonElement>("/api/items")).EnumerateArray());
        Assert.Equal(HttpStatusCode.NotFound, (await guest.GetAsync($"/api/items/{id}")).StatusCode);
        var own = await owner.GetFromJsonAsync<JsonElement>("/api/items/mine");
        var pausedRow = Assert.Single(own.EnumerateArray());
        Assert.Equal(paused, pausedRow.GetProperty("id").GetGuid());
        Assert.False(pausedRow.GetProperty("isActive").GetBoolean());
        Assert.Equal(HttpStatusCode.NotFound, (await owner.GetAsync($"/api/items/{id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await owner.PutAsJsonAsync($"/api/items/{id}", Input())).StatusCode);
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            Assert.NotNull((await db.Items.SingleAsync(x => x.Id == id)).DeletedAtUtc);
        }
        Assert.Equal(HttpStatusCode.OK, (await owner.PutAsJsonAsync($"/api/items/{paused}", Input())).StatusCode);
        Assert.Single((await guest.GetFromJsonAsync<JsonElement>("/api/items")).EnumerateArray());
    }
    [Fact]
    public async Task SearchCombinesKeywordCityCategoryPriceSortAndInclusiveAvailability()
    {
        using var factory = new AuthFlowTests.Factory(); using var client = factory.Open(); var user = await Login(client,"owner");
        var first = await Create(client, Input("Kamp ucuz", 100));
        var second = await Create(client, Input("Kamp pahalı", 200));
        await Create(client, Input("Bisiklet", 500, category:"10000000-0000-0000-0000-000000000005"));
        var matches = await client.GetFromJsonAsync<JsonElement>($"/api/items?keyword=kamp&city=Ankara&categoryId={Category}&minPrice=100&maxPrice=200&sortBy=price_desc");
        Assert.Equal(new[]{second,first}, matches.EnumerateArray().Select(x=>x.GetProperty("id").GetGuid()));
        using (var scope = factory.Services.CreateScope()) {
            var db = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            db.Reservations.Add(Reservation.Create(first,user,new DateOnly(2027,1,10),new DateOnly(2027,1,12)));
            db.ItemAvailability.Add(new ItemAvailability { ItemId=second,StartDate=new(2027,1,12),EndDate=new(2027,1,15),IsBlocked=true });
            await db.SaveChangesAsync();
        }
        matches = await client.GetFromJsonAsync<JsonElement>("/api/items?keyword=kamp&startDate=2027-01-12&endDate=2027-01-12");
        Assert.Empty(matches.EnumerateArray());
        matches = await client.GetFromJsonAsync<JsonElement>("/api/items?keyword=kamp&startDate=2027-01-16&endDate=2027-01-16");
        Assert.Equal(2,matches.GetArrayLength());
        var detail = await client.GetFromJsonAsync<JsonElement>($"/api/items/{first}");
        Assert.Single(detail.GetProperty("unavailableRanges").EnumerateArray());
        matches = await client.GetFromJsonAsync<JsonElement>("/api/items?latitude=0&longitude=0&radiusKm=1");
        Assert.Empty(matches.EnumerateArray());
    }
    [Theory]
    [InlineData("startDate=2027-01-01")]
    [InlineData("startDate=2027-02-01&endDate=2027-01-01")]
    [InlineData("minPrice=200&maxPrice=100")]
    [InlineData("minPrice=-1")]
    [InlineData("latitude=91&longitude=0")]
    [InlineData("radiusKm=10")]
    public async Task InvalidSearchInputsReturn400(string query)
    {
        using var factory = new AuthFlowTests.Factory(); using var client=factory.Open();
        Assert.Equal(HttpStatusCode.BadRequest,(await client.GetAsync($"/api/items?{query}")).StatusCode);
    }
    [Fact]
    public async Task CreateAndUpdateUseSameValidationAndFavoriteRequiresExistingItem()
    {
        using var factory=new AuthFlowTests.Factory(); using var client=factory.Open(); await Login(client,"owner");
        var id=await Create(client);
        foreach(var input in new[]{Input(" "),Input(price:-1),Input(category:Guid.NewGuid().ToString())}) {
            Assert.Equal(HttpStatusCode.BadRequest,(await client.PostAsJsonAsync("/api/items",input)).StatusCode);
            Assert.Equal(HttpStatusCode.BadRequest,(await client.PutAsJsonAsync($"/api/items/{id}",input)).StatusCode);
        }
        Assert.Equal(HttpStatusCode.NotFound,(await client.PostAsync($"/api/favorites/{Guid.NewGuid()}",null)).StatusCode);
        Assert.Equal(HttpStatusCode.OK,(await client.PostAsync($"/api/favorites/{id}",null)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict,(await client.PostAsync($"/api/favorites/{id}",null)).StatusCode);
        Assert.Single((await client.GetFromJsonAsync<JsonElement>("/api/favorites")).EnumerateArray());
        Assert.Equal(HttpStatusCode.NoContent,(await client.DeleteAsync($"/api/favorites/{id}")).StatusCode);
    }
    [Fact]
    public async Task OwnerCanUploadCoverAndInvalidImageIsRejected()
    {
        using var factory=new AuthFlowTests.Factory(); using var client=factory.Open(); await Login(client,"owner"); var id=await Create(client);
        using var invalid=new MultipartFormDataContent(); invalid.Add(new ByteArrayContent([1,2,3]),"files","bad.png");
        Assert.Equal(HttpStatusCode.BadRequest,(await client.PostAsync($"/api/items/{id}/images",invalid)).StatusCode);
        using var valid=new MultipartFormDataContent(); valid.Add(new ByteArrayContent(Convert.FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a34kAAAAASUVORK5CYII=")),"files","cover.png");
        var response=await client.PostAsync($"/api/items/{id}/images",valid);
        Assert.Equal(HttpStatusCode.OK,response.StatusCode);
        var image=Assert.Single((await response.Content.ReadFromJsonAsync<JsonElement>()).EnumerateArray());
        Assert.True(image.GetProperty("isPrimary").GetBoolean());
        Assert.Equal(HttpStatusCode.OK,(await client.GetAsync(image.GetProperty("url").GetString())).StatusCode);
    }
    [Fact]
    public async Task PriceSuggestionUsesMatchingCategoryCatalogAndHistoryResolvesItemTitle()
    {
        using var factory=new AuthFlowTests.Factory(); using var client=factory.Open(); var user=await Login(client,"owner"); var id=await Create(client);
        var categories=await client.GetFromJsonAsync<JsonElement>("/api/categories"); Assert.Equal(6,categories.GetArrayLength());
        var response=await client.PostAsJsonAsync("/api/items/price-suggestion",new { categoryId=Category, condition="İyi", ageInMonths=3, itemId=id });
        Assert.Equal(HttpStatusCode.OK,response.StatusCode);
        Assert.True((await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("suggestedDailyPrice").GetDecimal()>0);
        using(var scope=factory.Services.CreateScope()) {
            var db=scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
            db.Reservations.Add(Reservation.Create(id,user,new DateOnly(2027,1,1),new DateOnly(2027,1,2))); await db.SaveChangesAsync();
        }
        var history=await client.GetFromJsonAsync<JsonElement>("/api/rental-history");
        Assert.Equal("Kamp çadırı",Assert.Single(history.EnumerateArray()).GetProperty("itemTitle").GetString());
    }
    private sealed class UnavailableAi : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct) =>
            Task.FromResult(new HttpResponseMessage(HttpStatusCode.ServiceUnavailable));
    }
    [Fact]
    public async Task AiSearchFallsBackWithoutReturningUnrelatedItems()
    {
        using var factory = new AuthFlowTests.Factory(s => s.AddHttpClient("ai-assistant").ConfigurePrimaryHttpMessageHandler(() => new UnavailableAi()));
        using var client = factory.Open(); await Login(client, "owner");
        var relevant = await Create(client);
        await Create(client, Input("Bisiklet", 500, category:"10000000-0000-0000-0000-000000000005"));
        var response = await client.PostAsJsonAsync("/api/items/ai-search", new { query="kamp çadırı", city="Ankara" });
        Assert.Equal(HttpStatusCode.OK,response.StatusCode);
        var data = await response.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("kamp-outdoor",data.GetProperty("categorySlug").GetString());
        Assert.Equal(relevant,Assert.Single(data.GetProperty("recommendedItems").EnumerateArray()).GetProperty("id").GetGuid());
        response = await client.PostAsJsonAsync("/api/items/ai-search",new {query="zzzzzz"});
        Assert.Empty((await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("recommendedItems").EnumerateArray());
    }
}
