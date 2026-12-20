# Backend

The Django server the app talks to. Everything lives in `Backend/`:

```
Backend/
  server/          settings, URLs, middleware (app key, rate limit, health check), public legal pages
  features/        one folder per feature (below)
  deployment/      scripts that put the server on Google Cloud Run (see deployment.md)
  Dockerfile, docker-compose.yml, manage.py, requirements*.txt, pytest.ini, .env.example
```

## Features

| Folder | What it does | Routes | Details |
|---|---|---|---|
| `features/practice_hub/` | Practice feedback. `feedback_api/` receives a recorded phrase and returns what went wrong, plus a summary of the session. `feedback_generator/` does the judging (pitch, rhythm, tempo, articulation, dynamics, era). `guidelines/` lets contributors write "how to play" guidelines with rubrics that the feedback checks | `/api/feedback/*`, `/api/guidelines/*`, `/developer/chat/` | [routes](backend_features/practice_hub_routes.md), [feedback generator](backend_features/practice_hub_feedback_generator.md), [bar boxes](backend_features/practice_hub_bar_boxes.md) |
| `features/score_library/` | The searchable score catalog, built from the PDMX dataset. Serves each score's MusicXML and decides which scores are cleared for copyright | `/api/scores/*` | `manage.py import_pdmx`, `build_clearance`, `prune_uncleared` |
| `features/hum_to_song/` | A user hums a tune and gets a song back, then reshapes it by typing or speaking ("softer drums") | `/api/hum/*` | [hum_to_song.md](backend_features/hum_to_song.md) |
| `features/music_quiz/` | Music theory and history quizzes from a typed topic heading | `/api/quiz/*` | [music_quiz.md](backend_features/music_quiz.md) |
| `features/accounts/` | Email and password accounts: register, sign in, export and delete | `/api/auth/*` | [accounts.md](backend_features/accounts.md) |

`server/legal_pages/` holds the Privacy Policy, Terms and Support pages served at `/privacy`, `/terms`
and `/support`, filled in from settings (`server/legal.py`).

The full route table is in [backend_features/practice_hub_routes.md](backend_features/practice_hub_routes.md).
Some of those documents still name the folders by their old names; the table below maps them.

## Folder names and database names

The features were moved and renamed for readability, but each Django app kept its original *label*.
Django names tables after the label, so the tables, the migration history and the production database
are exactly as before. No migration was needed.

| Folder now | Was | App label (table prefix) |
|---|---|---|
| `features/accounts/` | `User_accounts/` | `accounts` |
| `features/score_library/` | `scores/` | `scores` |
| `features/hum_to_song/` | `hum/` | `hum` (no tables) |
| `features/music_quiz/` | `quiz/` | not a Django app |
| `features/practice_hub/guidelines/` | `guidelines/` | `guidelines` |
| `features/practice_hub/feedback_api/` | `api/` | `api` |
| `features/practice_hub/feedback_generator/` | `practice_hub/feedback_generator/` | not a Django app |
| `server/legal_pages/` | `legal/` | |
| `deployment/` | `deploy/` | |

Each moved app's `apps.py` sets `name` to the new import path and `label` to the old label. **Do not
change a label** (or the label strings inside migrations, such as `to='guidelines.tag'`): that would
make Django create new, empty tables and leave the old ones behind. Python imports use the new paths,
for example `from features.score_library.models import Score`.

## Data

All data lives outside `Backend/`, in the repo's `Datas/` folder. The server finds it through the
`DATA_ROOT` setting (`server/settings.py`): the environment variable `DATA_ROOT` if set, otherwise
`<repo>/Datas`. The Docker image sets `DATA_ROOT=/app/data`.

| Path | What | In git? |
|---|---|---|
| `Datas/storage/` (`STORAGE_ROOT`) | Score files and feedback sessions. `musicxml/` is filled by `import_pdmx`; `feedback/` holds each practice session's JSON; `scores/` holds PDFs and page images from the old pipeline. Served at `/storage/` in development only | yes, except `musicxml/` |
| `Datas/score_catalog/` (`SCORE_CATALOG_DIR`) | `pdmx.db`, the PDMX catalog `import_pdmx` reads (71 MB). Put the full PDMX download (`mxl/`, `PDMX.csv`) here too | `pdmx.db` only |
| `Datas/hum_data/` (`HUM_DATA_DIR`) | Users' hums and the songs made from them. Never served by URL. `HUM_DATA_DIR` can point elsewhere on its own | no |
| `Datas/music_catalog.dump` | A Postgres dump of the score table, for loading scores without PDMX (see [README.md](README.md#loading-scores-from-someone-elses-database-dump)) | yes |
| `Datas/shared_ignored_files/` | The zip of git-ignored files passed around by hand | no |

Everything structured (accounts, guidelines, the score table) is in PostgreSQL. The database stores
paths into `Datas/storage/`, never file contents. Locally Postgres runs from `Backend/docker-compose.yml`
(database `music_catalog`, user `app`, password `local_dev_password`); in production it is Neon.

## Configuration

`Backend/.env.example` lists every setting with a comment; copy it to `Backend/.env`. Locally nothing
is required. Production mode turns on by itself on Cloud Run and then refuses to start without
`DJANGO_SECRET_KEY`, `ALLOWED_HOSTS`, `APP_API_KEY` and `SUPPORT_EMAIL` (see `server/config.py`).

## Tests

From `Backend/`, with Postgres running:

```sh
python manage.py test            # every Django app and the server
python -m pytest                 # the hum-to-song engine (plain pytest, see pytest.ini)
```

Or run `Setup/check_everything.ps1` from the repo root, which runs these and the app's checks.

Known failure on Windows only: `PhraseFeedbackViewTests.test_result_is_written_to_a_dated_piece_directory`
expects `/` in the returned `stored_at` path and gets `\`. It fails the same way on `main`.
