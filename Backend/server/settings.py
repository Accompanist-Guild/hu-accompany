import os
from pathlib import Path
from dotenv import load_dotenv

from server.config import build_settings

load_dotenv()

BASE_DIR = Path(__file__).resolve().parent.parent

# Development by default; production when DJANGO_ENV=production or on Cloud Run (K_SERVICE).
# See server/config.py for what each mode requires.
_config = build_settings(os.environ)
IS_PRODUCTION = _config["IS_PRODUCTION"]
SECRET_KEY = _config["SECRET_KEY"]
DEBUG = _config["DEBUG"]
ALLOWED_HOSTS = _config["ALLOWED_HOSTS"]
SECURE_PROXY_SSL_HEADER = _config["SECURE_PROXY_SSL_HEADER"]
# The shared key the app sends in X-App-Key, and the per-minute limits (0 = off).
APP_API_KEY = _config["APP_API_KEY"]
RATE_LIMIT_HUM_PER_MINUTE = _config["RATE_LIMIT_HUM_PER_MINUTE"]
RATE_LIMIT_DEFAULT_PER_MINUTE = _config["RATE_LIMIT_DEFAULT_PER_MINUTE"]
# Origins whose pages may read the public score routes from a browser (server/middleware.py).
WEBSITE_ORIGINS = _config["WEBSITE_ORIGINS"]
# Shown on the public /privacy, /terms and /support pages (server/legal.py).
LEGAL_PUBLISHER = _config["LEGAL_PUBLISHER"]
SUPPORT_EMAIL = _config["SUPPORT_EMAIL"]
HUM_TTL_HOURS = _config["HUM_TTL_HOURS"]  # how long hum files are kept; stated in the privacy policy
LOGIN_REQUIRED = _config["LOGIN_REQUIRED"]  # whether the pages describe accounts
TALK_MODE = _config["TALK_MODE"]  # whether the pages describe Talk mode (Gemini, ElevenLabs)

INSTALLED_APPS = [
    "django.contrib.contenttypes",
    "django.contrib.auth",
    # Each app keeps its original label (see its apps.py), so table names and migration
    # history are unchanged by the folder moves.
    "features.accounts",
    "features.practice_hub.feedback_api",
    "features.practice_hub.guidelines",
    "features.score_library",
    "features.hum_to_song",
]

# Every data file the server reads or writes lives under DATA_ROOT: the repo's Datas/ folder by
# default, or wherever the DATA_ROOT environment variable points (the Docker image uses /app/data).
DATA_ROOT = Path(os.environ.get("DATA_ROOT", BASE_DIR.parent / "Datas"))

# Root directory score files are stored under; the DB stores paths
# relative to this (e.g. "musicxml/Qm....musicxml").
STORAGE_ROOT = DATA_ROOT / "storage"

# The local PDMX score catalog (pdmx.db, and PDMX.csv / mxl/ when the full PDMX download is there),
# read by `manage.py import_pdmx` and `build_clearance`.
SCORE_CATALOG_DIR = DATA_ROOT / "score_catalog"

# Hummed recordings and the songs made from them (hum_to_song). Kept out of STORAGE_ROOT, which
# server/urls.py serves publicly.
HUM_DATA_DIR = Path(os.environ.get("HUM_DATA_DIR", DATA_ROOT / "hum_data"))

# Where the extracted score MusicXML is fetched from when it is not on this server's disk (Cloud Run has no
# persistent disk): the public address of a bucket whose musicxml/ folder mirrors STORAGE_ROOT/musicxml.
# Empty means local disk only. See features/score_library/views.py.
MUSICXML_BASE_URL = os.environ.get("MUSICXML_BASE_URL", "")

# Order matters (server/middleware.py): health check, website header, rate limit, app key, then Django.
MIDDLEWARE = [
    "server.middleware.HealthCheckMiddleware",
    "server.middleware.WebsiteCorsMiddleware",
    "server.middleware.RateLimitMiddleware",
    "server.middleware.AppKeyMiddleware",
    "django.middleware.common.CommonMiddleware",
]

ROOT_URLCONF = "server.urls"

WSGI_APPLICATION = "server.wsgi.application"

# PostgreSQL is the single source of truth for all catalog + pipeline data.
# Only score files (MusicXML, plus legacy PDFs and page PNGs) live on disk
# under STORAGE_ROOT; everything else -- the score catalog and the legacy
# OMR pipeline's structured output -- is stored here.
#
# Defaults match Backend/docker-compose.yml's postgres service; override any
# of them via the environment (e.g. in .env).
DATABASES = {
    "default": {
        "ENGINE": "django.db.backends.postgresql",
        "NAME": os.environ.get("POSTGRES_DB", "music_catalog"),
        "USER": os.environ.get("POSTGRES_USER", "app"),
        "PASSWORD": os.environ.get("POSTGRES_PASSWORD", "local_dev_password"),
        "HOST": os.environ.get("POSTGRES_HOST", "localhost"),
        "PORT": os.environ.get("POSTGRES_PORT", "5432"),
    }
}

DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"
