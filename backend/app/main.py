import base64
import hashlib
import hmac
import logging
import os
from contextlib import asynccontextmanager

from fastapi import Body, Depends, FastAPI, Header, HTTPException, Query, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse, Response

from .config import assert_password_configured
from .config import (
    ALLOWED_LANGS,
    CACHE_DIR,
    CONTENT_RATINGS,
    COVER_BASE,
    DATA_DIR,
    IMAGE_CACHE_MAX_BYTES,
    IMAGE_MAX_SIDE,
    JPEG_QUALITY,
    PASSWORD,
    PORT,
    USER_AGENT,
)
from .policy import resolve_content_filter
from .syncstore import SyncError, SyncStore
from .images import DiskImageCache, ImageError
from .mangadex import (
    MangaClient,
    UpstreamError,
    thumbnail_name,
    valid_filename,
    valid_uuid,
)

log = logging.getLogger("manga3")
RESULT_WINDOW = 10000


def clamp_page(limit: int, offset: int, cap: int) -> tuple[int, int] | None:
    """Keep offset+limit inside MangaDex's 10000 result window. None means the window is exhausted."""
    offset = max(0, offset)
    limit = max(1, min(cap, limit))
    if offset >= RESULT_WINDOW:
        return None
    if offset + limit > RESULT_WINDOW:
        limit = RESULT_WINDOW - offset
    return limit, offset


def password_ok(presented: str | None) -> bool:
    if not PASSWORD:
        return True
    if not presented:
        return False
    try:
        return hmac.compare_digest(presented, PASSWORD)
    except Exception:
        return False


def _basic_password(value: str) -> str | None:
    try:
        decoded = base64.b64decode(value.strip(), validate=True).decode("utf-8")
    except Exception:
        return None
    _user, sep, password = decoded.partition(":")
    if not sep:
        return None
    return password


def presented_password(
    authorization: str | None,
    app_password: str | None,
    proxy_token: str | None,
) -> str | None:
    if app_password and app_password.strip():
        return app_password.strip()
    if proxy_token and proxy_token.strip():
        return proxy_token.strip()
    if not authorization:
        return None
    scheme, _, value = authorization.strip().partition(" ")
    if not value.strip():
        return None
    if scheme.lower() == "basic":
        return _basic_password(value)
    if scheme.lower() == "bearer":
        return value.strip()
    return None


def require_password(
    authorization: str | None = Header(default=None),
    x_app_password: str | None = Header(default=None),
    x_proxy_token: str | None = Header(default=None),
) -> None:
    if password_ok(presented_password(authorization, x_app_password, x_proxy_token)):
        return
    raise HTTPException(status_code=401, detail="invalid_password")


def normalize_lang(lang: str | None) -> str:
    value = (lang or "pt-br").strip().lower().replace("_", "-")
    if value == "pt":
        value = "pt-br"
    if value not in ALLOWED_LANGS:
        raise HTTPException(status_code=400, detail="invalid_language")
    return value


def parse_langs(raw: str | None, fallback: str) -> list[str]:
    values: list[str] = []
    source = raw if raw else fallback
    for part in source.split(","):
        try:
            language = normalize_lang(part)
        except HTTPException:
            continue
        if language not in values:
            values.append(language)
    return values or [fallback]


def parse_ratings(raw: str | None) -> list[str] | None:
    if not raw:
        return None
    allowed = {"safe", "suggestive", "erotica", "pornographic"}
    values = []
    for part in raw.split(","):
        item = part.strip().lower()
        if item in allowed and item not in values:
            values.append(item)
    return values or None


def parse_choice(raw: str | None, allowed: set[str]) -> list[str]:
    if not raw:
        return []
    values = []
    for part in raw.split(","):
        item = part.strip()
        if item in allowed and item not in values:
            values.append(item)
    return values


def parse_tags(raw: str) -> list[str]:
    tags: list[str] = []
    for part in (raw or "").split(","):
        item = part.strip()
        if not item:
            continue
        if not valid_uuid(item):
            raise HTTPException(status_code=400, detail="invalid_tag")
        if item not in tags:
            tags.append(item)
    if len(tags) > 20:
        raise HTTPException(status_code=400, detail="too_many_tags")
    return tags


def client_of(request: Request) -> MangaClient:
    return request.app.state.client


def enforced_filter(request: Request, profile: str, ratings: str | None, excluded: str) -> tuple[list[str], list[str]]:
    stored = request.app.state.sync.content_policy(profile) if profile else None
    return resolve_content_filter(
        (stored or {}).get("ratings"),
        (stored or {}).get("excluded"),
        parse_ratings(ratings),
        parse_tags(excluded or ""),
        CONTENT_RATINGS,
    )


def error_body(status: int, message: str, headers: dict | None = None) -> JSONResponse:
    return JSONResponse({"error": message}, status_code=status, headers=headers)


