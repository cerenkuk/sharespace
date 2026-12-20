using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Models;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Services;

public static class SessionTokens
{
    public record RefreshRequest(string? RefreshToken);
    public static string Hash(string token) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));
    public static async Task<object> Issue(User user, ShareSpaceDbContext db, IAuthService auth)
    {
        var token = Convert.ToBase64String(RandomNumberGenerator.GetBytes(48));
        db.RefreshSessions.Add(new RefreshSession { UserId = user.Id, TokenHash = Hash(token), ExpiresAt = DateTime.UtcNow.AddDays(90) });
        await db.SaveChangesAsync();
        return new { token = auth.CreateToken(user), userId = user.Id, refreshToken = token };
    }
    public static void MapSessionEndpoints(this WebApplication app)
    {
        app.MapPost("/api/auth/refresh", async (RefreshRequest request, ShareSpaceDbContext db, IAuthService auth) =>
        {
            if (string.IsNullOrWhiteSpace(request.RefreshToken) || request.RefreshToken.Length > 512) return Results.Unauthorized();
            var hash = Hash(request.RefreshToken);
            var now = DateTime.UtcNow;
            var session = await db.RefreshSessions.AsNoTracking().Include(x => x.User).ThenInclude(x => x.Roles)
                .SingleOrDefaultAsync(x => x.TokenHash == hash && x.RevokedAt == null && x.ExpiresAt > now);
            if (session is null) return Results.Unauthorized();
            await using var transaction = await db.Database.BeginTransactionAsync();
            var consumed = await db.RefreshSessions.Where(x => x.Id == session.Id && x.RevokedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, now));
            if (consumed != 1) return Results.Unauthorized();
            var response = await Issue(session.User, db, auth);
            await transaction.CommitAsync();
            return Results.Ok(response);
        });
        app.MapPost("/api/auth/logout", async (RefreshRequest request, ShareSpaceDbContext db) =>
        {
            if (!string.IsNullOrWhiteSpace(request.RefreshToken) && request.RefreshToken.Length <= 512)
            {
                var hash = Hash(request.RefreshToken);
                await db.RefreshSessions.Where(x => x.TokenHash == hash && x.RevokedAt == null)
                    .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, DateTime.UtcNow));
            }
            return Results.NoContent();
        });
    }
}
