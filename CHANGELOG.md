# Changelog

Notable changes to Manga3 (formerly MangaDex3). Version numbers follow the iPad package.

## 2.5.0

- Search, Discover (Popular), and Updated use an explicit pager: Previous, Page X of Y, and Next, in English and Portuguese. A page holds 24 manga. Changing pages replaces that list, scrolls to the top, and drops the previous page's decoded covers.
- Cover thumbnails are downsampled on a background queue to at most 320 pixels on the long side before they enter memory. The cover cache is capped at about 14 MB and 60 images, counted with the decoded RGBA size (`width * height * 4`).
- A cell cancels and ignores a stale cover fetch when it is reused. A memory warning flushes the image caches.
- This is the fix for the iPad 3 (1 GB) going white after a long scroll through covers.

## 2.4.0

- Search, filters, Popular, and Updated load the next page when you reach the bottom, up to MangaDex's 10,000 result window.
- Chapter lists do the same, in the manga screen and in the reader's chapter list.
- Page quality opens from More and from the reader. High uses the original pages; Saver uses the smaller ones. A chapter that is already open loads again. A download made at the other quality is left on disk and is not shown while you are online.
- The app-language checkmark updates when you pick Automatic, Portuguese, or English.
- A later page that fails to load no longer covers the titles you already have.

## 2.3.0

- The package id is `com.yangrandeza.manga3`. Version 2.3.0 replaces the old MangaDex3 package. The first launch moves Application Support data into Manga3.
- The app has Brazilian Portuguese and English. More → App language is Automatic, Portuguese (Brazil), or English. Chapter languages stay on the profile.
- The published server image is `ghcr.io/yangrandeza/manga3-server`.
- This is the first public release.

## 2.2.3

- Content ratings, languages, and the other per-profile settings are written into the profile file. Turning a rating off stays off.
- A profile that is not "only on this iPad" is uploaded when it is created, edited, or when the app opens.
- Night mode is remembered. Double-page spreads zoom both pages. The tag screen's Apply button returns to the previous screen.

## 2.2.2

- Content filter editor under More, Profile, with four ratings (safe, suggestive, erotica, pornographic) and excluded tags. Search can only narrow that list.
- Delete a profile from the profile editor or with a long-press on the profile picker. A synced profile is tombstoned on the server. The last profile cannot be deleted.
- Edit name, color, reading mode, languages, PIN, and the local-only switch.

## 2.2.1

- Search sends the typed title to MangaDex.
- Browse opens on Discover (popular and recently updated). Filters are a visible sheet.
- Tabs: Library, New, History, Browse, More.
- History is grouped by manga. Continue resumes the chapter. The row opens the manga.
- Reader bars hide after a few seconds. The page counter sits in the bottom bar. The chapter title opens the chapter list.
- The server enforces the profile's content ratings.

## 2.2.0

- Covers and pages send the app password. Relative `/v1/` image paths are no longer treated as local files.
- Library is a cover grid with shelves. Reader and settings follow a light layout with a black accent.

## 2.1.0

- Light interface with a black accent. The password field accepts the server secret.
- Reader: vertical mode with zoom, next-chapter prompt, page slider, landscape double page, brightness and night.
- Shelves, history, search filters, library sort, Wi-Fi auto-download, delete-after-read, a local PIN, and per-profile content ratings.

## 2.0.0

- Several profiles on one iPad, with separate library, progress, and downloads.
- Offline chapter downloads. Optional sync of a profile to the server.
- Password authentication instead of a raw token. Reading direction and vertical mode.

## 1.0.0

- First release: a small proxy and an iPad 3 app. Search, manga page, and a paged reader. The iPad speaks plain HTTP to the server. The server speaks HTTPS to MangaDex.
