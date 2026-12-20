# Changelog

## 2026-12-20: project reorganization

The repo was reorganized so each top-level folder has one plain purpose: `Backend/`, `Frontend/`,
`Setup/`, `Datas/`, `Documentation/` and `Archives/`. No behaviour changed.

- The production database needs no migration. Every Django app kept its label, so table names
  and migration history are the same (see [backend.md](backend.md#folder-names-and-database-names)).
- The server finds its data through a new `DATA_ROOT` setting, which defaults to `<repo>/Datas`. The Docker
  image sets `DATA_ROOT=/app/data`.
- Code that nothing used was moved to `Archives/`; [../Archives/README.md](../Archives/README.md)
  says what each entry was.
- File history is kept: every move was a `git mv`, so `git log --follow <file>` reaches back past it.

### Where things moved

| Old path | New path |
|---|---|
| `backend/` | `Backend/` |
| `backend/User_accounts/` | `Backend/features/accounts/` |
| `backend/scores/` | `Backend/features/score_library/` |
| `backend/hum/` | `Backend/features/hum_to_song/` |
| `backend/quiz/` | `Backend/features/music_quiz/` |
| `backend/practice_hub/feedback_generator/` | `Backend/features/practice_hub/feedback_generator/` |
| `backend/guidelines/` | `Backend/features/practice_hub/guidelines/` |
| `backend/api/` | `Backend/features/practice_hub/feedback_api/` |
| `backend/legal/` | `Backend/server/legal_pages/` |
| `backend/deploy/` | `Backend/deployment/` |
| `backend/storage/` | `Datas/storage/` |
| `backend/services/music_src/pdmx.db` | `Datas/score_catalog/pdmx.db` |
| `backend/hum_data/` (not in git) | `Datas/hum_data/` |
| `music_catalog.dump` | `Datas/music_catalog.dump` |
| `ignoredfilestransfer/` (not in git) | `Datas/shared_ignored_files/` |
| `frontend/` | `Frontend/app/` |
| `website/` | `Frontend/website/` |
| `native_ffi/` | `Setup/Engine/native_ffi/` |
| `web_engine/` | `Setup/Engine/web_engine/` |
| `scripts/` | `Setup/release_scripts/` |
| `build_rs.sh` | `Setup/build_ios_libs.sh` |
| (new) | `Setup/check_everything.ps1` |
| `README.md`, `how-to-run.md`, `Dockerguide.md`, `import-scores.md` | merged into [README.md](README.md) |
| `backend/Stucture.md`, `backend/storage/README.md` | merged into [backend.md](backend.md) |
| `frontend/README.md` | [app.md](app.md) |
| `documentation/native_ffi/README.md` | [engine.md](engine.md) |
| `native_ffi/README.md` (older) | [history/native_ffi-old-README.md](history/native_ffi-old-README.md) |
| `backend/deploy/README.md` | [deployment.md](deployment.md) |
| `docs/releasing.md` | [releasing.md](releasing.md) |
| `docs/app-store/` | [app_store/](app_store/) |
| `docs/plans/`, `docs/superpowers/specs/` | [plans/](plans/) |
| `CHANGES.md` | [history/changes-2026-09-to-10.md](history/changes-2026-09-to-10.md) |
| `docs/changes-2026-10-10.md` | [history/changes-2026-10-10.md](history/changes-2026-10-10.md) |
| `backend/<feature>/README.md` | [backend_features/](backend_features/) |
| Unused code: `backend/Archive/`, `backend/db/`, `backend/services/music_src/*.py`, `practice_hub/pdf_processor`, `practice_hub/image_enhancer`, `backend/rust_samples/`, `backend/db.sqlite3`, 8 unused Dart files and stray files in `frontend/lib/` | `Archives/Backend/*-19_12_2026`, `Archives/Frontend/*-19_12_2026` |
| The old root `README.md` (rating-formula scratch notes) | `Archives/Backend/OldRatingNotes-19_12_2026/` |

If you have a local checkout with uncommitted work, check it out on a branch first. In that checkout,
recreate `Backend/.venv` or move your old `backend/.venv` into `Backend/`. Then move any `backend/.env`
to `Backend/.env`, and any local `backend/hum_data/` to `Datas/hum_data/`.

## Earlier changes

These documents are kept as they were written, so the paths in them are the old ones (see the table above):

- [history/changes-2026-10-10.md](history/changes-2026-10-10.md): note `volume`, iOS static libraries,
  making the backend safe for the internet and ready for Cloud Run, the Privacy, Terms and Support pages,
  the score copyright screen.
- [history/changes-2026-09-to-10.md](history/changes-2026-09-to-10.md): the guideline and rubric editor
  (Oct 26), and the Sep 18 to 30 changes: real-instrument practice, iOS builds, phrase feedback, the quiz.
