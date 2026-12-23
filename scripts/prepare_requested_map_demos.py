"""Prepare the explicitly requested six examples for a reviewed SQL/storage import.

Does not connect to any database. Supply verified existing user IDs; never guesses
an account by name, creates users, changes passwords, roles or existing listings.
"""
import argparse
import json
from pathlib import Path
import shutil
import uuid

ROOT = Path(__file__).resolve().parents[1]
NAMESPACE = uuid.UUID('182750a0-7ba8-4a55-91a9-6931e5c4cd80')
CATEGORIES = ['kamp-outdoor', 'fotograf-kamera', 'el-aletleri', 'elektronik', 'spor-hobi', 'ev-etkinlik']


def load_manifest():
    rows = json.loads((ROOT / 'demo/requested-map-listings.json').read_text(encoding='utf-8-sig'))
    assert {x['categorySlug'] for x in rows} == set(CATEGORIES)
    assert {name: sum(x['owner'] == name for x in rows) for name in ['Ceren', 'Sevgi', 'Demo']} == {'Ceren': 2, 'Sevgi': 3, 'Demo': 1}
    assert any(x['owner'] == 'Ceren' and x['city'] == 'Erzurum' for x in rows)
    assert len({x['key'] for x in rows}) == len(rows) == 6
    credits = {x['file'] for x in json.loads((ROOT / 'demo/photo-credits.json').read_text(encoding='utf-8-sig'))}
    for row in rows:
        assert row['photo'] in credits and '/' not in row['photo'] and '\\' not in row['photo']
        assert (ROOT / 'demo/images' / row['photo']).read_bytes().startswith(b'\xff\xd8')
    return rows


def quote(value):
    return "'" + str(value).replace("'", "''") + "'"


def prepare(rows, owners, output):
    assert len(set(owners.values())) == 3, 'Ceren, Sevgi and Demo must be distinct verified accounts.'
    output.mkdir(parents=True, exist_ok=True)
    uploads = output / 'items'
    uploads.mkdir(exist_ok=True)
    sql = ['BEGIN;', '-- Upload the files under items/ into the private sharespace-media bucket before running this SQL.']
    for row in rows:
        item_id = uuid.uuid5(NAMESPACE, row['key'])
        image_id = uuid.uuid5(NAMESPACE, row['key'] + ':image')
        owner = owners[row['owner']]
        category = f"10000000-0000-0000-0000-{CATEGORIES.index(row['categorySlug']) + 1:012}"
        name = f'{image_id.hex}.jpg'
        shutil.copyfile(ROOT / 'demo/images' / row['photo'], uploads / name)
        sql += [f'''DO $$ BEGIN
          IF NOT EXISTS (SELECT 1 FROM "Users" WHERE "Id"={quote(owner)}) THEN RAISE EXCEPTION 'Verified owner is missing'; END IF;
          IF EXISTS (SELECT 1 FROM "Items" WHERE "Id"={quote(item_id)} AND "OwnerId"<>{quote(owner)}) THEN RAISE EXCEPTION 'Existing item has a different owner'; END IF;
        END $$;''']
        description = '[DEMO] ' + row['key'] + ' | Temsilî fotoğraflı örnek ilan. Ürün özellikleri örnektir; gerçek teslimat veya ödeme taahhüdü oluşturmaz.'
        sql += [f'''INSERT INTO "Items" ("Id","OwnerId","CategoryId","Title","Description","DailyPrice","DepositAmount","Condition","City","District","Latitude","Longitude","IsActive","CreatedAtUtc")
          VALUES ({quote(item_id)},{quote(owner)},{quote(category)},{quote(row['title'])},{quote(description)},
          {row['dailyPrice']},{row['depositAmount']},'İyi',{quote(row['city'])},{quote(row['district'])},{row['latitude']},{row['longitude']},true,now()) ON CONFLICT ("Id") DO NOTHING;''']
        sql += [f'''INSERT INTO "ItemImages" ("Id","ItemId","StorageName","ContentType","IsPrimary","DisplayOrder","UploadedAtUtc")
          VALUES ({quote(image_id)},{quote(item_id)},{quote(name)},'image/jpeg',true,0,now()) ON CONFLICT ("Id") DO NOTHING;''']
    sql += ['COMMIT;']
    (output / 'import.sql').write_text('\n\n'.join(sql), encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--validate-only', action='store_true')
    parser.add_argument('--ceren-id', type=uuid.UUID)
    parser.add_argument('--sevgi-id', type=uuid.UUID)
    parser.add_argument('--demo-id', type=uuid.UUID)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    manifest = load_manifest()
    if args.validate_only:
        print('PASS: six categories, six cities, requested owner counts, Ceren/Erzurum and six licensed photo assets.')
    else:
        if not all([args.ceren_id, args.sevgi_id, args.demo_id, args.output]):
            parser.error('Supply all three verified owner IDs and --output, or use --validate-only.')
        prepare(manifest, {'Ceren': args.ceren_id, 'Sevgi': args.sevgi_id, 'Demo': args.demo_id}, args.output.resolve())
        print('Prepared reviewed SQL and six private storage uploads. No database was modified.')
