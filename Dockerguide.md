# What was done to get the backend running (Nov 9, 2026)

Temporary notes. Delete this file when you no longer need it.

## The problem

`docker compose up -d` hung. Docker Desktop looked open, but its engine was
frozen: `docker version` got no reply, and its logs had stopped on Nov 4.
An old background process (`com.docker.backend`, PID 58343) stayed alive
through a normal quit, so every relaunch reused the frozen process.

## Steps taken

1. Checked Docker. The app processes were running, but the engine didn't
   answer `docker version` within 15 seconds.
2. Quit Docker Desktop and ran `pkill -f com.docker.backend` and
   `pkill -f com.docker.virtualization`, then reopened it. The engine still
   didn't come up because PID 58343 survived.
3. Force-killed the leftover process and relaunched:
   ```sh
   kill -9 58343
   open -a Docker
   ```
   After about a minute, `docker info` reported engine version 29.8.0.
4. Started Postgres (the only service in `backend/docker-compose.yml`):
   ```sh
   cd backend
   docker compose up -d
   docker compose ps                 # backend-postgres-1 Up, port 5432
   docker compose exec -T postgres pg_isready -U app -d music_catalog
   ```
   Result: "accepting connections".
5. Ran migrations:
   ```sh
   source .venv/bin/activate
   export DYLD_LIBRARY_PATH=/opt/homebrew/lib
   python manage.py migrate          # "No migrations to apply."
   ```
6. Started the server in the background from Kiro:
   ```sh
   python manage.py runserver 0.0.0.0:8000
   ```
   Django 6.1.1 started with no system check issues.
   `curl http://localhost:8000/` returns HTTP 404. That is expected because
   there is no page at `/`, and it shows the server is answering.

## If Docker hangs again

```sh
osascript -e 'quit app "Docker"'
pgrep -fl com.docker              # note any PIDs still listed
kill -9 <PID>                     # for each leftover com.docker.backend
open -a Docker
docker info | head -5             # wait until this answers
```

Docker Desktop also has an update (4.91 → 4.98) downloaded and waiting.
Installing it may stop the freezes.

## Not changed

No project files were edited apart from this one. No data was deleted.
