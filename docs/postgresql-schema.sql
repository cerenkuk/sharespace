CREATE TABLE IF NOT EXISTS "__EFMigrationsHistory" (
    "MigrationId" character varying(150) NOT NULL,
    "ProductVersion" character varying(32) NOT NULL,
    CONSTRAINT "PK___EFMigrationsHistory" PRIMARY KEY ("MigrationId")
);

START TRANSACTION;
CREATE TABLE "Reservations" (
    "Id" uuid NOT NULL,
    "ItemId" uuid NOT NULL,
    "RenterId" uuid NOT NULL,
    "StartDate" date NOT NULL,
    "EndDate" date NOT NULL,
    "Status" character varying(24) NOT NULL,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_Reservations" PRIMARY KEY ("Id")
);

CREATE TABLE "QRVerifications" (
    "Id" uuid NOT NULL,
    "ReservationId" uuid NOT NULL,
    "VerifierId" uuid NOT NULL,
    "Purpose" integer NOT NULL,
    "TokenHash" character varying(64) NOT NULL,
    "ExpiresAtUtc" timestamp with time zone NOT NULL,
    "UsedAtUtc" timestamp with time zone,
    CONSTRAINT "PK_QRVerifications" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_QRVerifications_Reservations_ReservationId" FOREIGN KEY ("ReservationId") REFERENCES "Reservations" ("Id") ON DELETE RESTRICT
);

CREATE INDEX "IX_QRVerifications_ReservationId" ON "QRVerifications" ("ReservationId");

CREATE INDEX "IX_Reservations_ItemId_StartDate_EndDate" ON "Reservations" ("ItemId", "StartDate", "EndDate");

CREATE INDEX "IX_Reservations_RenterId_CreatedAtUtc" ON "Reservations" ("RenterId", "CreatedAtUtc");

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20261106101428_InitialReservationsPostgres', '9.0.10');

COMMIT;

