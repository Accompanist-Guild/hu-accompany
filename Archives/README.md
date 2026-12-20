# Archives

Code and files that the running app and server don't use. Nothing outside this folder imports
anything in it, so it can be read or brought back but is never built, tested or shipped.

Each entry is named `<Feature>-<day>_<month>_<year>`, the date being the day it was archived.
`git log --follow <file>` still shows each file's history from before the move.

## Backend

| Entry | What it was | Why it was archived |
|---|---|---|
| `OldConverter-19_12_2026` | Early PDF-to-notes converter script with its HTML templates and a test PDF (was `backend/Archive/Converter`) | Already retired before this archive existed |
| `ImageProcessor-19_12_2026` | The 2026-08-07 snapshot of the OMR image pipeline, with sample input and output (was `backend/Archive/image_processor_2026.8.7`) | Already retired; replaced by `PdfProcessor` and then by the PDMX catalog |
| `OldScripts-19_12_2026` | `pdf_processor.py` and `rating.py` one-off scripts (was `backend/Archive/scripts`) | Already retired |
| `SqlAlchemyDb-19_12_2026` | SQLAlchemy models, CRUD and schemas for the score catalog (was `backend/db`) | The catalog lives in Django's ORM now; only `ScoreSources` imported it |
| `ScoreSources-19_12_2026` | PDMX and OpenScore ingestion code (was `backend/services/music_src/*.py`) | Replaced by the `import_pdmx` management command in the score library; nothing imported it. The catalog file it built, `pdmx.db`, is still used and lives in `Datas/score_catalog/` |
| `PdfProcessor-19_12_2026` | oemer-based OMR pipeline: score PDF to page PNGs, MusicXML and timed notes (was `backend/practice_hub/pdf_processor`) | No live route calls it; scores now come from the PDMX catalog as MusicXML |
| `ImageEnhancer-19_12_2026` | libvips script that cleaned scanned PDFs before OMR (was `backend/practice_hub/image_enhancer`) | Only `PdfProcessor` used it |
| `RustSamples-19_12_2026` | Sample JSON from the Rust note detector and a script that turns it into a feedback request (was `backend/rust_samples`) | A development aid, not part of the server |
| `OldSqliteDb-19_12_2026` | `db.sqlite3` | The server only uses PostgreSQL |

The archived Python code needs packages that are no longer in `Backend/requirements-prod.txt`
(oemer, opencv, pyvips, pytesseract, pdfplumber, PyMuPDF, SQLAlchemy). `Backend/requirements.txt`
still lists them for anyone who wants to run it again.

## Frontend

None of these files is imported by anything reachable from the app's `lib/main.dart`.

| Entry | What it was | Why it was archived |
|---|---|---|
| `NoteBurst-19_12_2026` | `Music_Note_Burst_Layer.dart` and `Note_Burst_Controller.dart`: music notes bursting out of the recorder button | Not used by any screen |
| `PhraseFeedbackPill-19_12_2026` | `Phrase_Feedback_Pill.dart` and `phrase_feedback_overlay.dart`: the floating card that showed one phrase's feedback; plus its widget test, taken out of `test/guidelines_test.dart` | Replaced by the phrase strip and session summary in the practice screen |
| `DeskPracticeControls-19_12_2026` | `Desk_Practice_Controls.dart`: a wooden-desk practice background and controls | Not used by any screen |
| `LiquidGlass-19_12_2026` | `LiquidGlass.dart`: an in-house glass effect widget | The recorder button uses the `liquid_glass_easy` package directly |
| `StaleRustTemplate-19_12_2026` | `src/rust/api/simple.dart`: a flutter_rust_bridge 2.12 template file | Nothing imports it; the bridge in use is 2.13 (`src/rust/api.dart`) |
| `EmptyLibraryState-19_12_2026` | `Music_Library_PageState.dart`: an empty file | The state class lives in `Music_Library_Page.dart` |
| `StrayFiles-19_12_2026` | `claude vinyl.jpg`, `larp-larping.png`, `Osmd_viewer.HTML` (was ` Osmd_viewer.HTML` with a leading space) from `lib/`, and `.flutter-plugins-dependencies 2` | Not referenced and not app assets. The live score viewer is `Frontend/app/assets/osmd/osmd_viewer.html` |
