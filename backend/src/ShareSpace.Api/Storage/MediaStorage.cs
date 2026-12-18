using System.Net;
using System.Net.Http.Headers;
using System.Text.RegularExpressions;

namespace ShareSpace.Api.Storage;

public interface IMediaStorage
{
    Task SaveAsync(string key, byte[] data, string contentType, CancellationToken ct = default);
    Task<byte[]?> ReadAsync(string key, CancellationToken ct = default);
    Task DeleteAsync(string key, CancellationToken ct = default);
}

public static partial class MediaKey
{
    [GeneratedRegex(@"^(items|profiles|evidence)/[a-zA-Z0-9][a-zA-Z0-9._-]{0,150}$")]
    private static partial Regex Pattern();
    public static string Validate(string key) => Pattern().IsMatch(key)
        ? key : throw new ArgumentException("Invalid media key.", nameof(key));
}

public sealed class LocalMediaStorage(IWebHostEnvironment environment) : IMediaStorage
{
    private string PathFor(string key)
    {
        var parts = MediaKey.Validate(key).Split('/');
        return parts[0] switch {
            "profiles" => Path.Combine(environment.WebRootPath ?? Path.Combine(environment.ContentRootPath, "wwwroot"), "uploads", "profiles", parts[1]),
            "items" => Path.Combine(environment.ContentRootPath, "uploads", "items", parts[1]),
            _ => Path.Combine(environment.ContentRootPath, "uploads", parts[1])
        };
    }
    public async Task SaveAsync(string key, byte[] data, string contentType, CancellationToken ct = default)
    {
        var path = PathFor(key);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        await File.WriteAllBytesAsync(path, data, ct);
    }
    public async Task<byte[]?> ReadAsync(string key, CancellationToken ct = default)
    {
        var path = PathFor(key);
        return File.Exists(path) ? await File.ReadAllBytesAsync(path, ct) : null;
    }
    public Task DeleteAsync(string key, CancellationToken ct = default)
    {
        File.Delete(PathFor(key));
        return Task.CompletedTask;
    }
}

// All objects remain private. Existing API routes enforce per-rental/item access.
public sealed class SupabaseMediaStorage : IMediaStorage
{
    private readonly HttpClient client;
    private readonly string bucket;
    private readonly string secret;
    public SupabaseMediaStorage(HttpClient client, IConfiguration config)
    {
        this.client = client;
        var url = config["MediaStorage:Url"] ?? throw new InvalidOperationException("MediaStorage:Url is required.");
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri) || uri.Scheme != "https" || uri.Query.Length != 0 || uri.UserInfo.Length != 0)
            throw new InvalidOperationException("Media storage requires an HTTPS project URL.");
        client.BaseAddress = new Uri(url.TrimEnd('/') + "/storage/v1/");
        bucket = config["MediaStorage:Bucket"] ?? "sharespace-media";
        if (!Regex.IsMatch(bucket, @"^[a-z0-9-]+$")) throw new InvalidOperationException("Invalid media bucket.");
        secret = config["MediaStorage:SecretKey"] ?? throw new InvalidOperationException("MediaStorage:SecretKey is required.");
        if (string.IsNullOrWhiteSpace(secret)) throw new InvalidOperationException("Media storage secret is empty.");
    }
    private HttpRequestMessage Request(HttpMethod method, string path)
    {
        var request = new HttpRequestMessage(method, path);
        request.Headers.Add("apikey", secret);
        // Legacy service_role keys are JWTs; new sb_secret keys belong only in apikey.
        if (secret.StartsWith("eyJ", StringComparison.Ordinal)) request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", secret);
        return request;
    }
    private string ObjectPath(string key) => "object/" + bucket + "/" + MediaKey.Validate(key);
    public async Task SaveAsync(string key, byte[] data, string contentType, CancellationToken ct = default)
    {
        using var request = Request(HttpMethod.Post, ObjectPath(key));
        request.Content = new ByteArrayContent(data);
        request.Content.Headers.ContentType = new MediaTypeHeaderValue(contentType);
        using var response = await client.SendAsync(request, ct);
        response.EnsureSuccessStatusCode();
    }
    public async Task<byte[]?> ReadAsync(string key, CancellationToken ct = default)
    {
        using var request = Request(HttpMethod.Get, ObjectPath(key));
        using var response = await client.SendAsync(request, ct);
        if (response.StatusCode == HttpStatusCode.NotFound) return null;
        response.EnsureSuccessStatusCode();
        return await response.Content.ReadAsByteArrayAsync(ct);
    }
    public async Task DeleteAsync(string key, CancellationToken ct = default)
    {
        using var request = Request(HttpMethod.Delete, "object/" + bucket);
        request.Content = JsonContent.Create(new { prefixes = new[] { MediaKey.Validate(key) } });
        using var response = await client.SendAsync(request, ct);
        if (response.StatusCode != HttpStatusCode.NotFound) response.EnsureSuccessStatusCode();
    }
}
