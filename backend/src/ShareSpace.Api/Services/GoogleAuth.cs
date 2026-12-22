using System.Security.Claims;
using System.Security.Cryptography;
using Google.Apis.Auth;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using ShareSpace.Api.Models;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Services;

public sealed class GoogleAuthOptions
{
    public string? ClientId { get; set; }
}
public sealed record GoogleIdentity(string Subject, string Email, bool EmailVerified, string? Name, string? PhotoUrl);
public interface IGoogleIdentityVerifier
{
    Task<GoogleIdentity> Verify(string idToken, CancellationToken ct);
}
public sealed class GoogleIdentityVerifier(IOptions<GoogleAuthOptions> options) : IGoogleIdentityVerifier
{
    public async Task<GoogleIdentity> Verify(string idToken, CancellationToken ct)
    {
        var payload = await GoogleJsonWebSignature.ValidateAsync(idToken,
            new GoogleJsonWebSignature.ValidationSettings { Audience = new[] { options.Value.ClientId! } });
        ct.ThrowIfCancellationRequested();
        return new(payload.Subject, payload.Email, payload.EmailVerified, payload.Name, payload.Picture);
    }
}

public static class GoogleAuth
{
    public record GoogleRequest(string? IdToken);
    public record GoogleLinkRequest(string? IdToken, string? CurrentPassword);
    private static bool Configured(GoogleAuthOptions options) => !string.IsNullOrWhiteSpace(options.ClientId);
    private static async Task<GoogleIdentity?> Verified(string? token, IGoogleIdentityVerifier verifier, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(token) || token.Length > 16384) return null;
        try
        {
            var identity = await verifier.Verify(token, ct);
            return identity.EmailVerified && !string.IsNullOrWhiteSpace(identity.Subject)
                && !string.IsNullOrWhiteSpace(identity.Email) ? identity : null;
        }
        catch (InvalidJwtException) { return null; }
    }

    public static void MapGoogleAuth(this WebApplication app)
    {
        app.MapGet("/api/auth/providers", (IOptions<GoogleAuthOptions> options) => Results.Ok(new
        {
            googleEnabled = Configured(options.Value),
            googleClientId = Configured(options.Value) ? options.Value.ClientId : null
        }));

        app.MapPost("/api/auth/google", async (GoogleRequest input, IGoogleIdentityVerifier verifier,
            IOptions<GoogleAuthOptions> options, ShareSpaceDbContext db, IAuthService auth, CancellationToken ct) =>
        {
            if (!Configured(options.Value)) return Results.Json(new { message = "Google giriş yapılandırması henüz tamamlanmadı." }, statusCode: 503);
            var identity = await Verified(input.IdToken, verifier, ct);
            if (identity is null) return Results.Unauthorized();
            var user = await db.Users.Include(x => x.Roles).SingleOrDefaultAsync(x => x.GoogleSubject == identity.Subject, ct);
            if (user is null)
            {
                var email = identity.Email.Trim().ToLowerInvariant();
                if (await db.Users.AnyAsync(x => x.Email == email, ct))
                    return Results.Conflict(new { message = "Bu e-postayla mevcut hesabın var. Şifrenle giriş yapıp profilinden Google hesabını bağla." });
                user = new User
                {
                    Email = email, GoogleSubject = identity.Subject,
                    // A random, discarded password is not a usable Google account password.
                    PasswordHash = auth.HashPassword(Convert.ToBase64String(RandomNumberGenerator.GetBytes(48))),
                    Profile = new UserProfile { FullName = string.IsNullOrWhiteSpace(identity.Name) ? "ShareSpace kullanıcısı" : identity.Name.Trim(), PhotoUrl = TrustedPhoto(identity.PhotoUrl) }
                };
                user.Roles.Add(new UserRole { UserId = user.Id, Role = "User" });
                db.Users.Add(user);
            }
            try { return Results.Ok(await SessionTokens.Issue(user, db, auth)); }
            catch (DbUpdateException) { return Results.Conflict(new { message = "Hesap durumu değişti. Tekrar giriş yap." }); }
        });

        app.MapPost("/api/me/google", async (GoogleLinkRequest input, ClaimsPrincipal principal,
            IGoogleIdentityVerifier verifier, IOptions<GoogleAuthOptions> options, ShareSpaceDbContext db,
            IAuthService auth, CancellationToken ct) =>
        {
            if (!Configured(options.Value)) return Results.Json(new { message = "Google giriş yapılandırması henüz tamamlanmadı." }, statusCode: 503);
            var actor = ReservationAccess.Actor(principal);
            var user = await db.Users.Include(x => x.Roles).SingleOrDefaultAsync(x => x.Id == actor, ct);
            if (user is null) return Results.Unauthorized();
            if (string.IsNullOrEmpty(input.CurrentPassword) || !auth.VerifyPassword(input.CurrentPassword, user.PasswordHash))
                return Results.BadRequest(new { message = "Google hesabını bağlamak için mevcut ShareSpace şifreni doğrula." });
            var identity = await Verified(input.IdToken, verifier, ct);
            if (identity is null) return Results.Unauthorized();
            if (!string.Equals(user.Email, identity.Email.Trim(), StringComparison.OrdinalIgnoreCase))
                return Results.BadRequest(new { message = "Seçtiğin Google hesabının e-postası ShareSpace hesabınla aynı olmalı." });
            if ((user.GoogleSubject is not null && user.GoogleSubject != identity.Subject)
                || await db.Users.AnyAsync(x => x.Id != actor && x.GoogleSubject == identity.Subject, ct)) return Results.Conflict();
            user.GoogleSubject = identity.Subject;
            try { return Results.Ok(await SessionTokens.Issue(user, db, auth)); }
            catch (DbUpdateException) { return Results.Conflict(); }
        }).RequireAuthorization();
    }

    private static string? TrustedPhoto(string? url) => Uri.TryCreate(url, UriKind.Absolute, out var uri)
        && uri.Scheme == "https" && uri.Host.EndsWith(".googleusercontent.com", StringComparison.OrdinalIgnoreCase) ? url : null;
}
