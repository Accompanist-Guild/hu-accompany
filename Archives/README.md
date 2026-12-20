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
