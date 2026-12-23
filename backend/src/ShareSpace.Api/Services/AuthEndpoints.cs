using ShareSpace.Api.Storage;
using System.IdentityModel.Tokens.Jwt;
using System.Net.Mail;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Models;
using ShareSpace.Api.Services;


namespace ShareSpace.Api.Services;
public static class AuthEndpoints
{
public static void MapAuthEndpoints(this WebApplication app)
{
app.MapSessionEndpoints();
app.MapGet("/uploads/profiles/{name}", async (string name, ShareSpaceDbContext db, IMediaStorage storage) =>
{
    if (name != Path.GetFileName(name) || !await db.UserProfiles.AnyAsync(x => x.PhotoUrl == "/uploads/profiles/" + name)) return Results.NotFound();
    var bytes = await storage.ReadAsync("profiles/" + name);
    if (bytes is null) return Results.NotFound();
    var type = name.EndsWith(".png") ? "image/png" : name.EndsWith(".webp") ? "image/webp" : "image/jpeg";
    return Results.File(bytes, type);
});
app.MapPost("/api/auth/register", async (RegisterRequest request, ShareSpaceDbContext db, IAuthService auth) =>
{
    var validation = ValidateCredentials(request.Email, request.Password, request.FullName);
    if (validation is not null) return Results.BadRequest(new { message = validation });
    var email = (request.Email ?? "").Trim().ToLowerInvariant();
    if (await db.Users.AnyAsync(x => x.Email == email)) return Results.Conflict(new { message = "Bu e-posta zaten kayıtlı." });

    var user = new User
    {
        Email = email,
        PasswordHash = auth.HashPassword(request.Password),
        Profile = new UserProfile { FullName = request.FullName.Trim() },
    };
    user.Roles.Add(new UserRole { UserId = user.Id, Role = "User" });
    db.Users.Add(user);
    await db.SaveChangesAsync();
    return Results.Ok(await SessionTokens.Issue(user, db, auth));
});

app.MapPost("/api/auth/login", async (LoginRequest request, ShareSpaceDbContext db, IAuthService auth) =>
{
    if (string.IsNullOrWhiteSpace(request.Email) || string.IsNullOrEmpty(request.Password)) return Results.Unauthorized();
    var email = (request.Email ?? "").Trim().ToLowerInvariant();
    var user = await db.Users.Include(x => x.Roles).SingleOrDefaultAsync(x => x.Email == email);
    return user is null || !auth.VerifyPassword(request.Password, user.PasswordHash)
        ? Results.Unauthorized()
        : Results.Ok(await SessionTokens.Issue(user, db, auth));
});

app.MapPost("/api/auth/forgot-password", async (ForgotPasswordRequest request, ShareSpaceDbContext db, IConfiguration config, IWebHostEnvironment environment, ILogger<Program> logger) =>
{
    var email = (request.Email ?? "").Trim().ToLowerInvariant();
    var user = await db.Users.SingleOrDefaultAsync(x => x.Email == email);
    string? developmentToken = null;
    if (user is not null)
    {
        var rawToken = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).Replace('+', '-').Replace('/', '_').TrimEnd('=');
        var tokenHash = Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(rawToken)));
        var lifetime = config.GetValue<int?>("PasswordReset:TokenLifetimeMinutes") ?? 30;
        db.PasswordResetTokens.Add(new PasswordResetToken { UserId = user.Id, TokenHash = tokenHash, ExpiresAt = DateTime.UtcNow.AddMinutes(lifetime) });
        await db.SaveChangesAsync();
        if (!string.IsNullOrWhiteSpace(config["Smtp:Host"]))
        {
            await SendPasswordResetEmailAsync(config, email, rawToken, lifetime);
        }
        else if (environment.IsDevelopment())
        {
            developmentToken = rawToken;
            logger.LogInformation("Development password reset token created for {Email}.", email);
        }
    }
    return Results.Json(new { message = "E-posta adresi kayıtlıysa şifre yenileme bağlantısı gönderildi.", resetToken = developmentToken }, statusCode: StatusCodes.Status202Accepted);
});

app.MapPost("/api/auth/reset-password", async (ResetPasswordRequest request, ShareSpaceDbContext db, IAuthService auth) =>
{
    var validation = ValidatePassword(request.NewPassword);
    if (validation is not null) return Results.BadRequest(new { message = validation });
    var email = (request.Email ?? "").Trim().ToLowerInvariant();
    var user = await db.Users.SingleOrDefaultAsync(x => x.Email == email);
    var tokenHash = Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(request.Token)));
    var resetToken = user is null ? null : await db.PasswordResetTokens.SingleOrDefaultAsync(x => x.UserId == user.Id && x.TokenHash == tokenHash && x.UsedAt == null);
    if (resetToken is null || resetToken.ExpiresAt <= DateTime.UtcNow) return Results.BadRequest(new { message = "Şifre yenileme kodu geçersiz veya süresi dolmuş." });
    user!.PasswordHash = auth.HashPassword(request.NewPassword);
    resetToken.UsedAt = DateTime.UtcNow;
    await db.RefreshSessions.Where(x => x.UserId == user!.Id && x.RevokedAt == null)
        .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, DateTime.UtcNow));
    await db.SaveChangesAsync();
    return Results.NoContent();
});

