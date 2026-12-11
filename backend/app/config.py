import os


def _flag(name: str, default: str = "0") -> bool:
    return os.environ.get(name, default).strip().lower() in {"1", "true", "yes", "on"}


PORT = int(os.environ.get("PORT", "8095"))
APP_PASSWORD = os.environ.get("APP_PASSWORD", "").strip()
PROXY_TOKEN = os.environ.get("PROXY_TOKEN", "").strip()
# PROXY_TOKEN is only a fallback name for the same secret. An empty secret is refused.
PASSWORD = APP_PASSWORD or PROXY_TOKEN
USER_AGENT = os.environ.get(
    "MANGADEX_USER_AGENT",
    "Manga3/2.5.0 (unofficial iOS 9 reader proxy; +https://github.com/yangrandeza/Manga3)",
).strip()


def assert_password_configured() -> None:
    """Stop the process unless a real password is set. An open proxy is not allowed."""
    secret = (os.environ.get("APP_PASSWORD") or os.environ.get("PROXY_TOKEN") or "").strip()
    if len(secret) < 8:
        raise SystemExit(
            "APP_PASSWORD is required and must be at least 8 characters. "
            "Manga3 will not start an open proxy. "
            "Set APP_PASSWORD in .env (see .env.example) and start again."
        )
DATA_DIR = os.environ.get("DATA_DIR", "/tmp/mangadex3-data")
if not USER_AGENT:
    raise RuntimeError("MANGADEX_USER_AGENT must not be empty")

API_BASE = "https://api.mangadex.org"
REPORT_URL = "https://api.mangadex.network/report"
COVER_BASE = "https://uploads.mangadex.org/covers"

CACHE_DIR = os.environ.get("CACHE_DIR", "/tmp/mangadex3-cache")
IMAGE_CACHE_MAX_BYTES = max(8, int(os.environ.get("IMAGE_CACHE_MAX_MB", "150"))) * 1024 * 1024
IMAGE_MAX_SIDE = max(512, int(os.environ.get("IMAGE_MAX_SIDE", "1536")))
JPEG_QUALITY = min(90, max(40, int(os.environ.get("JPEG_QUALITY", "72"))))
ATHOME_FORCE_443 = _flag("ATHOME_FORCE_443", "1")

ALLOWED_LANGS = {
    "pt-br", "en", "es", "es-la", "pt", "ja", "ko", "zh", "zh-hk", "zh-ro",
    "fr", "de", "it", "ru", "pl", "id", "th", "vi", "tr", "ar",
    "uk", "he", "hi", "hu", "ro", "cs", "da", "fi", "nl", "sv",
    "no", "bg", "ca", "el", "fa", "ms", "ja-ro", "tl", "mn", "lt",
    "my", "ne", "bn", "la", "eo", "af", "sq", "ta", "te", "fil",
}
_ratings = os.environ.get("CONTENT_RATINGS", "safe,suggestive,erotica")
CONTENT_RATINGS = tuple(
    part.strip()
    for part in _ratings.split(",")
    if part.strip() in {"safe", "suggestive", "erotica", "pornographic"}
) or ("safe", "suggestive")
