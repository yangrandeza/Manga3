# Contributing

Manga3 (formerly MangaDex3) is an unofficial reader for a jailbroken iPad 3 and the small server that iPad needs. Issues and pull requests are welcome.

## Before you start

- Do not put passwords, server addresses, or private profile names in a commit, an issue, or a screenshot.
- The app stays on iOS 9 APIs, Objective-C, and armv7. A change that needs a newer system does not belong here.
- Keep the server dependency list small. It should still run with `docker compose up`.

## Server

From the repository root, with an 8-character `APP_PASSWORD` in `.env`:

```bash
python3 -m venv .venv
.venv/bin/pip install -r backend/requirements.txt pytest
cd backend && PYTHONPATH=. ../.venv/bin/pytest tests -q
```

## iPad app

Building needs [Theos](https://theos.dev), the iOS 9.3 SDK, and `ARCHS=armv7`. The SDK is not in this repository and GitHub Actions does not compile the app. See the README section "Building from source".

```bash
export THEOS=$HOME/theos
cd ios
make package FINALPACKAGE=1
```

The package is `ios/packages/com.yangrandeza.manga3_<version>_iphoneos-arm.deb`.

## License

By contributing, you agree that your contribution is licensed under the MIT license in `LICENSE`.
