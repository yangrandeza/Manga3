# Manga3

**Portuguese:** [README.pt-BR.md](README.pt-BR.md)

**Source:** [github.com/yangrandeza/Manga3](https://github.com/yangrandeza/Manga3) · **Releases:** [github.com/yangrandeza/Manga3/releases](https://github.com/yangrandeza/Manga3/releases)

An unofficial manga reader for a jailbroken **iPad 3** (iOS 9.3.5, 32-bit), and the small server that makes it possible. Manga3 was formerly called MangaDex3. Version 2.3.0 and later replace that older package and, on first launch, moves its library, progress, and downloads into this app.

The iPad 3 did not get a new life from Apple. This project tries to give it one. yangrandeza built the app and the server from scratch, for his own iPad, and released them under the MIT license.

iOS 9 cannot complete a modern TLS handshake with MangaDex. The iPad talks plain HTTP to a server you run. That server talks HTTPS to MangaDex and sends back small JSON and JPEG.

```mermaid
flowchart LR
  iPad["iPad 3 app\niOS 9, HTTP"] --> Server["Your Manga3 server\nport 8095"]
  Server --> MD["MangaDex API\nHTTPS"]
```

## Screenshots

Screenshots of the iPad app will be added here. The same screens exist in Brazilian Portuguese and in English. More → App language chooses Automatic (the iPad's language), Portuguese (Brazil), or English.

## Features

Version 2.4.0. The app UI is Brazilian Portuguese and English.

- Profiles, like a profile picker. The first one is named Perfil 1. A short setup covers name, color, languages, content filter, reading direction, an optional 4-digit PIN, and "only on this iPad".
- Per-profile chapter languages, with Brazilian Portuguese first and an order you can change. The server uses that list.
- A content filter of the four MangaDex ratings: safe, suggestive, erotica, and pornographic, plus optional excluded tags. The server enforces the saved list. Search can only narrow it.
- Library as a cover grid, with shelves (Reading, Plan to read, Completed, On hold), unread badges, and a Continue strip.
- History grouped by manga. The row opens the manga. Continue resumes the chapter and page.
- A New tab for new chapters of manga you saved.
- Discover when the search box is empty: Popular and Updated. Search sends the title you type. A Filters sheet covers order, status, demographic, tags, and the ratings this search is allowed to use.
- Reader: right to left, left to right, or vertical. Zoom from 1× to 3×, including both pages of a landscape spread. Page slider, brightness, night mode, bars that hide after a few seconds, and a chapter list opened from the chapter title.
- Offline downloads. Wi-Fi can fetch the next unread chapters of manga you are reading. A chapter file is deleted from disk only when no profile still needs it. Progress is saved on the iPad and can sync later.
- Optional sync of a profile that is not "only on this iPad": library, progress, settings, and the content filter.
- App language under More: Automatic (follows the iPad), Portuguese (Brazil), or English. That is separate from the chapter languages on the profile.
- Search, filters, Popular, Updated, and chapter lists keep loading as you scroll.
- Page quality, under More and in the reader: Saver or High. High uses the original pages.

## Requirements

- A jailbroken iPad 3 on iOS 9, or another armv7 device on iOS 9 or later. The package is rootful (`iphoneos-arm`) and installs in `/Applications`.
- A machine that can run Docker, for the server. 1 CPU and a few hundred megabytes of RAM are enough for personal use.
- A network path from the iPad to that machine. The app uses HTTP, not HTTPS.

## Quick start

The server is the published Docker image [`ghcr.io/yangrandeza/manga3-server`](https://github.com/yangrandeza/Manga3/pkgs/container/manga3-server), tagged `2.4.0` and `latest`. The quick start only pulls that image.

1. Copy the example environment file and set a password of at least 8 characters.

   ```bash
   cp .env.example .env
   ```

2. Start the server.

   ```bash
   docker compose up -d
   ```

   Compose pulls `ghcr.io/yangrandeza/manga3-server` and listens on port 8095. The Compose service is `manga3`.

3. Open `http://YOUR-SERVER:8095/health`. It should return `{"ok": true, ...}`. On the iPad, set the server to `http://YOUR-SERVER:8095` and the same password.

The server exits immediately if `APP_PASSWORD` is missing or shorter than 8 characters. Building from this repository is in [Building from source](#building-from-source).

## Install the app

Download [`com.yangrandeza.manga3_2.4.0_iphoneos-arm.deb`](https://github.com/yangrandeza/Manga3/releases/download/v2.4.0/com.yangrandeza.manga3_2.4.0_iphoneos-arm.deb) from the [v2.4.0 release](https://github.com/yangrandeza/Manga3/releases/tag/v2.4.0). Installing it replaces the old MangaDex3 package. The first launch moves the saved library, progress, and downloads into Manga3.

1. Copy the `.deb` to the iPad.
2. Open it in Filza or iFile and install it.
3. Installing a package that is not from a signed Cydia repository needs AppSync Unified, or an equivalent that allows unsigned packages. Respring if the icon does not appear.

A Cydia repository is a directory of `.deb` files plus a `Packages` index served over HTTP. Point Cydia at that URL. The package id is `com.yangrandeza.manga3`. The app is installed at `/Applications/Manga3.app`.

## First run

1. The app opens on "Quem está lendo?" (Who is reading?). Perfil 1 is already there. You can add another profile. Setup is four short screens and can be skipped.
2. If the password is empty, the server screen opens. Enter `http://YOUR-SERVER:8095` and the password, then test the connection.
3. Browse starts on Discover. Save a manga with Favoritar. Continue on the library opens the last page.

The app speaks Brazilian Portuguese and English. More → App language is Automatic, Portuguese (Brazil), or English. Chapter languages stay on the profile, under Edit profile → Chapter languages.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `APP_PASSWORD` | none | Required. At least 8 characters. The iPad sends it as `X-App-Password` and as HTTP Basic user `leitor`. |
| `PROXY_TOKEN` | none | Older name for the same secret, used only if `APP_PASSWORD` is empty. |
| `PORT` | `8095` | Port on your machine. Inside the container the server listens on 8095. |
| `DATA_DIR` | `/data` | Profiles database and cache. Docker stores this in the `manga3-data` volume. |
| `MANGADEX_USER_AGENT` | a Manga3 string | User-Agent the server sends to MangaDex. MangaDex asks clients to identify themselves. |
| `IMAGE_CACHE_MAX_MB` | `150` | Disk cache for proxied images. |
| `IMAGE_MAX_SIDE` | `1536` | Longest side of a recompressed page, in pixels. |
| `JPEG_QUALITY` | `72` | JPEG quality after recompress. |
| `ATHOME_FORCE_443` | `1` | Ask MangaDex@Home for port 443. |
| `CONTENT_RATINGS` | `safe,suggestive,erotica` | Ceiling used only when a profile has no saved filter yet. The profile filter still wins once it is synced. |

## Building from source

### Server

The quick start pulls the published image. To build this repository instead:

```bash
docker build -t ghcr.io/yangrandeza/manga3-server:latest ./backend
docker compose up -d
```

From `backend/`, `docker compose up -d --build` does the same. To run it without Docker:

```bash
python3 -m venv .venv
.venv/bin/pip install -r backend/requirements.txt
cd backend
APP_PASSWORD='choose-a-long-password' DATA_DIR=/tmp/mangadex3-data \
  ../.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8095
```

Tests:

```bash
cd backend && PYTHONPATH=. ../.venv/bin/pytest tests -q
```

### iPad app

The app is Objective-C, Theos, `ARCHS=armv7`, deployment target iOS 9.0, SDK iOS 9.3. GitHub Actions does not compile it: the iOS 9.3 SDK is not redistributed. Build it on a machine where Theos and that SDK are already installed.

```bash
export THEOS=$HOME/theos
cd ios
make package FINALPACKAGE=1
```

The package is written to `ios/packages/`. On a tag `v*`, the release workflow attaches the `.deb` that is already in the repository. It does not compile one.

## Security

The app speaks HTTP. Anyone on the path between the iPad and the server can read the password and the pages.

- Set `APP_PASSWORD`. The server will not start without one.
- Do not publish port 8095 on the open internet.
- Use it on a network you trust, or reach the server through a VPN.
- The password is one secret for the server, not a MangaDex account, and not a separate password per profile. The PIN only locks a profile on the iPad.

## FAQ

**The iPad says it cannot connect.** The URL must start with `http://`, include the port, and be reachable from the iPad. `https://` to this server is not what the app is built for.

**Search returns nothing.** The profile's languages and content filter apply. A title only published in a language you did not select will not show. Widen the filter under More, Profile, Content filter.

**Covers are blank offline.** A cover is kept after it has been opened once. A manga you have never opened online has no cover file yet. Downloaded chapters still open.

**A profile came back after I deleted it.** Deletion of a synced profile sends a tombstone to the server. The iPad needs to reach the server once. "Only on this iPad" profiles are removed locally and are not on the server.

**Can I use my own CBZ or PDF?** Not in this version.

## Roadmap

Nothing here is promised. Ideas that have been discussed and then left out on purpose: a web panel for the server, and reading your own PDF, EPUB, and CBZ files. Both would be separate work.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Bugs and ideas: use the issue templates. Do not include passwords or server addresses.

## Disclaimer

Manga3 is unofficial. It is not affiliated with, endorsed by, or supported by MangaDex. It uses the public MangaDex API and is meant to follow MangaDex's API rules. It does not show ads and it is not a way to make money from other people's scans. Chapter pages are credited to the scanlation groups MangaDex returns.

The app and the server are provided as is, under the MIT license.

## License

MIT. Copyright (c) 2026 yangrandeza. See [LICENSE](LICENSE).
