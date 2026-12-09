#!/usr/bin/env python3
"""Sobe o proxy e prova cada endpoint contra a API real do MangaDex."""

import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.abspath(__file__))
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)


def fail(message):
    print("FALHOU:", message, file=sys.stderr)
    raise SystemExit(1)


def request(url, token=None, timeout=60, method=None, payload=None, basic=None, legacy=False):
    headers = {"Accept": "*/*"}
    if token and not legacy:
        headers["X-App-Password"] = token
    if token and legacy:
        headers["X-Proxy-Token"] = token
    if basic is not None:
        raw = base64.b64encode(("leitor:" + basic).encode("utf-8")).decode("ascii")
        headers["Authorization"] = "Basic " + raw
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
        if method is None:
            method = "PUT"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as response:
            return response.status, dict(response.headers), response.read()
    except urllib.error.HTTPError as exc:
        return exc.code, dict(exc.headers), exc.read()


def header(headers, name):
    for key, value in headers.items():
        if str(key).lower() == name.lower():
            return value
    return ""


def json_body(status, body, expected=200):
    if status != expected:
        fail(f"HTTP {status}, esperava {expected}: {body[:300]!r}")
    try:
        return json.loads(body.decode("utf-8"))
    except json.JSONDecodeError:
        fail(f"JSON inválido: {body[:300]!r}")


def wait_health(base, proc, log_path):
    deadline = time.monotonic() + 20
    last = ""
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            fail("o servidor encerrou cedo:\n" + open(log_path, encoding="utf-8", errors="replace").read()[-2000:])
        try:
            status, _headers, body = request(base + "/health", timeout=3)
            if status == 200 and b'"ok"' in body:
                return
            last = body[:200]
        except Exception as exc:
            last = str(exc)
        time.sleep(0.3)
    fail("timeout no /health: " + str(last))


def offline_checks():
    from app.mangadex import pick_localized, pick_title
    from app.tags_i18n import tag_name

    if tag_name("Action", "pt-br") != "Ação":
        fail("tradução de tag")
    if pick_localized({"en": "Hello", "pt-br": "Olá"}, "pt-br") != "Olá":
        fail("fallback de idioma")
    title = pick_title({"title": {"ja-ro": "Naruto"}, "altTitles": [{"pt-br": "Naruto"}]}, "pt-br")
    if title != "Naruto":
        fail("título " + title)
    print("ok  checagens locais")


def find_readable(base, token, items):
    for item in items:
        manga_id = item["id"]
        query = urllib.parse.urlencode({"lang": "en", "limit": "15", "offset": "0", "order": "asc"})
        status, _headers, body = request(f"{base}/v1/manga/{manga_id}/chapters?{query}", token)
        payload = json_body(status, body)
        for chapter in payload.get("chapters") or []:
            if chapter.get("readable") and int(chapter.get("pages") or 0) > 0:
                return item, chapter, payload
    return None, None, None


