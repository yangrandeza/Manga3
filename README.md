<p align="center">
  <img src="assets/icon.png" alt="Manga3" width="120" height="120" />
</p>

<h1 align="center">Manga3</h1>

<p align="center">
  A manga reader for a jailbroken iPad 3, and the small server that talks to MangaDex for it.
</p>

<p align="center">
  <a href="https://github.com/yangrandeza/Manga3/releases/tag/v2.5.0"><img src="https://img.shields.io/badge/version-2.5.0-111111?style=flat-square" alt="Version 2.5.0" /></a>
  <a href="https://github.com/yangrandeza/Manga3"><img src="https://img.shields.io/badge/platform-iOS%209.0%2B%20(armv7)-111111?style=flat-square" alt="Platform iOS 9.0+ (armv7)" /></a>
  <a href="https://github.com/yangrandeza/Manga3/pkgs/container/manga3-server"><img src="https://img.shields.io/badge/server-Docker%20%2F%20GHCR-111111?style=flat-square" alt="Server Docker / GHCR" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-111111?style=flat-square" alt="License MIT" /></a>
</p>

<p align="center">
  <a href="README.pt-BR.md">Português</a>
  ·
  <a href="https://github.com/yangrandeza/Manga3">Source</a>
  ·
  <a href="https://github.com/yangrandeza/Manga3/releases">Releases</a>
</p>

## Overview

Manga3 is an unofficial reader for a jailbroken **iPad 3** on iOS 9.3.5 (32-bit `armv7`, 1 GB of RAM) and the proxy that makes MangaDex reachable from that device. iOS 9 cannot complete a modern TLS handshake with MangaDex. The iPad speaks plain HTTP to a server you run. That server speaks HTTPS to MangaDex and returns small JSON and JPEG.

The package id is `com.yangrandeza.manga3`. Version 2.3.0 and later move an existing MangaDex3 library, progress, and offline downloads into this app on first launch. Profiles, shelves, and chapter files from 2.4.0 keep working.

The interface is English and Brazilian Portuguese. More → App language is Automatic, Portuguese (Brazil), or English. Chapter languages stay on the profile.

## Key features

- **Netflix-style profiles.** Each profile has its own library, progress, downloads, color, and optional 4-digit PIN. The first one is Profile 1. A profile can stay only on this iPad, or sync later.
- **RTL, LTR, and vertical reading.** Zoom from 1× to 3×, including both pages of a landscape spread. Page slider, brightness, night mode, and bars that hide after a few seconds.
- **Offline chapter downloads.** On Wi-Fi the app can fetch the next unread chapters of manga you are reading. A chapter file is deleted only when no profile still needs it.
- **Real pagination and a low-RAM cover cache.** Search, Discover (Popular), and Updated (the Browse tab) use Previous / Page X of Y / Next, localized in English and Portuguese, 24 manga per page. Changing pages replaces the list, scrolls to the top, and drops the previous page's decoded covers. Thumbnails are downsampled on a background queue to at most 320 pixels on the long side. The cover cache is capped at about 14 MB and 60 images, using the decoded RGBA cost `width * height * 4`. This is what keeps a 1 GB iPad from turning the UI white after a long scroll.
- **English and Portuguese UI.** Separate from the chapter languages on the profile.
- **Per-profile content filters and language priority.** Safe, suggestive, erotica, and pornographic, plus excluded tags. The server enforces the saved list. Search can only narrow it. Chapter languages are ordered per profile, Brazilian Portuguese first unless you change that.

Also in the app: a library grid with shelves and unread badges, history grouped by manga, a New tab, filters for order, status, demographic, and tags, and Saver or High page quality.

## Quick start