var secured = app.MapGroup("/api").RequireAuthorization();
secured.MapPut("/me/password", async (ChangePasswordRequest request, ClaimsPrincipal principal, ShareSpaceDbContext db, IAuthService auth) =>
{
    var validation = ValidatePassword(request.NewPassword);
    if (validation is not null) return Results.BadRequest(new { message = validation });
    var id = UserId(principal);
    var user = await db.Users.Include(x => x.Roles).SingleOrDefaultAsync(x => x.Id == id);
    if (user is null) return Results.Unauthorized();
    if (string.IsNullOrEmpty(request.CurrentPassword) || !auth.VerifyPassword(request.CurrentPassword, user.PasswordHash))
        return Results.BadRequest(new { message = "Mevcut şifre doğru değil." });
    if (request.CurrentPassword == request.NewPassword)
        return Results.BadRequest(new { message = "Yeni şifren mevcut şifrenden farklı olmalı." });
    await using var transaction = await db.Database.BeginTransactionAsync();
    user.PasswordHash = auth.HashPassword(request.NewPassword);
    var now = DateTime.UtcNow;
    await db.RefreshSessions.Where(x => x.UserId == id && x.RevokedAt == null)
        .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, now));
    await db.PasswordResetTokens.Where(x => x.UserId == id && x.UsedAt == null)
        .ExecuteUpdateAsync(s => s.SetProperty(x => x.UsedAt, now));
    var response = await SessionTokens.Issue(user, db, auth);
    await transaction.CommitAsync();
    return Results.Ok(response);
});
secured.MapGet("/me", async (ClaimsPrincipal principal, ShareSpaceDbContext db) =>
{
    var userId = UserId(principal);
    var user = await db.Users.Include(x => x.Profile).Include(x => x.Roles).SingleOrDefaultAsync(x => x.Id == userId);
    return user is null ? Results.NotFound() : Results.Ok(ToProfileResponse(user));
});

secured.MapPut("/me", async (ClaimsPrincipal principal, ProfileRequest request, ShareSpaceDbContext db) =>
{
    if (string.IsNullOrWhiteSpace(request.FullName)) return Results.BadRequest(new { message = "Ad soyad boş bırakılamaz." });
    var profile = await db.UserProfiles.FindAsync(UserId(principal));
    if (profile is null) return Results.NotFound();
    profile.FullName = request.FullName.Trim();
    profile.Phone = string.IsNullOrWhiteSpace(request.Phone) ? null : request.Phone.Trim();
    profile.Bio = string.IsNullOrWhiteSpace(request.Bio) ? null : request.Bio.Trim();
    await db.SaveChangesAsync();
    return Results.NoContent();
});

secured.MapPost("/me/photo", async (ClaimsPrincipal principal, IFormFile file, ShareSpaceDbContext db, IMediaStorage storage, IConfiguration config) =>
{
    var allowedTypes = new[] { "image/jpeg", "image/png", "image/webp" };
    var maxBytes = config.GetValue<long?>("FileStorage:MaxPhotoBytes") ?? 5 * 1024 * 1024;
    if (file.Length <= 0 || file.Length > maxBytes || !allowedTypes.Contains(file.ContentType.ToLowerInvariant())) return Results.BadRequest(new { message = "Fotoğraf JPEG, PNG veya WEBP olmalı ve 5 MB'ı geçmemeli." });
    var profile = await db.UserProfiles.FindAsync(UserId(principal));
    if (profile is null) return Results.NotFound();
    var extension = file.ContentType.ToLowerInvariant() switch { "image/png" => ".png", "image/webp" => ".webp", _ => ".jpg" };
    var fileName = $"{Guid.NewGuid():N}{extension}";
    using var data = new MemoryStream();
    await file.CopyToAsync(data);
    await storage.SaveAsync("profiles/" + fileName, data.ToArray(), file.ContentType);
    await DeleteProfilePhoto(profile.PhotoUrl, storage);
    profile.PhotoUrl = $"/uploads/profiles/{fileName}";
    await db.SaveChangesAsync();
    return Results.Ok(new { photoUrl = profile.PhotoUrl });
}).DisableAntiforgery();

secured.MapDelete("/me/photo", async (ClaimsPrincipal principal, ShareSpaceDbContext db, IMediaStorage storage) =>
{
    var profile = await db.UserProfiles.FindAsync(UserId(principal));
    if (profile is null) return Results.NotFound();
    await DeleteProfilePhoto(profile.PhotoUrl, storage);
    profile.PhotoUrl = null;
    await db.SaveChangesAsync();
    return Results.NoContent();
});

