using System.IdentityModel.Tokens.Jwt;
using System.Net.Mail;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using ShareSpace.Api.Data;
using ShareSpace.Api.Models;
using ShareSpace.Api.Services;

var builder = WebApplication.CreateBuilder(args);
builder.Logging.ClearProviders();
builder.Logging.AddConsole();

var provider = builder.Configuration["Database:Provider"]?.ToLowerInvariant() ?? "postgres";
builder.Services.AddDbContext<ShareSpaceDbContext>(options =>
{
    var connection = builder.Configuration.GetConnectionString("Default")
        ?? throw new InvalidOperationException("Default database connection is missing.");
    if (provider == "sqlite") options.UseSqlite(connection);
    else options.UseNpgsql(connection);
});
builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

var jwt = builder.Configuration.GetSection("Jwt");
var jwtKey = jwt["Key"] ?? throw new InvalidOperationException("Jwt:Key is missing.");
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(options =>
{
    options.TokenValidationParameters = new TokenValidationParameters
    {
        ValidateIssuer = true,
        ValidateAudience = true,
        ValidateLifetime = true,
        ValidateIssuerSigningKey = true,
        ValidIssuer = jwt["Issuer"],
        ValidAudience = jwt["Audience"],
        IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
        NameClaimType = ClaimTypes.NameIdentifier,
        RoleClaimType = ClaimTypes.Role,
        ClockSkew = TimeSpan.FromSeconds(30),
    };
});
builder.Services.AddAuthorization();

var app = builder.Build();
var uploadsDirectory = Path.Combine(app.Environment.WebRootPath ?? Path.Combine(app.Environment.ContentRootPath, "wwwroot"), "uploads", "profiles");
Directory.CreateDirectory(uploadsDirectory);
using (var scope = app.Services.CreateScope())
{
    var database = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
    database.Database.EnsureCreated();
    EnsurePasswordResetSchema(database, provider);
}

app.UseStaticFiles();
app.UseSwagger();
app.UseSwaggerUI();
app.UseAuthentication();
app.UseAuthorization();

app.MapPost("/api/auth/register", async (RegisterRequest request, ShareSpaceDbContext db, IAuthService auth) =>
{
    var validation = ValidateCredentials(request.Email, request.Password, request.FullName);
    if (validation is not null) return Results.BadRequest(new { message = validation });
    var email = request.Email.Trim().ToLowerInvariant();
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
    return Results.Ok(new AuthResponse(auth.CreateToken(user), user.Id));
});

app.MapPost("/api/auth/login", async (LoginRequest request, ShareSpaceDbContext db, IAuthService auth) =>
{
    if (string.IsNullOrWhiteSpace(request.Email) || string.IsNullOrEmpty(request.Password)) return Results.Unauthorized();
    var email = request.Email.Trim().ToLowerInvariant();
    var user = await db.Users.Include(x => x.Roles).SingleOrDefaultAsync(x => x.Email == email);
    return user is null || !auth.VerifyPassword(request.Password, user.PasswordHash)
        ? Results.Unauthorized()
        : Results.Ok(new AuthResponse(auth.CreateToken(user), user.Id));
});

app.MapPost("/api/auth/forgot-password", async (ForgotPasswordRequest request, ShareSpaceDbContext db, IConfiguration config, IWebHostEnvironment environment, ILogger<Program> logger) =>
{
    var email = request.Email.Trim().ToLowerInvariant();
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
    var email = request.Email.Trim().ToLowerInvariant();
    var user = await db.Users.SingleOrDefaultAsync(x => x.Email == email);
    var tokenHash = Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(request.Token)));
    var resetToken = user is null ? null : await db.PasswordResetTokens.SingleOrDefaultAsync(x => x.UserId == user.Id && x.TokenHash == tokenHash && x.UsedAt == null);
    if (resetToken is null || resetToken.ExpiresAt <= DateTime.UtcNow) return Results.BadRequest(new { message = "Şifre yenileme kodu geçersiz veya süresi dolmuş." });
    user!.PasswordHash = auth.HashPassword(request.NewPassword);
    resetToken.UsedAt = DateTime.UtcNow;
    await db.SaveChangesAsync();
    return Results.NoContent();
});

var secured = app.MapGroup("/api").RequireAuthorization();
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

