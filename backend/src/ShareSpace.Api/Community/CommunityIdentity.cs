using System.Security.Claims;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
namespace ShareSpace.Api.Community;

public static class CommunityIdentity
{
    public const string Policy = "CommunityUser";
    public const string AdminPolicy = "CommunityAdmin";
    public static Guid? UserId(this ClaimsPrincipal principal) => Guid.TryParse(principal.FindFirstValue(ClaimTypes.NameIdentifier) ?? principal.FindFirstValue("sub"), out var id) && id != Guid.Empty ? id : null;
}
public record CommunityUser(Guid Id, string Name, bool IsAdmin);
public record CommunityListing(Guid Id, Guid OwnerId, string Name);

// Request-scoped snapshot, projected from the shared account and listing tables.
public sealed class CommunityDirectory(ShareSpaceDbContext db)
{
    public IReadOnlyList<CommunityUser> Users { get; private set; } = [];
    public IReadOnlyList<CommunityListing> Listings { get; private set; } = [];
    public async Task LoadAsync(CancellationToken ct)
    {
        Users = await db.Users.AsNoTracking().Select(x => new CommunityUser(x.Id, x.Profile.FullName, x.Roles.Any(r => r.Role == "Admin"))).ToListAsync(ct);
        Listings = await db.Items.AsNoTracking().Select(x => new CommunityListing(x.Id, x.OwnerId, x.Title)).ToListAsync(ct);
    }
}
public sealed class CommunityDirectoryFilter(CommunityDirectory directory) : IAsyncActionFilter
{
    public async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
    {
        await directory.LoadAsync(context.HttpContext.RequestAborted);
        await next();
    }
}
