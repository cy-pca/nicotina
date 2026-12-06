"""tests/web_smoke.py ARIGL_WEB SHELL_ARI: nicotina as an application of libcvc's shell, in a web
page, in headless Chromium (docs/COMPONENTS.md 3.12), as thistledown runs it beside its hub app.

ARIGL_WEB is arigl-web's share/arigl-web; SHELL_ARI is libcvc's components/shell.ari, the one the
same release installs beside ari. The test stages a page as a site would: arigl-web, the shell as
the page's document, a catalog of nicotina's main.ari (no argv: the site comes from
nicotina/shell_entry.json) and a second application, tests/fixtures/web_peer.ari, that shares the
shell's credentials and nothing else. tests/stub_txwtf.py serves the page and TX.WTF on one origin
(--web). In the browser:

  - the page runs, with no warning but the host's optional requirements;
  - nicotina asks the page's own site for its page (GET /social/site-info): shell_entry.json's;
  - signing in on nicotina's form (ada) gets a token, and nicotina loads ada's feed with it;
  - the other application, which never signs in, asks who it is with nicotina's credential and
    is answered as ada: one sign-in for both.

What the stub saw is the evidence (its request log, one JSON line a request). Run with a python
that has playwright 1.55+ and its chromium-headless-shell (arigl-web needs JSPI: Chromium 137+).
WEB_SMOKE_OUT names a directory for the log, a screenshot and the page's output. Exits 0 when
every check passes.
"""

from __future__ import annotations

import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import stub_txwtf  # noqa: E402  (PASSWORD, the stub's users' password)

# Where nicotina's Sign in button is drawn in an 800x600 page, by release (the form's first field
# has the keys, so only the button needs a place): libcvc 4.0.12, 4.0.11.
SIGN_IN = [(56, 238), (42, 186)]

results: list[tuple[bool, str]] = []


def check(ok: bool, name: str) -> None:
    results.append((ok, name))
    print(("ok    " if ok else "FAIL  ") + name, flush=True)


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def stage(page: str, arigl_web: str, shell_ari: str, origin: str) -> None:
    shutil.copytree(arigl_web, page)
    shutil.copytree(os.path.join(REPO, "share", "nicotina"), os.path.join(page, "nicotina"))
    with open(os.path.join(page, "nicotina", "shell_entry.json"), "w") as f:
        json.dump({"instance": origin}, f)
    shutil.copy(shell_ari, os.path.join(page, "shell.ari"))
    shutil.copy(os.path.join(HERE, "fixtures", "web_peer.ari"), os.path.join(page, "peer.ari"))
    with open(os.path.join(page, "apps.json"), "w") as f:
        json.dump({"demos": [
            {"slug": "nicotina", "title": "nicotina", "desc": "a TX.WTF client", "doc": "nicotina/main.ari"},
            {"slug": "peer", "title": "Peer", "desc": "beside nicotina", "doc": "peer.ari"}]}, f)
    docs = sorted(os.path.relpath(os.path.join(d, n), page).replace(os.sep, "/")
                  for d, _, names in os.walk(os.path.join(page, "nicotina")) for n in names
                  if n.endswith(".ari"))
    with open(os.path.join(page, "ariadne.config.json"), "w") as f:
        json.dump({"title": "nicotina web smoke", "src": "shell.ari", "src_param": False,
                   "flags": ["--net"],
                   "args": ["--catalog", "apps.json", "--open", "nicotina,peer"],
                   "preload": ["apps.json", "peer.ari", "nicotina/shell_entry.json"] + docs}, f)


def seen(log: str) -> list[dict]:
    out = []
    try:
        with open(log) as f:
            for line in f:
                try:
                    out.append(json.loads(line))
                except ValueError:
                    pass
    except OSError:
        pass
    return out