secured.MapPost("/me/photo", async (ClaimsPrincipal principal, IFormFile file, ShareSpaceDbContext db, IWebHostEnvironment environment, IConfiguration config) =>
{
    var allowedTypes = new[] { "image/jpeg", "image/png", "image/webp" };
    var maxBytes = config.GetValue<long?>("FileStorage:MaxPhotoBytes") ?? 5 * 1024 * 1024;
    if (file.Length <= 0 || file.Length > maxBytes || !allowedTypes.Contains(file.ContentType.ToLowerInvariant())) return Results.BadRequest(new { message = "Fotoğraf JPEG, PNG veya WEBP olmalı ve 5 MB'ı geçmemeli." });
    var profile = await db.UserProfiles.FindAsync(UserId(principal));
    if (profile is null) return Results.NotFound();
    var extension = file.ContentType.ToLowerInvariant() switch { "image/png" => ".png", "image/webp" => ".webp", _ => ".jpg" };
    var fileName = $"{Guid.NewGuid():N}{extension}";
    var webRoot = environment.WebRootPath ?? Path.Combine(environment.ContentRootPath, "wwwroot");
    var fullPath = Path.Combine(webRoot, "uploads", "profiles", fileName);
    Directory.CreateDirectory(Path.GetDirectoryName(fullPath)!);
    await using (var stream = File.Create(fullPath)) await file.CopyToAsync(stream);
    DeleteStoredPhoto(profile.PhotoUrl, webRoot);
    profile.PhotoUrl = $"/uploads/profiles/{fileName}";
    await db.SaveChangesAsync();
    return Results.Ok(new { photoUrl = profile.PhotoUrl });
});

secured.MapDelete("/me/photo", async (ClaimsPrincipal principal, ShareSpaceDbContext db, IWebHostEnvironment environment) =>
{
    var profile = await db.UserProfiles.FindAsync(UserId(principal));
    if (profile is null) return Results.NotFound();
    DeleteStoredPhoto(profile.PhotoUrl, environment.WebRootPath ?? Path.Combine(environment.ContentRootPath, "wwwroot"));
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
secured.MapGet("/rental-history", () => Results.Ok(Array.Empty<RentalHistoryItem>()));
secured.MapGet("/admin-check", () => Results.Ok()).RequireAuthorization(policy => policy.RequireRole("Admin"));

app.Run();

static string? ValidateCredentials(string email, string password, string fullName)
{
    if (string.IsNullOrWhiteSpace(fullName)) return "Ad soyad boş bırakılamaz.";
    try { _ = new MailAddress(email); } catch { return "Geçerli bir e-posta adresi girin."; }
    return ValidatePassword(password);
}

static string? ValidatePassword(string password)
{
    if (password.Length < 8) return "Şifre en az 8 karakter olmalı.";
    if (!password.Any(char.IsUpper) || !password.Any(char.IsLower) || !password.Any(char.IsDigit)) return "Şifre büyük harf, küçük harf ve rakam içermeli.";
    return null;
}

static Guid UserId(ClaimsPrincipal principal) => Guid.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier) ?? principal.FindFirstValue(JwtRegisteredClaimNames.Sub)!);

static object ToProfileResponse(User user) => new { user.Id, user.Email, user.Profile.FullName, user.Profile.Phone, user.Profile.Bio, user.Profile.PhotoUrl, Roles = user.Roles.Select(x => x.Role) };

static void DeleteStoredPhoto(string? photoUrl, string webRoot)
{
    if (string.IsNullOrWhiteSpace(photoUrl)) return;
    var relative = photoUrl.TrimStart('/').Replace('/', Path.DirectorySeparatorChar);
    var uploadsRoot = Path.GetFullPath(Path.Combine(webRoot, "uploads", "profiles"));
    var candidate = Path.GetFullPath(Path.Combine(webRoot, relative));
    if (candidate.StartsWith(uploadsRoot, StringComparison.OrdinalIgnoreCase) && File.Exists(candidate)) File.Delete(candidate);
}

static void EnsurePasswordResetSchema(ShareSpaceDbContext database, string provider)
{
    if (provider == "sqlite")
    {
        database.Database.ExecuteSqlRaw("CREATE TABLE IF NOT EXISTS PasswordResetTokens (Id TEXT NOT NULL CONSTRAINT PK_PasswordResetTokens PRIMARY KEY, UserId TEXT NOT NULL, TokenHash TEXT NOT NULL, ExpiresAt TEXT NOT NULL, UsedAt TEXT NULL, CONSTRAINT FK_PasswordResetTokens_Users_UserId FOREIGN KEY (UserId) REFERENCES Users (Id) ON DELETE CASCADE);");
        database.Database.ExecuteSqlRaw("CREATE UNIQUE INDEX IF NOT EXISTS IX_PasswordResetTokens_TokenHash ON PasswordResetTokens (TokenHash);");
    }
    else
    {
        database.Database.ExecuteSqlRaw("CREATE TABLE IF NOT EXISTS \"PasswordResetTokens\" (\"Id\" uuid NOT NULL CONSTRAINT \"PK_PasswordResetTokens\" PRIMARY KEY, \"UserId\" uuid NOT NULL, \"TokenHash\" text NOT NULL, \"ExpiresAt\" timestamp with time zone NOT NULL, \"UsedAt\" timestamp with time zone NULL, CONSTRAINT \"FK_PasswordResetTokens_Users_UserId\" FOREIGN KEY (\"UserId\") REFERENCES \"Users\" (\"Id\") ON DELETE CASCADE);");
        database.Database.ExecuteSqlRaw("CREATE UNIQUE INDEX IF NOT EXISTS \"IX_PasswordResetTokens_TokenHash\" ON \"PasswordResetTokens\" (\"TokenHash\");");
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
record AuthResponse(string Token, Guid UserId);
