"""tests/web_smoke.py ARIGL_WEB SHELL_ARI PLAYWRIGHT: nicotina as an application of libcvc's
shell, in a web page, in headless Chromium (docs/COMPONENTS.md 3.12), as thistledown runs it
beside its hub app.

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


Then the cyberpcangel.com page, as nicotina-deploy.sh serves it: main.ari alone, its TX.WTF on
another origin (the stub with --cors), with the deploy's own Content-Security-Policy. Signed in,
nicotina's live updates connect to the site's socket, and the console shows no CSP violation (a
socket the CSP didn't name left Firefox with a blank page, 2026-12-06). And once more with a CSP
that refuses the socket: nicotina stays signed in, shows the feed, and asks what's new every
30 s instead.

What the stub saw is the evidence (its request log, one JSON line a request). PLAYWRIGHT is a
cvcpkg prefix with `playwright`, its `nodejs22` and `playwright-chromium-headless-shell`
(`cvcpkg install playwright playwright-chromium-headless-shell`): tests/web_page.js drives the page
on that node with that Playwright and its headless Chromium (arigl-web needs JSPI: Chromium 137+;
1.64's is 156). The python needs nothing but its standard library. WEB_SMOKE_OUT names a directory
for the log, a screenshot and the page's output. Exits 0 when every check passes.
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


class Page:
    """The page in headless Chromium, through tests/web_page.js on the prefix's node."""

    def __init__(self, prefix: str, stderr) -> None:
        self.proc = subprocess.Popen([os.path.join(prefix, "bin", "node"),
                                      os.path.join(HERE, "web_page.js"), prefix],
                                     stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=stderr,
                                     text=True)
        self.version = self._reply()

    def _reply(self):
        line = self.proc.stdout.readline()
        if not line:
            raise RuntimeError(f"tests/web_page.js exited ({self.proc.wait()})")
        r = json.loads(line)
        if not r.get("ok"):
            raise RuntimeError("tests/web_page.js: " + str(r.get("error")))
        return r.get("value")

    def __call__(self, op: str, **kw):
        self.proc.stdin.write(json.dumps({"op": op, **kw}) + "\n")
        self.proc.stdin.flush()
        return self._reply()

    def close(self) -> None:
        try:
            self("close")
        except (OSError, RuntimeError, ValueError):
            pass
        try:
            self.proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            self.proc.kill()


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


def wait_port(port: int) -> None:
    for _ in range(100):
        try:
            socket.create_connection(("127.0.0.1", port), timeout=0.2).close()
            return
        except OSError:
            time.sleep(0.1)


def deployed(page, arigl_web: str, work: str, out: str, refused: bool = False) -> None:
    """The cyberpcangel.com page: main.ari alone, its TX.WTF on another origin (CORS), and served
    with the CSP deploy/cyberpcangel/nicotina-deploy.sh gives it. Signed in, nicotina's live
    updates must reach the site's socket with no CSP violation: Firefox refused one an https://
    source didn't name and stopped with a blank page (2026-12-06); Chromium refuses it too,
    saying so in the console, which this checks."""
    pa, pb = free_port(), free_port()
    origin, site = f"http://127.0.0.1:{pa}", f"http://localhost:{pb}"
    d = os.path.join(work, "deployed-refused" if refused else "deployed")
    shutil.copytree(arigl_web, d)
    shutil.copytree(os.path.join(REPO, "share", "nicotina"), d, dirs_exist_ok=True)
    with open(os.path.join(d, "ariadne.config.json"), "w") as f:
        json.dump({"title": "nicotina", "src": "main.ari", "src_param": False,
                   "flags": ["--net-allow", site], "args": ["--instance", site]}, f)
    csp = subprocess.run(["bash", os.path.join(REPO, "deploy", "cyberpcangel", "nicotina-deploy.sh"),
                          "--print-csp", site], capture_output=True, text=True, check=True).stdout.strip()
    if refused:  # the CSP the pages had before 2026-12-06: the site's socket not named
        csp = csp.replace(" ws://" + site[len("http://"):], "")
    tag = "deployed-refused" if refused else "deployed"
    log_a, log_b = os.path.join(out, tag + "-page.log"), os.path.join(out, tag + "-site.log")
    stub = os.path.join(HERE, "stub_txwtf.py")
    procs = [subprocess.Popen([sys.executable, "-I", "-B", stub, "--port", str(pa), "--web", d,
                               "--web-csp", csp, "--log", log_a],
                              stderr=open(os.path.join(out, tag + "-page.stderr"), "w")),
             subprocess.Popen([sys.executable, "-I", "-B", stub, "--cors", "--port", str(pb),
                               "--log", log_b],
                              stderr=open(os.path.join(out, tag + "-site.stderr"), "w"))]
    try:
        wait_port(pa)
        wait_port(pb)
        before = len(page("console"))
        page("goto", url=f"{origin}/web/")
        page("wait_for_function", expr="window.ariadneWeb && window.ariadneWeb.state !== 'loading'",
             timeout=180_000)
        time.sleep(3)
        page("type", text="ada", delay=40)
        page("press", key="Tab")
        page("type", text=stub_txwtf.PASSWORD, delay=40)
        for at in SIGN_IN:
            page("click", x=at[0], y=at[1])
            if wait_for(log_b, lambda r: r.get("path") == "/user/login", 5):
                break
        if not refused:
            check(wait_for(log_b, lambda r: r.get("path") == "/user/login" and r.get("status") == 200, 30),
                  "the cyberpcangel.com page, its TX.WTF on another origin: signed in")
            check(wait_for(log_b, lambda r: r.get("path") == "/ws/events" and r.get("status") == 101
                           and r.get("user") == "ada", 30),
                  "... its live updates connect to the site's socket, through the deploy's CSP")
            lines = page("console")[before:]
            violations = [l for l in lines if "Content Security Policy" in l
                          or "Content-Security-Policy" in l or "Refused to connect" in l]
            check(not violations, "... with no CSP violation"
                  + ("" if not violations else ": " + violations[0][:200]))
        else:
            # A CSP that refuses the socket: signed in all the same, the feed, and what's new asked
            # every 30 s instead (Chromium refuses it quietly; Firefox throws, transfix/libcvc#1750).
            check(wait_for(log_b, lambda r: str(r.get("path", "")).startswith("/social/timeline/home")
                           and r.get("user") == "ada", 30),
                  "a CSP that refuses the site's socket: signed in, ada's feed all the same")
            check(not any(r.get("path") == "/ws/events" for r in seen(log_b)),
                  "... no socket reached the site")
            asked = lambda: sum(1 for r in seen(log_b) if r.get("path") == "/notifications/count")
            first = asked()
            time.sleep(35)
            check(asked() > first, f"... what's new asked again within 35 s ({first}, then {asked()})")
        state = page("evaluate", expr="window.ariadneWeb ? window.ariadneWeb.state : 'none'")
        check(state == "running", f"... and the page still running (state: {state})")
        page("screenshot", path=os.path.join(out, tag + ".png"))
    finally:
        for q in procs:
            q.terminate()


