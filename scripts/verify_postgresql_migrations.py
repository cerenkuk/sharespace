"""Isolated PostgreSQL 17 migration acceptance checks. Requires Docker and a built API.
Creates its own temporary container; never uses the application's database settings.
"""
import argparse
import json
import os
from pathlib import Path
import secrets
import subprocess
import time
import uuid

ROOT = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--project', type=Path, default=ROOT/'backend/src/ShareSpace.Api')
parser.add_argument('--report', type=Path, default=ROOT/'backend/TestResults/postgresql-migrations/results.json')
args = parser.parse_args()
PROJECT = args.project.resolve()
MIGRATION_COUNT = str(sum(1 for p in (PROJECT/'Persistence/Migrations').glob('[0-9]*_*.cs') if not p.name.endswith('.Designer.cs')))
REPORT = args.report.resolve()
REPORT.parent.mkdir(parents=True, exist_ok=True)
LOG = REPORT.parent / 'migration-check.log'
LOG.write_text('', encoding='utf-8')
CONFIG = {'password': secrets.token_hex(24), 'user': 'sharespace_test', 'name': '', 'port': 0}
RESULTS = []

def command(args, *, data=None, env=None, expected=True, binary=False):
    r = subprocess.run(args, input=data, capture_output=True, env=env)
    if not binary:
        with LOG.open('a', encoding='utf-8') as log:
            log.write((r.stdout + r.stderr).decode('utf-8', errors='replace').replace(CONFIG['password'], '[redacted]'))
    if expected and r.returncode:
        raise RuntimeError(f'Command failed ({r.returncode}): {args[0:3]}; see {LOG}')
    return r

def sql(db, text):
    r = command(['docker', 'exec', '-i', CONFIG['name'], 'psql', '-U', CONFIG['user'], '-d', db, '-v', 'ON_ERROR_STOP=1', '-At'], data=text.encode())
    return r.stdout.decode().strip()

def create(db):
    command(['docker', 'exec', CONFIG['name'], 'createdb', '-U', CONFIG['user'], db])

def migrate(db, target=None, expected=True):
    env = os.environ.copy()
    env['ConnectionStrings__ShareSpace'] = f"Host=127.0.0.1;Port={CONFIG['port']};Database={db};Username={CONFIG['user']};Password={CONFIG['password']}"
    args = ['dotnet', 'ef', 'database', 'update']
    if target:
        args.append(target)
    args += ['--no-build', '--project', str(PROJECT)]
    return command(args, env=env, expected=expected)

def check(name, condition):
    if not condition:
        raise AssertionError(name)
    RESULTS.append({'check': name, 'result': 'PASS'})
    print('PASS:', name, flush=True)

OWNER = '20000000-0000-0000-0000-000000000001'
RENTER = '20000000-0000-0000-0000-000000000002'
ITEM = '30000000-0000-0000-0000-000000000001'
LEGACY = '40000000-0000-0000-0000-000000000001'
RENTAL = '40000000-0000-0000-0000-000000000002'
CONVERSATION = '50000000-0000-0000-0000-000000000001'

def assert_state(db):
    return sql(db, '''SELECT (SELECT count(*) FROM "Users"), (SELECT count(*) FROM "Items"),
      (SELECT count(*) FROM "Favorites"), (SELECT count(*) FROM "Reservations"),
      (SELECT count(*) FROM "RentalEvidence"),
      (SELECT "TotalPrice" FROM "Reservations" WHERE "Id"='40000000-0000-0000-0000-000000000002');''') == '2|1|1|2|1|376.50'

container_name = 'sharespace-migration-check-' + uuid.uuid4().hex[:10]
container = command(['docker','run','--detach','--rm','--name',container_name,
    '--label','sharespace.task=migration-check','--tmpfs','/var/lib/postgresql/data',
    '-e',f"POSTGRES_PASSWORD={CONFIG['password']}",'-e','POSTGRES_USER=sharespace_test',
    '-p','127.0.0.1::5432','postgres:17']).stdout.decode().strip()
if len(container) != 64 or any(c not in '0123456789abcdef' for c in container):
    raise RuntimeError('Unexpected Docker container id')
