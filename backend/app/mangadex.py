import asyncio
import json
import logging
import time
from collections.abc import Iterable

import httpx

from .cache import TTLCache, TokenBucket
from .config import (
    API_BASE,
    ATHOME_FORCE_443,
    CONTENT_RATINGS,
    REPORT_URL,
    USER_AGENT,
)
from .images import ImageError, allowed_upstream, cache_hit, elapsed_ms, recompress, should_report
from .tags_i18n import group_label, tag_name

log = logging.getLogger("manga3")

UUID = __import__("re").compile(
    r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
)
FILENAME = __import__("re").compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,180}$")


class UpstreamError(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status
        self.message = message


def valid_uuid(value: str) -> bool:
    return bool(UUID.match(value or ""))


def valid_filename(value: str) -> bool:
    return bool(value) and ".." not in value and bool(FILENAME.match(value))


def pick_localized(mapping: dict | None, preferred: str) -> str:
    if not isinstance(mapping, dict):
        return ""
    order = [preferred, "pt-br", "pt", "en", "es", "ja-ro", "ja"]
    seen = set()
    for key in order:
        seen.add(key)
        value = mapping.get(key)
        if isinstance(value, str) and value.strip():
            return value.strip()
    for key, value in mapping.items():
        if key in seen:
            continue
        if isinstance(value, str) and value.strip():
            return value.strip()
    return ""


def pick_title(attributes: dict, preferred: str) -> str:
    title = pick_localized(attributes.get("title"), preferred)
    if title:
        return title
    for alt in attributes.get("altTitles") or []:
        if isinstance(alt, dict):
            found = pick_localized(alt, preferred)
            if found:
                return found
    return ""


def _cover_filename(relationships: Iterable[dict], preferred: str) -> str | None:
    covers = []
    for rel in relationships or []:
        if not isinstance(rel, dict) or rel.get("type") != "cover_art":
            continue
        attrs = rel.get("attributes") or {}
        name = attrs.get("fileName")
        if isinstance(name, str) and valid_filename(name):
            covers.append((attrs.get("locale") or "", attrs.get("volume"), name))
    if not covers:
        return None
    for locale, volume, name in covers:
        if locale == preferred and not volume:
            return name
    for locale, volume, name in covers:
        if locale == preferred:
            return name
    for _locale, volume, name in covers:
        if not volume:
            return name
    return covers[0][2]


def _people(relationships: Iterable[dict]) -> list[str]:
    names: list[str] = []
    seen = set()
    for kind in ("author", "artist"):
        for rel in relationships or []:
            if not isinstance(rel, dict) or rel.get("type") != kind:
                continue
            name = (rel.get("attributes") or {}).get("name")
            if isinstance(name, str) and name.strip() and name not in seen:
                seen.add(name)
                names.append(name.strip())
    return names


def _tags(attributes: dict, lang: str) -> list[dict]:
    items = []
    for tag in attributes.get("tags") or []:
        if not isinstance(tag, dict):
            continue
        attrs = tag.get("attributes") or {}
        english = (attrs.get("name") or {}).get("en") or ""
        if not isinstance(english, str):
            english = ""
        name = tag_name(english, lang) if english else pick_localized(attrs.get("name"), lang)
        if not name:
            continue
        items.append(
            {
                "id": tag.get("id"),
                "name": name,
                "group": attrs.get("group") or "",
            }
        )
    return items


def simplify_card(item: dict, lang: str) -> dict:
    attributes = item.get("attributes") or {}
    manga_id = item.get("id")
    filename = _cover_filename(item.get("relationships") or [], lang)
    cover = f"/v1/cover/{manga_id}/{filename}?size=256" if filename else None
    return {
        "id": manga_id,
        "title": pick_title(attributes, lang),
        "cover": cover,
    }


def simplify_manga(item: dict, lang: str) -> dict:
    attributes = item.get("attributes") or {}
    card = simplify_card(item, lang)
    synopsis = pick_localized(attributes.get("description"), lang)
    if len(synopsis) > 3500:
        synopsis = synopsis[:3499].rstrip() + "…"
    year = attributes.get("year")
    if not isinstance(year, int):
        year = None
    card.update(
        {
            "synopsis": synopsis,
            "status": attributes.get("status") or "",
            "year": year,
            "contentRating": attributes.get("contentRating") or "",
            "originalLanguage": attributes.get("originalLanguage") or "",
            "authors": _people(item.get("relationships") or []),
            "tags": _tags(attributes, lang),
        }
    )
    return card


def simplify_chapter(item: dict) -> dict:
    attributes = item.get("attributes") or {}
    group = ""
    for rel in item.get("relationships") or []:
        if isinstance(rel, dict) and rel.get("type") == "scanlation_group":
            name = (rel.get("attributes") or {}).get("name")
            if isinstance(name, str) and name.strip():
                group = name.strip()
                break
    pages = attributes.get("pages") or 0
    if not isinstance(pages, int):
        pages = 0
    external = attributes.get("externalUrl")
    volume = attributes.get("volume")
    chapter = attributes.get("chapter")
    title = attributes.get("title")
    return {
        "id": item.get("id"),
        "volume": volume if isinstance(volume, str) and volume else None,
        "chapter": chapter if isinstance(chapter, str) and chapter else None,
        "title": title if isinstance(title, str) else "",
        "language": attributes.get("translatedLanguage") or "",
        "pages": pages,
        "readable": pages > 0 and not external,
        "group": group,
    }


def _chapter_number(value) -> float:
    try:
        return float(value)
    except (TypeError, ValueError):
        return -1.0


def _sort_chapters(chapters: list, order: str, languages: list | None = None) -> list:
    ranks = {code: index for index, code in enumerate(languages or ["pt-br", "en", "es"])}

    def key(chapter: dict):
        direction = -1 if order == "desc" else 1
        return (
            direction * _chapter_number(chapter.get("volume")),
            direction * _chapter_number(chapter.get("chapter")),
            ranks.get(chapter.get("language") or "", 99),
        )

    return sorted(chapters, key=key)


def thumbnail_name(filename: str, size: int) -> str:
    if filename.endswith(f".{size}.jpg"):
        return filename
    return f"{filename}.{size}.jpg"


class MangaClient:
    def __init__(self, image_cache, max_side: int, jpeg_quality: int):
        self.cache = TTLCache(max_items=300)
        self.api_bucket = TokenBucket(rate=4.0, capacity=4.0)
        self.athome_bucket = TokenBucket(rate=30.0 / 60.0, capacity=8.0)
        self.http: httpx.AsyncClient | None = None
        self.image_cache = image_cache
        self.max_side = max_side
        self.jpeg_quality = jpeg_quality
        self.image_slots = asyncio.Semaphore(3)
        self.report_queue: asyncio.Queue = asyncio.Queue(maxsize=100)
        self.report_task: asyncio.Task | None = None

    async def start(self) -> None:
        self.http = httpx.AsyncClient(
            timeout=httpx.Timeout(40.0, connect=10.0),
            headers={"User-Agent": USER_AGENT},
            follow_redirects=True,
            limits=httpx.Limits(max_connections=8, max_keepalive_connections=4),
        )
        self.report_task = asyncio.create_task(self._report_loop())

    async def close(self) -> None:
        if self.report_task:
            self.report_task.cancel()
            try:
                await self.report_task
            except asyncio.CancelledError:
                pass
        if self.http:
            await self.http.aclose()

    async def _report_loop(self) -> None:
        while True:
            payload = await self.report_queue.get()
            try:
                body = json.dumps(payload).encode("utf-8")
                await self.http.post(
                    REPORT_URL,
                    content=body,
                    headers={"Content-Type": "application/json"},
                )
            except Exception:
                log.debug("relato MangaDex@Home falhou", exc_info=True)
            await asyncio.sleep(7)

    def _enqueue_report(self, url: str, success: bool, cached: bool, size: int, duration: int) -> None:
        if not should_report(url):
            return
        payload = {
            "url": url,
            "success": bool(success),
            "cached": bool(cached),
            "bytes": int(size),
            "duration": int(duration),
        }
        try:
            self.report_queue.put_nowait(payload)
        except asyncio.QueueFull:
            return

    async def _get_json(self, path: str, params: list[tuple[str, str]]) -> dict:
        await self.api_bucket.acquire()
        if path.startswith("/at-home/"):
            await self.athome_bucket.acquire()
        try:
            response = await self.http.get(
                API_BASE + path,
                params=params,
                headers={"Accept": "application/json"},
            )
        except httpx.HTTPError as exc:
            raise UpstreamError(502, "mangadex_contact") from exc
        if response.status_code == 429:
            raise UpstreamError(429, "mangadex_limited")
        if response.status_code == 404:
            raise UpstreamError(404, "mangadex_missing")
        if response.status_code >= 400:
            raise UpstreamError(response.status_code, f"mangadex_status:{response.status_code}")
        try:
            payload = response.json()
        except json.JSONDecodeError as exc:
            raise UpstreamError(502, "mangadex_bad") from exc
        if isinstance(payload, dict) and payload.get("result") == "error":
            errors = payload.get("errors") or []
            detail = ""
            if errors and isinstance(errors[0], dict):
                detail = errors[0].get("detail") or errors[0].get("title") or ""
            raise UpstreamError(502, detail or "mangadex_error")
        if not isinstance(payload, dict):
            raise UpstreamError(502, "mangadex_bad")
        return payload

    def _ratings(self) -> list[tuple[str, str]]:
        return [("contentRating[]", rating) for rating in CONTENT_RATINGS]

    async def tags(self, lang: str) -> dict:
        key = f"tags:{lang}"
        cached = await self.cache.get(key)
        if cached:
            return cached
        payload = await self._get_json("/manga/tag", [])
        items = []
        for tag in payload.get("data") or []:
            if not isinstance(tag, dict):
                continue
            attrs = tag.get("attributes") or {}
            english = (attrs.get("name") or {}).get("en") or ""
            if not isinstance(english, str) or not english:
                continue
            group = attrs.get("group") or ""
            items.append(
                {
                    "id": tag.get("id"),
                    "name": tag_name(english, lang),
                    "group": group,
                    "groupLabel": group_label(group, lang),
                }
            )
        order = {"genre": 0, "theme": 1, "format": 2, "content": 3}
        items.sort(key=lambda item: (order.get(item["group"], 9), item["name"].casefold()))
        result = {"tags": items}
        await self.cache.set(key, result, 12 * 60 * 60)
        return result

    def _rating_params(self, ratings: list[str] | None) -> list[tuple[str, str]]:
        chosen = ratings or list(CONTENT_RATINGS)
        return [("contentRating[]", rating) for rating in chosen]

    async def search(
        self,
        title: str,
        lang: str,
        tags: list[str],
        limit: int,
        offset: int,
        langs: list[str] | None = None,
        excluded: list[str] | None = None,
        statuses: list[str] | None = None,
        demographics: list[str] | None = None,
        ratings: list[str] | None = None,
        order_by: str | None = None,
    ) -> dict:
        languages = langs or [lang]
        key = "search:" + json.dumps(
            {
                "t": title,
                "l": languages,
                "tags": tags,
                "excluded": excluded or [],
                "statuses": statuses or [],
                "demographics": demographics or [],
                "ratings": ratings or [],
                "order": order_by or "",
                "limit": limit,
                "offset": offset,
            },
            sort_keys=True,
            ensure_ascii=False,
        )
        cached = await self.cache.get(key)
        if cached:
            return cached
        params = [
            ("limit", str(limit)),
            ("offset", str(offset)),
            ("includes[]", "cover_art"),
            *self._rating_params(ratings),
        ]
        if title:
            params.append(("title", title))
        for language in languages:
            params.append(("availableTranslatedLanguage[]", language))
        sort = order_by or ("relevance" if title else "popular")
        if sort == "latest":
            params.append(("order[latestUploadedChapter]", "desc"))
        elif sort == "rating":
            params.append(("order[rating]", "desc"))
        elif sort == "title":
            params.append(("order[title]", "asc"))
        elif sort == "relevance" and title:
            params.append(("order[relevance]", "desc"))
        else:
            params.append(("order[followedCount]", "desc"))
        for tag in tags:
            params.append(("includedTags[]", tag))
        if tags:
            params.append(("includedTagsMode", "AND"))
        for tag in excluded or []:
            params.append(("excludedTags[]", tag))
        for status in statuses or []:
            params.append(("status[]", status))
        for demographic in demographics or []:
            params.append(("publicationDemographic[]", demographic))
        payload = await self._get_json("/manga", params)
        items = [
            simplify_card(item, lang)
            for item in payload.get("data") or []
            if isinstance(item, dict)
        ]
        result = {
            "total": int(payload.get("total") or 0),
            "limit": limit,
            "offset": offset,
            "items": items,
        }
        await self.cache.set(key, result, 120)
        return result

    async def manga(self, manga_id: str, lang: str) -> dict:
        key = f"manga:{manga_id}:{lang}"
        cached = await self.cache.get(key)
        if cached:
            return cached
        params = [
            ("includes[]", "cover_art"),
            ("includes[]", "author"),
            ("includes[]", "artist"),
        ]
        payload = await self._get_json(f"/manga/{manga_id}", params)
        item = payload.get("data")
        if not isinstance(item, dict):
            raise UpstreamError(502, "mangadex_bad")
        result = simplify_manga(item, lang)
        await self.cache.set(key, result, 600)
        return result

    async def chapters(
        self,
        manga_id: str,
        lang: str,
        limit: int,
        offset: int,
        order: str,
        langs: list[str] | None = None,
        ratings: list[str] | None = None,
    ) -> dict:
        languages = langs or [lang]
        key = "chapters:" + json.dumps(
            {"id": manga_id, "l": languages, "order": order, "limit": limit, "offset": offset, "r": ratings or []},
            sort_keys=True,
        )
        cached = await self.cache.get(key)
        if cached:
            return cached
        params = [
            ("limit", str(limit)),
            ("offset", str(offset)),
            ("order[volume]", order),
            ("order[chapter]", order),
            ("includes[]", "scanlation_group"),
            ("includeFuturePublishAt", "0"),
            ("includeExternalUrl", "0"),
            *self._rating_params(ratings),
        ]
        for language in languages:
            params.append(("translatedLanguage[]", language))
        payload = await self._get_json(f"/manga/{manga_id}/feed", params)
        chapters = [
            simplify_chapter(item)
            for item in payload.get("data") or []
            if isinstance(item, dict)
        ]
        chapters = _sort_chapters(chapters, order, languages)
        result = {
            "total": int(payload.get("total") or 0),
            "limit": limit,
            "offset": offset,
            "order": order,
            "chapters": chapters,
        }
        await self.cache.set(key, result, 180)
        return result

    async def latest(self, manga_id: str, langs: list[str], ratings: list[str] | None = None) -> dict | None:
        page = await self.chapters(manga_id, langs[0], 1, 0, "desc", langs, ratings)
        chapters = page.get("chapters") or []
        if not chapters:
            return {"mangaId": manga_id, "chapterId": None}
        chapter = chapters[0]
        return {
            "mangaId": manga_id,
            "chapterId": chapter.get("id"),
            "chapter": chapter.get("chapter"),
            "title": chapter.get("title") or "",
            "language": chapter.get("language") or "",
            "publishedAt": chapter.get("publishedAt"),
        }

    async def athome(self, chapter_id: str, *, refresh: bool = False) -> dict:
        key = f"athome:{chapter_id}"
        if not refresh:
            cached = await self.cache.get(key)
            if cached:
                return cached
        params = [("forcePort443", "true" if ATHOME_FORCE_443 else "false")]
        payload = await self._get_json(f"/at-home/server/{chapter_id}", params)
        chapter = payload.get("chapter") or {}
        base = payload.get("baseUrl") or ""
        saver = chapter.get("dataSaver") or []
        original = chapter.get("data") or []
        if not isinstance(base, str) or not base or not isinstance(saver, list):
            raise UpstreamError(502, "page_server")
        result = {
            "baseUrl": base.rstrip("/"),
            "hash": chapter.get("hash") or "",
            "dataSaver": [name for name in saver if isinstance(name, str) and valid_filename(name)],
            "data": [name for name in original if isinstance(name, str) and valid_filename(name)],
        }
        if not result["hash"] or not allowed_upstream(result["baseUrl"] + "/"):
            raise UpstreamError(502, "page_server_bad")
        await self.cache.set(key, result, 14 * 60)
        return result

    async def invalidate_athome(self, chapter_id: str) -> None:
        await self.cache.delete(f"athome:{chapter_id}")

    def page_files(self, meta: dict, quality: str) -> list:
        if quality == "data" and meta.get("data"):
            return meta["data"]
        return meta.get("dataSaver") or []

    def page_list(self, chapter_id: str, meta: dict, quality: str = "saver") -> dict:
        chosen = "data" if quality == "data" else "saver"
        pages = [
            {"index": index, "url": f"/v1/page/{chapter_id}/{index}?quality={chosen}"}
            for index, _name in enumerate(self.page_files(meta, chosen))
        ]
        return {"id": chapter_id, "count": len(pages), "quality": chosen, "pages": pages}

    def page_url(self, meta: dict, index: int, quality: str = "saver") -> str:
        files = self.page_files(meta, quality)
        folder = "data" if quality == "data" and meta.get("data") else "data-saver"
        return f"{meta['baseUrl']}/{folder}/{meta['hash']}/{files[index]}"

    async def fetch_image(self, url: str, *, recompress_image: bool, max_side: int | None = None) -> bytes:
        if not allowed_upstream(url):
            raise ImageError("image_refused", 400)
        cached = await self.image_cache.get(url)
        if cached:
            return cached
        async with self.image_slots:
            cached = await self.image_cache.get(url)
            if cached:
                return cached
            data = await self._download_image(url)
        side = max_side if max_side else self.max_side
        if recompress_image:
            data = await asyncio.to_thread(recompress, data, side, self.jpeg_quality)
        elif not data.startswith(b"\xff\xd8\xff"):
            data = await asyncio.to_thread(recompress, data, self.max_side, self.jpeg_quality)
        await self.image_cache.put(url, data)
        return data

    async def _download_image(self, url: str) -> bytes:
        started = time.monotonic()
        try:
            response = await self.http.get(
                url,
                headers={"Accept": "image/jpeg,image/png,image/*;q=0.8"},
            )
        except httpx.HTTPError:
            self._enqueue_report(url, False, False, 0, elapsed_ms(started))
            raise ImageError("image_download")
        header = response.headers.get("x-cache", "")
        body = response.content or b""
        ok = response.status_code == 200 and (
            body.startswith(b"\xff\xd8\xff") or body.startswith(b"\x89PNG") or body.startswith(b"GIF8")
        )
        self._enqueue_report(url, ok, cache_hit(header), len(body) if ok else 0, elapsed_ms(started))
        if not ok:
            raise ImageError("image_download", 502 if response.status_code != 404 else 404)
        if len(body) > 12 * 1024 * 1024:
            raise ImageError("image_large", 502)
        return body