The server image is [`ghcr.io/yangrandeza/manga3-server`](https://github.com/yangrandeza/Manga3/pkgs/container/manga3-server), tag `2.5.0` (and `latest` once that tag has been published).

1. Copy the example environment file and set a password of at least 8 characters.

   ```bash
   cp .env.example .env
   ```

2. Start the server.

   ```bash
   docker compose up -d
   ```

   Compose pulls `ghcr.io/yangrandeza/manga3-server:2.5.0` and listens on port 8095.

3. Open `http://YOUR-SERVER:8095/health`. It should return `{"ok": true, ...}`. On the iPad, set the server to `http://YOUR-SERVER:8095` and the same password.

The server exits if `APP_PASSWORD` is missing or shorter than 8 characters. If tag `2.5.0` is not on GHCR yet, build it from this repository with the steps under [Building from source](#building-from-source).

| Variable | Default | Purpose |
| --- | --- | --- |
| `APP_PASSWORD` | none | Required. At least 8 characters. The iPad sends it as `X-App-Password` and as HTTP Basic user `leitor`. |
| `PROXY_TOKEN` | none | Older name for the same secret, used only if `APP_PASSWORD` is empty. |
| `PORT` | `8095` | Port on your machine. Inside the container the server listens on 8095. |
| `DATA_DIR` | `/data` | Profiles database and cache. Docker stores this in the `manga3-data` volume. |
| `MANGADEX_USER_AGENT` | a Manga3 string | User-Agent the server sends to MangaDex. |
| `IMAGE_CACHE_MAX_MB` | `150` | Disk cache for proxied images. |
| `IMAGE_MAX_SIDE` | `1536` | Longest side of a recompressed page, in pixels. |
| `JPEG_QUALITY` | `72` | JPEG quality after recompress. |
| `ATHOME_FORCE_443` | `1` | Ask MangaDex@Home for port 443. |
| `CONTENT_RATINGS` | `safe,suggestive,erotica` | Ceiling used only when a profile has no saved filter yet. |

The app speaks HTTP. Anyone on the path between the iPad and the server can read the password and the pages. Set `APP_PASSWORD`, do not publish port 8095 on the open internet, and use a network you trust or a VPN. The password is one secret for the server. It is not a MangaDex account, and it is not a separate password per profile. The PIN only locks a profile on the iPad.

## iOS 9 installation

Download [`com.yangrandeza.manga3_2.5.0_iphoneos-arm.deb`](https://github.com/yangrandeza/Manga3/releases/download/v2.5.0/com.yangrandeza.manga3_2.5.0_iphoneos-arm.deb) from the [v2.5.0 release](https://github.com/yangrandeza/Manga3/releases/tag/v2.5.0). The package is rootful (`iphoneos-arm`) and installs at `/Applications/Manga3.app`. It needs a jailbroken armv7 device on iOS 9.0 or later. The iPad 3 on iOS 9.3.5 is the machine it was built for.

**Filza or iFile.** Copy the `.deb` to the iPad, open it, and install it. A package that is not from a signed Cydia repository needs AppSync Unified, or an equivalent that allows unsigned packages. Respring if the icon does not appear.

**Cydia.** A Cydia repository is a directory of `.deb` files plus a `Packages` index served over HTTP. Point Cydia at that URL. The package id is `com.yangrandeza.manga3`.

On first launch the app moves a previous MangaDex3 library, progress, and downloads if they are still on the device. Then it opens on "Who is reading?" / "Quem está lendo?". If the password is empty, the server screen opens. Enter `http://YOUR-SERVER:8095` and the password, then test the connection. Browse starts on Discover. Save a manga, then Continue on the library opens the last page.

## Architecture

```mermaid
flowchart LR
  iPad["Manga3.app\niOS 9, armv7, HTTP"] --> Server["manga3-server\nDocker, port 8095"]
  Server --> API["MangaDex API\nHTTPS"]
  Server --> Home["MangaDex@Home\nchapter pages"]
  Server --> Covers["uploads.mangadex.org\ncover thumbnails"]
```

The iPad never opens a TLS connection to MangaDex. Search pages are explicit: the app asks for `offset` and `limit` (24) and replaces the on-screen array. Cover JPEG stays on disk under Caches; only a downsampled RGBA thumbnail is kept in the `NSCache`. Reader pages are a separate small cache and are not the Browse grid.

## Building from source

### Server

```bash
docker build -t ghcr.io/yangrandeza/manga3-server:2.5.0 ./backend
docker compose up -d
```

From `backend/`, `docker compose up -d --build` builds the image in that directory. Without Docker:

```bash
python3 -m venv .venv
.venv/bin/pip install -r backend/requirements.txt
cd backend
APP_PASSWORD='choose-a-long-password' DATA_DIR=/tmp/mangadex3-data \
  ../.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8095
```

Tests (pytest is installed for the test run only; it is not in the image):

```bash
python3 -m venv .venv
.venv/bin/pip install -r backend/requirements.txt pytest
cd backend && PYTHONPATH=. ../.venv/bin/pytest tests -q
```

### iPad app

Objective-C, Theos, `ARCHS=armv7`, deployment target iOS 9.0, SDK iOS 9.3. GitHub Actions does not compile it: the iOS 9.3 SDK is not redistributed. Build it on a machine where Theos and that SDK are already installed.

```bash
export THEOS=$HOME/theos
cd ios
make package FINALPACKAGE=1
```

The package is written to `ios/packages/`. On a tag `v*`, the release workflow attaches the `.deb` already in the repository. It does not compile one.

## Credits and acknowledgments

Full notices, including Pillow's bundled codecs and the CI actions, are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md). The tables below match that file. Manga3's own copyright is yangrandeza, MIT, 2026.

The only catalog is MangaDex. This repository does not use Suwayomi, Tachiyomi, Mihon, or any other provider. There is no Node package, CocoaPods, or Swift package. Icons and tab glyphs are original. The UI uses the iOS system font.

### Catalog

| Name | Role | License | Link |
| --- | --- | --- | --- |
| MangaDex | Search, manga, chapters, tags, and ratings through the public API. Unofficial client. Pages stay credited to the scanlation groups MangaDex returns. | MangaDex API terms. Content is not relicensed. | https://mangadex.org · https://api.mangadex.org/docs/ |
| MangaDex uploads | Cover files the server proxies as 256 px thumbnails. | Same as MangaDex. | https://uploads.mangadex.org |
| MangaDex@Home | Chapter page bytes. | Same as MangaDex. | https://api.mangadex.network |

### Server dependencies

Direct pins in `backend/requirements.txt`, installed by `backend/Dockerfile`:

| Name | Version | Role | License | Link |
| --- | --- | --- | --- | --- |
| FastAPI | 0.165.2 | HTTP API. | MIT | https://github.com/fastapi/fastapi |
| Uvicorn | 0.56.0 | ASGI process. | BSD-3-Clause | https://github.com/Kludex/uvicorn |
| HTTPX | 0.29.0 | HTTPS client to MangaDex. | BSD-3-Clause | https://github.com/encode/httpx |
| Pillow | 13.0.0 | JPEG recompress of chapter pages. | MIT-CMU | https://github.com/python-pillow/Pillow |

Installed because those pins require them (no optional extras):

| Name | Version | Role | License | Link |
| --- | --- | --- | --- | --- |
| Starlette | 1.10.0 | FastAPI's web toolkit. | BSD-3-Clause | https://github.com/Kludex/starlette |
| Pydantic | 2.14.4 | Models. | MIT | https://github.com/pydantic/pydantic |
| pydantic-core | 2.50.5 | Validation core. | MIT | https://github.com/pydantic/pydantic |
| typing-inspection | 0.4.5 | Type inspection for Pydantic. | MIT | https://github.com/pydantic/typing-inspection |
| annotated-doc | 0.0.7 | Required by FastAPI. | MIT | https://github.com/fastapi/annotated-doc |
| annotated-types | 0.8.0 | Constraint metadata for Pydantic. | MIT | https://github.com/annotated-types/annotated-types |
| typing-extensions | 4.16.0 | Typing backport. | PSF License 2.0 | https://github.com/python/typing_extensions |
| AnyIO | 4.16.0 | Async layer for Starlette and HTTPX. | MIT | https://github.com/agronholm/anyio |
| Click | 8.5.1 | Required by Uvicorn. | BSD-3-Clause | https://github.com/pallets/click |
| h11 | 0.16.0 | HTTP/1.1 for Uvicorn and HTTPCore. | MIT | https://github.com/python-hyper/h11 |
| HTTPCore | 1.0.9 | Connection pool for HTTPX. | BSD-3-Clause | https://github.com/encode/httpcore |
| certifi | 2026.11.20 | Mozilla CA bundle for HTTPS. | MPL-2.0 | https://github.com/certifi/python-certifi |
| idna | 3.22 | Domain names for HTTPX. | BSD-3-Clause | https://github.com/kjd/idna |
| OpenTelemetry API | 1.46.1 | Imported by FastAPI. No exporter is configured, and the OpenTelemetry SDK is not installed. | Apache-2.0 | https://github.com/open-telemetry/opentelemetry-python |

Pillow 13.0.0's wheel license also covers libjpeg (Independent JPEG Group), zlib, libpng, libtiff, libwebp, OpenJPEG, FreeType, HarfBuzz, Little CMS, bzip2, XZ Utils liblzma, Brotli, Zstandard, libaom, dav1d, libavif, libyuv, Raqm, and the X11 stubs named in that file. This software is based in part on the work of the Independent JPEG Group. This software includes code from XZ Utils <https://tukaani.org/xz/>. Component links are in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

### Tests, runtime, and container

| Name | Role | License | Link |
| --- | --- | --- | --- |
| pytest 9.2.0, pluggy 1.7.0, iniconfig 2.3.1, packaging 26.4, Pygments 2.21.0 | Test run only. Not in the image. | MIT, MIT, MIT, Apache-2.0 OR BSD-2-Clause, BSD-2-Clause | https://github.com/pytest-dev/pytest |
| Python 3.12 (`python:3.12-slim`) | Interpreter and standard library, including `sqlite3`. | PSF License 2.0 | https://www.python.org/ |
| SQLite | Sync database via Python's `sqlite3`. | Public domain | https://www.sqlite.org/copyright.html |
| Debian | Base of `python:3.12-slim`. Packages keep their own licenses. | Debian licenses | https://www.debian.org/legal/licenses/ |
| Docker Engine and Compose | Build and `docker compose up -d`. | Apache-2.0 | https://github.com/moby/moby · https://github.com/docker/compose |
| Docker Official Image `python` | `FROM python:3.12-slim`. | Apache-2.0 build files; contents as above | https://github.com/docker-library/python |
| GitHub Container Registry | Hosts `ghcr.io/yangrandeza/manga3-server`. | GitHub terms | https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry |

### iOS toolchain and artwork

| Name | Role | License | Link |
| --- | --- | --- | --- |
| Theos | Builds the armv7 app. Not linked into the binary. | GPL-3.0 | https://github.com/theos/theos |
| Apple iOS 9.3 SDK | Compile and link. UIKit, Foundation, CoreGraphics, ImageIO, CFNetwork, SystemConfiguration, CommonCrypto. | Apple proprietary | https://developer.apple.com/ios/ |
| `ios/tools/liblaunch.tbd` | Local linker stub for liblaunch. | Stub in this repo; the system library is Apple's | `ios/tools/liblaunch.tbd` |
| App icon and tab glyphs | Original. `assets/icon.png`, `ios/tools/make_assets.py`, `ios/MDIcon.m`. No icon font and no bundled font file. | MIT, with Manga3 | `assets/icon.png` |

### Continuous integration and badges

| Name | Role | License | Link |
| --- | --- | --- | --- |
| actions/checkout v4 | Checkout. | MIT | https://github.com/actions/checkout |
| softprops/action-gh-release v2 | Publish the GitHub release. | MIT | https://github.com/softprops/action-gh-release |
| docker/setup-qemu-action v3 | Multi-arch QEMU. | Apache-2.0 | https://github.com/docker/setup-qemu-action |
| docker/setup-buildx-action v3 | Buildx. | Apache-2.0 | https://github.com/docker/setup-buildx-action |
| docker/login-action v3 | GHCR login. | Apache-2.0 | https://github.com/docker/login-action |
| docker/build-push-action v6 | Push the server image. | Apache-2.0 | https://github.com/docker/build-push-action |
| Shields.io | Badge images in this README. Not a runtime dependency. | Apache-2.0 OR MIT | https://github.com/badges/shields |

`backend/app/tags_i18n.py` is original Portuguese and Spanish wording of MangaDex's English tag names.

## License

MIT. Copyright (c) 2026 yangrandeza. See [LICENSE](LICENSE).

```
Copyright (c) 2026 yangrandeza

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
