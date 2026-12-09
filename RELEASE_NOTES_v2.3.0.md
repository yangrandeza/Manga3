# Manga3 2.3.0

This is the first public release. Manga3 was formerly called MangaDex3.

The iPad app and the server are unofficial. They are not affiliated with MangaDex. iOS 9 cannot speak modern TLS to MangaDex, so the iPad talks HTTP to a server you run, and that server talks to MangaDex.

## What is in 2.3.0

- The package id is `com.yangrandeza.manga3`, and the app is `/Applications/Manga3.app`. Installing 2.3.0 replaces the old MangaDex3 package. The first launch moves the library, progress, and downloads into Manga3.
- Brazilian Portuguese and English. More → App language: Automatic (follows the iPad), Portuguese (Brazil), or English. Chapter languages are a different setting, under Edit profile.
- The server image is `ghcr.io/yangrandeza/manga3-server`.

Everything from 2.2.3 is included: profiles, the content filter, library, history, discover, filters, the reader, and offline downloads.

## Install

The package is `com.yangrandeza.manga3_2.3.0_iphoneos-arm.deb`. Copy it to the iPad and open it in Filza or iFile. It replaces the old MangaDex3 package and moves the saved data on first launch. The device needs a jailbreak and, for a package that is not from a signed repo, AppSync Unified or an equivalent. Then set the server URL to `http://YOUR-SERVER:8095` and the same password.

## Server

```bash
cp .env.example .env
# set APP_PASSWORD to 8 or more characters
docker compose up -d
```

That pulls `ghcr.io/yangrandeza/manga3-server` (`2.3.0` and `latest`).

The server refuses to start when the password is missing or shorter than 8 characters.

Source and license: https://github.com/yangrandeza/Manga3
