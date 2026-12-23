using Npgsql;
using ShareSpace.Api.Storage;
using ShareSpace.Api.Community;
using ShareSpace.Api.Items;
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

using ShareSpace.Api.Reservations;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllers();
builder.Services.AddOpenApi();
builder.Services.AddHttpClient("image-comparison", client => {
    client.BaseAddress = new Uri(builder.Configuration["ImageComparison:BaseUrl"] ?? "http://localhost:8001/");
    client.Timeout = TimeSpan.FromSeconds(90);
});
var databaseConnection = new NpgsqlConnectionStringBuilder(builder.Configuration.GetConnectionString("ShareSpace"));
if (builder.Configuration["Database:Password"] is { Length: > 0 } databasePassword)
    databaseConnection.Password = databasePassword;
builder.Services.AddDbContext<ShareSpaceDbContext>(options => options.UseNpgsql(databaseConnection.ConnectionString));
if (string.Equals(builder.Configuration["MediaStorage:Provider"], "Supabase", StringComparison.OrdinalIgnoreCase))
    builder.Services.AddHttpClient<IMediaStorage, SupabaseMediaStorage>(c => c.Timeout = TimeSpan.FromSeconds(30));
else
    builder.Services.AddScoped<IMediaStorage, LocalMediaStorage>();
builder.Services.AddScoped<ItemService>();
builder.Services.AddHttpClient("ai-assistant", client => {
    client.BaseAddress = new Uri(builder.Configuration["AiAssistant:BaseUrl"] ?? "http://localhost:8002/");
    client.Timeout = TimeSpan.FromSeconds(15);
});
builder.Services.AddScoped<IReservationRepository, EfReservationRepository>();
builder.Services.AddScoped<ReservationService>();
builder.Services.AddScoped<ReservationAccess>();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddScoped<ShareSpace.Api.Rentals.RentalVerificationService>();

builder.Services.AddScoped<IAuthService, AuthService>();
builder.Services.AddOptions<GoogleAuthOptions>().BindConfiguration("Google");
builder.Services.AddScoped<IGoogleIdentityVerifier, GoogleIdentityVerifier>();
var jwt = builder.Configuration.GetSection("Jwt");

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(options =>
{
    var jwtKey = jwt["Key"] ?? throw new InvalidOperationException("Jwt:Key is missing.");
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
builder.Services.AddAuthorization(options => {
    options.AddPolicy(CommunityIdentity.Policy, p => p.RequireAuthenticatedUser().RequireAssertion(c => c.User.UserId().HasValue));
    options.AddPolicy(CommunityIdentity.AdminPolicy, p => p.RequireAuthenticatedUser().RequireRole("Admin"));
});
builder.Services.AddSignalR();
builder.Services.AddScoped<CommunityDirectory>();
builder.Services.AddScoped<CommunityDirectoryFilter>();
builder.Services.AddScoped<CommunityPush>();
builder.Services.AddScoped<CommunityEvents>();
builder.Services.AddScoped<RentalReminderPublisher>();
builder.Services.AddSingleton<CommunityFirebase>();
builder.Services.AddOptions<TrustWeights>().BindConfiguration("Community:Trust").Validate(x => x.IsValid()).ValidateOnStart();
builder.Services.AddHostedService<CommunityReminders>();


var app = builder.Build();

if (!app.Environment.IsEnvironment("Testing"))
await using (var scope = app.Services.CreateAsyncScope())
{
    var database = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
    await DatabaseInitializer.InitializeAsync(database);
}

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

// Render terminates TLS at its proxy; only local development redirects here.
if (app.Environment.IsDevelopment()) app.UseHttpsRedirection();
app.MapGet("/health", () => Results.Ok(new { status = "ok" })).AllowAnonymous();

Directory.CreateDirectory(Path.Combine(app.Environment.ContentRootPath, "wwwroot"));
app.UseStaticFiles();
app.UseAuthentication();
app.UseAuthorization();
app.MapAuthEndpoints();
app.MapGoogleAuth();

app.MapControllers();
app.MapHub<CommunityHub>("/hubs/community");

app.Run();

public partial class Program;
