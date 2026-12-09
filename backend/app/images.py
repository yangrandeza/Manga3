import asyncio
import hashlib
import io
import os
import time
from urllib.parse import urlparse

from PIL import Image


class ImageError(Exception):
    def __init__(self, message: str, status: int = 502):
        super().__init__(message)
        self.message = message
        self.status = status


def host_of(url: str) -> str:
    return (urlparse(url).hostname or "").lower()


def should_report(url: str) -> bool:
    """O MangaDex pede relatório só para nós que não são mangadex.org."""
    host = host_of(url)
    return bool(host) and "mangadex.org" not in host


def allowed_upstream(url: str) -> bool:
    parsed = urlparse(url)
    if parsed.scheme not in {"https", "http"}:
        return False
    host = (parsed.hostname or "").lower()
    if host == "uploads.mangadex.org":
        return True
    return host.endswith(".mangadex.network") or host.endswith(".mangadex.org")


def recompress(data: bytes, max_side: int, quality: int) -> bytes:
    """Reduz a página para caber na RAM do iPad 3 e devolve JPEG."""
    if not data:
        raise ImageError("image_empty")
    try:
        with Image.open(io.BytesIO(data)) as image:
            image.load()
            if image.mode != "RGB":
                image = image.convert("RGB")
            width, height = image.size
            long_side = max(width, height)
            resized = False
            if long_side > max_side and long_side > 0:
                scale = max_side / float(long_side)
                image = image.resize(
                    (max(1, int(width * scale)), max(1, int(height * scale))),
                    Image.Resampling.LANCZOS,
                )
                resized = True
            buffer = io.BytesIO()
            image.save(buffer, format="JPEG", quality=quality, optimize=False)
            jpeg = buffer.getvalue()
    except ImageError:
        raise
    except Exception as exc:
        if data.startswith(b"\xff\xd8\xff"):
            return data
        raise ImageError("image_process") from exc
    if not resized and data.startswith(b"\xff\xd8\xff") and len(jpeg) >= len(data):
        return data
    return jpeg


class DiskImageCache:
    def __init__(self, directory: str, max_bytes: int):
        self.directory = directory
        self.max_bytes = max_bytes
        os.makedirs(directory, exist_ok=True)
        self._lock = asyncio.Lock()

    def _path(self, key: str) -> str:
        digest = hashlib.sha256(key.encode("utf-8")).hexdigest()
        return os.path.join(self.directory, digest + ".bin")

    async def get(self, key: str) -> bytes | None:
        path = self._path(key)

        def read() -> bytes | None:
            if not os.path.isfile(path):
                return None
            with open(path, "rb") as handle:
                blob = handle.read()
            os.utime(path, None)
            return blob

        try:
            return await asyncio.to_thread(read)
        except OSError:
            return None

    async def put(self, key: str, data: bytes) -> None:
        path = self._path(key)

        def write() -> None:
            temporary = path + ".tmp"
            with open(temporary, "wb") as handle:
                handle.write(data)
            os.replace(temporary, path)
            self._evict()

        async with self._lock:
            await asyncio.to_thread(write)

    def _evict(self) -> None:
        files = []
        total = 0
        for name in os.listdir(self.directory):
            path = os.path.join(self.directory, name)
            if not os.path.isfile(path):
                continue
            stat = os.stat(path)
            files.append((stat.st_mtime, stat.st_size, path))
            total += stat.st_size
        if total <= self.max_bytes:
            return
        files.sort()
        target = int(self.max_bytes * 0.8)
        for _mtime, size, path in files:
            if total <= target:
                break
            try:
                os.remove(path)
                total -= size
            except OSError:
                continue


def cache_hit(header: str) -> bool:
    return header.upper().startswith("HIT")


def elapsed_ms(started: float) -> int:
    return max(0, int((time.monotonic() - started) * 1000))
