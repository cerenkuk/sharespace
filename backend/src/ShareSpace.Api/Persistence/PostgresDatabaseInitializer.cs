using Microsoft.EntityFrameworkCore;

namespace ShareSpace.Api.Persistence;

public static class DatabaseInitializer
{
    public static Task InitializeAsync(ShareSpaceDbContext database, CancellationToken ct = default) =>
        database.Database.MigrateAsync(ct);
}