def image_response(data: bytes, request: Request, max_age: int) -> Response:
    etag = '"' + hashlib.sha256(data).hexdigest()[:20] + '"'
    headers = {
        "Cache-Control": f"private, max-age={max_age}",
        "ETag": etag,
        "X-Content-Type-Options": "nosniff",
    }
    if request.headers.get("if-none-match") == etag:
        return Response(status_code=304, headers=headers)
    return Response(content=data, media_type="image/jpeg", headers=headers)


@asynccontextmanager
async def lifespan(app: FastAPI):
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    assert_password_configured()
    cache = DiskImageCache(CACHE_DIR, IMAGE_CACHE_MAX_BYTES)
    client = MangaClient(cache, IMAGE_MAX_SIDE, JPEG_QUALITY)
    sync = SyncStore(os.path.join(DATA_DIR, "sync.sqlite"))
    await client.start()
    app.state.client = client
    app.state.sync = sync
    log.info("manga3 proxy listening on port %s", PORT)
    try:
        yield
    finally:
        await client.close()
        sync.close()


app = FastAPI(title="Manga3 Proxy", lifespan=lifespan, docs_url=None, redoc_url=None)


@app.exception_handler(UpstreamError)
async def upstream_error(_request: Request, exc: UpstreamError):
    status = 502
    headers = None
    if exc.status == 404:
        status = 404
    elif exc.status == 429:
        status = 503
        headers = {"Retry-After": "5"}
    elif exc.status == 400:
        status = 400
    return error_body(status, exc.message, headers)


@app.exception_handler(ImageError)
async def image_error(_request: Request, exc: ImageError):
    status = exc.status if exc.status in {400, 404} else 502
    return error_body(status, exc.message)


@app.exception_handler(HTTPException)
async def http_error(_request: Request, exc: HTTPException):
    detail = exc.detail if isinstance(exc.detail, str) else "error"
    return error_body(exc.status_code, detail)


@app.exception_handler(RequestValidationError)
async def invalid(_request: Request, _exc: RequestValidationError):
    return error_body(400, "invalid_parameters")


@app.get("/health")
async def health():
    return {"ok": True, "service": "manga3-proxy"}


@app.get("/")
async def root():
    return {
        "service": "manga3-proxy",
        "health": "/health",
        "version": "2.5.0",
        "auth": bool(PASSWORD),
        "userAgentSet": bool(USER_AGENT),
    }


@app.get("/v1/tags", dependencies=[Depends(require_password)])
async def tags(request: Request, lang: str | None = None):
    language = normalize_lang(lang)
    return await client_of(request).tags(language)


@app.get("/v1/manga", dependencies=[Depends(require_password)])
async def search_manga(
    request: Request,
    title: str = "",
    lang: str | None = None,
    langs: str | None = None,
    tags: str = "",
    excluded: str = "",
    status: str = "",
    demographic: str = "",
    ratings: str | None = None,
    order: str = "",
    profile: str = "",
    limit: int = 24,
    offset: int = 0,
):
    language = normalize_lang(lang)
    window = clamp_page(limit, offset, 40)
    title = title.strip()[:200]
    if order not in {"", "popular", "latest", "rating", "title", "relevance"}:
        raise HTTPException(status_code=400, detail="invalid_sort")
    if window is None:
        return {"total": 0, "limit": 0, "offset": offset, "items": []}
    limit, offset = window
    chosen, blocked = enforced_filter(request, profile, ratings, excluded)
    return await client_of(request).search(
        title,
        language,
        parse_tags(tags),
        limit,
        offset,
        parse_langs(langs, language),
        blocked,
        parse_choice(status, {"ongoing", "completed", "hiatus", "cancelled"}),
        parse_choice(demographic, {"shounen", "shoujo", "josei", "seinen", "none"}),
        chosen,
        order or None,
    )


@app.get("/v1/manga/{manga_id}", dependencies=[Depends(require_password)])
async def manga_detail(manga_id: str, request: Request, lang: str | None = None):
    if not valid_uuid(manga_id):
        raise HTTPException(status_code=400, detail="invalid_manga")
    return await client_of(request).manga(manga_id, normalize_lang(lang))


@app.get("/v1/manga/{manga_id}/chapters", dependencies=[Depends(require_password)])
async def manga_chapters(
    manga_id: str,
    request: Request,
    lang: str | None = None,
    langs: str | None = None,
    ratings: str | None = None,
    profile: str = "",
    limit: int = 40,
    offset: int = 0,
    order: str = "asc",
):
    if not valid_uuid(manga_id):
        raise HTTPException(status_code=400, detail="invalid_manga")
    language = normalize_lang(lang)
    if order not in {"asc", "desc"}:
        raise HTTPException(status_code=400, detail="invalid_order")
    window = clamp_page(limit, offset, 100)
    if window is None:
        return {"total": 0, "limit": 0, "offset": offset, "order": order, "chapters": []}
    limit, offset = window
    chosen, _blocked = enforced_filter(request, profile, ratings, "")
    return await client_of(request).chapters(
        manga_id,
        language,
        limit,
        offset,
        order,
        parse_langs(langs, language),
        chosen,
    )


