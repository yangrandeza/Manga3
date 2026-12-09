"""Estado de perfis, biblioteca e leitura. O último updatedAt ganha."""

import json
import os
import re
import sqlite3
import threading
import time

_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.:-]{0,80}$")
_UUID = re.compile(r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
_KINDS = {"library", "progress", "mode", "settings"}


class SyncError(Exception):
    def __init__(self, message: str):
        super().__init__(message)
        self.message = message


def _now_ms() -> int:
    return int(time.time() * 1000)


def _check_id(value: str, label: str) -> str:
    text = (value or "").strip()
    if not _ID.match(text):
        raise SyncError("bad_id")
    return text


class SyncStore:
    def __init__(self, path: str):
        folder = os.path.dirname(path)
        if folder:
            os.makedirs(folder, exist_ok=True)
        self.conn = sqlite3.connect(path, check_same_thread=False)
        self.conn.row_factory = sqlite3.Row
        self.lock = threading.Lock()
        with self.lock:
            self.conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS profiles (
                    id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    color INTEGER NOT NULL DEFAULT 0,
                    emoji TEXT NOT NULL DEFAULT '',
                    updated_at INTEGER NOT NULL,
                    deleted INTEGER NOT NULL DEFAULT 0
                );
                CREATE TABLE IF NOT EXISTS items (
                    profile_id TEXT NOT NULL,
                    kind TEXT NOT NULL,
                    item_id TEXT NOT NULL,
                    payload TEXT NOT NULL,
                    updated_at INTEGER NOT NULL,
                    deleted INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY (profile_id, kind, item_id)
                );
                """
            )
            columns = [row[1] for row in self.conn.execute("PRAGMA table_info(profiles)")]
            if "pin_hash" not in columns:
                self.conn.execute("ALTER TABLE profiles ADD COLUMN pin_hash TEXT NOT NULL DEFAULT ''")
            self.conn.commit()

    def close(self) -> None:
        with self.lock:
            self.conn.close()

    def list_profiles(self) -> dict:
        with self.lock:
            rows = self.conn.execute(
                "SELECT id, name, color, emoji, updated_at, deleted, pin_hash FROM profiles ORDER BY name"
            ).fetchall()
        return {"profiles": [self._profile_row(row) for row in rows]}

    def merge_profiles(self, profiles: list) -> dict:
        if not isinstance(profiles, list) or len(profiles) > 40:
            raise SyncError("bad_profile_list")
        applied = []
        with self.lock:
            for raw in profiles:
                if not isinstance(raw, dict):
                    raise SyncError("bad_profile")
                pid = _check_id(str(raw.get("id") or ""), "Perfil")
                updated = self._stamp(raw.get("updatedAt"))
                current = self.conn.execute(
                    "SELECT updated_at FROM profiles WHERE id = ?", (pid,)
                ).fetchone()
                if current and int(current["updated_at"]) > updated:
                    applied.append({"id": pid, "applied": False})
                    continue
                name = str(raw.get("name") or "Perfil").replace("\n", " ").strip()[:40] or "Perfil"
                emoji = str(raw.get("emoji") or "")[:8]
                color = int(raw.get("color") or 0)
                deleted = 1 if raw.get("deleted") else 0
                pin_hash = str(raw.get("pinHash") or "")[:128]
                self.conn.execute(
                    """
                    INSERT INTO profiles (id, name, color, emoji, updated_at, deleted, pin_hash)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET
                        name = excluded.name,
                        color = excluded.color,
                        emoji = excluded.emoji,
                        updated_at = excluded.updated_at,
                        deleted = excluded.deleted,
                        pin_hash = excluded.pin_hash
                    """,
                    (pid, name, color, emoji, updated, deleted, pin_hash),
                )
                applied.append({"id": pid, "applied": True})
            self.conn.commit()
        return {"profiles": applied}

    def delete_profile(self, profile_id: str) -> bool:
        pid = _check_id(profile_id, "Perfil")
        now = _now_ms()
        with self.lock:
            row = self.conn.execute("SELECT updated_at FROM profiles WHERE id = ?", (pid,)).fetchone()
            if not row:
                return False
            stamp = max(now, int(row["updated_at"]) + 1)
            self.conn.execute(
                "UPDATE profiles SET deleted = 1, updated_at = ? WHERE id = ?",
                (stamp, pid),
            )
            self.conn.commit()
        return True

    def get_state(self, profile_id: str) -> dict:
        pid = _check_id(profile_id, "Perfil")
        with self.lock:
            self._ensure_profile(pid)
            rows = self.conn.execute(
                """
                SELECT kind, item_id, payload, updated_at, deleted
                FROM items WHERE profile_id = ?
                """,
                (pid,),
            ).fetchall()
        grouped = {kind: [] for kind in _KINDS}
        for row in rows:
            grouped.setdefault(row["kind"], []).append(self._item_row(row))
        return {
            "profileId": pid,
            "library": grouped.get("library", []),
            "progress": grouped.get("progress", []),
            "modes": grouped.get("mode", []),
            "settings": grouped.get("settings", []),
        }

    def merge_state(self, profile_id: str, body: dict) -> dict:
        pid = _check_id(profile_id, "Perfil")
        if not isinstance(body, dict):
            raise SyncError("bad_state")
        mapping = {
            "library": body.get("library") or [],
            "progress": body.get("progress") or [],
            "mode": body.get("modes") or [],
            "settings": body.get("settings") or [],
        }
        result = {}
        with self.lock:
            self._ensure_profile(pid)
            for kind, items in mapping.items():
                if not isinstance(items, list):
                    raise SyncError("bad_list")
                if len(items) > 2000:
                    raise SyncError("state_large")
                result[kind] = self._merge_kind(pid, kind, items)
            self.conn.commit()
        return {"profileId": pid, "applied": result}

    def _ensure_profile(self, pid: str) -> None:
        row = self.conn.execute("SELECT id FROM profiles WHERE id = ?", (pid,)).fetchone()
        if row:
            return
        self.conn.execute(
            """
            INSERT INTO profiles (id, name, color, emoji, updated_at, deleted)
            VALUES (?, 'Perfil', 0, '', ?, 0)
            """,
            (pid, _now_ms()),
        )

    def _merge_kind(self, pid: str, kind: str, items: list) -> list:
        applied = []
        for raw in items:
            if not isinstance(raw, dict):
                raise SyncError("bad_item")
            item_id = _check_id(str(raw.get("id") or ""), "Item")
            updated = self._stamp(raw.get("updatedAt"))
            current = self.conn.execute(
                """
                SELECT updated_at FROM items
                WHERE profile_id = ? AND kind = ? AND item_id = ?
                """,
                (pid, kind, item_id),
            ).fetchone()
            if current and int(current["updated_at"]) > updated:
                applied.append({"id": item_id, "applied": False})
                continue
            payload = dict(raw)
            encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
            if len(encoded) > 16000:
                raise SyncError("item_large")
            deleted = 1 if raw.get("deleted") else 0
            self.conn.execute(
                """
                INSERT INTO items (profile_id, kind, item_id, payload, updated_at, deleted)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(profile_id, kind, item_id) DO UPDATE SET
                    payload = excluded.payload,
                    updated_at = excluded.updated_at,
                    deleted = excluded.deleted
                """,
                (pid, kind, item_id, encoded, updated, deleted),
            )
            applied.append({"id": item_id, "applied": True})
        return applied

    def _stamp(self, value) -> int:
        try:
            stamp = int(value)
        except (TypeError, ValueError):
            raise SyncError("bad_updated") from None
        if stamp < 0 or stamp > 9_000_000_000_000:
            raise SyncError("bad_updated")
        return stamp

    def _profile_row(self, row) -> dict:
        return {
            "id": row["id"],
            "name": row["name"],
            "color": row["color"],
            "emoji": row["emoji"],
            "pinHash": row["pin_hash"] or "",
            "updatedAt": row["updated_at"],
            "deleted": bool(row["deleted"]),
        }

    def _item_row(self, row) -> dict:
        try:
            payload = json.loads(row["payload"])
        except json.JSONDecodeError:
            payload = {}
        if not isinstance(payload, dict):
            payload = {}
        payload["id"] = row["item_id"]
        payload["updatedAt"] = row["updated_at"]
        payload["deleted"] = bool(row["deleted"])
        return payload

    def content_policy(self, profile_id: str) -> dict | None:
        try:
            pid = _check_id(profile_id, "Perfil")
        except SyncError:
            return None
        with self.lock:
            row = self.conn.execute(
                """
                SELECT payload, deleted FROM items
                WHERE profile_id = ? AND kind = 'settings' AND item_id = 'default'
                """,
                (pid,),
            ).fetchone()
        if not row or int(row["deleted"]):
            return None
        try:
            payload = json.loads(row["payload"])
        except json.JSONDecodeError:
            return None
        if not isinstance(payload, dict):
            return None
        allowed = {"safe", "suggestive", "erotica", "pornographic"}
        ratings = [item for item in payload.get("ratings") or [] if item in allowed]
        excluded = []
        for item in payload.get("excludedTags") or []:
            text = str(item)
            if _UUID.match(text) and text not in excluded:
                excluded.append(text)
        if not ratings and not excluded:
            return None
        return {"ratings": ratings, "excluded": excluded}
