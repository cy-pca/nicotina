#!/usr/bin/env bash
# tests/shell.sh: nicotina in an Ariadne shell (libcvc's components/shell.ari), against the stub
# instance (tests/stub_txwtf.py): the nicotina golden of libcvc's docs/roadmap/ARIADNE_SHELL.md
# 4.12 (SH15), nicotina's half. libcvc's own half is its shell_remote_golden.
#
#   tests/shell.sh                           # ari from PATH, the shell as cvc://components/shell.ari
#   ARI=/path/to/ari COMPONENTS=<libcvc>/src/cvc/ariadne tests/shell.sh   # a libcvc build's
#
# The shell's catalog holds nicotina, as bin/nicotina runs it: a network policy of its own (the
# stub's origin) and a credential store of its own (ada's session, kept from an earlier sign-in).
# A post at the top of ada's feed links to a page and to an application (tests/fixtures/
# shell_app: a scene, an import, a dataset), which the test packs with `ari pack`, signs with a
# key made for the run, and the stub serves. `ari snapshot` runs the shell, which opens nicotina
# from its catalog, then clicks the post's links in nicotina's card as a person would (--click):
#  1. the page: the shell says it is not a document (app-open's kind other), and nicotina copies
#     the link, as it always has; nothing opens;
#  2. the application: the shell opens it at once, without a sheet, beside nicotina (not inside
#     it), with its badge (the stub's origin, pinned by the link, signed), and its panel shows its
#     dataset loaded from the pack;
#  3. the opened application asks the stub who is signed in, with nicotina's credential name: the
#     shell keeps credentials per principal, so it finds none, and the stub saw its request with
#     no Authorization, while nicotina's own requests carry ada's token.
#
# It needs an ari whose shell opens documents for its applications (request.open, libcvc SH14)
# and whose snapshot clicks (--click, SH15). With an older one it says so and skips. No tmux.
set -uo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
stub_pid=
stop_stub() { [ -z "$stub_pid" ] || kill "$stub_pid" 2>/dev/null; }
on_exit stop_stub

components=()
[ -n "${COMPONENTS:-}" ] && components=(--component-path "$COMPONENTS")
# The shell: SHELL_ARI, else the one installed beside ari (a packaged ari opens no cvc:// URL as
# its document), else cvc://components/shell.ari.
installed_shell=$(dirname "$(command -v "${ARI:-ari}" 2>/dev/null || echo .)")/../share/libcvc/ariadne/components/shell.ari
if [ -n "${SHELL_ARI:-}" ]; then shell_doc=$SHELL_ARI
elif [ -f "$installed_shell" ]; then shell_doc=$installed_shell
else shell_doc=cvc://components/shell.ari; fi

# --- what this ari can do ---------------------------------------------------------------------

# Whether its snapshot clicks (--click arrived with request.open's golden, libcvc SH15, after the
# shell's request.open, SH14): a button pressed in a probe.
printf '%s\n' 'meta: { name: Probe, min_libcvc: "0.0.0" }' 'init: (state-set "p" "unclicked")' \
  'windows:' '  - window: P' '    children:' '      - button: probe-button' \
  '        on: (state-set "p" "clicked")' '      - text: State' '        bind: p' >"$work/probe.ari"
probe=$("$ARI" snapshot --width 60 --height 8 --settle 1 --click probe-button "$work/probe.ari" 2>&1)
case $probe in
  *"State: clicked"*) ;;
  *)
    skip "nicotina in the shell: this ari's snapshot does not click (--click, libcvc SH15)"
    finish
    exit $?
    ;;
esac

# --- the stub, the pack, the post -------------------------------------------------------------

python3 -I -B -c "
import sys; sys.path.insert(0, sys.argv[1]); import stub_txwtf as s
for name, token in s.TOKENS.items(): print(name, token)" "$here" >"$work/token-names"
awk '{ print $2 }' "$work/token-names" >"$work/tokens" # for the scan at the end
token() { awk -v n="$1" '$1 == n { print $2 }' "$work/token-names"; } # never echoed

mkdir -p "$work/apps"
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port" --log "$out/shell-stub.log" \
  --signed-in ada --apps "$work/apps" --post-html-file "$work/post.html" \
  2>"$out/shell-stub.stderr" &
