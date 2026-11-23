# Load scores from someone else's database dump

You need a dump file (here `music_catalog.dump`, made with `pg_dump -Fc`) and Docker's
Postgres running (`cd backend && docker compose up -d`). Run everything from `backend/`.

## 1. Restore the dump into a scratch database

This doesn't touch your real database or your accounts.

```sh
docker cp ../music_catalog.dump backend-postgres-1:/tmp/mc.dump
docker exec backend-postgres-1 createdb -U app mc_import
docker exec backend-postgres-1 pg_restore -U app -d mc_import --no-owner /tmp/mc.dump
docker exec backend-postgres-1 psql -U app -d mc_import -c "select count(*) from scores_score;"
```

## 2. Copy the scores into your database

```sh
docker exec backend-postgres-1 sh -c "
psql -U app -d mc_import -c \"\\copy (select id,title,composer,rating,pdmx_path,musicxml_path,sha256,part_count,measure_count,time_signature,tempo_bpm,created_at,'' from scores_score) to '/tmp/scores.csv' csv\" &&
psql -U app -d music_catalog -v ON_ERROR_STOP=1 \
  -c \"\\copy scores_score(id,title,composer,rating,pdmx_path,musicxml_path,sha256,part_count,measure_count,time_signature,tempo_bpm,created_at,composed_date) from '/tmp/scores.csv' csv\" \
  -c \"select setval(pg_get_serial_sequence('scores_score','id'), (select max(id) from scores_score));\""
```

- The `''` fills `composed_date`. Older dumps don't have that column, and it can't be empty.
  If the dump already has the column, put `composed_date` in place of `''`.
- If your table already has scores, step 2 fails with `duplicate key`. To replace them, run
  `docker exec backend-postgres-1 psql -U app -d music_catalog -c "TRUNCATE scores_score CASCADE;"`
  first, then step 2 again.

## 3. Clean up

```sh
docker exec backend-postgres-1 sh -c "dropdb -U app mc_import; rm -f /tmp/mc.dump /tmp/scores.csv"
```

## 4. Check

```sh
curl -s "http://127.0.0.1:8000/api/scores/search?q=bach" | head -c 300
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8000/api/scores/36/musicxml
```

The first command should list scores. The second should print `200`.

## 5. The score files

The dump holds only the database rows. Each row points to a file in
`backend/storage/musicxml/`, so opening a score gives a 404 until you have the files.
Use one of these:

- **Copy the folder:** get the `backend/storage/musicxml/` folder from whoever made the dump
  and put it in the same place on your Mac.
- **Use the R2 bucket:** add `MUSICXML_BASE_URL=https://pub-....r2.dev` to `backend/.env`,
  then restart the server. It downloads each file from the bucket when it's first opened.
