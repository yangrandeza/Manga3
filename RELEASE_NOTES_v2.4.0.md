# Manga3 2.4.0

Search, filters, and chapter lists now keep loading. Page quality actually changes the pages you read.

## What is in 2.4.0

- Search, a genre filter, Popular, and Updated fetch the next page when you reach the bottom. The list stops at MangaDex's 10,000 result window.
- The manga screen and the reader's chapter list do the same. A spinner sits at the bottom while the next page loads.
- More → Page quality, and the same control in the reader, switches between Saver and High. High asks the server for the original at-home pages (`/data`). Saver uses the smaller ones (`/data-saver`). An open chapter loads again. A download made at the other quality stays on disk and is not what you see while the iPad is online.
- The app-language picker updates its checkmark. A failed later page no longer hides the titles already on screen.

The package id is still `com.yangrandeza.manga3`. Installing this replaces 2.3.0 in place.

## Install

The package is `com.yangrandeza.manga3_2.4.0_iphoneos-arm.deb`. Copy it to the iPad and open it in Filza or iFile. The device needs a jailbreak and, for a package that is not from a signed repo, AppSync Unified or an equivalent.

## Server

The server image is `ghcr.io/yangrandeza/manga3-server:2.4.0` (also `latest`). Pull it again so page offsets past the first screen, and High quality, are honored.

```bash
docker compose pull && docker compose up -d
```

Source and license: https://github.com/yangrandeza/Manga3
