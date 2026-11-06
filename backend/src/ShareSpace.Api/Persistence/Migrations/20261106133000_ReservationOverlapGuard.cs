using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace ShareSpace.Api.Persistence.Migrations;

[DbContext(typeof(ShareSpaceDbContext))]
[Migration("20261106133000_ReservationOverlapGuard")]
public sealed class ReservationOverlapGuard : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder) => migrationBuilder.Sql("""
        CREATE EXTENSION IF NOT EXISTS btree_gist;
        ALTER TABLE "Reservations" ADD CONSTRAINT "EX_Reservations_NoOverlap"
        EXCLUDE USING gist (
            "ItemId" WITH =,
            daterange("StartDate", "EndDate", '[]') WITH &&
        ) WHERE ("Status" IN ('Pending', 'Approved', 'Active'));
        """);

    protected override void Down(MigrationBuilder migrationBuilder) => migrationBuilder.Sql("""
        ALTER TABLE "Reservations" DROP CONSTRAINT "EX_Reservations_NoOverlap";
        """);
}
