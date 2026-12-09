import os
import uuid

os.environ.setdefault("APP_PASSWORD", "test-pass")
os.environ.setdefault("DATA_DIR", "/tmp/mangadex3-pytest")
os.environ.setdefault("CACHE_DIR", "/tmp/mangadex3-pytest-cache")

from fastapi.testclient import TestClient

from app.main import app
from app.mangadex import MangaClient

AUTH = {"X-App-Password": "test-pass"}


def test_search_sends_title_and_enforced_ratings(monkeypatch, tmp_path):
    captured = {}

    async def fake_search(self, title, lang, tags, limit, offset, langs, excluded, statuses, demographics, ratings, order_by):
        captured.update(
            title=title,
            ratings=ratings,
            excluded=excluded,
            order_by=order_by,
            langs=langs,
        )
        return {"total": 1, "limit": limit, "offset": offset, "items": [{"id": "x", "title": title or "Popular"}]}

    monkeypatch.setattr(MangaClient, "search", fake_search)
    profile = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"
    with TestClient(app) as client:
        app.state.sync.merge_profiles([{"id": profile, "name": "Convidado", "updatedAt": 5}])
        app.state.sync.merge_state(
            profile,
            {"settings": [{"id": "default", "updatedAt": 6, "ratings": ["safe", "suggestive"], "excludedTags": []}]},
        )
        response = client.get(
            "/v1/manga",
            params={
                "title": "Naruto",
                "order": "popular",
                "ratings": "safe,suggestive,erotica,pornographic",
                "profile": profile,
                "langs": "pt-br,en",
            },
            headers=AUTH,
        )
    assert response.status_code == 200
    assert captured["title"] == "Naruto"
    assert captured["ratings"] == ["safe", "suggestive"]
    assert captured["order_by"] == "popular"
    assert response.json()["items"][0]["title"] == "Naruto"


def test_search_requires_password():
    with TestClient(app) as client:
        response = client.get("/v1/manga", params={"title": "One Piece"})
    assert response.status_code == 401


def test_chapters_and_updates_use_profile_ratings(monkeypatch):
    seen = {}

    async def fake_chapters(self, manga_id, lang, limit, offset, order, langs, ratings):
        seen["chapters"] = ratings
        return {"total": 0, "limit": limit, "offset": offset, "order": order, "chapters": []}

    async def fake_latest(self, manga_id, langs, ratings=None):
        seen["updates"] = ratings
        return {"mangaId": manga_id, "chapterId": None}

    monkeypatch.setattr(MangaClient, "chapters", fake_chapters)
    monkeypatch.setattr(MangaClient, "latest", fake_latest)
    profile = "cccccccc-cccc-cccc-cccc-cccccccccccc"
    manga = "dddddddd-dddd-dddd-dddd-dddddddddddd"
    with TestClient(app) as client:
        app.state.sync.merge_profiles([{"id": profile, "name": "Reader", "updatedAt": 8}])
        app.state.sync.merge_state(
            profile,
            {"settings": [{"id": "default", "updatedAt": 9, "ratings": ["safe"], "excludedTags": []}]},
        )
        chapters = client.get(
            f"/v1/manga/{manga}/chapters",
            params={"ratings": "safe,erotica,pornographic", "profile": profile},
            headers=AUTH,
        )
        updates = client.get(
            "/v1/updates",
            params={"ids": manga, "ratings": "pornographic", "profile": profile},
            headers=AUTH,
        )
    assert chapters.status_code == 200
    assert updates.status_code == 200
    assert seen["chapters"] == ["safe"]
    assert seen["updates"] == ["safe"]


def test_profile_rating_update_is_accepted(monkeypatch):
    captured = {}

    async def fake_search(self, title, lang, tags, limit, offset, langs, excluded, statuses, demographics, ratings, order_by):
        captured["ratings"] = list(ratings)
        return {"total": 0, "limit": limit, "offset": offset, "items": []}

    monkeypatch.setattr(MangaClient, "search", fake_search)
    profile = str(uuid.uuid4())
    with TestClient(app) as client:
        app.state.sync.merge_profiles([{"id": profile, "name": "Reader", "updatedAt": 1}])
        app.state.sync.merge_state(
            profile,
            {"settings": [{"id": "default", "updatedAt": 2, "ratings": ["safe", "suggestive"], "excludedTags": []}]},
        )
        client.get(
            "/v1/manga",
            params={"ratings": "safe,suggestive,erotica,pornographic", "profile": profile},
            headers=AUTH,
        )
        assert captured["ratings"] == ["safe", "suggestive"]
        app.state.sync.merge_state(
            profile,
            {
                "settings": [
                    {
                        "id": "default",
                        "updatedAt": 3,
                        "ratings": ["safe", "suggestive", "erotica", "pornographic"],
                        "excludedTags": [],
                    }
                ]
            },
        )
        client.get(
            "/v1/manga",
            params={"ratings": "safe,suggestive,erotica,pornographic", "profile": profile},
            headers=AUTH,
        )
        assert captured["ratings"] == ["safe", "suggestive", "erotica", "pornographic"]
        removed = client.delete(f"/v1/profiles/{profile}", headers=AUTH)
        assert removed.status_code == 200
        listed = client.get("/v1/profiles", headers=AUTH).json()["profiles"]
        match = [item for item in listed if item["id"] == profile]
        assert match and match[0]["deleted"] is True


def test_search_respects_the_result_window(monkeypatch):
    captured = {}

    async def fake_search(self, title, lang, tags, limit, offset, langs, excluded, statuses, demographics, ratings, order_by):
        captured["limit"] = limit
        captured["offset"] = offset
        return {"total": 12000, "limit": limit, "offset": offset, "items": [{"id": "x"}]}

    monkeypatch.setattr(MangaClient, "search", fake_search)
    with TestClient(app) as client:
        near = client.get("/v1/manga", params={"offset": 9990, "limit": 40}, headers=AUTH)
        assert near.status_code == 200
        assert captured["offset"] == 9990
        assert captured["limit"] == 10
        captured.clear()
        past = client.get("/v1/manga", params={"offset": 10000, "limit": 24}, headers=AUTH)
        assert past.status_code == 200
        assert past.json()["items"] == []
        assert captured == {}


def test_high_quality_uses_original_at_home_files():
    client = MangaClient.__new__(MangaClient)
    meta = {
        "baseUrl": "https://uploads.mangadex.org",
        "hash": "abc",
        "data": ["full.jpg"],
        "dataSaver": ["small.jpg"],
    }
    assert client.page_url(meta, 0, "data") == "https://uploads.mangadex.org/data/abc/full.jpg"
    assert client.page_url(meta, 0, "saver") == "https://uploads.mangadex.org/data-saver/abc/small.jpg"
    listed = client.page_list("chapter", meta, "data")
    assert listed["quality"] == "data"
    assert listed["pages"][0]["url"].endswith("quality=data")
