# Third-party licenses

Manga3 2.5.0. Copyright (c) 2026 yangrandeza. The app and the server in this repository are MIT; see [LICENSE](LICENSE).

This file lists what the repository actually builds, links, or calls. Versions for Python packages were taken from `backend/requirements.txt` and from a clean install of that file (plus `pytest`, which [CONTRIBUTING.md](CONTRIBUTING.md) installs only to run tests). Nothing in this list is vendored as source except the linker stub noted below.

Manga3 does not use Node, CocoaPods, Swift Package Manager, Suwayomi, Tachiyomi, Mihon, or any catalog besides MangaDex. It does not bundle a third-party icon set or a font file.

## Catalog and page source

| Name | Role | License | Link |
| --- | --- | --- | --- |
| MangaDex | Only manga catalog. Search, manga records, chapters, tags, and content ratings come from the public API. | MangaDex's own API terms. Manga3 is unofficial and is not affiliated with MangaDex. Series and chapter files stay with their rightsholders and the scanlation groups MangaDex names. | https://mangadex.org · https://api.mangadex.org/docs/ |
| MangaDex uploads | Cover files fetched by the server (`uploads.mangadex.org`), then sent to the iPad as 256 px thumbnails. | Same as MangaDex. Not relicensed by Manga3. | https://uploads.mangadex.org |
| MangaDex@Home | Chapter page bytes fetched by the server (`api.mangadex.network`). | Same as MangaDex. Not relicensed by Manga3. | https://api.mangadex.network |

## Server, installed from `backend/requirements.txt`

These four are the direct pins. `backend/Dockerfile` installs them into `python:3.12-slim` and does not install the test tools.

| Name | Version | Role | License | Link |
| --- | --- | --- | --- | --- |
| FastAPI | 0.165.2 | HTTP API (`/health`, `/v1/manga`, chapters, covers, pages, sync). | MIT | https://github.com/fastapi/fastapi |
| Uvicorn | 0.56.0 | ASGI server that runs the FastAPI app. | BSD-3-Clause | https://github.com/Kludex/uvicorn |
| HTTPX | 0.29.0 | HTTPS client from the server to MangaDex and MangaDex@Home. | BSD-3-Clause | https://github.com/encode/httpx |
| Pillow | 13.0.0 | Recompresses chapter pages to JPEG so they fit the iPad. | MIT-CMU | https://github.com/python-pillow/Pillow |

### Pulled in by those pins

