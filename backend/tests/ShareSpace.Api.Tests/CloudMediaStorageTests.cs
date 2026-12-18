using System.Net;
using Microsoft.Extensions.Configuration;
using ShareSpace.Api.Storage;

namespace ShareSpace.Api.Tests;

public class CloudMediaStorageTests
{
    [Theory]
    [InlineData("evidence/../../secret")]
    [InlineData("profiles/../secret")]
    [InlineData("items\\photo.jpg")]
    [InlineData("other/photo.jpg")]
    public void RejectsPathsOutsideKnownMediaFolders(string key) => Assert.Throws<ArgumentException>(() => MediaKey.Validate(key));

    [Fact]
    public async Task PrivateObjectsUseServerKeyWithoutMakingPublicUrls()
    {
        var requests = new List<(string Method, string Path, string? ApiKey, string? Bearer)>();
        var handler = new TestHandler(async request => {
            requests.Add((request.Method.Method, request.RequestUri!.AbsolutePath,
                request.Headers.GetValues("apikey").Single(), request.Headers.Authorization?.ToString()));
            if (request.Method == HttpMethod.Delete) {
                var body = await request.Content!.ReadAsStringAsync();
                Assert.Contains("evidence/test.jpg", body);
            }
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new ByteArrayContent([1, 2, 3]) };
        });
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?> {
            ["MediaStorage:Url"] = "https://project.supabase.co",
            ["MediaStorage:SecretKey"] = "sb_secret_test-only",
        }).Build();
        using var client = new HttpClient(handler);
        var storage = new SupabaseMediaStorage(client, config);
        await storage.SaveAsync("evidence/test.jpg", [1,2,3], "image/jpeg");
        Assert.Equal(new byte[] { 1,2,3 }, await storage.ReadAsync("evidence/test.jpg"));
        await storage.DeleteAsync("evidence/test.jpg");
        Assert.All(requests, r => { Assert.Equal("sb_secret_test-only", r.ApiKey); Assert.Null(r.Bearer); Assert.DoesNotContain("/public/", r.Path); });
        Assert.Equal("/storage/v1/object/sharespace-media/evidence/test.jpg", requests[0].Path);
        Assert.Equal("/storage/v1/object/sharespace-media", requests[2].Path);
    }

    [Theory]
    [InlineData(HttpStatusCode.NotFound, true)]
    [InlineData(HttpStatusCode.Unauthorized, false)]
    [InlineData(HttpStatusCode.InternalServerError, false)]
    public async Task MissingObjectIsDistinctFromAuthenticationAndStorageFailures(HttpStatusCode status, bool missing)
    {
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string,string?> {
            ["MediaStorage:Url"]="https://project.supabase.co", ["MediaStorage:SecretKey"]="sb_secret_test-only"
        }).Build();
        using var client = new HttpClient(new TestHandler(_ => Task.FromResult(new HttpResponseMessage(status))));
        var storage = new SupabaseMediaStorage(client, config);
        if (missing) Assert.Null(await storage.ReadAsync("items/test.jpg"));
        else await Assert.ThrowsAsync<HttpRequestException>(() => storage.ReadAsync("items/test.jpg"));
    }

    private sealed class TestHandler(Func<HttpRequestMessage, Task<HttpResponseMessage>> send) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct) => send(request);
    }
}
