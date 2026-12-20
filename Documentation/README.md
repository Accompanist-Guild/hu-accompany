# Accompanist (hu-accompany)

A practice app for musicians. You pick a score or an exercise, play it on a real instrument, and the
app listens and gives feedback on each phrase. It also has a music quiz and "hum a tune, get a song".

## What is where

| Folder | What it holds | Read more |
|---|---|---|
| `Backend/` | The Django server. `server/` is its settings, URLs and middleware; `features/` holds one folder per feature; `deployment/` holds the scripts that put it online | [backend.md](backend.md), [deployment.md](deployment.md) |
| `Frontend/app/` | The Flutter app (macOS, iOS, Windows) | [app.md](app.md) |
| `Frontend/website/` | The public website, with a play-along demo that runs the engine in the browser | [app.md](app.md#the-website) |
| `Setup/Engine/native_ffi/` | The Rust note detector the app uses to listen to the microphone | [engine.md](engine.md) |
| `Setup/Engine/web_engine/` | The same detector built for the browser (the website) | [engine.md](engine.md) |
| `Setup/release_scripts/` | Signing, packaging and the Windows installer, used by the release workflow | [releasing.md](releasing.md) |
| `Setup/build_ios_libs.sh` | Builds the Rust engine for iOS and copies it into the app (Mac only) | [engine.md](engine.md) |
| `Setup/check_everything.ps1` | Runs every local check (backend, app, engine) and prints pass or fail for each | below |
| `Datas/` | All data: score files (`storage/`), the PDMX score catalog (`score_catalog/`), hum recordings (`hum_data/`), the database dump | [backend.md](backend.md#data) |
| `Documentation/` | These documents | |
| `Archives/` | Code and files the app and server no longer use | [../Archives/README.md](../Archives/README.md) |
| `.github/` | CI (`ci.yml`), the Mac and Windows release (`release.yml`) and the App Store release (`release-ios.yml`) | [releasing.md](releasing.md) |

## How to run it locally

You need Docker Desktop (for Postgres), Python 3.13 and Flutter. Rust is only needed to rebuild the
note detector; the app still starts without it, it just can't listen.

### 1. Backend (terminal 1)

Open Docker Desktop first. Then, from the repo root:

macOS / Linux:
```sh
cd Backend
python3 -m venv .venv && source .venv/bin/activate      # first time only
pip install -r requirements.txt                          # first time only
pip install --no-deps basic-pitch                        # first time only (see requirements.txt)
docker compose up -d                                     # Postgres on localhost:5432
python manage.py migrate                                 # once after pulling changes
python manage.py runserver 0.0.0.0:8000
```

Windows (PowerShell):
```powershell
cd Backend
python -m venv .venv; .\.venv\Scripts\Activate.ps1      # first time only
pip install -r requirements.txt                          # first time only
pip install --no-deps basic-pitch                        # first time only
pip install pyvips-binary                                # Windows stand-in for `brew install vips`
docker compose up -d
python manage.py migrate
python manage.py runserver 0.0.0.0:8000
```

`requirements.txt` still lists the packages of the archived PDF pipeline (oemer, opencv, pyvips). The
running server doesn't import them; `requirements-prod.txt` is the slimmer list the Docker image uses.
On a Mac, the old `DYLD_LIBRARY_PATH=/opt/homebrew/lib` line was only needed for pyvips.

Songs from the hum feature need FluidSynth (`brew install fluid-synth`) and, for real instrument
sounds, a General MIDI soundfont; see [backend_features/hum_to_song.md](backend_features/hum_to_song.md#setup).

### 2. App (terminal 2)

```sh
cd Frontend/app
flutter run -d macos            # on the Mac itself
flutter run -d windows          # on Windows
```

On an iPhone simulator, start one first (`open -a Simulator`), then `flutter devices` and
`flutter run -d "iPhone"`. On a real phone: plug it in (or use the same Wi-Fi), unlock it, and use the
start of its name from `flutter devices`, e.g. `flutter run -d Kelvin`.

The app finds the server by itself over Bonjour (mDNS), so there is no IP address to set. It opens on
the login page: register or sign in.

### 3. Check everything still works

```powershell
powershell -ExecutionPolicy Bypass -File Setup\check_everything.ps1
```

It runs the Django checks, the migration check, the Django and hum-engine tests, `flutter analyze`,
`flutter test` and, when Rust is installed, the engine tests. Steps whose tool is missing are skipped
and say so. It starts the Postgres container itself if Docker Desktop is running.

## Looking at the database

Postgres runs in Docker. From `Backend/`:

```sh
docker compose exec postgres psql -U app -d music_catalog
```

```sql
\dt
SELECT id, email, is_staff, date_joined FROM auth_user;
SELECT id, title, status, version FROM guidelines_guideline;
SELECT id, title, composer, composed_date FROM scores_score LIMIT 20;
\q
```

Or connect a GUI (TablePlus, DBeaver, Postico, pgAdmin): host `localhost`, port `5432`, database
`music_catalog`, user `app`, password `local_dev_password` (or `POSTGRES_PASSWORD` from `Backend/.env`).

The table names keep their original prefixes (`scores_`, `guidelines_`, `api_`, `accounts_`) even
though the folders were renamed; see [backend.md](backend.md#folder-names-and-database-names).

Everyday Docker commands, from `Backend/`: `docker compose stop` pauses the database and keeps its data,
`docker compose up -d` starts it again. **Never run `docker compose down -v`**: it deletes all data.

### If Docker hangs

If `docker compose up -d` hangs, Docker's engine is usually frozen while the app looks open. Quit
Docker Desktop, end any leftover Docker background processes (on a Mac: `pgrep -fl com.docker`, then
`kill -9 <PID>`; on Windows: Task Manager), reopen it, and wait until `docker info` answers.

## Writing guidelines (contributors only)

Register in the app, then make that account a contributor, from `Backend/`:

```sh
python manage.py guideline_contributor add you@example.com
```

Log out and sign in again in the app. The Guides tab then has "New guideline" and Mine / All.

## Loading scores from someone else's database dump

The dump is `Datas/music_catalog.dump` (made with `pg_dump -Fc`). Start Postgres, then run these from
`Backend/`. Step 1 restores into a scratch database, so your own data and accounts are not touched.

```sh
# 1. Restore into a scratch database
docker cp ../Datas/music_catalog.dump backend-postgres-1:/tmp/mc.dump
docker exec backend-postgres-1 createdb -U app mc_import
docker exec backend-postgres-1 pg_restore -U app -d mc_import --no-owner /tmp/mc.dump
docker exec backend-postgres-1 psql -U app -d mc_import -c "select count(*) from scores_score;"

# 2. Copy the scores into your database
docker exec backend-postgres-1 sh -c "
psql -U app -d mc_import -c \"\\copy (select id,title,composer,rating,pdmx_path,musicxml_path,sha256,part_count,measure_count,time_signature,tempo_bpm,created_at,'' from scores_score) to '/tmp/scores.csv' csv\" &&
psql -U app -d music_catalog -v ON_ERROR_STOP=1 \
  -c \"\\copy scores_score(id,title,composer,rating,pdmx_path,musicxml_path,sha256,part_count,measure_count,time_signature,tempo_bpm,created_at,composed_date) from '/tmp/scores.csv' csv\" \
  -c \"select setval(pg_get_serial_sequence('scores_score','id'), (select max(id) from scores_score));\""

# 3. Clean up
docker exec backend-postgres-1 sh -c "dropdb -U app mc_import; rm -f /tmp/mc.dump /tmp/scores.csv"

# 4. Check: the first should list scores, the second print 200
curl -s "http://127.0.0.1:8000/api/scores/search?q=bach" | head -c 300
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8000/api/scores/36/musicxml
```

- The `''` in step 2 fills `composed_date`, which older dumps don't have. If the dump has it, put
  `composed_date` in place of `''`.
- If your table already has scores, step 2 fails with `duplicate key`. To replace them, run
  `docker exec backend-postgres-1 psql -U app -d music_catalog -c "TRUNCATE scores_score CASCADE;"` and
  then step 2 again.

The dump holds only database rows. Each row points to a file in `Datas/storage/musicxml/`, so a score
gives a 404 until the files are there. Either copy that folder from whoever made the dump, or add
`MUSICXML_BASE_URL=https://pub-....r2.dev` to `Backend/.env` and restart the server, which then
downloads each file from the R2 bucket the first time it is opened.

## Other documents

- [backend.md](backend.md): the server's features, where data lives, tests.
- [app.md](app.md): the Flutter app and the website.
- [engine.md](engine.md): the Rust note detector.
- [deployment.md](deployment.md): putting the backend online (Google Cloud Run, Neon, Cloudflare R2).
- [releasing.md](releasing.md): releasing the Mac and Windows apps.
- [changelog.md](changelog.md): what changed, including where every folder moved in the reorganization.
- [app_store/](app_store/): App Store accounts, legal texts, listing and checklist.
- [plans/](plans/): design notes for the guideline editor and the Cloud Run hosting.