def wait_for(log: str, pred, seconds: float) -> bool:
    end = time.time() + seconds
    while time.time() < end:
        if any(pred(r) for r in seen(log)):
            return True
        time.sleep(0.5)
    return False


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        return 2
    arigl_web, shell_ari = sys.argv[1], sys.argv[2]
    from playwright.sync_api import sync_playwright

    out = os.environ.get("WEB_SMOKE_OUT") or tempfile.mkdtemp(prefix="nicotina-web-smoke.")
    os.makedirs(out, exist_ok=True)
    work = tempfile.mkdtemp(prefix="nicotina-web.")
    port = free_port()
    origin = f"http://127.0.0.1:{port}"
    page_dir = os.path.join(work, "page")
    stage(page_dir, arigl_web, shell_ari, origin)
    log = os.path.join(out, "stub.log")
    stub = subprocess.Popen([sys.executable, "-I", "-B", os.path.join(HERE, "stub_txwtf.py"),
                             "--port", str(port), "--web", page_dir, "--log", log],
                            stderr=open(os.path.join(out, "stub.stderr"), "w"))
    console: list[str] = []
    try:
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", port), timeout=0.2).close()
                break
            except OSError:
                time.sleep(0.1)
        with sync_playwright() as pw:
            browser = pw.chromium.launch(headless=True)
            page = browser.new_page(viewport={"width": 800, "height": 600})
            page.on("console", lambda m: console.append(m.text))
            page.goto(f"{origin}/web/")
            try:
                page.wait_for_function("window.ariadneWeb && window.ariadneWeb.state !== 'loading'",
                                       timeout=180_000)
            except Exception:
                pass
            state = page.evaluate("window.ariadneWeb ? window.ariadneWeb.state : 'none'")
            check(state == "running", f"the page runs the shell (state: {state})")

            check(wait_for(log, lambda r: r.get("path") == "/social/site-info", 60),
                  "nicotina asks the page's own site, shell_entry.json's, for its page")

            # The form opens with its Username field focused: keys alone, as a person types them
            # (no coordinates: the page's scale differs by release and display).
            time.sleep(3)  # the page's loading cover goes, and the canvas takes keys
            page.keyboard.type("ada", delay=40)
            page.keyboard.press("Tab")
            page.keyboard.type(stub_txwtf.PASSWORD, delay=40)
            # Sign in, where an 800x600 page draws it: libcvc 4.0.12's size, then 4.0.11's (a
            # field there, harmless here). Each click waits to see the stub asked to sign in.
            for at in SIGN_IN:
                page.mouse.click(*at)
                if wait_for(log, lambda r: r.get("path") == "/user/login", 5):
                    break
            check(wait_for(log, lambda r: r.get("path") == "/user/login" and r.get("status") == 200, 30),
                  "signing in on nicotina's form: TX.WTF gives a token")
            check(wait_for(log, lambda r: str(r.get("path", "")).startswith("/social/timeline/home")
                           and r.get("user") == "ada", 30),
                  "... nicotina loads ada's feed with it")
            check(wait_for(log, lambda r: r.get("path") == "/user/?from=peer" and r.get("user") == "ada", 30),
                  "the application beside it, never signed in, is ada with nicotina's credential")
            logins = sum(1 for r in seen(log) if r.get("path") == "/user/login")
            check(logins == 1, f"... with one sign-in (TX.WTF saw {logins})")

            warnings = page.evaluate("window.ariadneWeb ? window.ariadneWeb.warnings : []") or []
            other = [w for w in warnings if "optional requirement" not in str(w)]
            check(not other, "no warning but the host's optional requirements"
                  + ("" if not other else ": " + " | ".join(map(str, other[:3]))))
            page.screenshot(path=os.path.join(out, "page.png"))
            with open(os.path.join(out, "page-output.txt"), "w") as f:
                f.write("\n".join(page.evaluate("window.ariadneWeb ? window.ariadneWeb.log : []") or []))
            browser.close()
    finally:
        stub.terminate()
        with open(os.path.join(out, "console.txt"), "w") as f:
            f.write("\n".join(console))
        shutil.rmtree(work, ignore_errors=True)
    failed = sum(1 for ok, _ in results if not ok)
    print(f"\n{len(results) - failed} passed, {failed} failed; outputs in {out}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