CONFIG['name'] = container
try:
    binding = command(['docker','port',container,'5432/tcp']).stdout.decode().strip()
    CONFIG['port'] = int(binding.rsplit(':',1)[1])
    for attempt in range(60):
        ready = command(['docker','exec',container,'pg_isready','-h','127.0.0.1','-U',CONFIG['user']], expected=False)
        if ready.returncode == 0: break
        if attempt == 59: raise RuntimeError('PostgreSQL did not become ready')
        time.sleep(.5)
    create('fresh')
    create('upgrade')
    migrate('fresh')
    check(f'Blank PostgreSQL database applies all {MIGRATION_COUNT} migrations', sql('fresh', 'SELECT count(*) FROM "__EFMigrationsHistory";') == MIGRATION_COUNT)
    check('Canonical category seed contains 6 rows', sql('fresh', 'SELECT count(*) FROM "Categories";') == '6')
    env = os.environ.copy()
    env['SHARESPACE_TEST_POSTGRES'] = f"Host=127.0.0.1;Port={CONFIG['port']};Database=fresh;Username={CONFIG['user']};Password={CONFIG['password']}"
    command(['dotnet', 'test', str(ROOT/'backend/tests/ShareSpace.Api.Tests/ShareSpace.Api.Tests.csproj'),
             '--no-restore', '--filter', 'FullyQualifiedName~PostgresAnalyticsTests'], env=env)
    check('Analytics day/month queries execute on PostgreSQL with UTC boundaries and refunds', True)

    migrate('upgrade', '20261106133000_ReservationOverlapGuard')
    sql('upgrade', f'''INSERT INTO "Reservations" ("Id","ItemId","RenterId","StartDate","EndDate","Status","CreatedAtUtc")
     VALUES ('{LEGACY}','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','2026-01-01','2026-01-02','Completed',now());
     INSERT INTO "RentalEvidence" ("Id","ReservationId","Purpose","StorageName","ContentType","CreatedAtUtc")
     VALUES ('60000000-0000-0000-0000-000000000001','{LEGACY}',0,'legacy.png','image/png',now());''')
    migrate('upgrade', 'SecureRentalSnapshots')
    check('Legacy reservation and evidence survive auth/items upgrade', sql('upgrade', f'''SELECT (SELECT count(*) FROM "Reservations" WHERE "Id"='{LEGACY}' AND "TotalPrice" IS NULL), (SELECT count(*) FROM "RentalEvidence");''') == '1|1')
    sql('upgrade', f'''INSERT INTO "Users" ("Id","Email","PasswordHash","CreatedAt") VALUES
     ('{OWNER}','owner@example.invalid','migration-fixture',now()), ('{RENTER}','renter@example.invalid','migration-fixture',now());
     INSERT INTO "UserProfiles" ("UserId","FullName") VALUES ('{OWNER}','Migration owner'),('{RENTER}','Migration renter');
     INSERT INTO "UserRoles" ("UserId","Role") VALUES ('{OWNER}','User'),('{RENTER}','User');
     INSERT INTO "Items" ("Id","OwnerId","CategoryId","Title","Description","DailyPrice","DepositAmount","Condition","City","District","IsActive","CreatedAtUtc")
     VALUES ('{ITEM}','{OWNER}','10000000-0000-0000-0000-000000000001','Migration item','Fixture',125.50,400,'Good','Test','Test',true,now());
     INSERT INTO "Favorites" ("Id","UserId","ItemId","CreatedAt") VALUES ('70000000-0000-0000-0000-000000000001','{RENTER}','{ITEM}',now());
     INSERT INTO "Reservations" ("Id","ItemId","RenterId","StartDate","EndDate","Status","CreatedAtUtc","AgreedDailyPrice","AgreedDepositAmount","TotalPrice")
     VALUES ('{RENTAL}','{ITEM}','{RENTER}','2027-01-10','2027-01-12','Pending',now(),125.50,400,376.50);''')
    migrate('upgrade')
    check('Community upgrade preserves users, listings, favorites, rentals and frozen prices', assert_state('upgrade'))
    migrate('upgrade')
    check('Repeated migration application is idempotent', assert_state('upgrade') and sql('upgrade', 'SELECT count(*) FROM "__EFMigrationsHistory";') == MIGRATION_COUNT)
    sql('upgrade', f'''UPDATE "Users" SET "GoogleSubject"='fixture-google-subject' WHERE "Id"='{OWNER}';
      DO $$ BEGIN BEGIN
        UPDATE "Users" SET "GoogleSubject"='fixture-google-subject' WHERE "Id"='{RENTER}';
        RAISE EXCEPTION 'Google subject uniqueness was not enforced';
      EXCEPTION WHEN unique_violation THEN NULL; END; END $$;
      INSERT INTO "TestPayment" ("Id","ReservationId","PayerId","RentalAmount","DepositAmount","Status","Scenario","CreatedAtUtc")
      VALUES ('b0000000-0000-0000-0000-000000000001','{RENTAL}','{RENTER}',376.50,400,'Failed','decline',now()),
             ('b0000000-0000-0000-0000-000000000002','{RENTAL}','{RENTER}',376.50,400,'Succeeded','success',now());
      DO $$ BEGIN BEGIN
        INSERT INTO "TestPayment" ("Id","ReservationId","PayerId","RentalAmount","DepositAmount","Status","Scenario","CreatedAtUtc")
        VALUES ('b0000000-0000-0000-0000-000000000003','{RENTAL}','{RENTER}',376.50,400,'Succeeded','success',now());
        RAISE EXCEPTION 'Duplicate completed payment was accepted';
      EXCEPTION WHEN unique_violation THEN NULL; END; END $$;
      UPDATE "TestPayment" SET "Status"='Refunded', "RefundedAtUtc"=now() WHERE "Status"='Succeeded';
      DO $$ BEGIN BEGIN
        INSERT INTO "TestPayment" ("Id","ReservationId","PayerId","RentalAmount","DepositAmount","Status","Scenario","CreatedAtUtc")
        VALUES ('b0000000-0000-0000-0000-000000000004','{RENTAL}','{RENTER}',376.50,400,'Succeeded','success',now());
        RAISE EXCEPTION 'Payment after refund was accepted';
      EXCEPTION WHEN unique_violation THEN NULL; END; END $$;''')
    check('Google identity and completed test payments are unique, including after refund', sql('upgrade', 'SELECT count(*) FROM "TestPayment";') == '2')
    sql('upgrade', f'''INSERT INTO "RefreshSessions" ("Id","UserId","TokenHash","ExpiresAt")
      VALUES ('a0000000-0000-0000-0000-000000000001','{OWNER}','fixture-refresh-hash',now()+interval '90 days');
      DO $$ BEGIN BEGIN
        INSERT INTO "RefreshSessions" ("Id","UserId","TokenHash","ExpiresAt")
        VALUES ('a0000000-0000-0000-0000-000000000002','{OWNER}','fixture-refresh-hash',now()+interval '90 days');
        RAISE EXCEPTION 'Refresh token uniqueness was not enforced';
      EXCEPTION WHEN unique_violation THEN NULL; END; END $$;''')
    check('Persistent session migration preserves data and enforces unique refresh hashes', assert_state('upgrade') and sql('upgrade', 'SELECT count(*) FROM "RefreshSessions";') == '1')


    sql('upgrade', f'''DO $$ BEGIN
     BEGIN INSERT INTO "Reservations" ("Id","ItemId","RenterId","StartDate","EndDate","Status","CreatedAtUtc") VALUES
     ('40000000-0000-0000-0000-000000000099','{ITEM}','{RENTER}','2027-01-12','2027-01-13','Pending',now());
     RAISE EXCEPTION 'Overlap constraint did not reject the inclusive boundary';
     EXCEPTION WHEN exclusion_violation THEN NULL; END; END $$;''')
    check('PostgreSQL exclusion constraint rejects inclusive overlapping dates', assert_state('upgrade'))
    sql('upgrade', f'''INSERT INTO "Conversations" ("Id","FirstUserId","SecondUserId") VALUES ('{CONVERSATION}','{OWNER}','{RENTER}');
     INSERT INTO "Messages" ("Id","ConversationId","SenderId","Body","CreatedAt") VALUES ('80000000-0000-0000-0000-000000000001','{CONVERSATION}','{OWNER}','Fixture message',now());
     INSERT INTO "Notifications" ("Id","RecipientId","Kind","Title","EventKey","CreatedAt") VALUES ('90000000-0000-0000-0000-000000000001','{RENTER}','test','Fixture notification','migration-event',now());
     DO $$ BEGIN BEGIN
     INSERT INTO "Messages" ("Id","ConversationId","SenderId","Body","CreatedAt") VALUES ('80000000-0000-0000-0000-000000000099','{CONVERSATION}','ffffffff-ffff-ffff-ffff-ffffffffffff','Invalid sender',now());
     RAISE EXCEPTION 'Sender FK was not enforced';
     EXCEPTION WHEN foreign_key_violation THEN NULL; END; END $$;
     DO $$ BEGIN BEGIN
     INSERT INTO "Notifications" ("Id","RecipientId","Kind","Title","EventKey","CreatedAt") VALUES ('90000000-0000-0000-0000-000000000099','{RENTER}','test','Duplicate','migration-event',now());
     RAISE EXCEPTION 'Event key uniqueness was not enforced';
     EXCEPTION WHEN unique_violation THEN NULL; END; END $$;''')
    check('Community foreign keys and event uniqueness are enforced', sql('upgrade', 'SELECT (SELECT count(*) FROM "Messages"),(SELECT count(*) FROM "Notifications");') == '1|1')

    dump = command(['docker', 'exec', CONFIG['name'], 'pg_dump', '-U', CONFIG['user'], '-Fc', '-d', 'upgrade'], binary=True).stdout
    (REPORT.parent / 'upgrade-fixture.dump').write_bytes(dump)
    for target in ['restorecheck', 'rollbackcheck']:
        create(target)
        command(['docker', 'exec', '-i', CONFIG['name'], 'pg_restore', '-U', CONFIG['user'], '-d', target, '--exit-on-error'], data=dump)
    check('pg_dump/pg_restore preserves core and community data', assert_state('restorecheck') and sql('restorecheck', 'SELECT count(*) FROM "Messages";') == '1')
    migrate('rollbackcheck', 'NotificationPreferences')
    check('Persistent session rollback preserves accounts and rentals', assert_state('rollbackcheck') and sql('rollbackcheck', "SELECT to_regclass('public.\"RefreshSessions\"') IS NULL;") == 't')
    migrate('rollbackcheck')
    check('Persistent session migration reapplies cleanly', assert_state('rollbackcheck') and sql('rollbackcheck', 'SELECT count(*) FROM "RefreshSessions";') == '0')
    migrate('rollbackcheck', 'SecureRentalSnapshots')
    check('Community rollback preserves previous modules', assert_state('rollbackcheck') and sql('rollbackcheck', "SELECT to_regclass('public.\"Messages\"') IS NULL;") == 't')
    migrate('rollbackcheck')
    check('Reapplying community after rollback succeeds', assert_state('rollbackcheck') and sql('rollbackcheck', 'SELECT count(*) FROM "__EFMigrationsHistory";') == MIGRATION_COUNT)

    create('orphancheck')
    migrate('orphancheck', 'AddAuthProfile')
    sql('orphancheck', f'''INSERT INTO "Users" ("Id","Email","PasswordHash","CreatedAt") VALUES ('{OWNER}','orphan@example.invalid','migration-fixture',now());
     INSERT INTO "Favorites" ("Id","UserId","ItemId","CreatedAt") VALUES ('70000000-0000-0000-0000-000000000001','{OWNER}','{ITEM}',now());''')
    blocked = migrate('orphancheck', expected=False)
    check('Unmapped legacy favorite aborts upgrade without deleting the favorite', blocked.returncode != 0 and sql('orphancheck', 'SELECT count(*) FROM "Favorites";') == '1' and sql('orphancheck', 'SELECT count(*) FROM "__EFMigrationsHistory";') == '5')

    demo_owner = '20000000-0000-0000-0000-000000000003'
    sql('upgrade', f'''INSERT INTO "Users" ("Id","Email","PasswordHash","CreatedAt") VALUES ('{demo_owner}','demo@example.invalid','migration-fixture',now());''')
    demo_dir = REPORT.parent / 'requested-demo-import'
    command(['python', str(ROOT/'scripts/prepare_requested_map_demos.py'), '--ceren-id', OWNER,
             '--sevgi-id', RENTER, '--demo-id', demo_owner, '--output', str(demo_dir)])
    demo_sql = (demo_dir/'import.sql').read_text(encoding='utf-8')
    sql('upgrade', demo_sql)
    sql('upgrade', demo_sql)
    check('Requested demo import is idempotent with 2/3/1 owners, all categories and Ceren/Erzurum',
          sql('upgrade', f'''SELECT count(*),count(DISTINCT "CategoryId"),
            count(*) FILTER (WHERE "OwnerId"='{OWNER}'),count(*) FILTER (WHERE "OwnerId"='{RENTER}'),
            count(*) FILTER (WHERE "OwnerId"='{demo_owner}') FROM "Items" WHERE "Description" LIKE '[DEMO] map-demo-%';''') == '6|6|2|3|1'
          and sql('upgrade', f'''SELECT count(*) FROM "Items" WHERE "OwnerId"='{OWNER}' AND "City"='Erzurum';''') == '1')

    REPORT.write_text(json.dumps({'postgres_version':sql('fresh','SHOW server_version;'),
        'production_database_touched':False,'checks':RESULTS},indent=2),encoding='utf-8')
    print(f'Completed {len(RESULTS)} PostgreSQL migration checks. Report: {REPORT}',flush=True)
finally:
    # This id was returned by the container creation above. --rm removes only this test container.
    command(['docker','stop',container], expected=False)