@app.get("/v1/updates", dependencies=[Depends(require_password)])
async def manga_updates(request: Request, ids: str = "", langs: str | None = None, lang: str | None = None, ratings: str | None = None, profile: str = ""):
    language = normalize_lang(lang)
    languages = parse_langs(langs, language)
    chosen, _blocked = enforced_filter(request, profile, ratings, "")
    manga_ids = []
    for part in ids.split(","):
        item = part.strip()
        if not item:
            continue
        if not valid_uuid(item):
            raise HTTPException(status_code=400, detail="invalid_manga")
        if item not in manga_ids:
            manga_ids.append(item)
    if len(manga_ids) > 30:
        raise HTTPException(status_code=400, detail="too_many_titles")
    client = client_of(request)
    items = []
    for manga_id in manga_ids:
        items.append(await client.latest(manga_id, languages, chosen))
    return {"items": items}


@app.get("/v1/chapter/{chapter_id}/pages", dependencies=[Depends(require_password)])
async def chapter_pages(chapter_id: str, request: Request, quality: str = "saver"):
    if not valid_uuid(chapter_id):
        raise HTTPException(status_code=400, detail="invalid_chapter")
    if quality not in {"saver", "data"}:
        quality = "saver"
    client = client_of(request)
    meta = await client.athome(chapter_id)
    if quality == "data" and not meta.get("data"):
        await client.invalidate_athome(chapter_id)
        meta = await client.athome(chapter_id, refresh=True)
    return client.page_list(chapter_id, meta, quality)


@app.get("/v1/cover/{manga_id}/{filename}", dependencies=[Depends(require_password)])
async def cover(
    manga_id: str,
    filename: str,
    request: Request,
    size: int = Query(default=256),
):
    if not valid_uuid(manga_id) or not valid_filename(filename):
        raise HTTPException(status_code=400, detail="invalid_cover")
    if size not in {256, 512}:
        size = 256
    name = thumbnail_name(filename, size)
    url = f"{COVER_BASE}/{manga_id}/{name}"
    data = await client_of(request).fetch_image(url, recompress_image=False)
    return image_response(data, request, max_age=86400)


@app.get("/v1/page/{chapter_id}/{index}", dependencies=[Depends(require_password)])
async def page(chapter_id: str, index: int, request: Request, quality: str = "saver"):
    if not valid_uuid(chapter_id) or index < 0 or index > 2000:
        raise HTTPException(status_code=400, detail="invalid_page")
    if quality not in {"saver", "data"}:
        quality = "saver"
    data = await _load_page(client_of(request), chapter_id, index, quality)
    return image_response(data, request, max_age=604800)


async def _load_page(client: MangaClient, chapter_id: str, index: int, quality: str) -> bytes:
    meta = await client.athome(chapter_id)
    files = client.page_files(meta, quality)
    if index >= len(files):
        raise HTTPException(status_code=404, detail="page_not_found")
    side = 2048 if quality == "data" else None
    url = client.page_url(meta, index, quality)
    try:
        return await client.fetch_image(url, recompress_image=True, max_side=side)
    except ImageError:
        await client.invalidate_athome(chapter_id)
        meta = await client.athome(chapter_id, refresh=True)
        files = client.page_files(meta, quality)
        if index >= len(files):
            raise HTTPException(status_code=404, detail="page_not_found")
        return await client.fetch_image(client.page_url(meta, index, quality), recompress_image=True, max_side=side)


def _sync(request: Request) -> SyncStore:
    return request.app.state.sync


def _sync_call(func):
    try:
        return func()
    except SyncError as exc:
        raise HTTPException(status_code=400, detail=exc.message) from exc


@app.get("/v1/profiles", dependencies=[Depends(require_password)])
async def list_profiles(request: Request):
    return _sync(request).list_profiles()


@app.put("/v1/profiles", dependencies=[Depends(require_password)])
async def put_profiles(request: Request, body: dict = Body(...)):
    profiles = body.get("profiles") if isinstance(body, dict) else None
    return _sync_call(lambda: _sync(request).merge_profiles(profiles))


@app.delete("/v1/profiles/{profile_id}", dependencies=[Depends(require_password)])
async def delete_profile(profile_id: str, request: Request):
    found = _sync_call(lambda: _sync(request).delete_profile(profile_id))
    if not found:
        raise HTTPException(status_code=404, detail="profile_not_found")
    return {"ok": True, "id": profile_id}


@app.get("/v1/profiles/{profile_id}/state", dependencies=[Depends(require_password)])
async def get_profile_state(profile_id: str, request: Request):
    return _sync_call(lambda: _sync(request).get_state(profile_id))


@app.put("/v1/profiles/{profile_id}/state", dependencies=[Depends(require_password)])
async def put_profile_state(profile_id: str, request: Request, body: dict = Body(...)):
    return _sync_call(lambda: _sync(request).merge_state(profile_id, body))
