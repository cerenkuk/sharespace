using Microsoft.EntityFrameworkCore;

namespace ShareSpace.Api.Persistence;

public static class DatabaseInitializer
{
    // Additive upgrade for the initial local SQLite schema. Existing reservations
    // and their timestamp representation are preserved.
    public static async Task InitializeAsync(ShareSpaceDbContext database, CancellationToken ct = default)
    {
        await database.Database.EnsureCreatedAsync(ct);
        await database.Database.ExecuteSqlRawAsync("""
            CREATE TABLE IF NOT EXISTS "QRVerifications" (
                "Id" TEXT NOT NULL CONSTRAINT "PK_QRVerifications" PRIMARY KEY,
                "ReservationId" TEXT NOT NULL,
                "VerifierId" TEXT NOT NULL,
                "Purpose" INTEGER NOT NULL,
                "TokenHash" TEXT NOT NULL,
                "ExpiresAtUtc" TEXT NOT NULL,
                "UsedAtUtc" TEXT NULL,
                FOREIGN KEY ("ReservationId") REFERENCES "Reservations" ("Id") ON DELETE RESTRICT
            );
            CREATE INDEX IF NOT EXISTS "IX_QRVerifications_ReservationId"
            ON "QRVerifications" ("ReservationId");
            """, ct);
    }
}