secured.MapGet("/favorites", async (ClaimsPrincipal principal, ShareSpaceDbContext db) =>
{
    var userId = UserId(principal);
    return Results.Ok(await db.Favorites.Where(x => x.UserId == userId).OrderByDescending(x => x.CreatedAt).ToListAsync());
});
secured.MapPost("/favorites/{itemId:guid}", async (Guid itemId, ClaimsPrincipal principal, ShareSpaceDbContext db) =>
{
    var userId = UserId(principal);
    if (!await db.Items.AnyAsync(x => x.Id == itemId && x.IsActive)) return Results.NotFound();
    if (await db.Favorites.AnyAsync(x => x.UserId == userId && x.ItemId == itemId)) return Results.Conflict();
    db.Favorites.Add(new Favorite { UserId = userId, ItemId = itemId });
    await db.SaveChangesAsync();
    return Results.Ok();
});
secured.MapDelete("/favorites/{itemId:guid}", async (Guid itemId, ClaimsPrincipal principal, ShareSpaceDbContext db) =>
{
    var userId = UserId(principal);
    var favorite = await db.Favorites.SingleOrDefaultAsync(x => x.UserId == userId && x.ItemId == itemId);
    if (favorite is null) return Results.NotFound();
    db.Remove(favorite);
    await db.SaveChangesAsync();
    return Results.NoContent();
});
secured.MapGet("/rental-history", async (ClaimsPrincipal principal, ShareSpaceDbContext db) =>
{
    var id = UserId(principal);
    return Results.Ok(await db.Reservations.Where(x => x.RenterId == id || db.Items.Any(i => i.Id == x.ItemId && i.OwnerId == id))
        .OrderByDescending(x => x.StartDate)
        .Select(x => new { x.Id, x.ItemId, ItemTitle = db.Items.Where(i => i.Id == x.ItemId).Select(i => i.Title).FirstOrDefault() ?? "", StartDate = x.StartDate, EndDate = x.EndDate, Status = x.Status.ToString() }).ToListAsync());
});
secured.MapGet("/admin-check", () => Results.Ok()).RequireAuthorization(policy => policy.RequireRole("Admin"));

}
static string? ValidateCredentials(string email, string password, string fullName)
{
    if (string.IsNullOrWhiteSpace(fullName)) return "Ad soyad boş bırakılamaz.";
    try { _ = new MailAddress(email); } catch { return "Geçerli bir e-posta adresi girin."; }
    return ValidatePassword(password);
}

static string? ValidatePassword(string password)
{
    if (string.IsNullOrEmpty(password) || password.Length < 8) return "Şifre en az 8 karakter olmalı.";
    if (!password.Any(char.IsUpper) || !password.Any(char.IsLower) || !password.Any(char.IsDigit)) return "Şifre büyük harf, küçük harf ve rakam içermeli.";
    return null;
}

static Guid UserId(ClaimsPrincipal principal) => Guid.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier) ?? principal.FindFirstValue(JwtRegisteredClaimNames.Sub)!);

static object ToProfileResponse(User user) => new { user.Id, user.Email, user.Profile.FullName, user.Profile.Phone, user.Profile.Bio, user.Profile.PhotoUrl, GoogleLinked = user.GoogleSubject != null, Roles = user.Roles.Select(x => x.Role) };

private static async Task DeleteProfilePhoto(string? url, IMediaStorage storage)
{
    const string prefix = "/uploads/profiles/";
    if (url?.StartsWith(prefix, StringComparison.Ordinal) == true) {
        var name = url[prefix.Length..];
        if (name == Path.GetFileName(name)) await storage.DeleteAsync("profiles/" + name);
    }
}

static async Task SendPasswordResetEmailAsync(IConfiguration config, string recipient, string token, int lifetimeMinutes)
{
    var smtp = config.GetSection("Smtp");
    using var message = new MailMessage(smtp["From"] ?? smtp["Username"] ?? throw new InvalidOperationException("Smtp:From is missing."), recipient)
    {
        Subject = "ShareSpace şifre yenileme",
        Body = $"Şifre yenileme kodunuz: {token}\nBu kod {lifetimeMinutes} dakika geçerlidir.",
        IsBodyHtml = false,
    };
    using var client = new SmtpClient(smtp["Host"], smtp.GetValue<int>("Port", 587))
    {
        EnableSsl = true,
        Credentials = new System.Net.NetworkCredential(smtp["Username"], smtp["Password"]),
    };
    await client.SendMailAsync(message);
}

record RegisterRequest(string Email, string Password, string FullName);
record LoginRequest(string Email, string Password);
record ForgotPasswordRequest(string Email);
record ResetPasswordRequest(string Email, string Token, string NewPassword);
record ProfileRequest(string FullName, string? Phone, string? Bio);
record ChangePasswordRequest(string CurrentPassword, string NewPassword);
record AuthResponse(string Token, Guid UserId);

}