def run_live(base, token):
    status, _headers, body = request(base + "/health")
    health = json_body(status, body)
    if health.get("ok") is not True:
        fail("health sem ok")
    print("ok  GET /health")

    status, _headers, body = request(base + "/v1/tags?lang=pt-br")
    if status != 401:
        fail(f"sem senha deveria ser 401, veio {status}")
    print("ok  GET /v1/tags sem senha -> 401")
    run_sync(base, token)

    status, _headers, body = request(base + "/v1/tags?lang=pt-br", token)
    tags = json_body(status, body)
    names = [tag.get("name") for tag in tags.get("tags") or []]
    if len(names) < 50 or "Ação" not in names:
        fail(f"tags inesperadas: {len(names)} amostra={names[:8]}")
    if any(tag.get("group") == "genre" and not tag.get("groupLabel") for tag in tags["tags"]):
        fail("tag sem groupLabel")
    print(f"ok  GET /v1/tags ({len(names)})")

    for lang in ("pt-br", "en", "es"):
        query = urllib.parse.urlencode({"title": "naruto", "lang": lang, "limit": "5", "offset": "0"})
        status, _headers, body = request(f"{base}/v1/manga?{query}", token)
        page = json_body(status, body)
        if "items" not in page or "total" not in page:
            fail(f"busca {lang} sem items")
        if len(body) > 80_000:
            fail(f"busca {lang} grande demais: {len(body)} bytes")
        print(f"ok  GET /v1/manga busca {lang} total={page['total']} n={len(page['items'])}")

    query = urllib.parse.urlencode({"title": "chainsaw man", "lang": "en", "limit": "5"})
    status, _headers, body = request(f"{base}/v1/manga?{query}", token)
    search = json_body(status, body)
    card, chapter, chapter_page = find_readable(base, token, search.get("items") or [])
    if not card:
        query = urllib.parse.urlencode({"title": "yotsuba", "lang": "en", "limit": "5"})
        status, _headers, body = request(f"{base}/v1/manga?{query}", token)
        search = json_body(status, body)
        card, chapter, chapter_page = find_readable(base, token, search.get("items") or [])
    if not card or not chapter:
        fail("nenhum capítulo legível na busca")
    print(f"ok  capítulo legível {chapter['id']} págs={chapter['pages']}")

    status, _headers, body = request(f"{base}/v1/manga/{card['id']}?lang=en", token)
    detail = json_body(status, body)
    for key in ("id", "title", "synopsis", "cover", "authors", "tags", "status"):
        if key not in detail:
            fail(f"detalhe sem {key}")
    if "biography" in body.decode("utf-8", errors="replace").lower():
        fail("detalhe vazou biografia")
    if len(body) > 100_000:
        fail(f"detalhe grande demais: {len(body)}")
    if not detail["cover"] or not str(detail["cover"]).startswith("/v1/cover/"):
        fail("capa não passa pelo proxy: " + str(detail["cover"]))
    print(f"ok  GET /v1/manga/{{id}} {detail['title']!r}")

    if chapter_page is None or "chapters" not in chapter_page:
        fail("lista de capítulos")
    if len(json.dumps(chapter_page).encode()) > 200_000:
        fail("capítulos grandes demais")
    print(f"ok  GET /v1/manga/{{id}}/chapters total={chapter_page['total']}")

    status, _headers, body = request(f"{base}/v1/chapter/{chapter['id']}/pages", token)
    pages = json_body(status, body)
    if not pages.get("pages") or pages.get("count", 0) < 1:
        fail("sem páginas: " + body[:200].decode("utf-8", errors="replace"))
    first = pages["pages"][0]
    if first.get("index") != 0 or not str(first.get("url", "")).startswith("/v1/page/"):
        fail("URL de página não passa pelo proxy: " + str(first))
    print(f"ok  GET /v1/chapter/{{id}}/pages count={pages['count']}")

    status, headers, body = request(base + detail["cover"], token, timeout=60)
    if status != 200 or not body.startswith(b"\xff\xd8"):
        fail(f"capa HTTP {status} tipo={header(headers, 'Content-Type')} magic={body[:8]!r}")
    if "max-age" not in header(headers, "Cache-Control"):
        fail("capa sem Cache-Control: " + repr(list(headers)))
    print(f"ok  GET capa {len(body)} bytes {header(headers, 'Content-Type')}")

    status, _headers, body = request(base + detail["cover"], timeout=60)
    if status != 401:
        fail(f"capa sem senha deveria ser 401, veio {status}")
    print("ok  capa sem senha -> 401")
    status, _headers, body = request(base + detail["cover"], basic=token, timeout=60)
    if status != 200 or not body.startswith(b"\xff\xd8"):
        fail(f"capa com Basic HTTP {status} magic={body[:8]!r}")
    print("ok  capa com Authorization Basic")

    status, headers, body = request(base + first["url"], token, timeout=90)
    if status != 200 or not body.startswith(b"\xff\xd8"):
        fail(f"página HTTP {status} tipo={header(headers, 'Content-Type')} magic={body[:12]!r} corpo={body[:120]!r}")
    if "max-age" not in header(headers, "Cache-Control"):
        fail("página sem Cache-Control: " + repr(list(headers)))
    print(f"ok  GET página dataSaver {len(body)} bytes {header(headers, 'Content-Type')}")

    status, _headers, body = request(
        f"{base}/v1/manga/{card['id']}/chapters?langs=pt-br,en&order=asc&limit=5",
        token,
    )
    both = json_body(status, body)
    if "chapters" not in both:
        fail("capítulos com dois idiomas")
    print(f"ok  capítulos langs=pt-br,en n={len(both['chapters'])}")

    status, headers, body = request(base + first["url"] + "&quality=data", token, timeout=90)
    if "quality=" not in first["url"]:
        status, headers, body = request(base + first["url"] + "?quality=data", token, timeout=90)
    if status != 200 or not body.startswith(b"\xff\xd8"):
        fail(f"página alta HTTP {status} magic={body[:8]!r}")
    print(f"ok  GET página quality=data {len(body)} bytes")

    status, _headers, body = request(f"{base}/v1/updates?ids={card['id']}&langs=en", token)
    updates = json_body(status, body)
    if not updates.get("items"):
        fail("updates vazio")
    print(f"ok  GET /v1/updates chapter={updates['items'][0].get('chapter')}")

    status, _headers, body = request(base + "/v1/manga/nao-e-uuid", token)
    if status != 400:
        fail(f"uuid inválido deveria ser 400, veio {status}")
    print("ok  id inválido -> 400")


