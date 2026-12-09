import os

os.environ.setdefault("APP_PASSWORD", "test-pass")
os.environ.setdefault("DATA_DIR", "/tmp/mangadex3-pytest")
os.environ.setdefault("CACHE_DIR", "/tmp/mangadex3-pytest-cache")

import pytest

from app.config import assert_password_configured
from app.policy import resolve_content_filter
from app.syncstore import SyncStore


def test_refuses_missing_or_short_password(monkeypatch):
    monkeypatch.setenv("APP_PASSWORD", "")
    monkeypatch.setenv("PROXY_TOKEN", "")
    with pytest.raises(SystemExit, match="at least 8 characters"):
        assert_password_configured()
    monkeypatch.setenv("APP_PASSWORD", "short")
    with pytest.raises(SystemExit, match="at least 8 characters"):
        assert_password_configured()
    monkeypatch.setenv("APP_PASSWORD", "long-enough")
    assert_password_configured()


def test_stored_ratings_cannot_be_widened():
    chosen, excluded = resolve_content_filter(
        ["safe", "suggestive"],
        ["11111111-1111-1111-1111-111111111111"],
        ["safe", "suggestive", "erotica", "pornographic"],
        ["22222222-2222-2222-2222-222222222222"],
        ("safe", "suggestive", "erotica"),
    )
    assert chosen == ["safe", "suggestive"]
    assert excluded == [
        "11111111-1111-1111-1111-111111111111",
        "22222222-2222-2222-2222-222222222222",
    ]


def test_missing_request_uses_profile_or_default():
    guest, _ = resolve_content_filter(["safe", "suggestive"], [], None, [], ("safe", "suggestive", "erotica"))
    assert guest == ["safe", "suggestive"]
    fallback, _ = resolve_content_filter(None, [], None, [], ("safe", "suggestive", "erotica"))
    assert "pornographic" not in fallback
    assert "erotica" in fallback


def test_policy_roundtrip(tmp_path):
    store = SyncStore(str(tmp_path / "sync.sqlite"))
    store.merge_profiles([{"id": "reader", "name": "Reader", "updatedAt": 10}])
    store.merge_state(
        "reader",
        {
            "settings": [
                {
                    "id": "default",
                    "updatedAt": 11,
                    "ratings": ["safe", "suggestive"],
                    "excludedTags": ["aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"],
                }
            ]
        },
    )
    policy = store.content_policy("reader")
    assert policy["ratings"] == ["safe", "suggestive"]
    assert policy["excluded"] == ["aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"]
    assert store.content_policy("ausente") is None
    store.close()