def main() -> int:
    if len(sys.argv) != 4:
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        return 2
    arigl_web, shell_ari, playwright = sys.argv[1], sys.argv[2], sys.argv[3]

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
    page = None
    try:
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", port), timeout=0.2).close()
                break
            except OSError:
                time.sleep(0.1)
        page = Page(playwright, open(os.path.join(out, "browser.stderr"), "w"))
        print(f"headless Chromium {page.version}", flush=True)
        page("goto", url=f"{origin}/web/")
        page("wait_for_function", expr="window.ariadneWeb && window.ariadneWeb.state !== 'loading'",
             timeout=180_000)
        state = page("evaluate", expr="window.ariadneWeb ? window.ariadneWeb.state : 'none'")
        check(state == "running", f"the page runs the shell (state: {state})")

        check(wait_for(log, lambda r: r.get("path") == "/social/site-info", 60),
              "nicotina asks the page's own site, shell_entry.json's, for its page")

        # The form opens with its Username field focused: keys alone, as a person types them
        # (no coordinates: the page's scale differs by release and display).
        time.sleep(3)  # the page's loading cover goes, and the canvas takes keys
        page("type", text="ada", delay=40)
        page("press", key="Tab")
        page("type", text=stub_txwtf.PASSWORD, delay=40)
        # Sign in, where an 800x600 page draws it: libcvc 4.0.12's size, then 4.0.11's (a
        # field there, harmless here). Each click waits to see the stub asked to sign in.
        for at in SIGN_IN:
            page("click", x=at[0], y=at[1])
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

        warnings = page("evaluate",
                        expr="window.ariadneWeb ? window.ariadneWeb.warnings : []") or []
        other = [w for w in warnings if "optional requirement" not in str(w)]
        check(not other, "no warning but the host's optional requirements"
              + ("" if not other else ": " + " | ".join(map(str, other[:3]))))
        page("screenshot", path=os.path.join(out, "page.png"))
        with open(os.path.join(out, "page-output.txt"), "w") as f:
            f.write("\n".join(page("evaluate",
                                   expr="window.ariadneWeb ? window.ariadneWeb.log : []") or []))

        deployed(page, arigl_web, work, out)
        deployed(page, arigl_web, work, out, refused=True)
    finally:
        stub.terminate()
        if page:
            try:
                console = page("console")
            except (OSError, RuntimeError, ValueError):
                console = []
            page.close()
            with open(os.path.join(out, "console.txt"), "w") as f:
                f.write("\n".join(console))
        shutil.rmtree(work, ignore_errors=True)
    failed = sum(1 for ok, _ in results if not ok)
    print(f"\n{len(results) - failed} passed, {failed} failed; outputs in {out}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