Confirmed by installing `backend/requirements.txt`. Optional extras (OpenTelemetry SDK, Uvicorn's `standard` extra, HTTPX HTTP/2) are not installed.

| Name | Version | Role | License | Link |
| --- | --- | --- | --- | --- |
| Starlette | 1.10.0 | Web toolkit FastAPI runs on. | BSD-3-Clause | https://github.com/Kludex/starlette |
| Pydantic | 2.14.4 | Request and response models for FastAPI. | MIT | https://github.com/pydantic/pydantic |
| pydantic-core | 2.50.5 | Validation core used by Pydantic. | MIT | https://github.com/pydantic/pydantic |
| typing-inspection | 0.4.5 | Type inspection used by Pydantic. | MIT | https://github.com/pydantic/typing-inspection |
| annotated-doc | 0.0.7 | Docstring helper required by FastAPI. | MIT | https://github.com/fastapi/annotated-doc |
| annotated-types | 0.8.0 | Constraint metadata used by Pydantic. | MIT | https://github.com/annotated-types/annotated-types |
| typing-extensions | 4.16.0 | Backported typing used by FastAPI, Pydantic, and AnyIO. | PSF License 2.0 | https://github.com/python/typing_extensions |
| AnyIO | 4.16.0 | Async primitives used by Starlette and HTTPX. | MIT | https://github.com/agronholm/anyio |
| Click | 8.5.1 | Command-line helpers required by Uvicorn. | BSD-3-Clause | https://github.com/pallets/click |
| h11 | 0.16.0 | HTTP/1.1 implementation used by Uvicorn and HTTPCore. | MIT | https://github.com/python-hyper/h11 |
| HTTPCore | 1.0.9 | Connection pool used by HTTPX. | BSD-3-Clause | https://github.com/encode/httpcore |
| certifi | 2026.11.20 | CA bundle HTTPX uses for HTTPS. The bundle is Mozilla NSS `certdata`. | MPL-2.0 | https://github.com/certifi/python-certifi |
| idna | 3.22 | Internationalized domain names for HTTPX. | BSD-3-Clause | https://github.com/kjd/idna |
| OpenTelemetry API | 1.46.1 | Required by FastAPI 0.165.2. Manga3 does not export traces and does not install the OpenTelemetry SDK. | Apache-2.0 | https://github.com/open-telemetry/opentelemetry-python |

### Codecs inside the Pillow 13.0.0 wheel

Pillow's own `LICENSE` file, shipped in the installed wheel, includes these image libraries. Manga3 does not checkout their repositories. Page recompression uses Pillow's JPEG path.

This software is based in part on the work of the Independent JPEG Group.

This software includes code from XZ Utils <https://tukaani.org/xz/>.

| Name | Role in the wheel | License | Link |
| --- | --- | --- | --- |
| Independent JPEG Group libjpeg | JPEG encode and decode. | IJG license | https://www.ijg.org/ |
| zlib | Deflate used by PNG and other codecs. | zlib license | https://zlib.net/ |
| libpng | PNG inside Pillow. | libpng license | http://www.libpng.org/pub/png/libpng.html |
| libtiff | TIFF inside Pillow. | libtiff license | http://www.libtiff.org/ |
| libwebp | WebP inside Pillow. | BSD-3-Clause | https://chromium.googlesource.com/webm/libwebp/ |
| OpenJPEG | JPEG 2000 inside Pillow. | BSD-2-Clause | https://www.openjpeg.org/ |
| FreeType | Font rasterizer linked by the wheel. | FreeType License | https://freetype.org/license.html |
| HarfBuzz | Text shaping linked by the wheel. | MIT | https://github.com/harfbuzz/harfbuzz |
| Little CMS (lcms2) | Color management inside Pillow. | MIT | https://github.com/mm2/Little-CMS |
| bzip2 | bzip2 decode inside Pillow. | bzip2 license | https://sourceware.org/bzip2/ |
| XZ Utils liblzma | LZMA inside Pillow. liblzma is public domain. | Public domain | https://tukaani.org/xz/ |
| Brotli | Brotli inside Pillow. | MIT | https://github.com/google/brotli |
| Zstandard | zstd inside Pillow. | BSD-3-Clause | https://github.com/facebook/zstd |
| libaom | AV1 inside Pillow. | BSD-2-Clause | https://aomedia.org/ |
| dav1d | AV1 decode inside Pillow. | BSD-2-Clause | https://code.videolan.org/videolan/dav1d |
| libavif | AVIF inside Pillow. | BSD-2-Clause | https://github.com/AOMediaCodec/libavif |
| libyuv | Pixel conversion inside Pillow. | BSD-3-Clause | https://chromium.googlesource.com/libyuv/libyuv/ |
| Raqm | Text layout inside Pillow. | MIT | https://github.com/HOST-Oman/libraqm |
| Tcl/Tk | Listed in the Pillow wheel license text. | Tcl/Tk license | https://www.tcl.tk/ |
| libXau, libXdmcp, libxcb | X11 client stubs listed in the Pillow wheel license text. | MIT and Open Group licenses, as stated in that file | https://www.x.org/ |

## Test suite only

Not copied into the Docker image. [CONTRIBUTING.md](CONTRIBUTING.md) installs `pytest` on top of `backend/requirements.txt`. The versions below are what that install resolved.

| Name | Version | Role | License | Link |
| --- | --- | --- | --- | --- |
| pytest | 9.2.0 | Runs `backend/tests`. | MIT | https://github.com/pytest-dev/pytest |
| pluggy | 1.7.0 | Plugin hook used by pytest. | MIT | https://github.com/pytest-dev/pluggy |
| iniconfig | 2.3.1 | INI parser used by pytest. | MIT | https://github.com/pytest-dev/iniconfig |
| packaging | 26.4 | Version parsing used by pytest. | Apache-2.0 OR BSD-2-Clause | https://github.com/pypa/packaging |
| Pygments | 2.21.0 | Traceback highlighting used by pytest. | BSD-2-Clause | https://github.com/pygments/pygments |

## Language, database, and container

| Name | Role | License | Link |
| --- | --- | --- | --- |
| Python 3.12 | Interpreter. The image is the official `python:3.12-slim`. The standard library (`sqlite3`, `hashlib`, `asyncio`, and the rest of the server) comes with it. | PSF License 2.0 | https://www.python.org/ · https://docs.python.org/3/license.html |
| SQLite | Profile sync database, through Python's `sqlite3` module (`backend/app/syncstore.py`). | Public domain | https://www.sqlite.org/copyright.html |
| Debian | Operating system inside `python:3.12-slim`. This repository does not pin individual Debian packages. | Each Debian package under its own license | https://www.debian.org/legal/licenses/ |
| Docker Engine | Builds and runs the server image. | Apache-2.0 | https://github.com/moby/moby |
| Docker Compose | `docker compose up -d` in the quick start. | Apache-2.0 | https://github.com/docker/compose |
| Docker Official Image `python` | Dockerfile `FROM python:3.12-slim`. | Image build files are Apache-2.0; Python and Debian inside the image keep the licenses above | https://github.com/docker-library/python · https://hub.docker.com/_/python |
| GitHub Container Registry | Publishes `ghcr.io/yangrandeza/manga3-server`. | GitHub's terms of service | https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry |

## iOS app

The app is Objective-C. It links only Apple system frameworks. Theos is the build system and is not linked into `Manga3.app`.

| Name | Role | License | Link |
| --- | --- | --- | --- |
| Theos | Makefile include (`ios/Makefile`). `ARCHS=armv7`, deployment target iOS 9.0, SDK 9.3. Not shipped inside the app. | GPL-3.0 | https://github.com/theos/theos · https://theos.dev |
| Apple iOS 9.3 SDK | Compile and link the armv7 binary. Not redistributed in this repository. | Apple proprietary SDK terms | https://developer.apple.com/ios/ |
| UIKit, Foundation, CoreGraphics, ImageIO, CFNetwork, SystemConfiguration, CommonCrypto | System frameworks the app calls. ImageIO downsamples covers. CommonCrypto hashes cover cache file names. | Apple proprietary, part of iOS | https://developer.apple.com/documentation |
| liblaunch stub | `ios/tools/liblaunch.tbd` is a local text stub so the linker can see `liblaunch`. It is not Apple's source. | Stub written for this build; the system library is Apple's | `ios/tools/liblaunch.tbd` |
| App icon | `assets/icon.png` and `ios/Resources/AppIcon*.png`, drawn by `ios/tools/make_assets.py` (Python standard library only). | MIT, with the rest of Manga3. Original artwork. | `ios/tools/make_assets.py` |
| Tab glyphs | Drawn at runtime in `ios/MDIcon.m` with CoreGraphics. No icon font. | MIT, with the rest of Manga3. Original artwork. | `ios/MDIcon.m` |
| System font | `UIFont` only. No font file is in the repository. | Part of iOS | https://developer.apple.com/documentation/uikit/uifont |

Filza, Cydia, and AppSync Unified are mentioned in the install guide as jailbreak tools a person may already have. They are not linked, not downloaded by the build, and not vendored here.

## Continuous integration

Used by `.github/workflows`. They are not in the iPad package or the server image.

| Name | Role | License | Link |
| --- | --- | --- | --- |
| actions/checkout v4 | Checks out the repository. | MIT | https://github.com/actions/checkout |
| softprops/action-gh-release v2 | Publishes the GitHub release on a `v*` tag, attaching the `.deb` that is already in the repo. | MIT | https://github.com/softprops/action-gh-release |
| docker/setup-qemu-action v3 | QEMU for the multi-arch server image. | Apache-2.0 | https://github.com/docker/setup-qemu-action |
| docker/setup-buildx-action v3 | Buildx for the server image. | Apache-2.0 | https://github.com/docker/setup-buildx-action |
| docker/login-action v3 | Logs in to GHCR. | Apache-2.0 | https://github.com/docker/login-action |
| docker/build-push-action v6 | Builds and pushes the server image. | Apache-2.0 | https://github.com/docker/build-push-action |
| Shields.io | Renders the badges in `README.md`. The badge service is not a runtime dependency. | Apache-2.0 OR MIT | https://github.com/badges/shields |

## Tag names

`backend/app/tags_i18n.py` is an original Portuguese and Spanish wording of MangaDex's English tag names. The names themselves come from MangaDex. The translations in that file are part of Manga3.
