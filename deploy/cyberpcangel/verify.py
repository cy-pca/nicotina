#!/usr/bin/env python3
"""Check the live cyberpcangel.com sites against a staged payload.

    deploy/cyberpcangel/verify.py PAYLOAD [BASE_URL]

PAYLOAD is stage.sh's OUT. For each site it has (nicotina, nicotina-term, and nicotina-pixels when
stage.sh made it) every staged file must be served byte for byte, uncompressed, with the page's Content-Security-Policy; the site's directory
URL must serve its page (index.html, or ari.html for the terminal), and the URL without the
trailing slash must redirect to it. cvc-image-worker.js and cvc-audio-worklet.js, where stage.sh
staged them, must be served as JavaScript, and the CSP must let the page load them. Python's urllib
only (the CI runner's curl is broken).
"""
import json
import pathlib
import sys
import urllib.error
import urllib.request

PAGES = {"nicotina": "index.html", "nicotina-term": "ari.html", "nicotina-pixels": "ari.html"}
# The files a page's module loads by name from beside its .js, and the CSP directives that decide
# whether it may, in fallback order: a worker's worker-src, an AudioWorklet's (addModule) script-src.
BESIDE = {"cvc-image-worker.js": ("worker-src", "child-src", "script-src", "default-src"),
          "cvc-audio-worklet.js": ("script-src", "default-src")}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def get(url, follow=True):
    req = urllib.request.Request(url, headers={"Accept-Encoding": "identity",
                                               "Cache-Control": "no-cache"})
    opener = urllib.request.build_opener() if follow else urllib.request.build_opener(NoRedirect)
    try:
        with opener.open(req, timeout=60) as r:
            return r.status, r.headers, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.headers, b""


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    payload = pathlib.Path(sys.argv[1])
    base = (sys.argv[2] if len(sys.argv) == 3 else "https://cyberpcangel.com").rstrip("/")
    ok = True

    def check(cond, what):
        nonlocal ok
        print(f"  {'OK  ' if cond else 'FAIL'} {what}")
        ok = ok and cond

    for site, page in PAGES.items():
        root = payload / site
        if site == "nicotina-pixels" and not root.is_dir():
            continue  # stage.sh makes it only from an arigl-web with xterm.js's image addon
        print(f"{base}/{site}/")
        status, headers, body = get(f"{base}/{site}/")
        check(status == 200 and body == (root / page).read_bytes(), f"/{site}/ serves {page}")
        csp = headers.get("Content-Security-Policy", "")
        check("'wasm-unsafe-eval'" in csp, "Content-Security-Policy set")
        # Without media-src the players' <video> and <audio> fall back to default-src 'self', and
        # Chrome refuses every attachment from the instance ("Media load rejected by URL safety
        # check").
        check("media-src 'self' blob:" in csp, "Content-Security-Policy lets video and audio play")
        # Each site the page config lets the document reach (--net-allow) must be in the CSP's
        # connect-src and media-src too, or the browser blocks it: the Site combo would offer a
        # site the page can't sign in to.
        directives = {d.split()[0]: d.split()[1:] for d in csp.split(";") if d.split()}
        flags = json.loads((root / "ariadne.config.json").read_text())["flags"]
        allowed = [flags[i + 1] for i, f in enumerate(flags[:-1]) if f == "--net-allow"]
        for name in ("connect-src", "media-src"):
            missing = [a for a in allowed if a not in directives.get(name, [])]
            check(not missing, f"{name} lists the page config's {len(allowed)} --net-allow sites"
                  + (f" (missing {' '.join(missing)})" if missing else ""))
        # ... and connect-src each one's WebSocket origin (wss:// for https://): signed in, nicotina
        # opens its live updates there, and Firefox refuses a socket an https:// source doesn't
        # name, leaving a blank page (2026-12-06).
        sockets = ["wss://" + a[len("https://"):] if a.startswith("https://") else
                   "ws://" + a[len("http://"):] for a in allowed]
        missing = [w for w in sockets if w not in directives.get("connect-src", [])]
        check(not missing, f"connect-src lists their {len(sockets)} WebSocket origins"
              + (f" (missing {' '.join(missing)})" if missing else ""))
        status, headers, _ = get(f"{base}/{site}", follow=False)
        check(status in (301, 302) and headers.get("Location", "").endswith(f"/{site}/"),
              f"/{site} redirects to /{site}/")
        for f in sorted(p for p in root.rglob("*") if p.is_file()):
            rel = f.relative_to(root).as_posix()
            status, fheaders, body = get(f"{base}/{site}/{rel}")
            check(status == 200 and body == f.read_bytes(), rel)
            if rel in BESIDE:
                # A file the page's module loads by name (stage.sh stages each one arigl-web has):
                # the page's CSP must let it load from 'self' (the directive that decides it, else
                # the ones it falls back to); a worker runs under its own response's CSP, so that
                # must be the page's; and a worker or worklet script must be served as JavaScript.
                # Otherwise the page goes without it: pictures decoded on its own thread, or a
                # conference's mic and speaker on SDL's.
                src = next((directives[d] for d in BESIDE[rel] if d in directives), [])
                check("'self'" in src, "  Content-Security-Policy lets the page load it")
                kind = fheaders.get("Content-Type", "").split(";")[0].strip()
                check(kind in ("text/javascript", "application/javascript"),
                      f"  served as JavaScript ({kind or 'no type'})")
                check(fheaders.get("Content-Security-Policy", "") == csp,
                      "  served with the page's Content-Security-Policy")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