def run_sync(base, password):
    status, _headers, body = request(base + "/v1/profiles", basic=password)
    listed = json_body(status, body)
    if "profiles" not in listed:
        fail("lista de perfis")
    print("ok  GET /v1/profiles com Basic")

    status, _headers, body = request(base + "/v1/profiles", legacy=True, token=password)
    json_body(status, body)
    print("ok  GET /v1/profiles com X-Proxy-Token legado")

    pid = "11111111-1111-4111-8111-111111111111"
    status, _headers, body = request(
        base + "/v1/profiles",
        password,
        payload={
            "profiles": [
                {"id": pid, "name": "Perfil 1", "color": 1, "emoji": "", "updatedAt": 1000, "deleted": False}
            ]
        },
    )
    put = json_body(status, body)
    if not put["profiles"][0]["applied"]:
        fail("perfil não gravado")

    request(
        base + "/v1/profiles",
        password,
        payload={"profiles": [{"id": pid, "name": "Velho", "color": 1, "emoji": "", "updatedAt": 500}]},
    )
    status, _headers, body = request(base + "/v1/profiles", password)
    found = {item["id"]: item for item in json_body(status, body)["profiles"]}
    if found[pid]["name"] != "Perfil 1":
        fail("perfil antigo sobrescreveu o novo")

    request(
        base + "/v1/profiles",
        password,
        payload={"profiles": [{"id": pid, "name": "Perfil 2", "color": 2, "emoji": "", "updatedAt": 2000}]},
    )
    status, _headers, body = request(base + "/v1/profiles", password)
    found = {item["id"]: item for item in json_body(status, body)["profiles"]}
    if found[pid]["name"] != "Perfil 2":
        fail("perfil novo não venceu")
    print("ok  PUT /v1/profiles last-write-wins")

    manga = "22222222-2222-4222-8222-222222222222"
    chapter = "33333333-3333-4333-8333-333333333333"
    status, _headers, body = request(
        base + "/v1/profiles/" + pid + "/state",
        password,
        payload={
            "library": [{"id": manga, "title": "Um", "cover": "/v1/cover/x", "updatedAt": 1000}],
            "progress": [
                {
                    "id": chapter,
                    "mangaId": manga,
                    "page": 2,
                    "pageCount": 10,
                    "read": False,
                    "updatedAt": 1000,
                }
            ],
            "modes": [{"id": manga, "readingMode": "rtl", "updatedAt": 1000}],
            "settings": [{"id": "default", "readingMode": "rtl", "updatedAt": 1000}],
        },
    )
    json_body(status, body)
    request(
        base + "/v1/profiles/" + pid + "/state",
        password,
        payload={"library": [{"id": manga, "title": "Velho", "updatedAt": 100}]},
    )
    status, _headers, body = request(base + "/v1/profiles/" + pid + "/state", password)
    state = json_body(status, body)
    titles = {item["id"]: item.get("title") for item in state["library"]}
    if titles.get(manga) != "Um":
        fail("estado antigo sobrescreveu o novo: " + str(titles))
    request(
        base + "/v1/profiles/" + pid + "/state",
        password,
        payload={"progress": [{"id": chapter, "mangaId": manga, "page": 9, "pageCount": 10, "read": True, "updatedAt": 3000}]},
    )
    status, _headers, body = request(base + "/v1/profiles/" + pid + "/state", password)
    state = json_body(status, body)
    pages = {item["id"]: item for item in state["progress"]}
    if pages[chapter]["page"] != 9 or not pages[chapter]["read"]:
        fail("progresso não atualizou")
    print("ok  GET/PUT /v1/profiles/{id}/state")

    status, _headers, body = request(base + "/v1/profiles/" + pid, password, method="DELETE")
    json_body(status, body)
    status, _headers, body = request(base + "/v1/profiles", password)
    found = {item["id"]: item for item in json_body(status, body)["profiles"]}
    if not found[pid]["deleted"]:
        fail("perfil não foi apagado")
    print("ok  DELETE /v1/profiles/{id}")


def main():
    offline_checks()
    port = "18095"
    token = "smoke-pass"
    cache = tempfile.mkdtemp(prefix="md3-smoke-")
    log_path = os.path.join(cache, "server.log")
    env = os.environ.copy()
    env.pop("PROXY_TOKEN", None)
    env.update(
        {
            "PORT": port,
            "APP_PASSWORD": token,
            "PROXY_TOKEN": "",
            "CACHE_DIR": cache,
            "DATA_DIR": cache,
            "IMAGE_CACHE_MAX_MB": "64",
            "ATHOME_FORCE_443": "1",
            "PYTHONUNBUFFERED": "1",
        }
    )
    log_file = open(log_path, "w", encoding="utf-8")
    proc = subprocess.Popen(
        [
            sys.executable,
            "-m",
            "uvicorn",
            "app.main:app",
            "--host",
            "127.0.0.1",
            "--port",
            port,
            "--log-level",
            "info",
        ],
        cwd=ROOT,
        env=env,
        stdout=log_file,
        stderr=subprocess.STDOUT,
    )
    base = f"http://127.0.0.1:{port}"
    try:
        wait_health(base, proc, log_path)
        run_live(base, token)
    except SystemExit:
        print("--- log do servidor ---")
        log_file.flush()
        print(open(log_path, encoding="utf-8", errors="replace").read()[-4000:])
        raise
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
        log_file.close()
    print("SMOKE OK")


if __name__ == "__main__":
    main()
