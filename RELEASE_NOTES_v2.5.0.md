# Manga3 2.5.0

Search, Discover, and Updated no longer grow without a bound. The iPad 3 keeps its covers small enough for 1 GB of RAM.

## What is in 2.5.0

- Browse, Discover (Popular and Updated), and Search use a pager: Previous, Page X of Y, Next. The same labels exist in Portuguese (Anterior, Página X de Y, Próxima). A page is 24 manga.
- Changing pages replaces the list on screen, returns to the top, and releases the decoded covers from the page you left.
- Cover art is downsampled on a background queue to at most 320 pixels on the long side, then stored in a cache capped at about 14 MB and 60 images. The cost is the decoded RGBA size, `width * height * 4`.
- Reusing a cell cancels the cover fetch it no longer needs. A memory warning clears the image caches.
- Profiles, libraries, reading progress, and offline downloads stay compatible with 2.4.0 and with a MangaDex3 library already on the device.

## Install

The package is `com.yangrandeza.manga3_2.5.0_iphoneos-arm.deb`. Copy it to the iPad and open it in Filza or iFile. The device needs a jailbreak and, for a package that is not from a signed repo, AppSync Unified or an equivalent.

The server image is `ghcr.io/yangrandeza/manga3-server:2.5.0` (also `latest` once this tag is published). `docker compose up -d` from this repository pulls that image.

Chapter lists still append as you scroll. The pager is for the manga grids, which were the lists that held onto decoded covers.