stub_pid=$!
for _ in $(seq 100); do [ -s "$work/port" ] && break; sleep 0.05; done
[ -s "$work/port" ] || { echo "tests: the stub did not start" >&2; cat "$out/shell-stub.stderr" >&2; exit 2; }
base="http://127.0.0.1:$(cat "$work/port")"
hostport=${base#http://}
echo "stub TX.WTF at $base; outputs in $out"

# The application, packed and signed with a key made for this run (never kept).
cp -r "$here/fixtures/shell_app" "$work/app"
sed "s|@ORIGIN@|$base|g" "$here/fixtures/shell_app/main.ari" >"$work/app/main.ari"
"$ARI" pack --new-key "$work/publisher.key" >"$out/shell-key.txt" 2>&1
"$ARI" pack "$work/app" -o "$work/apps/orrery.aria" --sign "$work/publisher.key" \
  --publisher charles >"$out/shell-pack.txt" 2>&1
pin=$(sed -n 's/^sha256 //p' "$out/shell-pack.txt")
check "ari pack: the application, signed" "$out/shell-pack.txt" "orrery.aria (3 files" "signed)"
printf '<html><body>About the orrery</body></html>\n' >"$work/apps/about.html"
link="$base/apps/orrery.aria#sha256=$pin"
# charles's post: a page, then the application. Written now the stub's port is known; the stub
# puts it at the top of the feed.
printf '<p>Notes: <a href="%s">about-orrery</a>, and try my <a href="%s">orrery.aria</a></p>\n' \
  "$base/apps/about.html" "$link" >"$work/post.html"

# nicotina in the shell's catalog, with its own policy and store, as bin/nicotina runs it. The
# catalog's paths are the host's own (Git Bash's /c/... is C:/... to a Windows ari).
native() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
mkdir -p "$work/nicotina" && chmod 700 "$work/nicotina"
(umask 077 && printf 'txwtf %s %s\n' "$base" "$(token ada)" >"$work/nicotina/credentials")
printf 'allow %s\ncredential txwtf %s\n' "$base" "$base" >"$work/nicotina.policy"
cat >"$work/apps.json" <<EOF
{"demos": [{"slug": "nicotina", "title": "nicotina", "desc": "a TX.WTF client",
  "doc": "$(native "$main")", "net_policy": "$(native "$work/nicotina.policy")",
  "credential_store": "$(native "$work/nicotina/credentials")"}]}
EOF

# --- the shell: nicotina from its catalog, its card's links clicked ---------------------------

# The shell's snapshot, after clicking each CLICK in order: ari waits (rendering frames, as a
# terminal would, at most --settle seconds) until a frame shows it, so a click on a post's link is
# also the proof that nicotina signed in and drew the feed. Its exit status is ari's (1: a CLICK
# never showed).
sets=(--set tree.settings.maximized=0) # more --set for the next run_shell
run_shell() { # run_shell NAME CLICK...
  local name=$1 clicks=() c
  shift
  for c in "$@"; do clicks+=(--click "$c"); done
  XDG_CACHE_HOME="$work/cache" CVC_DATA_CACHE="$work/data" \
    "$ARI" snapshot --net --width 200 --height 70 --frames 20 --settle 30 "${components[@]}" \
    --set "shell.apps.nicotina.argv=--instance $base" --set tree.launcher.open=0 \
    --set tree.settings.open=0 "${sets[@]}" "${clicks[@]}" \
    "$shell_doc" --catalog "$work/apps.json" --open nicotina >"$out/$name.txt" 2>&1
}
served() { python3 -I -c 'import json,sys
for l in open(sys.argv[1]):
    d=json.loads(l)
    if "method" in d: print(d["authorization"], d["user"], d["method"], d["path"].split("?")[0])' "$1"; }

# 1. The page: not a document. nicotina copies it, and nothing opens.
if run_shell shell-page about-orrery; then
  pass "the shell opens nicotina from its catalog, signed in as ada, charles's post in the feed"
else
  fail "nicotina in the shell never drew charles's post with its links" "$out/shell-page.txt"
fi
check "a page in a post: the shell says it is no document, nicotina copies the link" \
  "$out/shell-page.txt" "$base/apps/about.html"
check_not "... and nothing opens" "$out/shell-page.txt" "Open about?" "about ["
check "nicotina's window in the shell: titled by the site's name and its host" "$out/shell-page.txt" \
  " TX.WTF ($hostport) "

# 2 and 3. The application: opened at once, beside nicotina, with its badge; no session of
# nicotina's reaches it.
: >"$out/shell-stub.log"
run_shell shell-open orrery.aria
served "$out/shell-stub.log" >"$out/shell-served.txt"
check "the application in the post opens at once, its badge in its title: the stub's origin, pinned" \
  "$out/shell-open.txt" "Orrery [$hostport, pinned, signed" "Mercury Venus Earth Mars"
check_not "... with no sheet before it" "$out/shell-open.txt" "Open Orrery?"
check "... its dataset loaded from the pack" "$out/shell-open.txt" "Sun: ready"
check "... and it finds no session of nicotina's: the shell keeps credentials per principal" \
  "$out/shell-open.txt" "Probe: no session: " "no credential 'txwtf'"
check "the stub: the pack fetched with no token, nicotina's own requests with ada's" \
  "$out/shell-served.txt" "none None GET /apps/orrery.aria" "valid ada GET /social/timeline/home"
fetched=$(grep -c "GET /apps/orrery.aria" "$out/shell-served.txt")
if [ "$fetched" = 1 ]; then
  pass "... the pack fetched once: the shell's look at the link is the fetch it opens from"
else
  fail "the pack was fetched $fetched times" "$out/shell-served.txt"
fi
check_not "... its request for the account never left the shell (no credential to send), nor came as ada's" \
  "$out/shell-served.txt" "none None GET /user/" "valid ada GET /apps/orrery.aria"
# The shell's bar is Apps, Settings, Help, Windows (libcvc 4.0.14, SH19): each running application
# is a submenu of Apps, the one opened from the post beside nicotina.
run_shell shell-open-apps orrery.aria Apps
check "... beside nicotina, as the shell's own application: its menu in the shell's Apps menu" \
  "$out/shell-open-apps.txt" "nicotina ▸" "Orrery ▸"

# 4. nicotina's menu in the shell: Apps > nicotina, its application menu, has main.ari's own menu's
# items first, straight in it (role: app, libcvc 4.0.14), with no Sites submenu and no second
# "nicotina", then the site signed in to, then the shell's commands for nicotina. main.ari's own
# Quit is hidden there, the shell's Quit nicotina doing the same (docs/COMPONENTS.md 3.12).
run_shell shell-menu about-orrery Apps nicotina
check "nicotina's menu in the shell: main.ari's own items first, straight in it" \
  "$out/shell-menu.txt" "Sign in to another site" "Sign out of every site" "$hostport ▸" \
  "Quit nicotina"
check_not "... not under a Sites submenu" "$out/shell-menu.txt" "Sites ▸"
n=$(grep -o "nicotina ▸" "$out/shell-menu.txt" | wc -l)
if [ "$n" = 1 ]; then
  pass "... not nicotina > nicotina"
else
  fail "nicotina ▸ shows $n times in its own menu" "$out/shell-menu.txt"
fi
if grep -E "│ Quit +│" "$out/shell-menu.txt" >/dev/null; then
  fail "... main.ari's own Quit shows beside the shell's Quit nicotina" "$out/shell-menu.txt"
else
  pass "... main.ari's own Quit hidden, the shell's Quit nicotina doing it"
fi

# 5. The main window (libcvc SH18b section 9): the shell's Settings has nicotina's Main window page,
# its button opens nicotina's picker on ada's pictures and videos at the stub, and a picture in it
# asks the shell to show it behind the windows. The shell asks (its main window's change is "Ask
# me"), the click on Allow answers, and once the picker is closed the shell's page names the file
# and that nicotina set it. tests/main_window_test.ari checks the look itself, and tests/run.sh
# the stub's content route.
: >"$out/shell-stub.log"
sets=(--set tree.settings.maximized=1)
if run_shell shell-main-window about-orrery Settings "Shell settings..." \
  "Use one of my pictures or videos..." harbour-dusk.png Allow Close; then
  pass "the shell's Settings: nicotina's Main window, its picker, a picture, the shell's question"
else
  fail "nicotina's picker never reached the shell's question" "$out/shell-main-window.txt"
fi
served "$out/shell-stub.log" >"$out/shell-mw-served.txt"
check "... the picker lists ada's pictures from the stub, with ada's session" \
  "$out/shell-mw-served.txt" "valid ada GET /social/files/search"
check "... and once allowed, the shell's main window is that file, set by nicotina" \
  "$out/shell-main-window.txt" "$base/social/files/810/content" "nicotina[ Put back ]"
# The file itself: the shell fetches it with the credential the look names, from the store of the
# application that set it, here nicotina's own (as bin/nicotina keeps it), with ada's session.
# libcvc 4.0.16's shell looked in its own store instead, which holds none here: its page says the
# picture needs that sign-in, and it fetches nothing. Such a shell skips this.
if grep -q "valid ada GET /social/files/810/content" "$out/shell-mw-served.txt"; then
  pass "... and the shell fetches it with ada's sign-in, from nicotina's credential store"
elif grep -q "needs your sign-in to ${hostport%:*} (credential 'txwtf')" "$out/shell-main-window.txt"; then
  skip "the shell fetches the main window's file with its own credentials, not nicotina's (libcvc 4.0.16)"
else
  fail "the shell neither fetched the main window's file nor said why" "$out/shell-mw-served.txt"
fi
check_not "... and never without ada's sign-in" "$out/shell-mw-served.txt" \
  "None GET /social/files/810/content"

no_secrets_in_output "$work/tokens"
finish
