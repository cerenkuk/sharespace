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

CREATE TABLE "DamageReports" (
    "Id" uuid NOT NULL,
    "ReservationId" uuid NOT NULL,
    "Description" character varying(2000) NOT NULL,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_DamageReports" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_DamageReports_Reservations_ReservationId" FOREIGN KEY ("ReservationId") REFERENCES "Reservations" ("Id") ON DELETE RESTRICT
);

CREATE TABLE "RentalEvidence" (
    "Id" uuid NOT NULL,
    "ReservationId" uuid NOT NULL,
    "Purpose" integer NOT NULL,
    "StorageName" character varying(80) NOT NULL,
    "ContentType" character varying(30) NOT NULL,
    "CreatedAtUtc" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_RentalEvidence" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_RentalEvidence_Reservations_ReservationId" FOREIGN KEY ("ReservationId") REFERENCES "Reservations" ("Id") ON DELETE RESTRICT
);

CREATE INDEX "IX_DamageReports_ReservationId" ON "DamageReports" ("ReservationId");

CREATE INDEX "IX_RentalEvidence_ReservationId" ON "RentalEvidence" ("ReservationId");

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20261106125508_RentalEvidenceAndDamage', '9.0.10');

CREATE TABLE "DeliveryRecords" (
    "Id" uuid NOT NULL,
    "ReservationId" uuid NOT NULL,
    "VerificationId" uuid NOT NULL,
    "VerifiedAtUtc" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_DeliveryRecords" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_DeliveryRecords_Reservations_ReservationId" FOREIGN KEY ("ReservationId") REFERENCES "Reservations" ("Id") ON DELETE RESTRICT
);

CREATE TABLE "RentalTransactions" (
    "Id" uuid NOT NULL,
    "ReservationId" uuid NOT NULL,
    "StartedAtUtc" timestamp with time zone NOT NULL,
    "CompletedAtUtc" timestamp with time zone,
    CONSTRAINT "PK_RentalTransactions" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_RentalTransactions_Reservations_ReservationId" FOREIGN KEY ("ReservationId") REFERENCES "Reservations" ("Id") ON DELETE RESTRICT
);

CREATE TABLE "ReturnRecords" (
    "Id" uuid NOT NULL,
    "ReservationId" uuid NOT NULL,
    "VerificationId" uuid NOT NULL,
    "VerifiedAtUtc" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_ReturnRecords" PRIMARY KEY ("Id"),
    CONSTRAINT "FK_ReturnRecords_Reservations_ReservationId" FOREIGN KEY ("ReservationId") REFERENCES "Reservations" ("Id") ON DELETE RESTRICT
);

CREATE UNIQUE INDEX "IX_DeliveryRecords_ReservationId" ON "DeliveryRecords" ("ReservationId");

CREATE UNIQUE INDEX "IX_RentalTransactions_ReservationId" ON "RentalTransactions" ("ReservationId");

CREATE UNIQUE INDEX "IX_ReturnRecords_ReservationId" ON "ReturnRecords" ("ReservationId");

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20261106125919_RentalLifecycleRecords', '9.0.10');

CREATE EXTENSION IF NOT EXISTS btree_gist;
ALTER TABLE "Reservations" ADD CONSTRAINT "EX_Reservations_NoOverlap"
EXCLUDE USING gist (
    "ItemId" WITH =,
    daterange("StartDate", "EndDate", '[]') WITH &&
) WHERE ("Status" IN ('Pending', 'Approved', 'Active'));

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20261106133000_ReservationOverlapGuard', '9.0.10');

COMMIT;

