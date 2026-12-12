"""tests/web_media.py ARIGL_WEB PLAYWRIGHT [options]: nicotina's feed heavy with pictures, in a web
page in headless Chromium, measured: the feed, a picture opened in the viewer, and Back to the feed.

Joe, 2026-12-06, on cyberpcangel.com/nicotina: a feed with a lot of media runs slowly, and after a
media post is opened and closed the feed's pictures flash and load slowly again. This stages the
page as nicotina-deploy.sh does (main.ari alone, --instance the page's origin), with
tests/stub_txwtf.py serving both and its --media-feed: posts whose pictures are large, as phones
take them, served as txwtf's /uploads mount serves a file (an ETag and a Last-Modified, no
Cache-Control). With --previews each picture also has the preview txwtf makes for a picture over
1 MB (800 px), named by the attachment's preview_url.

In the page, before arigl-web's own scripts, a probe counts what reaches the GPU (texImage2D calls
with pixels, and their bytes; deleteTexture), the gaps between the browser's animation frames,
and the long tasks (over 50 ms on the main thread). The stub's log counts what was fetched, and
how: 200 (the bytes again) or 304 (asked again, not sent).

Phases: sign in; the feed until its pictures settle; a click on the first picture opens the
viewer, which stays DWELL seconds; Back; the feed again until it settles; then the feed scrolled
to its end with the mouse wheel, a step at a time. Each phase's numbers are printed, and written
to OUT/media.json. With --check, the pass/fail checks of a regression test: the feed fetches the
pictures near its view, each once (from libcvc 4.0.16 a page loads only the pictures within a
screen of its view, transfix/libcvc#1777; an older one loads all of them), going back fetches no
picture's bytes again, uploads at most as many rasters as the feed shows, and scrolled to its
end the feed has fetched every picture once.

ARIGL_WEB is arigl-web's share/arigl-web; PLAYWRIGHT as tests/web_smoke.py's. The pictures are
JPEGs made with Pillow when the python has it, else PNGs made with the standard library.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import statistics
import struct
import subprocess
import sys
import tempfile
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import stub_txwtf  # noqa: E402
from web_smoke import Page, free_port, seen, wait_for, wait_port  # noqa: E402

# The pictures each post of the first page has (10 posts, the feed's page): 30 in all.
COUNTS = [1, 4, 3, 2, 4, 1, 4, 3, 4, 4]

PROBE = r"""
(() => {
  const P = window.__media = {tex: 0, texBytes: 0, texMs: 0, del: 0, gaps: [], long: [], t0: 0};
  for (const C of [window.WebGLRenderingContext, window.WebGL2RenderingContext]) {
    if (!C) continue;
    const up = C.prototype.texImage2D, del = C.prototype.deleteTexture;
    C.prototype.texImage2D = function (...a) {
      const t = performance.now();
      const r = up.apply(this, a);
      // (target, level, internalformat, width, height, border, format, type, pixels)
      if (a.length >= 9 && a[8]) {
        P.tex++;
        P.texBytes += a[3] * a[4] * 4;
        P.texMs += performance.now() - t;
      }
      return r;
    };
    C.prototype.deleteTexture = function (...a) { P.del++; return del.apply(this, a); };
  }
  // The module's memory, to read its size: from the instance arigl.js makes.
  for (const k of ['instantiate', 'instantiateStreaming']) {
    const f = WebAssembly[k];
    WebAssembly[k] = function (...a) {
      return f.apply(this, a).then((r) => {
        const ex = (r.instance || r).exports || {};
        for (const v of Object.values(ex)) if (v instanceof WebAssembly.Memory) P.memory = v;
        return r;
      });
    };
  }
  let last = 0;
  const tick = (t) => { if (last) P.gaps.push(+(t - last).toFixed(1)); last = t; requestAnimationFrame(tick); };
  requestAnimationFrame(tick);
  try {
    new PerformanceObserver((l) => { for (const e of l.getEntries()) P.long.push(+e.duration.toFixed(1)); })
      .observe({type: 'longtask', buffered: true});
  } catch (e) {}
  // A phase's numbers so far, and a fresh start.
  P.take = () => {
    const out = {tex: P.tex, texBytes: P.texBytes, texMs: +P.texMs.toFixed(1), del: P.del,
                 gaps: P.gaps.slice(), long: P.long.slice(),
                 heap: P.memory ? P.memory.buffer.byteLength : 0};
    P.tex = 0; P.texBytes = 0; P.texMs = 0; P.del = 0; P.gaps = []; P.long = [];
    return out;
  };
})();
"""


def png_bytes(width: int, height: int, k: int) -> bytes:
    """A noisy PNG, standard library only: a photo-sized picture that compresses about as badly as
    a photo does (four levels a channel), each k a different tint."""
    levels = bytes(range(256))
    tint = [(1, 0, 0), (0, 1, 0), (0, 0, 1), (1, 1, 0)][k % 4]
    table = bytes(min(255, 60 + (b & 3) * 50 + 40 * tint[i % 3]) for i, b in enumerate(levels))
    rows = []
    for _ in range(height):
        rows.append(b"\x00" + os.urandom(width * 3).translate(table))

    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"".join(rows), 1)) + chunk(b"IEND", b""))


def make_pictures(folder: str, previews: bool, width: int, height: int, odd: bool = False) -> int:
    """DIR/feed.json and its pictures (and their previews); returns the pictures' bytes. `odd`:
    the first post's picture a long screenshot (1:10) and the sixth's a banner (20:1)."""
    try:
        from PIL import Image, ImageFilter  # noqa: F401
        pil = True
    except ImportError:
        pil = False
    posts, total, n = [], 0, 0
    size = (width, height)
    for i, c in enumerate(COUNTS):
        names = []
        for _ in range(c):
            stem = f"p{n:02d}"
            width, height = size
            if odd and i == 0:
                width, height = size[0] // 4, size[0] * 10 // 4
            elif odd and i == 5:
                width, height = size[0], size[0] // 20
            if pil:
                from PIL import Image
                noise = Image.effect_noise((width, height), 48).convert("RGB")
                tint = Image.new("RGB", (width, height),
                                 [(200, 90, 60), (60, 140, 200), (90, 170, 90), (180, 160, 60)][n % 4])
                img = Image.blend(noise, tint, 0.45)
                name = stem + ".jpg"
                img.save(os.path.join(folder, name), quality=90)
                if previews:
                    small = img.copy()
                    small.thumbnail((800, 800))
                    small.save(os.path.join(folder, stem + ".preview.jpg"), quality=85)
            else:
                name = stem + ".png"
                with open(os.path.join(folder, name), "wb") as f:
                    f.write(png_bytes(width, height, n))
                if previews:  # no JPEG writer in the standard library: a small PNG
                    with open(os.path.join(folder, stem + ".preview.png"), "wb") as f:
                        k = 800 / max(width, height)  # txwtf's 800 px box, its shape kept
                        f.write(png_bytes(max(1, round(width * k)), max(1, round(height * k)), n))
            total += os.path.getsize(os.path.join(folder, name))
            names.append(name)
            n += 1
        posts.append({"author": ["charles", "grace"][i % 2],
                      "content": f"Pictures, {c} of them (post {i + 1}).", "pictures": names})
    with open(os.path.join(folder, "feed.json"), "w") as f:
        json.dump(posts, f)
    return total


def summary(phase: dict, fetched: list[dict], sizes: dict) -> dict:
    gaps = phase["gaps"] or [0.0]
    pics = [r for r in fetched if str(r.get("path", "")).startswith("/uploads/feed/")]
    got = [r for r in pics if r.get("status") == 200]
    return {
        "frames": len(phase["gaps"]),
        "frame_ms_p50": round(statistics.median(gaps), 1),
        "frame_ms_p95": round(sorted(gaps)[int(0.95 * (len(gaps) - 1))], 1),
        "frame_ms_max": round(max(gaps), 1),
        "frames_over_50ms": sum(1 for g in gaps if g > 50),
        "long_tasks": len(phase["long"]),
        "long_task_ms": round(sum(phase["long"]), 1),
        "tex_uploads": phase["tex"],
        "tex_upload_mb": round(phase["texBytes"] / 2**20, 1),
        "tex_upload_ms": phase["texMs"],
        "tex_deleted": phase["del"],
        "pictures_asked": len(pics),
        "pictures_200": len(got),
        "pictures_304": sum(1 for r in pics if r.get("status") == 304),
        "pictures_mb": round(sum(sizes.get(os.path.basename(r["path"]), 0) for r in got) / 2**20, 1),
        "wasm_heap_mb": round(phase["heap"] / 2**20, 1),
        "asked": [os.path.basename(r["path"]) for r in pics],
        "fetched": [os.path.basename(r["path"]) for r in got],
    }


# The sign-in form's Username and Password fields and its Sign in button, in an 800x600 page or a
# larger one (the window keeps its place): libcvc 4.0.12.
USERNAME_AT, PASSWORD_AT, SIGN_IN_AT = (150, 186), (150, 212), (56, 238)


def sign_in(page, log: str, tries: int = 3) -> bool:
    """ada signs in: each field clicked, emptied and typed, then Sign in. A keystroke a slow runner
    drops (a password typed right after Tab arrived empty, 2026-12-07) is a 400: type it again."""
    for _ in range(tries):
        for at, text in ((USERNAME_AT, "ada"), (PASSWORD_AT, stub_txwtf.PASSWORD)):
            page("click", x=at[0], y=at[1])
            time.sleep(0.3)
            page("press", key="Control+A")
            page("press", key="Backspace")
            page("type", text=text, delay=80)
            time.sleep(0.3)
        page("click", x=SIGN_IN_AT[0], y=SIGN_IN_AT[1])
        if wait_for(log, lambda r: r.get("path") == "/user/login" and r.get("status") == 200, 10):
            return True
    return False


def settle(log: str, quiet: float, longest: float) -> None:
    """Wait until no picture has been asked for for `quiet` seconds (at most `longest`)."""
    end = time.time() + longest
    last_n, last_t = -1, time.time()
    while time.time() < end:
        n = sum(1 for r in seen(log) if str(r.get("path", "")).startswith("/uploads/feed/"))
        if n != last_n:
            last_n, last_t = n, time.time()
        elif time.time() - last_t >= quiet:
            return
        time.sleep(0.25)


def feed_fetched(log: str, previews: bool) -> list[str]:
    """The feed's pictures the stub has sent so far (200s), in order: txwtf's previews where it has
    them, else the originals (so with previews, the viewer's original is not one of them)."""
    return [os.path.basename(r["path"]) for r in seen(log)
            if str(r.get("path", "")).startswith("/uploads/feed/") and r.get("status") == 200
            and (".preview." in r["path"]) == previews]


def scroll_to_end(page, log: str, x: int, y: int, want: int, previews: bool, steps: int = 60) -> None:
    """The mouse wheel over the feed at x, y, a step at a time, each step's pictures given time to
    be asked for, until the feed has fetched all `want` of them (at most `steps` steps); then the
    feed settles."""
    for _ in range(steps):
        if len(set(feed_fetched(log, previews))) >= want:
            break
        page("wheel", x=x, y=y, dy=240)
        time.sleep(0.5)
    settle(log, 4, 60)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.strip().splitlines()[0])
    ap.add_argument("arigl_web")
    ap.add_argument("playwright")
    ap.add_argument("--previews", action="store_true", help="pictures with txwtf's previews")
    ap.add_argument("--dwell", type=float, default=40.0, help="seconds in the viewer")
    ap.add_argument("--size", default="3000x2250", help="the pictures' size, WxH")
    ap.add_argument("--viewport", default="800x600", help="the page's size, WxH")
    ap.add_argument("--maximize-at", default="", help="click X,Y first (the window's maximize button)")
    ap.add_argument("--viewer-at", default="", help="where to click the first picture, X,Y")
    ap.add_argument("--back-at", default="", help="where Back is, X,Y")
    ap.add_argument("--out", default=os.environ.get("WEB_MEDIA_OUT", ""))
    ap.add_argument("--check", action="store_true", help="the regression test's checks")
    ap.add_argument("--odd-shapes", action="store_true",
                    help="the first post's picture a long screenshot (1:10), the sixth's a banner (20:1)")
    ap.add_argument("--profile", action="store_true",
                    help="Chromium's CPU profile of each phase (OUT/PHASE.cpuprofile), its top functions")
    a = ap.parse_args()
    out = a.out or tempfile.mkdtemp(prefix="nicotina-web-media.")
    os.makedirs(out, exist_ok=True)
    work = tempfile.mkdtemp(prefix="nicotina-media.")
    w, h = (int(v) for v in a.size.split("x"))
    pics = os.path.join(work, "pictures")
    os.makedirs(pics)
    total = make_pictures(pics, a.previews, w, h, a.odd_shapes)
    sizes = {n: os.path.getsize(os.path.join(pics, n)) for n in os.listdir(pics)}
    print(f"{sum(COUNTS)} pictures, {w}x{h}, {total / 2**20:.1f} MB"
          + (" (with previews)" if a.previews else ""), flush=True)

    page_dir = os.path.join(work, "page")
    shutil.copytree(a.arigl_web, page_dir)
    shutil.copytree(os.path.join(REPO, "share", "nicotina"), page_dir, dirs_exist_ok=True)
    with open(os.path.join(page_dir, "ariadne.config.json"), "w") as f:
        json.dump({"title": "nicotina", "src": "main.ari", "src_param": False,
                   "flags": ["--net"], "args": ["--instance", "{origin}"]}, f)
    port = free_port()
    origin = f"http://127.0.0.1:{port}"
    log = os.path.join(out, "stub.log")
    if os.path.exists(log):
        os.remove(log)
    stub = subprocess.Popen([sys.executable, "-I", "-B", os.path.join(HERE, "stub_txwtf.py"),
                             "--port", str(port), "--web", page_dir, "--log", log,
                             "--media-feed", pics],
                            stderr=open(os.path.join(out, "stub.stderr"), "w"))
    page = None
    phases: dict[str, dict] = {}
    marks = [0]

    def phase(name: str) -> None:
        taken = page("evaluate", expr="window.__media.take()")
        if a.profile:
            top = page("profile_stop", path=os.path.join(out, name + ".cpuprofile"), top=25)
            print(f"{name:>12}: top self time: " + ", ".join(f"{f} {ms}" for f, ms in top), flush=True)
            page("profile_start")
        rows = seen(log)
        phases[name] = summary(taken, rows[marks[0]:], sizes)
        marks[0] = len(rows)
        s = phases[name]
        print(f"{name:>12}: {s['frames']} frames, p50 {s['frame_ms_p50']} ms, p95 {s['frame_ms_p95']},"
              f" max {s['frame_ms_max']}, >50ms {s['frames_over_50ms']}; long tasks {s['long_tasks']}"
              f" ({s['long_task_ms']} ms); GPU uploads {s['tex_uploads']} ({s['tex_upload_mb']} MB,"
              f" {s['tex_upload_ms']} ms), deleted {s['tex_deleted']}; pictures asked"
              f" {s['pictures_asked']} (200: {s['pictures_200']}, {s['pictures_mb']} MB; 304:"
              f" {s['pictures_304']}); heap {s['wasm_heap_mb']} MB", flush=True)

    try:
        wait_port(port)
        os.environ["WEB_PAGE_VIEWPORT"] = a.viewport
        page = Page(a.playwright, open(os.path.join(out, "browser.stderr"), "w"))
        print(f"headless Chromium {page.version}", flush=True)
        page("init_script", script=PROBE)
        page("goto", url=f"{origin}/web/")
        page("wait_for_function", expr="window.ariadneWeb && window.ariadneWeb.state !== 'loading'",
             timeout=180_000)
        time.sleep(3)
        if not sign_in(page, log):
            print("FAIL  signing in (the stub never answered 200 to /user/login)", flush=True)
            return 1
        if not wait_for(log, lambda r: str(r.get("path", "")).startswith("/social/timeline/home"), 30):
            print("FAIL  the feed never loaded", flush=True)
            return 1
        # The feed's phase counts from its first page (the window maximized after, where asked).
        page("evaluate", expr="window.__media.take()")
        rows = seen(log)
        marks[0] = next((i for i, r in enumerate(rows)
                         if str(r.get("path", "")).startswith("/uploads/feed/")), len(rows))
        if a.profile:
            page("profile_start")
        if a.maximize_at:
            time.sleep(1)
            mx, my = (int(v) for v in a.maximize_at.split(","))
            page("click", x=mx, y=my, delay=700)  # held: a loaded runner's frame can miss a tap
        settle(log, 6, 120)
        phase("feed")
        page("screenshot", path=os.path.join(out, "1-feed.png"))
        # The feed again, still: nothing should change.
        time.sleep(5)
        phase("feed-idle")

        vx, vy = (int(v) for v in a.viewer_at.split(",")) if a.viewer_at else (400, 300)
        page("click", x=vx, y=vy)
        time.sleep(min(a.dwell, 5))
        page("screenshot", path=os.path.join(out, "2-viewer.png"))
        if a.dwell > 5:
            time.sleep(a.dwell - 5)
        phase("viewer")

        bx, by = (int(v) for v in a.back_at.split(",")) if a.back_at else (35, 93)
        page("click", x=bx, y=by)
        time.sleep(0.6)
        page("screenshot", path=os.path.join(out, "3-back-0.6s.png"))
        settle(log, 6, 120)
        time.sleep(2)
        phase("back")
        page("screenshot", path=os.path.join(out, "4-back-settled.png"))

        # The feed scrolled to its end: the pictures it hadn't asked for, as they come near.
        scroll_to_end(page, log, vx, vy, sum(COUNTS), a.previews)
        phase("scroll")
        page("screenshot", path=os.path.join(out, "5-scrolled.png"))
    finally:
        stub.terminate()
        if page:
            try:
                with open(os.path.join(out, "console.txt"), "w") as f:
                    f.write("\n".join(page("console")))
            except (OSError, RuntimeError, ValueError):
                pass
            page.close()
        shutil.rmtree(work, ignore_errors=True)
    with open(os.path.join(out, "media.json"), "w") as f:
        json.dump({"pictures": sum(COUNTS), "size": a.size, "previews": a.previews,
                   "dwell": a.dwell, "phases": phases}, f, indent=1)
    print(f"outputs in {out}")
    if not a.check:
        return 0
    results: list[bool] = []

    def check(ok: bool, name: str) -> None:
        results.append(ok)
        print(("ok    " if ok else "FAIL  ") + name, flush=True)

    feed, idle, viewer, back, scroll = (phases.get(k, {}) for k in
                                        ("feed", "feed-idle", "viewer", "back", "scroll"))
    n = sum(COUNTS)
    # From libcvc 4.0.16 the feed asks only for the pictures within a screen of its view
    # (transfix/libcvc#1777); an older page asks for all n at once. Either way, each only once.
    got, fetched = feed.get("pictures_200") or 0, feed.get("fetched", [])
    twice = len(fetched) - len(set(fetched))
    check(0 < got <= n and twice == 0 and feed.get("pictures_304") == 0,
          f"the feed fetches the pictures near its view, each once ({got} of {n} fetched,"
          f" {twice} twice, {feed.get('pictures_304')} asked again)")
    if a.previews:
        originals = [x for x in feed.get("asked", []) + scroll.get("asked", []) if ".preview." not in x]
        check(not originals, "... txwtf's previews, never an original"
              + ("" if not originals else ": " + ", ".join(originals[:4])))
        check(any(".preview." not in x for x in viewer.get("asked", [])),
              "the viewer shows the original")
    check(idle.get("pictures_asked") == 0 and idle.get("tex_deleted") == 0,
          f"the feed, shown and still, asks for no picture again and drops none"
          f" ({idle.get('pictures_asked')} asked, {idle.get('tex_deleted')} dropped)")
    check(viewer.get("tex_deleted") == 0,
          f"{a.dwell:g} s in the viewer drops none of the feed's pictures"
          f" ({viewer.get('tex_deleted')} dropped)")
    check(back.get("pictures_asked") == 0,
          f"Back: no picture asked for again ({back.get('pictures_200')} fetched,"
          f" {back.get('pictures_304')} asked again)")
    # (a placeholder or an icon may go up again; a picture is 0.5 MB and more)
    check(back.get("tex_upload_mb", 0) < 0.5,
          f"... and none decoded and uploaded again ({back.get('tex_uploads')} uploads,"
          f" {back.get('tex_upload_mb')} MB)")
    # Scrolled to its end, the feed has every picture, each fetched once in all (the viewer's
    # original apart): those it passed on the way were asked for as they came near, not again.
    every = [x for k in ("feed", "feed-idle", "back", "scroll")
             for x in phases.get(k, {}).get("fetched", []) if (".preview." in x) == a.previews]
    check(len(set(every)) == n and len(every) == n,
          f"scrolled to its end, the feed has fetched each of its {n} pictures once"
          f" ({len(set(every))} of {n}, {len(every) - len(set(every))} twice;"
          f" {scroll.get('pictures_200')} while scrolling)")
    failed = results.count(False)
    print(f"\n{len(results) - failed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
