#!/usr/bin/env bash
# tests/run.sh: nicotina's M0 tests, against a stub TX.WTF instance (tests/stub_txwtf.py).
#
#   tests/run.sh                                   # ari and arigl from PATH
#   ARI=/path/to/ari ARIGL=/path/to/arigl tests/run.sh
#
#  1. bin/nicotina --dry-run: the host, flags and credential store it picks.
#  2. ari check: without the network flags the document refuses to load, and says why. ari
#     validate, where this ari has it: every document fits the .ari schema, and main.ari's load
#     gives no warning.
#  3. ari snapshot, FTXUI and tvision: the sign-in form; a stored session, resumed (the TX.WTF
#     window: its bar, the feed; the profile, laid out as the web app's: the banner and avatar
#     slots, the card, the Posts tab; the Settings tab, your content filter; the Calls tab, your
#     call rules); a stored session the
#     server no longer knows (back to the form, and the host forgets it). Then each view --start
#     opens: a post with its replies, a hashtag's posts (and one left out below a content filter of
#     -1), the hashtags, the notifications, search, a new post, another's profile (Block, then
#     Unblock once blocked), the Calls tab's blocked list and countries, the
#     viewer; and for ada, the stub's administrator, the Admin view's parts (the accounts, the
#     groups, the invite codes, the site's settings, the system log, the traffic), an account and
#     a group, the country policy and what the public figures show, none of which someone who
#     isn't an administrator sees or asks the instance for; the traffic refused by the site's
#     country policy, which leaves her signed in; for mary, in txwtf's site_admin group, the
#     traffic alone;
#     and for grace, who isn't, the site's traffic figures (Stats: GET /stats/public), as well as
#     where the site hides some of them, has turned them off (404) or refuses them (403); and
#     signed out, --start stats: the same in the sign-in form's place, asked without a session.
#  4. arigl snapshot, if arigl is here: the resumed session as text (--terminal) and in a window
#     (a PNG; checked only for being drawn, since nothing here reads pixels).
#  5. bin/nicotina --terminal in a tmux pane, FTXUI and tvision, typed at the way a person types:
#     sign in, see the profile, the Replies, Balances, Settings and Calls tabs (Hide below
#     changed and back; Who can call changed and back) and an older page of posts, open a post and go Back, like a post and take it back,
#     dislike one (a like and a dislike each taking the other off), delete someone else's post as
#     the administrator (it asks first), write a post and a reply, attach a picture
#     and a big file to a post where the host picks and uploads files (the Open file window, then
#     the uploads the stub must get whole), open a hashtag,
#     follow someone and stop, send a direct message, start again still signed in, sign out; a
#     wrong password; the emailed code, wrong and then right; an account that must change its
#     password. As ada, the Admin view: the accounts sorted, a group's members, Load more; an
#     account found, disabled (its sign-in refused), enabled, its emailed code turned off, made an
#     administrator and not; a group's member added, made its admin, removed; a group found, made
#     and deleted; sign-up closed and opened, an invite code made and turned off, the codes by
#     state; the site's title changed and back, its time zone found and saved, a form the client
#     refuses; the mail servers and federation, refused and saved; the log by kind, order and
#     account, and Load more; the traffic: its last minute pushed on the socket (traffic.live) and asked for by
#     itself once the pushes stop, each chart, a day's range, each label's busiest values; the
#     country policy and the public figures saved, and refused in the site's words; the traffic
#     where a series fails once (loaded by the next tick) and where the country policy refuses
#     her; and an administrator whose rights went (the traffic's pushes taken away, then the
#     accounts, then the site's settings saved), which leaves her signed in. Stats: its countries
#     over a week, and (FTXUI) the nicotina menu's Stats; signed out, the sign-in form's Site
#     traffic and Back.
#
# The direct-message views are in 3 too: the conversations, a plaintext one, and an encrypted
# one locked on a host that keeps no keys. tests/e2ee.sh is the end-to-end encrypted round trip
# with a host that does (libcvc 3.7.14) and TX.WTF's own e2ee.js on the other side.
#
# So is Mail (ui/mail.ari, the stub's /mail routes in tests/stub_mail.py): a mailbox's inbox, a
# message with a picture, a video and a PDF, an HTML-only one as its text, the Drafts folder and a
# draft, the form; an account with no mailbox; and, on the second site, a message as txwtf 0.4.0
# answers it, its attachments with no URL. In 5: open a message, Reply and Send; Write, Save draft
# and Send; and on the second site Save to files, which shows the picture.
#
# Calls too (components/calls.ari, libcvc 4.0.21's call components): in 3, a conversation's Call and Video
# call, and, from a stub whose grace calls ada as her live socket connects, the incoming-call
# dialog and (Accept with audio clicked) the call window, each in an 80x24 frame in both backends;
# in 4, tests/calls_test.ari under arigl test: a call made, rung, accepted, declined, missed,
# answered elsewhere, a group's, warned of blocks, lost and joined again, and a guest's; and
# tests/calls_two_test.ari: components/calls.ari mounted twice, on two sessions.

# And a new account: the sign-in form's Create an account, the form (--start signup), open and
# invite-only, and the Settings tab's email address, verified (ada) or not yet (mary). In 5: an
# account made with an invite code where sign-up is invite-only, signed in at Settings, then its
# address verified (Send code, the code, Verify).
#
# `ari snapshot` lays a frame out with FTXUI whatever --backend says, so 5 is what checks the
# tvision desktop itself. 5 needs tmux; without it those cases are skipped.
#
# Every output (frames, panes, the hosts' stderr, the stub's log) is kept in $NICOTINA_TEST_OUT
# (a fresh temp dir by default) and searched for the stub's session tokens at the end: none may
# appear anywhere. Exits non-zero if any check failed.
set -uo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
stub_pid=
stop_stub() { [ -z "$stub_pid" ] || kill "$stub_pid" 2>/dev/null; }
on_exit stop_stub

# --- the stub ---------------------------------------------------------------------------------

python3 -I -B -c "
import sys; sys.path.insert(0, sys.argv[1]); import stub_txwtf as s
made = [(n, s.new_token(n)) for n in ('joan-ftxui', 'joan-tvision')]  # signed up in 5
for name, token in list(s.TOKENS.items()) + [('stale', s.STALE_TOKEN)] + made: print(name, token)" \
  "$here" >"$work/token-names"
awk '{ print $2 }' "$work/token-names" >"$work/tokens" # for the scan at the end
token() { awk -v n="$1" '$1 == n { print $2 }' "$work/token-names"; } # never echoed
block_user() { # block_user AS ID POST|DELETE: a block made or undone through the stub's API
  curl -s -o /dev/null -w '%{http_code}' -X "$3" -H "Authorization: Bearer $(token "$1")" \
    "$base/social/block/$2"
}

# Its mail has the routes Mail proposes to txwtf too (stub_mail.py's --mail-api next); the second
# site's (below) is txwtf 0.4.0's, as the fleet's sites are.
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port" --log "$out/stub.log" \
  --signed-in ada --signed-in grace --signed-in mary --signed-in bob@peer.example \
  --signed-in slowpoke --signed-in ivy --mail-api next \
  2>"$out/stub.stderr" &
stub_pid=$!
for _ in $(seq 100); do [ -s "$work/port" ] && break; sleep 0.05; done
[ -s "$work/port" ] || { echo "tests: the stub did not start" >&2; cat "$out/stub.stderr" >&2; exit 2; }
base="http://127.0.0.1:$(cat "$work/port")"
hostport=${base#http://} # the instance as a handle names it
echo "stub TX.WTF at $base; outputs in $out"

# A second site, for the sessions on two sites at once (3): another stub, with its own port.
stub2_pid=
stop_stub2() { [ -z "$stub2_pid" ] || kill "$stub2_pid" 2>/dev/null; }
on_exit stop_stub2
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port2" --log "$out/stub2.log" \
  --signed-in grace 2>"$out/stub2.stderr" &
stub2_pid=$!
for _ in $(seq 100); do [ -s "$work/port2" ] && break; sleep 0.05; done
[ -s "$work/port2" ] || { echo "tests: the second stub did not start" >&2; cat "$out/stub2.stderr" >&2; exit 2; }
base2="http://127.0.0.1:$(cat "$work/port2")"
hostport2=${base2#http://}

# A credential store holding one session, as the host writes one: owner-only.
seed_store() { # seed_store PATH TOKEN-NAME [ORIGIN]
  mkdir -p "$(dirname "$1")" && chmod 700 "$(dirname "$1")"
  (umask 077 && printf 'txwtf %s %s\n' "${3:-$base}" "$(token "$2")" >"$1")
}

# --- 1. the launcher --------------------------------------------------------------------------

launch() { # launch NAME ENV... -- ARGS...: bin/nicotina --dry-run, its output in $out/NAME.txt
  local name=$1
  shift
  local envs=()
  while [ "$1" != -- ]; do envs+=("$1"); shift; done
  shift
  env -u DISPLAY -u WAYLAND_DISPLAY -u SSH_CONNECTION -u SSH_CLIENT -u SSH_TTY -u XDG_CONFIG_HOME \
    NICOTINA_ARI="$ARI" NICOTINA_ARIGL=/bin/true HOME="$work/home" \
    "${envs[@]}" /bin/sh "$root/bin/nicotina" --dry-run "$@" >"$out/$name.txt" 2>&1
}
launch launcher-desktop DISPLAY=:0 -- --instance "$base/"
check "launcher: a display gets arigl, the instance's origin and a credential store" \
  "$out/launcher-desktop.txt" "/bin/true 'run' '--net' '--net-allow' '$base'" \
  "'--credential-store' '$work/home/.config/nicotina/credentials'" "'--instance' '$base'"
check "launcher: ... and the fleet's sites, for the Site combo" "$out/launcher-desktop.txt" \
  "'--net-allow' '$base' '--net-policy' '$root/share/nicotina/fleet.policy'"
# The fleet: fleet.policy allows the sites main.ari's fleet-sites lists, the same ones in the same
# order (an https:// site's label is its host).
policy_sites=$(sed -n 's|^allow https://||p' "$root/share/nicotina/fleet.policy" | tr '\n' ' ')
main_sites=$(sed -n '/(defun fleet-sites ()/,/))$/p' "$root/share/nicotina/main.ari" |
  grep -o '"[^"]*"' | tr -d '"' | tr '\n' ' ')
if [ -n "$policy_sites" ] && [ "$policy_sites" = "$main_sites" ]; then
  pass "fleet.policy allows the sites main.ari offers"
else
  fail "fleet.policy [$policy_sites] and main.ari's fleet-sites [$main_sites] differ"
fi
# The cyberpcangel.com pages reach the same sites: the page config's --net-allow, and the CSP's
# connect-src and media-src (nicotina-deploy.sh's INSTANCES), in fleet.policy's order.
web_sites=$(grep -o '"--net-allow", *"https://[^"]*"' "$root/deploy/cyberpcangel/ariadne.config.json" |
  sed 's|.*"https://||; s|"$||' | tr '\n' ' ')
csp_sites=$(sed -n '/^INSTANCES=(/,/^)/p' "$root/deploy/cyberpcangel/nicotina-deploy.sh" |
  sed -n 's|^ *https://||p' | tr '\n' ' ')
if [ -n "$policy_sites" ] && [ "$web_sites" = "$policy_sites" ] && [ "$csp_sites" = "$policy_sites" ]
then
  pass "the web pages' --net-allow and CSP list fleet.policy's sites"
else
  fail "fleet.policy [$policy_sites], the web --net-allow [$web_sites] and CSP [$csp_sites] differ"
fi
# ... and the CSP's connect-src lets each one's live updates through: its wss:// origin too
# (an https:// source doesn't cover wss:// in Firefox, which then blanked the page at sign-in).
csp_connect=$(bash "$root/deploy/cyberpcangel/nicotina-deploy.sh" --print-csp | tr ';' '\n' |
  sed -n 's/^ *connect-src //p')
no_socket=""
for s in $policy_sites; do
  case " $csp_connect " in *" wss://$s "*) ;; *) no_socket="$no_socket wss://$s" ;; esac
done
if [ -n "$policy_sites" ] && [ -z "$no_socket" ]; then
  pass "the web pages' CSP lets each site's live updates (wss://) through"
else
  fail "the web pages' CSP connect-src lacks:$no_socket"
fi
# The web payload: stage.sh, with a stand-in arigl-web, makes one that nicotina-deploy.sh's checks
# accept (it then stops at the docroot, which only the box has). A document file a page doesn't
# serve, like fleet.policy, would fail the deploy on the box.
stage=$work/stage
mkdir -p "$stage/web/xterm" "$stage/tmp" "$stage/apache/sites-enabled"
# With xterm.js's image addon, stage.sh adds nicotina-pixels: the terminal page asking for its
# pictures in pixels. libcvc's page helpers, cvc-image-worker.js (the pictures, transfix/libcvc#1775)
# and cvc-audio-worklet.js (a conference's mic and speaker), go to each site beside its arigl.js or
# ari.js, which loads them from there.
for f in index.html arigl-web.js arigl-web.css arigl.js arigl.wasm ari.html ari.js ari.wasm \
         ari-web.js ari-web.css LICENSE THIRD_PARTY_NOTICES.md xterm/xterm.js xterm/addon-image.js \
         cvc-image-worker.js cvc-audio-worklet.js; do
  echo stand-in >"$stage/web/$f"
done
{ bash "$root/deploy/cyberpcangel/stage.sh" "$stage/web" "$root/share/nicotina" "$stage/payload" &&
  tar czf - -C "$stage/payload" $(ls "$stage/payload") |
  NICOTINA_TMPDIR="$stage/tmp" NICOTINA_APACHE_ETC="$stage/apache" \
    bash "$root/deploy/cyberpcangel/nicotina-deploy.sh"; } >"$out/web-payload.txt" 2>&1 || true
check "the web payload passes nicotina-deploy.sh's checks" "$out/web-payload.txt" "payload ok:"
cat "$stage/payload/nicotina-pixels/ariadne.config.json" >"$out/web-pixels-config.txt" 2>&1 || true
check "nicotina-pixels' page config asks for pictures in pixels, and reaches the fleet" \
  "$out/web-pixels-config.txt" '"--graphics", "iterm",' '"--net-allow", "https://tx.wtf"'
no_helper=""
for s in nicotina nicotina-term nicotina-pixels; do
  for f in cvc-image-worker.js cvc-audio-worklet.js; do
    [ -f "$stage/payload/$s/$f" ] || no_helper="$no_helper $s/$f"
  done
done
if [ -z "$no_helper" ]; then
  pass "each site has libcvc's page helpers (the picture worker, the audio worklet)"
else
  fail "the web payload lacks:$no_helper"
fi
# Without the addon there is no nicotina-pixels, and nicotina-deploy.sh still takes the payload;
# without the helpers (an arigl-web from before them) no site has them, and it still stages. A
# module that loads a helper the package lacks gets a warning: here arigl.js, as libcvc's does.
rm "$stage/web/xterm/addon-image.js" "$stage/web/cvc-image-worker.js" "$stage/web/cvc-audio-worklet.js"
echo 'var file=locateFile("cvc-audio-worklet.js")' >"$stage/web/arigl.js"
{ bash "$root/deploy/cyberpcangel/stage.sh" "$stage/web" "$root/share/nicotina" "$stage/payload2" &&
  ls "$stage/payload2" && tar czf - -C "$stage/payload2" $(ls "$stage/payload2") |
  NICOTINA_TMPDIR="$stage/tmp" NICOTINA_APACHE_ETC="$stage/apache" \
    bash "$root/deploy/cyberpcangel/nicotina-deploy.sh"; } >"$out/web-payload2.txt" 2>&1 || true
check "an arigl-web without the image addon or the page helpers still deploys" \
  "$out/web-payload2.txt" "payload ok:"
check_not "... with no nicotina-pixels" "$out/web-payload2.txt" "nicotina-pixels"
check "... and says arigl.js will miss the audio worklet" "$out/web-payload2.txt" \
  "stage: arigl.js loads cvc-audio-worklet.js, which"
find "$stage/payload2" -name 'cvc-*.js' >"$out/web-helpers2.txt" 2>&1 || true
check_not "... and no site has a helper" "$out/web-helpers2.txt" "cvc-"
launch launcher-nodisplay -- --instance "$base"
check "launcher: no display gets ari" "$out/launcher-nodisplay.txt" "$ARI 'run' '--net'"
launch launcher-ssh DISPLAY= SSH_CONNECTION="10.0.0.2 5000 10.0.0.1 22" -- --instance "$base"
check "launcher: SSH without X forwarding gets ari" "$out/launcher-ssh.txt" "$ARI 'run'"
# A host with --e2ee-store (libcvc 3.7.14) gets the key store beside the credentials.
ari_help=$("$ARI" --help 2>&1 || true) # whole: grep -q on a pipe can SIGPIPE ari under pipefail
keys_flag=
grep -q -- '--e2ee-store' <<<"$ari_help" && keys_flag=" '--e2ee-store' '$work/xdg/nicotina/e2ee'"
launch launcher-tvision DISPLAY=:0 XDG_CONFIG_HOME="$work/xdg" -- --backend tvision --fps 30 \
  -- --user ada
check "launcher: --backend tvision, host flags before the document, document args after" \
  "$out/launcher-tvision.txt" "$ARI 'run' '--backend' 'tvision' '--net'" \
  "'$work/xdg/nicotina/credentials'$keys_flag '--fps' '30' '$main' '--instance' 'https://tx.wtf' '--user' 'ada'"
# ari-media (ari with sound and video) is the terminal's ari where it is installed.
mkdir -p "$work/fakebin" && printf '#!/bin/sh\n' >"$work/fakebin/ari-media" &&
  chmod +x "$work/fakebin/ari-media"
launch launcher-ari-media NICOTINA_ARI= PATH="$work/fakebin:/usr/bin:/bin" -- --terminal
check "launcher: a terminal gets ari-media (sound and video) where it is installed" \
  "$out/launcher-ari-media.txt" "$work/fakebin/ari-media 'run' '--net'"
# A host whose help lists --e2ee-store (libcvc 3.7.14) keeps the account's encryption keys beside
# the session; NICOTINA_E2EE=0 leaves them out. (The hosts above have no such flag.)
printf '#!/bin/sh\n[ "$1" = --help ] && echo "  --e2ee-store S         keep end-to-end encryption keys"\nexit 0\n' \
  >"$work/fakebin/ari-e2ee" && chmod +x "$work/fakebin/ari-e2ee"
launch launcher-e2ee NICOTINA_ARI="$work/fakebin/ari-e2ee" -- --terminal
check "launcher: a host with --e2ee-store keeps the encryption keys beside the session" \
  "$out/launcher-e2ee.txt" \
  "'--credential-store' '$work/home/.config/nicotina/credentials' '--e2ee-store' '$work/home/.config/nicotina/e2ee'"
launch launcher-e2ee-off NICOTINA_ARI="$work/fakebin/ari-e2ee" NICOTINA_E2EE=0 -- --terminal
check_not "launcher: ... and NICOTINA_E2EE=0 leaves them out" "$out/launcher-e2ee-off.txt" \
  "--e2ee-store"
if ! grep -q -- '--e2ee-store' <<<"$ari_help"; then
  check_not "launcher: a host without the flag gets none" "$out/launcher-nodisplay.txt" "--e2ee-store"
fi
launch launcher-bad -- --instance ftp://example.org
check "launcher: refuses an instance that is not http(s)" "$out/launcher-bad.txt" \
  "--instance must be an http:// or https:// URL"
if PATH=/usr/bin:/bin command -v ari >/dev/null; then
  skip "launcher: without ari (ari is in /usr/bin here)"
else
  launch launcher-nohost NICOTINA_ARI= NICOTINA_ARIGL= PATH=/usr/bin:/bin -- --terminal
  check "launcher: says so when neither host is installed" "$out/launcher-nohost.txt" \
    "neither ari nor arigl is installed"
  launch launcher-arigl-terminal NICOTINA_ARI= PATH=/usr/bin:/bin -- --terminal
  check "launcher: a terminal without ari gets arigl --terminal" \
    "$out/launcher-arigl-terminal.txt" "/bin/true 'run' '--terminal' '--net'"
fi

# --- 2. ari check -----------------------------------------------------------------------------

"$ARI" check "$main" >"$out/check-no-net.txt" 2>&1
echo "exit $?" >>"$out/check-no-net.txt"
check "ari check without --net: the document says it needs the network" \
  "$out/check-no-net.txt" "does not provide what the document requires: net" "exit 1"
"$ARI" check --net-allow "$base" "$main" >"$out/check-net.txt" 2>&1
echo "exit $?" >>"$out/check-net.txt"
check "ari check with --net-allow: it loads" "$out/check-net.txt" "exit 0"

# ari validate (libcvc 4.0.7, transfix/libcvc#1464): the documents against the .ari schema, whose
# every map is closed, so a misspelt key or one on the wrong widget is caught here and not by its
# missing effect. Each file's structure on its own; then main.ari's load, which runs nothing and
# reaches the rest (its import:, its load: of nicotina.ari, and nicotina.ari's ui/ includes),
# with --strict so a loader warning fails it too. An older ari has neither validate nor `ari
# schema` (and refuses validate's flags before the command), and one built without
# json-schema-validator says so (exit 4): both skip.
docs=("$root"/share/nicotina/*.ari "$root"/share/nicotina/ui/*.ari "$root"/share/nicotina/components/*.ari
      "$root"/tests/host.ari "$root"/tests/host_two.ari "$root"/tests/host_signin.ari "$root"/tests/events_test.ari
      "$root"/tests/host_two_dm.ari "$root"/tests/host_dm.ari "$root"/tests/host_feed.ari
      "$root"/tests/host_profile.ari
      "$root"/tests/peer_events_test.ari "$root"/tests/main_window_test.ari "$root"/tests/calls_test.ari
      "$root"/tests/calls_two_test.ari "$root"/tests/calls_tick_test.ari)
if ! "$ARI" schema >/dev/null 2>&1; then
  skip "ari validate (this ari has none: libcvc 4.0.7, transfix/libcvc#1464)"
else
  "$ARI" validate --structural-only "${docs[@]}" >"$out/validate-structure.txt" 2>&1
  validate=$?
  echo "exit $validate" >>"$out/validate-structure.txt"
  if [ "$validate" = 4 ]; then
    skip "ari validate (this ari was built without json-schema-validator)"
  else
    check "ari validate: all ${#docs[@]} documents fit the .ari schema" \
      "$out/validate-structure.txt" "exit 0"
    "$ARI" validate --strict --net-allow "$base" "$main" >"$out/validate-load.txt" 2>&1
    echo "exit $?" >>"$out/validate-load.txt"
    # libcvc 4.0.21's validate host registers no stream_view, the call window's camera tile (call.ari,
    # components/calls.ari), which ari and arigl themselves draw (ari check doesn't warn of it): --strict
    # fails on that warning alone, so it is the one let by, and any other still fails the check.
    grep -v -e "widget type 'stream_view' has no registered handler" -e '^exit ' \
      "$out/validate-load.txt" >"$out/validate-load-other.txt"
    if grep -qx "exit 0" "$out/validate-load.txt" ||
       { grep -qx "exit 2" "$out/validate-load.txt" && [ ! -s "$out/validate-load-other.txt" ]; }; then
      pass "ari validate --strict: main.ari's load reaches every part, with no warning (but stream_view's)"
    else
      fail "ari validate --strict: main.ari's load warned or failed" "$out/validate-load.txt"
    fi
  fi
fi

# ari test (libcvc 3.7.13): how a site is named, its key in the state tree (tx_wtf), its credential,
# its account's handle in the E2EE key store (a long host's never loses the user id), and main.ari's
# slot_of (docs/COMPONENTS.md 3.6, 4.1). An ari without `test` skips.
if "$ARI" test --help >/dev/null 2>&1 || grep -q "ari test" <<<"$("$ARI" 2>&1)"; then
  "$ARI" test --net-allow "$base" "$root/tests/naming_test.ari" >"$out/naming-test.txt" 2>&1
  echo "exit $?" >>"$out/naming-test.txt"
  check "ari test: site keys, credentials, E2EE handles and slot_of" "$out/naming-test.txt" \
    "ok   " "exit 0"
else
  skip "ari test (this ari has none)"
fi

# ari test: components/session.ari mounted as a host mounts it (docs/COMPONENTS.md 3.2-3.8): out
# with no session kept, a guest, a session the host makes and hands over (adopt), no token in the
# state, a sign-out. Against a stub of its own, since its sign-out ends ada's session there.
if "$ARI" test --help >/dev/null 2>&1 || grep -q "ari test" <<<"$("$ARI" 2>&1)"; then
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port3" --log "$out/stub3.log" \
    2>"$out/stub3.stderr" &
  stub3_pid=$!
  for _ in $(seq 100); do [ -s "$work/port3" ] && break; sleep 0.05; done
  base3="http://127.0.0.1:$(cat "$work/port3" 2>/dev/null)"
  # CVC_DEVICE_KEY_FILE: the device key the site's own guest signs with (3.13), this run's only
  CVC_DEVICE_KEY_FILE="$work/device-key" "$ARI" test --net-allow "$base3" --set "sites.stub.instance=$base3" \
    "$root/tests/session_test.ari" >"$out/session-test.txt" 2>&1
  echo "exit $?" >>"$out/session-test.txt"
  kill "$stub3_pid" 2>/dev/null
  check "ari test: the session component (resume, guest, adopt, no token in state, traffic.live, sign-out, the site's own guest)" \
    "$out/session-test.txt" "ok   " "exit 0"
fi

# ari test: the sign-in events an outer app watches (tests/events_test.ari; docs/COMPONENTS.md
# 3.11), from a host that mounts only the session and the sign-in and reacts to sessions.one.event
# alone: none with nothing kept, then signed_in, restored, signed_out, switched and expired, in
# order. Against a stub of its own: it signs out there.
if "$ARI" test --help >/dev/null 2>&1 || grep -q "ari test" <<<"$("$ARI" 2>&1)"; then
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port10" --log "$out/stub10.log" \
    2>"$out/stub10.stderr" &
  stub10_pid=$!
  for _ in $(seq 100); do [ -s "$work/port10" ] && break; sleep 0.05; done
  base10="http://127.0.0.1:$(cat "$work/port10" 2>/dev/null)"
  "$ARI" test --net-allow "$base10" --set "sites.one.instance=$base10" \
    "$root/tests/events_test.ari" >"$out/events-test.txt" 2>&1
  echo "exit $?" >>"$out/events-test.txt"
  kill "$stub10_pid" 2>/dev/null
  check "ari test: the sign-in events (signed_in, restored, signed_out, switched, expired)" \
    "$out/events-test.txt" "ok   " "exit 0"
fi
# ... and from an app that shares the host's credentials but none of nicotina's state, as an app
# beside nicotina in a shell does (tests/peer_events_test.ari; docs/COMPONENTS.md 3.12): its own
# session watches the credential, and sees ada sign in, sign out, mary sign in (switched) and her
# token refused (signed_out), with nothing more.
if "$ARI" test --help >/dev/null 2>&1 || grep -q "ari test" <<<"$("$ARI" 2>&1)"; then
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port15" --log "$out/stub15.log" \
    2>"$out/stub15.stderr" &
  stub15_pid=$!
  for _ in $(seq 100); do [ -s "$work/port15" ] && break; sleep 0.05; done
  base15="http://127.0.0.1:$(cat "$work/port15" 2>/dev/null)"
  "$ARI" test --net-allow "$base15" --set "sites.one.instance=$base15" \
    "$root/tests/peer_events_test.ari" >"$out/peer-events-test.txt" 2>&1
  echo "exit $?" >>"$out/peer-events-test.txt"
  kill "$stub15_pid" 2>/dev/null
  check "ari test: a peer's sign-in events, from the shared credential alone" \
    "$out/peer-events-test.txt" "ok   " "exit 0"
fi

# ari test: the main-window picker (components/main_window.ari; libcvc's ARIADNE_SHELL_SH18b.md 9)
# under a document that stands in for the shell (tests/main_window_test.ari): signed out, ada's
# pictures a page at a time, Videos, a search, and the look a pick sends, which the stand-in
# writes into its settings. Then the stub's log: what each search asked for, all as ada, and the
# picked picture fetched by id with her sign-in (image.auth), as the shell's main window fetches it.
if "$ARI" test --help >/dev/null 2>&1 || grep -q "ari test" <<<"$("$ARI" 2>&1)"; then
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port16" --log "$out/stub16.log" \
    2>"$out/stub16.stderr" &
  stub16_pid=$!
  for _ in $(seq 100); do [ -s "$work/port16" ] && break; sleep 0.05; done
  base16="http://127.0.0.1:$(cat "$work/port16" 2>/dev/null)"
  "$ARI" test --net-allow "$base16" --set "sites.stub.instance=$base16" \
    "$root/tests/main_window_test.ari" >"$out/main-window-test.txt" 2>&1
  echo "exit $?" >>"$out/main-window-test.txt"
  kill "$stub16_pid" 2>/dev/null
  check "ari test: the main-window picker (pages, Pictures / Videos, a search, the look a pick sends)" \
    "$out/main-window-test.txt" "ok   " "exit 0"
  # Each search as "<who> <mime_type_prefix> <limit> <offset> <search>", in order.
  python3 -I -c 'import json, sys
from urllib.parse import parse_qs, urlsplit
for line in open(sys.argv[1]):
    d = json.loads(line)
    if d.get("method") != "GET":
        continue
    u = urlsplit(d["path"])
    q = {k: v[0] for k, v in parse_qs(u.query).items()}
    if u.path == "/social/files/search":
        print("search", d["authorization"], d["user"], q.get("mime_type_prefix"), q.get("limit"),
              q.get("offset"), q.get("search", "-"))
    elif u.path.startswith("/social/files/"):
        print("content", d["authorization"], d["user"], u.path)' "$out/stub16.log" \
    >"$out/main-window-served.txt" 2>&1
  page=8 # a page is two rows of four in a terminal (ari test lays out with FTXUI)
  check "... the stub: pictures, newest first, a page at a time to the end, then videos and a name" \
    "$out/main-window-served.txt" "search valid ada image/ $page 0 -" \
    "search valid ada image/ $page $page -" "search valid ada image/ $page $((2 * page)) -" \
    "search valid ada video/ $page 0 -" "search valid ada image/ $page 0 HARBOUR"
  check_not "... every search as ada" "$out/main-window-served.txt" "search none" "search rejected"
  check "... the picture picked fetched by its id, with ada's sign-in (image.auth)" \
    "$out/main-window-served.txt" "content valid ada /social/files/809/content"
fi

# A host that isn't nicotina (tests/host.ari, tests/host_two.ari; docs/COMPONENTS.md 3, 3.6): its
# own window, a session outside it (components/session.ari), and nicotina's profile, DMs and feed
# inside it, against stubs of their own, whose logs say what each view asked for. One kept session,
# no sign-in: every view's requests carry its token. The feed asked for a profile it doesn't show
# (nav.open), and the host opened it in the profile. The session's live connection brought a DM the
# host had the stub push, and the session's counts and queue have it (3.9, 3.10). Then two sites at once: a feed of each, each
# stub seeing only its own account, and one site signed out while the other stays in.
host_stub() { # host_stub N USER: a stub at $work/portN, its log $out/stubN.log
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port$1" --log "$out/stub$1.log" \
    --signed-in "$2" 2>"$out/stub$1.stderr" &
  eval "stub$1_pid=$!"
  for _ in $(seq 100); do [ -s "$work/port$1" ] && break; sleep 0.05; done
}
host_store() { # host_store PATH BASE USER...: the site's own credential name (site.ari's site-cred)
  local path=$1 b=$2 n
  shift 2
  n="txwtf.${b#http://}"
  mkdir -p "$(dirname "$path")" && chmod 700 "$(dirname "$path")"
  (umask 077 && for u in "$@"; do printf '%s %s %s\n' "${n//:/-}" "$b" "$(token "$u")"; done >>"$path")
}
# who the stub at log FILE served signed in, as "user path" lines, and what it was asked (its
# requests: not the lines on a live socket's end, {"ws": ...})
served() { python3 -I -c 'import json,sys
for l in open(sys.argv[1]):
    d=json.loads(l)
    if "method" in d: print(d["authorization"], d["user"], d["method"], d["path"].split("?")[0])' "$1"; }
host_stub 4 ada
base4="http://127.0.0.1:$(cat "$work/port4" 2>/dev/null)"
host_store "$work/host-store/credentials" "$base4" ada
"$ARI" snapshot --width 100 --height 70 --net-allow "$base4" --credential-store "$work/host-store/credentials" \
  "$root/tests/host.ari" --instance "$base4" >"$out/snap-host.txt" 2>&1
served "$out/stub4.log" >"$out/host-served.txt"
check "a host's own window holds nicotina's profile, DMs and feed, on its one session" \
  "$out/snap-host.txt" "The host's own view: hubs, say." "session: in ada" \
  "3 conversations" "The Difference Engine No. 2, working at last."
check "... the feed asked the host for a profile (nav.open), which the host opened in the profile" \
  "$out/snap-host.txt" "routed: feed asked for user:2" "@grace@${base4#http://}  Grace Hopper"
check "... what's new reached the host with no nicotina posting it: live, the counts, a DM pushed" \
  "$out/snap-host.txt" "live: on" "counts: alerts 3 conversations 3 unread 1" "newest: dm Through the socket"
check "... every view's requests carry the one session: ada's" "$out/host-served.txt" \
  "valid ada GET /user/" "valid ada GET /social/timeline/home" "valid ada GET /social/dm/conversations" \
  "valid ada GET /user/profile/2"
check_not "... and none signed in again, or asked without it" "$out/host-served.txt" \
  "POST /user/login" "invalid" "none None GET /user/" "none None GET /social/timeline/home"
# the same host in arigl (as text: arigl snapshot --terminal), and running, in tmux, in both of ari's
# terminal backends: the feed's nav.open routed to the profile, and a DM pushed through the socket
if [ -n "$ARIGL" ] && [ -x "$ARIGL" ]; then
  "$ARIGL" snapshot --terminal --frames 80 --width 100 --height 70 --net --net-allow "$base4" \
    --credential-store "$work/host-store/credentials" "$root/tests/host.ari" --instance "$base4" \
    >"$out/arigl-host.txt" 2>&1
  check "arigl snapshot --terminal: the same host, its views on the one session" "$out/arigl-host.txt" \
    "The host's own view: hubs, say." "session: in ada" "routed: feed asked for user:2"
fi
if command -v tmux >/dev/null; then
  for backend in ftxui tvision; do
    stop
    tmux -L "$sock" -f /dev/null new-session -d -s app -x 100 -y 50 \
      "$(printf '%q ' env TERM=xterm-256color "$ARI" run --backend "$backend" --net-allow "$base4" \
          --credential-store "$work/host-store/credentials" "$root/tests/host.ari" --instance "$base4"); sleep 60"
    STEP_SECONDS=15 step "tests/host.ari running ($backend): routed, and a DM through the socket" \
      "routed: feed asked for user:2" "live: on" "newest: dm Through the socket"
    stop
  done
fi
"$ARI" snapshot --width 100 --height 40 --net-allow "$base4" "$root/tests/host.ari" --instance "$base4" \
  >"$out/snap-host-out.txt" 2>&1
check "... with no session kept, each view says it isn't signed in" "$out/snap-host-out.txt" \
  "Not signed in to ${base4#http://}"
host_stub 5 grace
base5="http://127.0.0.1:$(cat "$work/port5" 2>/dev/null)"
host_stub 6 ada
base6="http://127.0.0.1:$(cat "$work/port6" 2>/dev/null)"
host_store "$work/host-two/credentials" "$base6" ada
host_store "$work/host-two/credentials" "$base5" grace
"$ARI" snapshot --width 180 --height 30 --net-allow "$base6" --net-allow "$base5" \
  --credential-store "$work/host-two/credentials" "$root/tests/host_two.ari" --one "$base6" --two "$base5" \
  >"$out/snap-host-two.txt" 2>&1
key6=$(printf '%s' "${base6#http://}" | tr '.:' '__')
key5=$(printf '%s' "${base5#http://}" | tr '.:' '__')
served "$out/stub6.log" >"$out/host-two-served6.txt"
served "$out/stub5.log" >"$out/host-two-served5.txt"
check "two sites at once: sessions named by their sites' keys, one signed out, the other still in" \
  "$out/snap-host-two.txt" "one: $key6 out signed-out" "two: $key5 in  grace" \
  "Not signed in to ${base6#http://}" "Signed in to ${base5#http://}."
check "... the first site served ada alone, and her sign-out" "$out/host-two-served6.txt" \
  "valid ada GET /user/" "valid ada POST /user/logout"
check_not "... and never grace" "$out/host-two-served6.txt" "grace"
check "... the second served grace alone" "$out/host-two-served5.txt" "valid grace GET /social/timeline/home"
check_not "... and never ada" "$out/host-two-served5.txt" " ada "
kill "$stub4_pid" "$stub5_pid" "$stub6_pid" 2>/dev/null

# The sign-in alone (tests/host_signin.ari): a host that mounts nicotina's session and sign-in and
# nothing else of nicotina's loads with no warning, as the sublevels app mounts them; signed out it
# shows the form, with a kept session it says who is signed in, and in a terminal it signs in once.
"$ARI" check --net-allow "$base4" "$root/tests/host_signin.ari" --instance "$base4" \
  >"$out/check-host-signin.txt" 2>&1
echo "exit $?" >>"$out/check-host-signin.txt"
check "the sign-in mounted alone loads with no warning" "$out/check-host-signin.txt" "exit 0"
# ari check attaches no relay links, so the one thing it may lack is the session's optional
# device key (the site's own guest, docs/COMPONENTS.md 3.13), which ari run and test have
grep "warning" "$out/check-host-signin.txt" | grep -v "optional requirement device-sign-challenge" \
  >"$out/check-host-signin-other.txt"
check_not "... none at all (but the device key ari check lacks)" "$out/check-host-signin-other.txt" "warning"
host_stub 9 ada
base9="http://127.0.0.1:$(cat "$work/port9" 2>/dev/null)"
"$ARI" snapshot --width 90 --height 24 --net-allow "$base9" "$root/tests/host_signin.ari" --instance "$base9" \
  >"$out/snap-host-signin.txt" 2>&1
check "... signed out: the form, in the host's window" "$out/snap-host-signin.txt" \
  "The host's own view: a hub, say." "Username: [" "Password: [" "[ Sign in ]"
host_store "$work/host-signin/credentials" "$base9" ada
"$ARI" snapshot --width 90 --height 24 --net-allow "$base9" --credential-store "$work/host-signin/credentials" \
  "$root/tests/host_signin.ari" --instance "$base9" >"$out/snap-host-signin-in.txt" 2>&1
check "... a kept session: who is signed in, and Sign out" "$out/snap-host-signin-in.txt" \
  "session: in" "Signed in to ${base9#http://} as ada" "[ Sign out ]"
if command -v tmux >/dev/null; then
  stop
  tmux -L "$sock" -f /dev/null new-session -d -s app -x 90 -y 24 \
    "$(printf '%q ' env TERM=xterm-256color "$ARI" run --net-allow "$base9" "$root/tests/host_signin.ari" \
        --instance "$base9"); sleep 60"
  if wait_for "sign-in alone: the form" "Username: [" 10; then
    form_focus; type_text ada; keys Tab; type_text "correct horse"; keys Tab; keys Enter
    STEP_SECONDS=10 step "sign-in alone, in a terminal: signed in" "Signed in to ${base9#http://} as ada" \
      "session: in"
  else fail "sign-in alone: the form" "$out/tmux-$(slug "sign-in alone: the form").txt"; fi
  stop
  if [ "$(grep -c '"path": "/user/login"' "$out/stub9.log")" = 1 ]
  then pass "... one /user/login"
  else fail "... one /user/login" "$out/stub9.log"; fi
fi
kill "$stub9_pid" 2>/dev/null
# The DMs alone (tests/host_dm.ari; docs/COMPONENTS.md 2.1): a host that mounts nicotina's session,
# sign-in and DMs and nothing else of nicotina's, as the sublevels app mounts them for its signed-in
# users. ari check: no warning with --e2ee-store, and none but the e2ee-* verbs' optional
# requirements without it. Then a round trip between two such hosts on one stub, ada's and
# grace's, in tmux: ada writes in conversation 900, grace's host shows it and she answers, and
# ada's host shows the answer.
host_stub 11 ada
mkdir -p "$work/dm-keys" && chmod 700 "$work/dm-keys"
base11="http://127.0.0.1:$(cat "$work/port11" 2>/dev/null)"
"$ARI" check --net-allow "$base11" --e2ee-store "$work/dm-keys/e2ee" "$root/tests/host_dm.ari" \
  --instance "$base11" >"$out/check-host-dm-keys.txt" 2>&1
echo "exit $?" >>"$out/check-host-dm-keys.txt"
check "the DMs mounted alone (session, sign-in, DMs) load with no warning where the host keeps keys" \
  "$out/check-host-dm-keys.txt" "exit 0"
grep "warning" "$out/check-host-dm-keys.txt" | grep -v "optional requirement device-sign-challenge" \
  >"$out/check-host-dm-keys-other.txt"
check_not "... none at all (but the device key ari check lacks)" "$out/check-host-dm-keys-other.txt" "warning"
"$ARI" check --net-allow "$base11" "$root/tests/host_dm.ari" --instance "$base11" \
  >"$out/check-host-dm.txt" 2>&1
echo "exit $?" >>"$out/check-host-dm.txt"
grep "warning" "$out/check-host-dm.txt" | grep -v -e "optional requirement e2ee-" \
  -e "optional requirement device-sign-challenge" >"$out/check-host-dm-other.txt"
check "... where it keeps none, it loads" "$out/check-host-dm.txt" "exit 0" \
  "optional requirement e2ee-seal"
check_not "... warning of nothing but the e2ee-* verbs and the device key it lacks" "$out/check-host-dm-other.txt" "warning"
if command -v tmux >/dev/null; then
  kill "$stub11_pid" 2>/dev/null
  # ada's and grace's sessions, both live at one stub
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port13" --log "$out/stub13.log" \
    --signed-in ada --signed-in grace 2>"$out/stub13.stderr" &
  stub13_pid=$!
  for _ in $(seq 100); do [ -s "$work/port13" ] && break; sleep 0.05; done
  base13="http://127.0.0.1:$(cat "$work/port13" 2>/dev/null)"
  host_store "$work/dm-ada/credentials" "$base13" ada
  host_store "$work/dm-grace/credentials" "$base13" grace
  dm_host() { # dm_host USER: the DMs host as USER, at conversation 900, in a tmux pane
    stop
    tmux -L "$sock" -f /dev/null new-session -d -s app -x 90 -y 30 \
      "$(printf '%q ' env TERM=xterm-256color "$ARI" run --net-allow "$base13" \
          --credential-store "$work/dm-$1/credentials" "$root/tests/host_dm.ari" \
          --instance "$base13" --goto dm:900); sleep 60"
  }
  dm_host ada
  step "DMs alone, ada's host: the conversation" "Lunch on Thursday?" "Message: ["
  type_text "From ada's host, Grace."
  keys Enter
  step "DMs alone, ada's host: sent" "Sent." "  From ada's host, Grace."
  dm_host grace
  step "DMs alone, grace's host: ada's message" "  From ada's host, Grace." "Message: ["
  type_text "Got it, Ada, from mine."
  keys Enter
  step "DMs alone, grace's host: her answer sent" "Sent." "  Got it, Ada, from mine."
  stop
  "$ARI" snapshot --width 90 --height 30 --net-allow "$base13" --credential-store "$work/dm-ada/credentials" \
    "$root/tests/host_dm.ari" --instance "$base13" --goto dm:900 >"$out/snap-host-dm-back.txt" 2>&1
  check "DMs alone, ada's host again: grace's answer" "$out/snap-host-dm-back.txt" \
    "  From ada's host, Grace." "  Got it, Ada, from mine."
  kill "$stub13_pid" 2>/dev/null
else
  kill "$stub11_pid" 2>/dev/null
fi
# The feed alone and the profile alone (tests/host_feed.ari, tests/host_profile.ari; docs/COMPONENTS.md
# 2.1): hosts that mount nicotina's session, sign-in and one view component and nothing else of
# nicotina's, as the sublevels app mounts them inside its own views. ari check: no warning but the
# optional requirements the component lists. With a kept session, ada's at a stub of their own: the
# feed shows charles's post, the profile ada's own, every request with her token and no sign-in. A
# host's goto: the feed opens a post, and asks the host for a profile (nav.open); the profile opens
# grace's, and asks the host for a post.
host_stub 14 ada
base14="http://127.0.0.1:$(cat "$work/port14" 2>/dev/null)"
host_store "$work/host-views/credentials" "$base14" ada
for view in feed profile; do
  "$ARI" check --net-allow "$base14" "$root/tests/host_$view.ari" --instance "$base14" \
    >"$out/check-host-$view.txt" 2>&1
  echo "exit $?" >>"$out/check-host-$view.txt"
  grep "warning" "$out/check-host-$view.txt" | grep -v "optional requirement " >"$out/check-host-$view-other.txt"
  check "the $view mounted alone (session, sign-in, $view) loads" "$out/check-host-$view.txt" "exit 0"
  check_not "... warning of nothing but optional requirements this host lacks" \
    "$out/check-host-$view-other.txt" "warning"
done
"$ARI" snapshot --width 90 --height 30 --net-allow "$base14" --credential-store "$work/host-views/credentials" \
  "$root/tests/host_feed.ari" --instance "$base14" >"$out/snap-host-feed.txt" 2>&1
check "the feed alone, a kept session: the feed, charles's post first" "$out/snap-host-feed.txt" \
  "The host's own view: a hub, say." "Signed in to ${base14#http://} as ada" \
  "Show: (*) Following  ( ) Everyone  ( ) Friends" "Charles Babbage  @charles@${base14#http://}" \
  "The Difference Engine No. 2, working at last. #engines #brass"
"$ARI" snapshot --width 90 --height 30 --net-allow "$base14" --credential-store "$work/host-views/credentials" \
  "$root/tests/host_profile.ari" --instance "$base14" >"$out/snap-host-profile.txt" 2>&1
check "the profile alone, a kept session: ada's own, her tab of posts" "$out/snap-host-profile.txt" \
  "The host's own view: a hub, say." "@ada@${base14#http://}  Ada Lovelace" \
  "[ Refresh ][ Sign out ][ Admin ]" "Show: (*) Posts  ( ) Replies  ( ) Balances  ( ) Settings" \
  "Hello, TX.WTF."
"$ARI" snapshot --width 90 --height 30 --net-allow "$base14" --credential-store "$work/host-views/credentials" \
  "$root/tests/host_feed.ari" --instance "$base14" --goto post:312 >"$out/snap-host-feed-post.txt" 2>&1
check "... the feed's goto post:312: the post whole" "$out/snap-host-feed-post.txt" \
  "Tags: (*) #engines  ( ) #brass  [ Open tag ]" "Link: ${base14}/app/post/312"
"$ARI" snapshot --width 90 --height 30 --net-allow "$base14" --credential-store "$work/host-views/credentials" \
  "$root/tests/host_feed.ari" --instance "$base14" --goto user:2 >"$out/snap-host-feed-user.txt" 2>&1
check "... the feed's goto user:2, which it doesn't show: asked of the host (nav.open)" \
  "$out/snap-host-feed-user.txt" "asked: feed asked for user:2"
"$ARI" snapshot --width 90 --height 30 --net-allow "$base14" --credential-store "$work/host-views/credentials" \
  "$root/tests/host_profile.ari" --instance "$base14" --goto user:2 >"$out/snap-host-profile-user.txt" 2>&1
check "... the profile's goto user:2: grace's, with Unfollow and Message" "$out/snap-host-profile-user.txt" \
  "@grace@${base14#http://}  Grace Hopper" "[ Unfollow ][ Message ]"
"$ARI" snapshot --width 90 --height 30 --net-allow "$base14" --credential-store "$work/host-views/credentials" \
  "$root/tests/host_profile.ari" --instance "$base14" --goto post:312 >"$out/snap-host-profile-post.txt" 2>&1
check "... the profile's goto post:312, which it doesn't show: asked of the host (nav.open)" \
  "$out/snap-host-profile-post.txt" "asked: profile asked for post:312"
if [ -n "$ARIGL" ] && [ -x "$ARIGL" ]; then
  for view in feed profile; do
    "$ARIGL" snapshot --terminal --frames 80 --width 90 --height 30 --net --net-allow "$base14" \
      --credential-store "$work/host-views/credentials" "$root/tests/host_$view.ari" --instance "$base14" \
      >"$out/arigl-host-$view.txt" 2>&1
  done
  check "arigl snapshot --terminal: the feed alone" "$out/arigl-host-feed.txt" \
    "Charles Babbage  @charles@${base14#http://}"
  check "arigl snapshot --terminal: the profile alone" "$out/arigl-host-profile.txt" \
    "@ada@${base14#http://}  Ada Lovelace"
fi
served "$out/stub14.log" >"$out/host-views-served.txt"
check "... every request on the one session: ada's" "$out/host-views-served.txt" \
  "valid ada GET /user/" "valid ada GET /social/timeline/home" "valid ada GET /social/posts/312" \
  "valid ada GET /user/profile/2"
check_not "... and none signed in again, or asked without it" "$out/host-views-served.txt" \
  "POST /user/login" "invalid" "none None GET /user/" "none None GET /social/timeline/home"
kill "$stub14_pid" 2>/dev/null
# Live updates (docs/COMPONENTS.md 3.9), in the terminal, against a stub of its own: signed in, the
# session opens /ws/events with a single-use ticket and the bar's live icon shows no badge. A DM
# pushed through the socket shows in the tray at once, not at the next 30 s (the bell: its
# notification, and the message itself); the stub drops the
# socket, the session connects again, and the next push shows too.
if command -v tmux >/dev/null; then
  host_stub 7 ada
  base7="http://127.0.0.1:$(cat "$work/port7" 2>/dev/null)"
  xdg7=$work/xdg-live
  host_store "$xdg7/nicotina/credentials" "$base7" ada
  push7() { curl -s -X POST -H 'Content-Type: application/json' -d "$1" "$base7/stub/$2" >/dev/null; }
  t="live updates (ftxui)"
  start ftxui "$xdg7" "$base7"
  step "$t: signed in, the session live" "Signed in to ${base7#http://}" "⇅ "
  check_not "$t: ... the live icon with no badge" "$out/tmux-$(slug "$t: signed in, the session live").txt" "⇅1"
  if grep -qF '"path": "/ws/events", "status": 101, "authorization": "ticket", "user": "ada"' "$out/stub7.log"
  then pass "$t: ... over a single-use ticket, not the session's token"
  else fail "$t: ... over a single-use ticket, not the session's token" "$out/stub7.log"; fi
  push7 '{"type": "direct_message", "from": "grace", "conversation_id": 900, "text": "Live, Ada?"}' push
  STEP_SECONDS=5 step "$t: a DM through the socket, in the tray at once" "✉1" "🔔4"
  push7 '{}' drop
  sleep 3 # gone, and back after the first wait (2 s)
  push7 '{"type": "reply", "message": "Grace Hopper replied to your post", "related_id": 314}' push
  STEP_SECONDS=5 step "$t: dropped, connected again, the next one in too" "🔔5"
  if [ "$(grep -c '"path": "/ws/events", "status": 101, "authorization": "ticket"' "$out/stub7.log")" -ge 2 ]
  then pass "$t: ... on a new ticket"
  else fail "$t: ... on a new ticket" "$out/stub7.log"; fi
  # while live, no asking every 30 s: no /notifications/count over 32 s with nothing pushed
  asked=$(grep -c '"path": "/notifications/count"' "$out/stub7.log")
  sleep 32
  if [ "$(grep -c '"path": "/notifications/count"' "$out/stub7.log")" = "$asked" ]
  then pass "$t: while live, nothing asked every 30 s"
  else fail "$t: while live, nothing asked every 30 s" "$out/stub7.log"; fi
  stop
  kill "$stub7_pid" 2>/dev/null
fi
# A site without live updates (no /ws/ticket, as txwtf 0.4.0's sites): the live icon has a badge,
# its menu says what's new is asked every 30 s, and it is.
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port8" --log "$out/stub8.log" \
  --signed-in ada --no-live 2>"$out/stub8.stderr" &
stub8_pid=$!
for _ in $(seq 100); do [ -s "$work/port8" ] && break; sleep 0.05; done
base8="http://127.0.0.1:$(cat "$work/port8" 2>/dev/null)"
host_store "$work/no-live/credentials" "$base8" ada
"$ARI" snapshot --width 100 --height 8 --net-allow "$base8" --credential-store "$work/no-live/credentials" \
  "$main" --instance "$base8" >"$out/snap-no-live.txt" 2>&1
check "a site without live updates: the live icon has a badge" "$out/snap-no-live.txt" "⇅1"
check_not "... and no socket was asked for" "$out/stub8.log" '"/ws/events"'
kill "$stub8_pid" 2>/dev/null

# nicotina as an application of libcvc's shell (docs/COMPONENTS.md 3.12), as a page or a package
# runs it: a catalog entry whose doc is main.ari, with its own credential store. libcvc 4.0.11's
# shell passes it no argv and applies no args: defaults, so main.ari takes the site from
# shell_entry.json beside it, and its defaults for the rest, with no warning. Without the file,
# tx.wtf. The shell is the host's own (cvc://components/shell.ari, installed beside ari).
shell_doc=$(dirname "$ARI")/../share/libcvc/ariadne/components/shell.ari
if [ -f "$shell_doc" ]; then
  sa=$work/shell-app
  mkdir -p "$sa" && cp -R "$root/share/nicotina" "$sa/nicotina"
  printf '{"instance": "%s"}\n' "$base" >"$sa/nicotina/shell_entry.json"
  host_store "$sa/store/credentials" "$base" ada
  printf '{"demos": [{"slug": "nicotina", "title": "nicotina", "desc": "a TX.WTF client", "doc": "nicotina/main.ari", "credential_store": "%s"}]}\n' \
    "$sa/store/credentials" >"$sa/apps.json"
  shell_app() { # shell_app NAME: the shell with nicotina open, as text
    (cd "$sa" && "$ARI" snapshot --width 100 --height 30 --frames 60 --net-allow "$base" --set tree.launcher.open=0 \
      "$shell_doc" --catalog apps.json --open nicotina) >"$out/snap-shell-app-$1.txt" 2>&1
  }
  shell_app entry
  check "a shell's application, no argv: shell_entry.json's site, signed in from the entry's store" \
    "$out/snap-shell-app-entry.txt" "Signed in to ${base#http://}"
  check_not "... and no warning" "$out/snap-shell-app-entry.txt" "warning"
  # A file that lands after main.ari's init: (ari loads it on a thread of its own, here a padded
  # one): on_ready: starts nicotina at its site once it is in, not at tx.wtf. Its sign-in may
  # still be under way when the snapshot is taken, so the check is the site's host.
  python3 -I -c 'import json, sys; json.dump({"instance": sys.argv[1], "pad": ["x" * 100] * 200000}, open(sys.argv[2], "w"))' \
    "$base" "$sa/nicotina/shell_entry.json"
  shell_app late
  check "... a shell_entry.json that lands after init: still its site (on_ready:)" \
    "$out/snap-shell-app-late.txt" "${base#http://}"
  check_not "... not tx.wtf's" "$out/snap-shell-app-late.txt" "tx.wtf"
  check_not "... and no warning" "$out/snap-shell-app-late.txt" "warning"
  printf '{"instance": "%s"}\n' "$base" >"$sa/nicotina/shell_entry.json"
  # given an argv, the file is ignored: the command line's site
  "$ARI" snapshot --width 100 --height 12 --net-allow "$base" --net-allow "$base2" \
    "$sa/nicotina/main.ari" --instance "$base2" >"$out/snap-shell-app-argv.txt" 2>&1
  check "... run with --instance: its site (its menu), not shell_entry.json's" \
    "$out/snap-shell-app-argv.txt" " ${base2#http://} "
  rm "$sa/nicotina/shell_entry.json"
  shell_app none
  check "... without shell_entry.json: tx.wtf's sign-in" "$out/snap-shell-app-none.txt" "Sign in to tx.wtf"
  check_not "... and no warning" "$out/snap-shell-app-none.txt" "warning"
else
  skip "nicotina as a shell's application (no shell.ari beside this ari: $shell_doc)"
fi

# --- 3. ari snapshot --------------------------------------------------------------------------

snap() { # snap NAME BACKEND STORE [doc args...]
  local name=$1 backend=$2 store=$3
  shift 3
  local flags=(--backend "$backend" --width 80 --height 24 --net --net-allow "$base")
  [ -n "$store" ] && flags+=(--credential-store "$store")
  "$ARI" snapshot "${flags[@]}" "$main" --instance "$base" "$@" >"$out/$name.txt" 2>&1
}

# Whether this ari shows pictures from a URL (image.url, transfix/libcvc#931): where it does,
# the avatar and the banner are pictures, not the placeholders.
pictures=
lacks image.url || pictures=1
# Whether this ari plays video and audio (media.player: ari-media and arigl with
# transfix/libcvc#935): then a card's recording has a player, three Tab stops (Play, the seek
# slider, Mute), and four where the player has a Loop box too (libcvc 3.7.13, #1079; the players'
# snapshot below tells). Its video plays with no controls, so no stops: the viewer has them.
media=
lacks media.player || media=1
player_stops=0
[ -n "$media" ] && player_stops=3
# Whether this ari draws a post's :emoji: (text.emoji, transfix/libcvc#1052): a standard one's
# shortcode becomes its character; a custom one stays its :name: in a terminal, which can't put
# a picture in a line of text.
emoji=
lacks text.emoji || emoji=1
# Whether this ari draws a post's text as rich text (text.runs, transfix/libcvc#1180): its
# mentions, hashtags and URLs are links then, and in a terminal each link is a Tab stop, before
# its card's buttons. The first card has two (#engines, #brass), and the feed's first page five
# (with post 306's @ada and URL, and post 303's #engines).
runs=
lacks text.runs || runs=1
card1_links=0
page1_links=0
[ -n "$runs" ] && card1_links=2 page1_links=5
# Whether this ari picks and uploads files (file-pick and http-upload, transfix/libcvc#1190): a new
# post then has Attach. ari has no picker of its own, so the Runtime draws an Open file window.
attach=
lacks file-pick || attach=1
# Whether this ari saves a URL as a file (save-url, libcvc 4.0.9's #1533): a mail attachment with
# a URL then has Save between View and Save to files.
saveurl=
lacks save-url || saveurl=1
mail_btns="[ View ][ Save to files ]"
[ -n "$saveurl" ] && mail_btns="[ View ][ Save ][ Save to files ]"
# check_line NAME FILE A B: a line of FILE has both A and B (a row and its buttons).
check_line() {
  if grep -F -- "$3" "$2" | grep -qF -- "$4"; then pass "$1"; else
    fail "$1: no line with [$3] and [$4]" "$2"
  fi
}
# Whether a window's title bar has a maximize button (ui.maximize, libcvc 3.7.13's #1086): the
# nicotina menu's Maximize the window is on then, and the tmux walk below uses it.
maximize=
ari_info=$("$ARI" info 2>/dev/null || true) # whole: grep -q on a pipe can SIGPIPE ari under pipefail
awk '$1 == "ui.maximize" && $2 == "yes" { f = 1 } END { exit !f }' <<<"$ari_info" && maximize=1
# The picture the tmux cases attach: a small PNG, drawn by the stub's own writer.
attach_file=$work/attach/kitten.png
mkdir -p "$work/attach"
python3 -I -B -c "
import sys; sys.path.insert(0, sys.argv[1]); import stub_txwtf as s
open(sys.argv[2], 'wb').write(s.png(24, 16, lambda x, y: (240, 160 if (x + y) % 2 else 120, 60)))" \
  "$here" "$attach_file"
attach_size=$(wc -c <"$attach_file" | tr -d ' ')
# ... and one over 8 MiB, which goes by the resumable upload, in chunks.
attach_big=$work/attach/engine-log.bin
head -c $((9 * 1024 * 1024 + 4321)) /dev/urandom >"$attach_big"
# check_upload NAME FILENAME FILE: the stub's log has FILENAME uploaded whole: FILE's size and
# sha256.
check_upload() {
  local want
  want="\"upload\": \"$2\", \"size\": $(wc -c <"$3" | tr -d ' '), \"sha256\": \"$(sha256sum "$3" | cut -d' ' -f1)\""
  if grep -qF -- "$want" "$out/stub.log"; then pass "$1"; else
    fail "$1: the stub's log has no [$want]" "$out/stub.log"
  fi
}
# The bar along the window's top, in every view.
bar="[ Back ][ Home ][ Tags ][ Search ][ Alerts ][ Profile ][ Post ][ DMs ]"
# The first card's counts and buttons, and View on its first attachment's row (it has a picture
# and a video), inside the card's frame. (The window's own frame is rounded, or heavy while it
# has the focus, by host: the checks look inside it.)
open_row="│↩5 ⇄3 ♥21 · 310 views              [ Open ][ Reply ][ Like ][ Repost ]"
view_row="│[image] engine-diagram.png · 47 KB · The engine, from the ... [ View ]"

for backend in ftxui tvision; do
  snap "snap-$backend-signin" "$backend" "" --user ada
  check "ari snapshot ($backend): the sign-in form" "$out/snap-$backend-signin.txt" \
    "Sign in to TX.WTF ($hostport)" "Site: < $base >" "Username: [ada" "Password: []" "[ Sign in ]" \
    "[ ] Advanced options" "No account here? [ Create an account ]" \
    "How busy is it? [ Site traffic ]"
  check_not "ari snapshot ($backend): ... the session's length only under them" \
    "$out/snap-$backend-signin.txt" "Session:"
  # Under the Site combo, the site as its sign-in page shows it (GET /social/site-info): its
  # name, tagline and txwtf version, beside its logo where this ari draws pictures by URL.
  check "ari snapshot ($backend): ... under Site, the site's name, tagline and txwtf version" \
    "$out/snap-$backend-signin.txt" "TX.WTF" "Austin's crypto club, on the web." "txwtf 0.6.0" &&
    check "ari snapshot ($backend): ... from GET /social/site-info" "$out/stub.log" \
      '"path": "/social/site-info"'

  store=$work/snap-$backend/credentials
  seed_store "$store" ada
  snap "snap-$backend-feed" "$backend" "$store"
  # A card's rows from its left edge, without the padding to its right edge: how wide a card is
  # comes from ari (4.0.10's window gives its scroll bar a column of its own), not from nicotina.
  check "ari snapshot ($backend): a stored session opens the home feed, a card a post" \
    "$out/snap-$backend-feed.txt" " TX.WTF ($hostport) " "$bar 2" \
    "Show: (*) Following  ( ) Everyone  ( ) Friends" "Signed in to 127.0.0.1" \
    " Charles Babbage  @charles@$hostport" " 2026-10-30 22:40" \
    "│The Difference Engine No. 2, working at last. #engines #brass " \
    "│#engines  #brass "
  check_not "ari snapshot ($backend): ... and no In browser button" "$out/snap-$backend-feed.txt" \
    "In browser"
  if [ -z "$pictures$media" ]; then
    check "ari snapshot ($backend): ... its attachments, a row each" "$out/snap-$backend-feed.txt" \
      "│[image] engine-diagram.png · 47 KB · The engine, from the side " \
      "│[video] engine.mp4 · 11 KB "
  fi
  if [ -z "$pictures" ]; then
    check "ari snapshot ($backend): ... the author's initials, and the next card" \
      "$out/snap-$backend-feed.txt" "│(CB) Charles Babbage  @charles@$hostport" "│     2026-10-30 22:40" \
      "$open_row" "$view_row" \
      "│(GH) Grace Hopper  @grace@$hostport"
  fi
  grep -v '^ari: ' "$out/snap-$backend-feed.txt" >"$work/frame.txt"
  if [ "$(wc -l <"$work/frame.txt")" -le 24 ] && [ "$(wc -L <"$work/frame.txt")" -le 80 ] &&
    grep -qE '^  [╰┗][─┴━┷]{70}' "$work/frame.txt"; then
    pass "ari snapshot ($backend): the feed fits 80x24, its frame whole"
  else
    fail "ari snapshot ($backend): the feed runs past 80x24" "$out/snap-$backend-feed.txt"
  fi
  # Each site's menu in the bar: named by its host where this ari names a loaded document's menu
  # by the load's name: (libcvc 4.0.7), else "nicotina 1", "nicotina 2".
  if [ -z "${two_menus:-}" ]; then
    printf '%s\n' 'meta: {name: probe}' 'menubar:' '  - menu_item: P' '    on: (state-set "p" 1)' \
      'root: [{text: p}]' >"$work/name-probe-mod.ari"
    printf '%s\n' 'meta: {min_libcvc: 3.7.5}' 'init: (state-set "n" "probe-named")' 'root:' \
      '  - load: name-probe-mod.ari' '    name: n' >"$work/name-probe.ari"
    if "$ARI" snapshot --width 60 --height 4 "$work/name-probe.ari" 2>/dev/null |
      grep -qF 'probe-named'; then
      two_menus=" Sites  $hostport  $hostport2 "
    else
      two_menus=" Sites  nicotina 1  nicotina 2 "
    fi
  fi
  # Two sites at once: the store keeps a session on each, ada's on this site under "txwtf" (the
  # name nicotina gave its one site's session before), grace's on the second under its own name,
  # txwtf.<host> (site.ari's site-cred-name: ":" goes to "-"). Each opens its own copy of the
  # client, signed in, with its own menu in the bar; the second's window is in front.
  two=$work/snap-$backend-two/credentials
  seed_store "$two" ada
  (umask 077 && printf 'txwtf.%s %s %s\n' "$(printf '%s' "$hostport2" | tr ':' '-')" "$base2" \
    "$(token grace)" >>"$two")
  "$ARI" snapshot --backend "$backend" --width 80 --height 24 --net --net-allow "$base" \
    --net-allow "$base2" --credential-store "$two" "$main" --instance "$base" --sites "$base2" \
    --start profile >"$out/snap-$backend-two.txt" 2>&1
  check "ari snapshot ($backend): two sites' sessions: a copy each, a menu each, both signed in" \
    "$out/snap-$backend-two.txt" "$two_menus" \
    " @grace@$hostport2  Grace Hopper" "Signed in to $hostport2."
  # One tray for every site (main.ari's), where the host has one (notify): one mail icon,
  # counting every site's unread conversations, and one bell, however many sites are signed in.
  if ! lacks notify; then
    if python3 -I -B -c '
import sys
bar = next(l for l in open(sys.argv[1], encoding="utf-8") if not l.startswith("ari: "))
sys.exit(0 if bar.count("✉") == 1 and bar.count("\U0001F514") == 1 else 1)' \
      "$out/snap-$backend-two.txt"; then
      pass "ari snapshot ($backend): ... one tray for both sites: one mail icon, one bell"
    else
      fail "ari snapshot ($backend): ... one tray for both sites: one mail icon, one bell" \
        "$out/snap-$backend-two.txt"
    fi
  fi
  snap "snap-$backend-resume" "$backend" "$store" --start profile
  check "ari snapshot ($backend): --start profile: the profile, as the web app lays it out" \
    "$out/snap-$backend-resume.txt" " TX.WTF ($hostport) " "$bar" " @ada@$hostport  Ada Lovelace" \
    "Writes notes on the analytical engine. Prefers punched cards t..." \
    "admin · Verified · online" "GB · Joined 2025-03-01 · 42 posts · 1234 views" \
    "Groups: users, analysts" "[ Refresh ][ Sign out ][ Admin ]" \
    "Show: (*) Posts  ( ) Replies  ( ) Balances" \
    "2026-10-30  Finished the notes on Menabrea's paper. Not...  ↩2 ♥5 [ Open ]" \
    "2026-10-28  The Analytical Engine weaves algebraic patt...  ↩4 ♥9 [ Open ]" \
    "2026-10-24  Hello, TX.WTF." "[ Newer ][ Older ]  Page 1" "Signed in to 127.0.0.1"
  if [ -z "$pictures" ]; then
    check "ari snapshot ($backend): ... the banner and avatar placeholders" \
      "$out/snap-$backend-resume.txt" "████████" "╭──────╮ @ada@$hostport  Ada Lovelace" \
      "│  AL  │ Writes notes" "│      │ admin · Verified" "╰──────╯ GB · Joined"
  else
    # The card's picture (card_image_url) is half-blocks behind its text, as the web app dims it
    # behind the card.
    check "ari snapshot ($backend): ... the card's picture behind its text" \
      "$out/snap-$backend-resume.txt" "▀Writes notes" "▀admin · Verified" "▀GB · Joined" \
      "views▀▀▀"
  fi
  # The owner found the SCRIP runway (days left at the current burn) confusing: it is gone.
  check_not "ari snapshot ($backend): ... no Runway, no replies on the Posts tab" \
    "$out/snap-$backend-resume.txt" "Runway" "Thank you, Mr. Babbage." "Testing, testing."
  # The frame alone: a host's warnings (an older ari's about the spinner) go to the same file.
  grep -v '^ari: ' "$out/snap-$backend-resume.txt" >"$work/frame.txt"
  if [ "$(wc -l <"$work/frame.txt")" -le 24 ] && [ "$(wc -L <"$work/frame.txt")" -le 80 ]; then
    pass "ari snapshot ($backend): the profile fits 80x24"
  else
    fail "ari snapshot ($backend): the profile runs past 80x24" "$out/snap-$backend-resume.txt"
  fi
  # Your content filter, the profile's Settings tab: the level the server keeps (txwtf's
  # default, -3), what it means, and that your own posts always show.
  snap "snap-$backend-settings" "$backend" "$store" --start settings
  check "ari snapshot ($backend): --start settings: your content filter" \
    "$out/snap-$backend-settings.txt" "Show: ( ) Posts  ( ) Replies  ( ) Balances  (*) Settings" \
    "Your content filter: a post's score is its likes less its dislikes." \
    "Hide below: < -3  hide flagged (default) >" \
    "Hiding posts scored below -3 (hide flagged), the default." \
    "Your own posts, and promoted ones, always show."
  grep -v '^ari: ' "$out/snap-$backend-settings.txt" >"$work/frame.txt"
  if [ "$(wc -l <"$work/frame.txt")" -le 24 ] && [ "$(wc -L <"$work/frame.txt")" -le 80 ]; then
    pass "ari snapshot ($backend): the Settings tab fits 80x24"
  else
    fail "ari snapshot ($backend): the Settings tab runs past 80x24" "$out/snap-$backend-settings.txt"
  fi
  # Your call rules, the profile's Calls tab (GET /calls/policy): the stub's defaults, as
  # txwtf's, each a choice saved as it's picked.
  snap "snap-$backend-calls" "$backend" "$store" --start calls
  check "ari snapshot ($backend): --start calls: your call rules" \
    "$out/snap-$backend-calls.txt" "( ) Settings  (*) Calls" \
    "Who can call you here, and message you as a guest:" "Who can call: < everyone >" \
    "Guests: < may call you >" "Guests' DMs: < may start one with you >" \
    "In a call: < mutual follows see it >" "Countries: < any >" \
    "A call these rules refuse only ever says 'unavailable' to its caller."
  check_not "ari snapshot ($backend): ... no countries to type while any are let in" \
    "$out/snap-$backend-calls.txt" "Codes"
  grep -v '^ari: ' "$out/snap-$backend-calls.txt" >"$work/frame.txt"
  if [ "$(wc -l <"$work/frame.txt")" -le 24 ] && [ "$(wc -L <"$work/frame.txt")" -le 80 ]; then
    pass "ari snapshot ($backend): the Calls tab fits 80x24"
  else
    fail "ari snapshot ($backend): the Calls tab runs past 80x24" "$out/snap-$backend-calls.txt"
  fi

  seed_store "$store" stale
  snap "snap-$backend-expired" "$backend" "$store"
  check "ari snapshot ($backend): an expired session goes back to the sign-in form" \
    "$out/snap-$backend-expired.txt" "Sign in to TX.WTF ($hostport)" "Your session has expired. Sign in again."
  if [ "$(sessions_in "$store")" = 0 ]; then
    pass "ari snapshot ($backend): the host forgot the expired session"
  else
    fail "ari snapshot ($backend): the expired session is still in the store"
  fi
done

# Each view, as --start opens it (a deep link: post:ID, tag:NAME, user:ID, view:ID[:N], tags,
# alerts, search, compose), in a tall terminal so the whole view is in the frame.
store=$work/snap-views/credentials
seed_store "$store" ada
view() { # view NAME START: a 80x60 frame of the view START opens
  "$ARI" snapshot --width 80 --height 60 --net-allow "$base" --credential-store "$store" "$main" \
    --instance "$base" --start "$2" >"$out/snap-view-$1.txt" 2>&1
}
view post post:312
check "ari snapshot: a post: its text, hashtags, counts, reactions, buttons and link" \
  "$out/snap-view-post.txt" "$bar" " Charles Babbage  @charles@$hostport" \
  "The Difference Engine No. 2, working at last. #engines #brass" \
  "Tags: (*) #engines  ( ) #brass  [ Open tag ]" "↩5 ⇄3 ♥21 · 310 views" \
  "Reactions: :thumbsup: 12  :heart: 9" "[ Like ][ Dislike ][ Repost ][ Author ][ Delete ]" \
  "Link: $base/app/post/312" "[image] engine-diagram.png · 47 KB · The engine, from the side" \
  "[ View ]"
# Its replies are post cards, as the feed's: who, when, the text, its hashtags, the counts and
# the card's buttons. A card is taller than a line, and where the host has a player the post's
# video has its controls, so the replies are looked for in a taller frame (80x100).
"$ARI" snapshot --width 80 --height 100 --net-allow "$base" --credential-store "$store" "$main" \
  --instance "$base" --start post:312 >"$out/snap-view-post-tall.txt" 2>&1
check "ari snapshot: ... its replies, oldest first, each a card, and the reply box" \
  "$out/snap-view-post-tall.txt" "2 replies" " Grace Hopper  @grace@$hostport" \
  "2026-10-30 22:50" "│Splendid. How many digits?" "│↩1 ⇄0 ♥2" \
  " Alan Turing  @alan@peer.example" "2026-10-30 23:10" "│A fine machine. #engines" \
  "│#engines" "Reply: [Write a reply (Enter sends it)"
if [ "$(grep -c '\[ Open \]\[ Reply \]\[ Like \]\[ Repost \]' "$out/snap-view-post-tall.txt")" = 2 ]
then
  pass "ari snapshot: ... both replies have a card's Open, Reply, Like and Repost"
else
  fail "ari snapshot: ... both replies have a card's Open, Reply, Like and Repost" \
    "$out/snap-view-post-tall.txt"
fi
# (Delete, on Charles's post: ada is the stub's administrator. grace's view of it, below, has none.)
check_not "ari snapshot: ... not a reply's reply" "$out/snap-view-post-tall.txt" "Thirty-one"
view mention post:306
check "ari snapshot: a post with a mention and a URL, wrapped at the window's width" \
  "$out/snap-view-mention.txt" "Can machines think? Ask @ada, or read" \
  "https://example.org/computing-machinery"
if [ -n "$runs" ]; then
  # In colour: the links underlined (SGR 4) where the rest is not.
  "$ARI" snapshot --ansi --width 80 --height 60 --net-allow "$base" --credential-store "$store" \
    "$main" --instance "$base" --start post:306 >"$out/snap-view-mention-ansi.txt" 2>&1
  if grep -qP '\e\[4m(\e\[[0-9;]*m)*@ada' "$out/snap-view-mention-ansi.txt" &&
    grep -qP '\e\[4m(\e\[[0-9;]*m)*https://example\.org' "$out/snap-view-mention-ansi.txt" &&
    ! grep -qP '\e\[4m(\e\[[0-9;]*m)*Can machines' "$out/snap-view-mention-ansi.txt"; then
    pass "ari snapshot: ... the mention and the URL are links, underlined"
  else
    fail "ari snapshot: ... the mention and the URL are links, underlined" \
      "$out/snap-view-mention-ansi.txt"
  fi
else
  skip "ari snapshot: a post's links (this ari has no text.runs: transfix/libcvc#1180)"
fi
view reply post:315
check "ari snapshot: a reply: the post it replies to, and your own post's Delete" \
  "$out/snap-view-reply.txt" "[ In reply to ]" "Grace Hopper: Splendid. How many digits?" \
  "Thirty-one, and seven orders of differences." "[ Like ][ Dislike ][ Repost ][ Author ][ Delete ]" \
  "No replies yet."
view tag tag:engines
check "ari snapshot: a hashtag's posts, newest first, as cards" "$out/snap-view-tag.txt" \
  "#engines  ·  3 posts" "A fine machine. #engines" \
  "The Difference Engine No. 2, working at last. #engines #brass" "Nanoseconds, in wire. #engines" \
  "[ Load more ]"
# A content filter of -1 (set here through the API, as Settings sets it): the post scored -2 (the
# stub's two dislikes on "The engine needs more #brass.") is left out of the hashtag's posts.
# invite_mode true|false: sign-up invite-only or open, as ada (the administrator) through the
# stub's API (PUT /invite/mode). She signs in first (POST /user/login, the stub's test password),
# since a walk may have signed her out, and the stub gives her the same token again.
invite_mode() {
  curl -s -o /dev/null -X POST -H 'Content-Type: application/json' \
    -d '{"username": "ada", "password": "correct horse"}' "$base/user/login"
  curl -s -o /dev/null -w '%{http_code}' -X PUT -H "Authorization: Bearer $(token ada)" \
    -H 'Content-Type: application/json' -d "{\"invite_only\": $1}" "$base/invite/mode"
}
read_level() { # read_level AS LEVEL, through the stub's API
  curl -s -o /dev/null -w '%{http_code}' -X PUT -H "Authorization: Bearer $(token "$1")" \
    -H 'Content-Type: application/json' -d "{\"read_level\": $2}" "$base/social/settings/read-level"
}
view brass tag:brass
check "ari snapshot: a hashtag's posts, at the default content filter" "$out/snap-view-brass.txt" \
  "#brass  ·  2 posts" "The engine needs more #brass."
if [ "$(read_level ada -1)" = 200 ]; then
  view brass-filtered tag:brass
  check "ari snapshot: ... at -1: the post scored -2 left out" "$out/snap-view-brass-filtered.txt" \
    "#brass  ·  1 post" "The Difference Engine No. 2, working at last. #engines #brass"
  check_not "ari snapshot: ... not the post scored -2" "$out/snap-view-brass-filtered.txt" \
    "The engine needs more #brass."
else
  fail "the stub took no read level for ada"
fi
read_level ada -3 >/dev/null
check_not "ari snapshot: ... no feed choice, no posts without it" "$out/snap-view-tag.txt" \
  "Show: (*) Following" "A ship in port"
view tags tags
check "ari snapshot: the hashtags, the most named first" "$out/snap-view-tags.txt" \
  "2 hashtags, the most named first" "#engines  ·  3 posts" "#brass  ·  2 posts" "[ Open ]"
view alerts alerts
check "ari snapshot: the notifications, the new ones marked" "$out/snap-view-alerts.txt" \
  "3 notifications, 2 new" "● Grace Hopper replied to your post" \
  "● Charles Babbage liked your post" "  Alan Turing followed you" "2026-10-30 22:50  reply"
view alerts-read alerts
check "ari snapshot: ... and once seen, read" "$out/snap-view-alerts-read.txt" "3 notifications"
check_not "ari snapshot: ... none new now" "$out/snap-view-alerts-read.txt" "● " " new"
view search search
check "ari snapshot: search, and where it looks" "$out/snap-view-search.txt" "Find: [" \
  "[ Search ]" "[x] Posts" "[x] People" "[x] Hashtags" "Find posts, people and hashtags."
view search-hits search:engine
check "ari snapshot: search: a hashtag's card, then the posts' cards, as the feed's" \
  "$out/snap-view-search-hits.txt" "Find: [engine" "Found for \"engine\":" "1 hashtag" \
  "│#engines" "│3 posts" "7 posts" " Charles Babbage  @charles@$hostport" \
  "│The Difference Engine No. 2, working at last. #engines #brass" \
  "[ Open ][ Reply ][ Like ][ Repost ]"
check_not "ari snapshot: ... and no person" "$out/snap-view-search-hits.txt" "1 person"
view search-people search:grace
check "ari snapshot: search: a person's card, their handle and name (txwtf's <mark> gone)" \
  "$out/snap-view-search-people.txt" "1 person" "@grace@$hostport" "Grace Hopper"
check_not "ari snapshot: ... no markup or entities in it" "$out/snap-view-search-people.txt" \
  "<mark>" "&#"
check "search: it asks for what the checkboxes tick, all three at first (categories=)" \
  "$out/stub.log" "/search/search?q=engine&limit=10&categories=posts%2Cusers%2Chashtags"
view compose compose
check "ari snapshot: a new post: who sees it, and the text" "$out/snap-view-compose.txt" \
  "Who sees it: (*) Public  ( ) Followers  ( ) Private" "Post: [What's happening? (Enter posts it)"
if [ -n "$attach" ]; then
  check "ari snapshot: ... and Attach, the host picking files" "$out/snap-view-compose.txt" \
    "[ Attach ]"
  check_not "ari snapshot: ... no files yet, so no Post beside it" "$out/snap-view-compose.txt" \
    "[ Attach ][ Post ]" "Text only: this host"
else
  check "ari snapshot: ... text only: this host can't attach files" \
    "$out/snap-view-compose.txt" "Text only: this host can't attach files."
fi
view user user:7
check "ari snapshot: another's profile: Unfollow (ada follows him), Posts and Replies" \
  "$out/snap-view-user.txt" "@charles@$hostport  Charles Babbage" "[ Unfollow ]" \
  "Show: (*) Posts  ( ) Replies" "The Difference Engine No. 2"
check_not "ari snapshot: ... not his balance, nor ada's Sign out" "$out/snap-view-user.txt" \
  "Balances" "[ Sign out ]" "[ Follow ]"
view viewer view:312:1
check "ari snapshot: the viewer: a post's picture and video, one at a time" \
  "$out/snap-view-viewer.txt" "[ Prev ][ Next ]  2 of 2" "[video] engine.mp4 · 11 KB"
view gone post:9999
check "ari snapshot: a post that is gone: the feed instead, saying so" "$out/snap-view-gone.txt" \
  "Show: (*) Following" " Charles Babbage"
check "ari snapshot: ... another's profile has Message beside Unfollow" "$out/snap-view-user.txt" \
  "[ Unfollow ][ Message ]"

# Direct messages (ui/dm.ari): the conversations, a plaintext one, and an encrypted one on a host
# that keeps no keys here (no --e2ee-store: tests/e2ee.sh opens them with one that does).
view dms dms
check "ari snapshot: DMs: the conversations, the latest first" "$out/snap-view-dms.txt" "$bar" \
  "3 conversations" "[ Refresh ]" "@grace@$hostport  Grace Hopper" "  2026-10-31 09:10" \
  "@charles@$hostport  Charles Babbage" "  2026-10-29 12:05  · end-to-end encrypted" "[ Open ]" \
  "Encrypted conversations stay locked here:"
view dm-plain dm:900
check "ari snapshot: a conversation: its messages, oldest first, and a box to write in" \
  "$out/snap-view-dm-plain.txt" "@grace@$hostport  Grace Hopper" \
  "Not encrypted: the server can read these messages." "2026-10-31 08:58  @grace@$hostport" \
  "  Ada, did you see Charles's engine post?" "2026-10-31 09:02  you" \
  "  I did. The carry mechanism is lovely." \
  "  Lunch on Thursday? I'll bring the compiler notes, all three binders of" \
  "  them, and the bugs we found." "Message: [Write a message (Enter sends it)"
# ... and Call, Video call (components/calls.ari): the stub has calls on (GET /calls/config), and ari opens
# relay links and derives a device key for one
check "ari snapshot: ... Call and Video call, under its header" "$out/snap-view-dm-plain.txt" \
  "[ Call ][ Video call ]"
view dm-locked dm:901
check "ari snapshot: an encrypted conversation where the host keeps no keys: locked, saying why" \
  "$out/snap-view-dm-locked.txt" "@charles@$hostport  Charles Babbage" \
  "End-to-end encrypted: the server sees ciphertext only." \
  "These messages are end-to-end encrypted, and stay locked here:"
check_not "ari snapshot: ... no box to write in, and no ciphertext" "$out/snap-view-dm-locked.txt" \
  "Message: [" "c3RhbmQtaW4"

# Calls (components/calls.ari; libcvc 4.0.21's call components): a stub of their own, whose grace calls ada
# each time ada's live socket holds her events.user.<id> (--ring), so the dialog shows over the
# conversation; then Accept with audio clicked: the call window, connecting at the stub's relay,
# which takes the socket and never answers. Both in an 80x24 frame, in both backends.
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port-ring" --log "$out/stub-ring.log" \
  --signed-in ada --ring ada:900 2>"$out/stub-ring.stderr" &
stub_ring_pid=$!
stop_stub_ring() { kill "$stub_ring_pid" 2>/dev/null; }
on_exit stop_stub_ring
for _ in $(seq 100); do [ -s "$work/port-ring" ] && break; sleep 0.05; done
base_ring="http://127.0.0.1:$(cat "$work/port-ring" 2>/dev/null)"
ring_store=$work/snap-calls/credentials
seed_store "$ring_store" ada "$base_ring"
fits() { # fits FILE WHAT: the frame (less ari's own lines) within 80x24
  grep -v '^ari: ' "$1" >"$work/frame.txt"
  if [ "$(wc -l <"$work/frame.txt")" -le 24 ] && [ "$(wc -L <"$work/frame.txt")" -le 80 ]; then
    pass "ari snapshot: $2 fits 80x24"
  else
    fail "ari snapshot: $2 runs past 80x24" "$1"
  fi
}
for backend in ftxui tvision; do
  "$ARI" snapshot --backend "$backend" --width 80 --height 24 --net --net-allow "$base_ring" \
    --credential-store "$ring_store" "$main" --instance "$base_ring" --start dm:900 \
    >"$out/snap-$backend-call-incoming.txt" 2>&1
  check "ari snapshot ($backend): a call rung: the dialog over the conversation, who calls, Accept, Decline" \
    "$out/snap-$backend-call-incoming.txt" "Incoming call" "Grace Hopper is calling" \
    "[ Accept with audio ][ Decline ]" "@grace@${base_ring#http://}  Grace Hopper"
  check_not "ari snapshot ($backend): ... an audio call: no Accept with video, no Call while it rings" \
    "$out/snap-$backend-call-incoming.txt" "Accept with video" "[ Call ]"
  fits "$out/snap-$backend-call-incoming.txt" "($backend) the incoming-call dialog"
  "$ARI" snapshot --backend "$backend" --width 80 --height 24 --net --net-allow "$base_ring" \
    --credential-store "$ring_store" --click "Accept with audio" "$main" --instance "$base_ring" \
    --start dm:900 >"$out/snap-$backend-call-window.txt" 2>&1
  check "ari snapshot ($backend): ... accepted: the call window, connecting, your tile, Hang up" \
    "$out/snap-$backend-call-window.txt" "Call [" "connecting..." "You" \
    "this device sends no audio or video" "[ Safety code ][ Hang up ]"
  check_not "ari snapshot ($backend): ... the dialog gone" "$out/snap-$backend-call-window.txt" \
    "Grace Hopper is calling" "Accept with audio"
  fits "$out/snap-$backend-call-window.txt" "($backend) the call window"
done
# each accept with this host's device key for the relay (43 characters of base64url)
if grep -q '"call": "accept"' "$out/stub-ring.log" &&
   ! grep '"call": "accept"' "$out/stub-ring.log" | grep -qv '"device_key": 43'; then
  pass "ari snapshot: ... the accepts sent a device key for the relay"
else
  fail "ari snapshot: ... an accept with no device key, or none" "$out/stub-ring.log"
fi
check "ari snapshot: ... the call joined at the site's relay (GET /calls/config's, the stub's)" \
  "$out/stub-ring.log" '"path": "/stub/relay", "status": 101'
stop_stub_ring

# A new account's form (--start signup, with no session kept): who, the password twice, and an
# invite code, optional while sign-up is open (invite-only: after the Admin log's snapshot).
signup_snap() { # signup_snap NAME
  "$ARI" snapshot --width 80 --height 30 --net-allow "$base" "$main" --instance "$base" \
    --start signup >"$out/snap-$1.txt" 2>&1
}
signup_snap signup
check "ari snapshot: --start signup: a new account's form" "$out/snap-signup.txt" \
  "Create an account at $hostport" "At TX.WTF ($hostport)" "Username: [" "Name: [" "Email: [" \
  "Password: [" "Password again: [" "Invite code: [" "An invite code, if you have one (optional)." \
  "[ Create account ][ Back ]"
# Calls, in a tall frame: whom you've blocked (grace, blocked here through the API), with
# Unblock; countries asked for once they're limited (PUT /calls/policy through the API).
if [ "$(block_user ada 2 POST)" = 200 ]; then
  view calls calls
  check "ari snapshot: Calls: whom you've blocked, with Unblock" "$out/snap-view-calls.txt" \
    "Blocked (1): they can't call you or start a DM with you." "@grace  Grace Hopper" "[ Unblock ]"
else
  fail "the stub took no block for ada"
fi
block_user ada 2 DELETE >/dev/null
curl -s -o /dev/null -X PUT -H "Authorization: Bearer $(token ada)" -H 'Content-Type: application/json' \
  -d '{"countries_mode": "deny", "countries": ["fr", "DE"]}' "$base/calls/policy"
view calls-countries calls
check "ari snapshot: Calls: the countries refused, to edit" "$out/snap-view-calls-countries.txt" \
  "Countries: < not from these >" "DE, FR" "[ Save ]" "You haven't blocked anyone."
# Contacts, as TX.WTF counts them: a mutual follow, or someone you've written to in a 1:1.
curl -s -o /dev/null -X PUT -H "Authorization: Bearer $(token ada)" -H 'Content-Type: application/json' \
  -d '{"countries_mode": "off", "countries": [], "from": "contacts"}' "$base/calls/policy"
view calls-contacts calls
check "ari snapshot: Calls: your contacts, said as TX.WTF counts them" "$out/snap-view-calls-contacts.txt" \
  "Who can call: < your contacts >" "Contacts: people you follow who follow you back, and anyone" \
  "you've written to in a one-to-one DM."
curl -s -o /dev/null -X PUT -H "Authorization: Bearer $(token ada)" -H 'Content-Type: application/json' \
  -d '{"from": "everyone"}' "$base/calls/policy"
# Another's profile: Block, or Unblock once blocked (GET /social/block/check/{id}).
view user-grace user:2
check "ari snapshot: another's profile: Block" "$out/snap-view-user-grace.txt" "[ Message ][ Block ]"
block_user ada 2 POST >/dev/null
view user-grace-blocked user:2
check "ari snapshot: ... Unblock once blocked" "$out/snap-view-user-grace-blocked.txt" \
  "[ Message ][ Unblock ]"
block_user ada 2 DELETE >/dev/null
# Settings: your email address, and until it is verified, Send code and Verify (mary's isn't).
view settings settings
check "ari snapshot: Settings: ada's email address, verified" "$out/snap-view-settings.txt" \
  "Email: ada@example.org  · verified"
check_not "ari snapshot: ... nothing to send" "$out/snap-view-settings.txt" "[ Send code ]"
mary_store=$work/snap-mary/credentials
seed_store "$mary_store" mary
"$ARI" snapshot --width 80 --height 30 --net-allow "$base" --credential-store "$mary_store" \
  "$main" --instance "$base" --start settings >"$out/snap-settings-mary.txt" 2>&1
check "ari snapshot: Settings: an address not verified yet, Send code and Verify" \
  "$out/snap-settings-mary.txt" "Email: mary@example.org  · not verified yet" \
  "[ Send code ]  Code: [][ Verify ]"

# Mail (ui/mail.ari): ada's first mailbox (she has two: a combo), its inbox, a page of ten; a
# message whose picture, video and PDF each have their own URL here (the route Mail proposes,
# stub_mail.py's --mail-api next); an HTML-only message, as its text; Drafts, and a draft; the
# form. The inbox is first: reading a message marks it read.
view mail mail
check "ari snapshot: Mail: a mailbox's inbox, the newest first, a page of ten" \
  "$out/snap-view-mail.txt" "$bar" "Mailbox: < ada@analytical.example >  [ Write ][ Refresh ]" \
  "Folder: (*) Inbox  ( ) Sent  ( ) Drafts  ( ) Archive  ( ) Spam  ( ) Trash" "Inbox: 12 messages" \
  "● Grace Hopper       Engine drawings and the test run  2026-11-24 [ Open ]" \
  "  Charles Babbage    Re: The Difference Engine, par... 2026-11-23 [ Open ]" \
  "  Charles Babbage    Notes, week 34                    2026-11-08 [ Open ]" \
  "[ Newer ][ Older ]  1-10 of 12"
check_not "ari snapshot: ... the oldest two on the next page" "$out/snap-view-mail.txt" \
  "Notes, week 33" "Notes, week 32"
# (in a taller frame, 80x100: where the host has a player, the video plays under its row too,
# which pushes the PDF's row past 60 rows, as a post's video pushes its replies)
"$ARI" snapshot --width 80 --height 100 --net-allow "$base" --credential-store "$store" "$main" \
  --instance "$base" --start mail:inbox:112 >"$out/snap-view-mail-msg.txt" 2>&1
check "ari snapshot: a message: its subject, who, to whom, when, Reply, and its text" \
  "$out/snap-view-mail-msg.txt" "Engine drawings and the test run" \
  "From: Grace Hopper <grace@navy.example>" "To: ada@analytical.example" \
  "Cc: Charles Babbage <charles@engine.example>" "Date: 2026-11-24 14:02" \
  "[ Reply ][ Reply all ][ Forward ]" \
  "Here are the drawings of the engine, and a short film of yesterday's test" \
  "run. The log of the run is in the PDF: the carry mechanism jammed twice," \
  "Could you check the punched cards for the Bernoulli numbers against it"
check "ari snapshot: ... its attachments as a post's: a row each" "$out/snap-view-mail-msg.txt" \
  "3 attachments:" "[image] engine-diagram.png · 456 B" "[video] test-run.mp4 · 11 KB" \
  "[file] test-log.pdf · 36 B"
check_line "ari snapshot: ... View on the picture" "$out/snap-view-mail-msg.txt" \
  "[image] engine-diagram.png" "$mail_btns"
check_line "ari snapshot: ... and on the video" "$out/snap-view-mail-msg.txt" \
  "[video] test-run.mp4" "$mail_btns"
if [ -n "$saveurl" ]; then
  check_line "ari snapshot: ... the PDF's Save, no View" "$out/snap-view-mail-msg.txt" \
    "[file] test-log.pdf" "  [ Save ][ Save to files ]"
else
  check_line "ari snapshot: ... the PDF's Save to files, no View" "$out/snap-view-mail-msg.txt" \
    "[file] test-log.pdf" "  [ Save to files ]"
fi
if [ -n "$pictures" ]; then
  if grep -A1 -F "[image] engine-diagram.png" "$out/snap-view-mail-msg.txt" | grep -qF "▀▀▀▀▀▀▀▀"; then
    pass "ari snapshot: ... the picture in the message, under its row"
  else
    fail "ari snapshot: ... no picture under the picture's row" "$out/snap-view-mail-msg.txt"
  fi
fi
view mail-html mail:inbox:111
check "ari snapshot: an HTML-only message: its text, the tags out" "$out/snap-view-mail-html.txt" \
  "Re: The Difference Engine, part two" "Dear Ada," \
  "The second engine needs fewer parts & less brass than the first:" \
  "• 25,000 parts, not 30,000" "• three tons, not fifteen" "I'd value your notes on it." \
  "Sent from the Analytical Society"
check_not "ari snapshot: ... nothing of its style, script or tags" "$out/snap-view-mail-html.txt" \
  "color: #333" "tracker" "<p>" "&nbsp;" "&amp;"
view mail-drafts mail:drafts
check "ari snapshot: Drafts: whom each is to" "$out/snap-view-mail-drafts.txt" \
  "(*) Drafts" "Drafts: 1 message" "  To grace@navy.e... Notes for the meeting"
view mail-draft mail:drafts:5
check "ari snapshot: a draft: Edit, not Reply" "$out/snap-view-mail-draft.txt" \
  "Notes for the meeting" "To: grace@navy.example" "Cc: mary@somerville.example" "[ Edit ]" \
  "- the carry mechanism, column four"
check_not "ari snapshot: ... no Reply or Forward" "$out/snap-view-mail-draft.txt" "[ Reply ]" \
  "[ Forward ]"
view mail-new mail:new
check "ari snapshot: an email to write: From, To, Cc, Subject, its text, Send, Save draft" \
  "$out/snap-view-mail-new.txt" "From: < ada@analytical.example >" "To: [" "Cc: [" \
  "Subject: [" "Message: [Write your email (Send sends it)" "[ Send ][ Save draft ]"
if [ -n "$attach" ]; then
  check "ari snapshot: ... and Attach, as a new post's" "$out/snap-view-mail-new.txt" \
    "[ Attach ][ Send ][ Save draft ]"
fi
# mary has no mailbox at the stub.
mail_store=$work/snap-mail-none/credentials
seed_store "$mail_store" mary
"$ARI" snapshot --width 80 --height 30 --net-allow "$base" --credential-store "$mail_store" \
  "$main" --instance "$base" --start mail >"$out/snap-view-mail-none.txt" 2>&1
check "ari snapshot: Mail with no mailbox: it says so" "$out/snap-view-mail-none.txt" \
  "You have no mailbox at $hostport yet: the web app's Mail makes one." "[ Write ][ Refresh ]"
# The second site answers as txwtf 0.4.0 does: an attachment has no URL, so it shows only once
# Save to files has copied it into grace's files there.
mail_store2=$work/snap-mail-04/credentials
seed_store "$mail_store2" grace "$base2"
"$ARI" snapshot --width 80 --height 30 --net-allow "$base2" --credential-store "$mail_store2" \
  "$main" --instance "$base2" --start mail:inbox:7 >"$out/snap-view-mail-04.txt" 2>&1
check "ari snapshot: a message from txwtf 0.4.0: its attachments' rows, Save to files on each" \
  "$out/snap-view-mail-04.txt" "The punched cards" "From: Ada Lovelace <ada@analytical.example>" \
  "2 attachments:" "To see one here, Save to files: it shows from your files." \
  "[image] cards.png · 456 B                                [ Save to files ]" \
  "[file] bernoulli-table.pdf · 36 B                        [ Save to files ]"
check_not "ari snapshot: ... nothing to View yet" "$out/snap-view-mail-04.txt" "[ View ]"

# The tray (transfix/libcvc#1241, the release after libcvc 4.0.0), where the host keeps a
# notification feed: TX.WTF's unread notifications and the direct messages that come while the
# client runs go to the feed, which the tray's bell shows (🔔 and the unread count), and the mail
# icon counts the conversations with a message not read here (✉ and the count).
tray=
lacks notify || tray=1
if [ -n "$tray" ]; then
  check "ari snapshot: the tray: the mail icon, and the bell with ada's two unread notifications" \
    "$out/snap-ftxui-feed.txt" "✉" "🔔2"
  # ivy: grace writes her right after she signs in (the stub's ARRIVAL), and the first poll finds
  # it. Her conversations, the one with grace marked.
  tray_store=$work/snap-tray/credentials
  seed_store "$tray_store" ivy
  "$ARI" snapshot --width 80 --height 30 --net-allow "$base" --credential-store "$tray_store" \
    "$main" --instance "$base" --start dms >"$out/snap-tray-dms.txt" 2>&1
  check "ari snapshot: the tray: a message that came while it ran: the mail icon counts one" \
    "$out/snap-tray-dms.txt" "✉1" "🔔1" "1 conversation " "● @grace@$hostport  Grace Hopper"
  # ... and in its conversation, the message's emoji: the standard one's character; the custom
  # one (a picture) stays its :name: in a terminal, which can't put a picture in a line of text.
  "$ARI" snapshot --width 80 --height 30 --net-allow "$base" --credential-store "$tray_store" \
    "$main" --instance "$base" --start dm:903 >"$out/snap-tray-dm.txt" 2>&1
  check "ari snapshot: a direct message's emoji, as a post's" "$out/snap-tray-dm.txt" \
    "  Welcome aboard, Ivy." "  The engine runs :gear: and the tests pass ☕"
  check_not "ari snapshot: ... the conversation open, nothing unread" "$out/snap-tray-dm.txt" "✉1"
else
  skip "the tray: this host has no notification feed (transfix/libcvc#1241)"
  check_not "ari snapshot: ... and nothing of it is drawn" "$out/snap-ftxui-feed.txt" "✉" "🔔"
fi

# The Admin view, for ada, the stub's administrator: each of its parts, one account, one group.
# A list's first page is what fills a terminal's window (ten rows); Load more adds the next.
view admin admin
check "ari snapshot: Admin: the accounts, newest first, a page of ten, and their filters" \
  "$out/snap-view-admin.txt" "$bar" "Admin: (*) Users  ( ) Groups  ( ) Invites  ( ) Site  ( ) Log" \
  "Find user: []  In: < Username >" "Group: < Any >  Sort: < Newest >" \
  "24 accounts, the newest first" "@ivy  Ivy Lane" \
  "@eve  Eve Example                  2026-04-01               [ Open ]" \
  "@mary  Mary Kenneth Keller of ...  2025-12-01" "@charles  Charles Babbage" \
  "@ada 👑  Ada Lovelace" "[ Load more ]  10 of 24 shown"
check_not "ari snapshot: ... an administrator's crown, not a word" "$out/snap-view-admin.txt" \
  "2025-03-01 admin"
check_not "ari snapshot: ... not the next page" "$out/snap-view-admin.txt" "@student"
view admin-groups admin:groups
check "ari snapshot: Admin: the groups, found by name, and a new one" \
  "$out/snap-view-admin-groups.txt" "(*) Groups" "Find group: [" "3 groups" \
  "users               The default user group                [ Open ]" \
  "root                The administrators" "[ Load more ]" "New group: [" "About it: [" "[ Create ]"
check_not "ari snapshot: ... all of them shown" "$out/snap-view-admin-groups.txt" " shown"
view admin-invites admin:invites
check "ari snapshot: Admin: who may sign up, and her invite codes, each in its state" \
  "$out/snap-view-admin-invites.txt" "(*) Invites" "Sign-up: (*) Open  ( ) Invite only" \
  "Codes: < All >" "Anyone may sign up. Your 3 codes:" \
  "ENGINE-7Q2X  3 of 10 used until 2099-12-31 the lecture  [ Turn off ]" \
  "LOOM-4K9D    1 of 1 used  off              for Charles  [ Turn on ]" \
  "OLD-2B8C     0 used       ended 2026-01-01 last year    [ Turn off ]" "Uses: [" \
  "Note: [" "[ New code ]"
# The site's settings, in groups; the time zone a region and a place, from IANA's names.
view admin-site admin:site
check "ari snapshot: Admin: the site's settings" "$out/snap-view-admin-site.txt" "(*) Site" \
  "The site" "Title: [TX.WTF]" "About: [Austin's crypto club, on the web.]" \
  "Time zone: < UTC >" "Find zone: [" "New accounts join: < users >" "Administrators: < root >" \
  "[x] A shortest length  Shortest: [8]" "[ ] A longest length   Longest: [128]" \
  "[x] A digit  [ ] A capital  [ ] A small letter  [ ] A symbol" "Symbols: [!@#$%^&*]" \
  "[x] Check an email address's domain takes mail" "[ Save ]" "[ Mail servers ][ Federation ]"
check_not "ari snapshot: ... no place for UTC" "$out/snap-view-admin-site.txt" "Place:" \
  "isn't one IANA" "is no IANA zone"
view admin-aemail aemail
check "ari snapshot: the site's mail servers, no password shown" "$out/snap-view-admin-aemail.txt" \
  "Email: on; sending set up, reading not set up." "[x] Send email" \
  "SMTP server: [smtp.analytical.example]" "SMTP port: [587]" "SMTP password: []" \
  "[x] STARTTLS  [ ] SMTP over SSL" "From address: [noreply@analytical.example]" \
  "IMAP port: [993]" "[x] IMAP over SSL" "[ Save ]  A password left blank stays as it is."
view admin-afed afed
check "ari snapshot: federation's settings" "$out/snap-view-admin-afed.txt" \
  "Federation is off, and no domain is set. Peering: allowlist." \
  "Its key: SHA256:3f2a9c0b7d4e1a6f" "[ ] Federate with other servers" "Domain: [" \
  "Peering: ( ) open  (*) allowlist  ( ) closed" "[ Save ]"
# The system log asks nothing until a filter is picked or Show all pressed: txwtf counts it by
# reading every row (cy-pca/txwtf#55), so opening it must not ask for the whole log.
logs_before=$(grep -c '"path": "/logs/' "$out/stub.log")
view admin-log admin:log
check "ari snapshot: Admin: the system log's filters, and nothing asked yet" \
  "$out/snap-view-admin-log.txt" "(*) Log" "Events: < All >" "User: []  Order: < Newest first >" \
  "Nothing asked yet: pick a kind of event or an account, or Show all." "[ Show all ]"
check_not "ari snapshot: ... no rows" "$out/snap-view-admin-log.txt" "User Login" " shown"
if [ "$(grep -c '"path": "/logs/' "$out/stub.log")" = "$logs_before" ]; then
  pass "ari snapshot: ... and no GET /logs/"
else
  fail "ari snapshot: the Log part asked for the whole log by itself" "$out/stub.log"
fi
# (after the log's snapshot: the stub logs each change)
# site_tz ZONE: the site's time zone, as ada through the stub's API (txwtf takes any text).
site_tz() {
  curl -s -o /dev/null -w '%{http_code}' -X PUT -H "Authorization: Bearer $(token ada)" \
    -H 'Content-Type: application/json' -d "{\"timezone\": \"$1\"}" "$base/site/timezone"
}
if [ "$(site_tz America/Argentina/Salta)" = 200 ]; then
  view admin-site-tz admin:site
  check "ari snapshot: ... a zone in its region, as the site has it" \
    "$out/snap-view-admin-site-tz.txt" "Time zone: < America >  Place: < Argentina/Salta >"
  site_tz "Central Time" >/dev/null
  view admin-site-badtz admin:site
  check "ari snapshot: ... a zone IANA doesn't name (another client saved it): UTC, and why" \
    "$out/snap-view-admin-site-badtz.txt" "Time zone: < UTC >" \
    "\"Central Time\" is no IANA zone: Save sets UTC, or the one you pick."
  site_tz UTC >/dev/null
else
  fail "the stub took no time zone"
fi
# The traffic (txwtf's /admin/traffic/..., tests/stub_admin.py): the last minute (asked for at
# first; the site's socket may push it before the frame, so the head's end isn't checked), the
# charts over the last hour (in a terminal each curve a sparkline, its newest value and range: the
# stub's figures depend only on a bucket's distance to the range's end), latency the chart picked
# first, and the countries with the most requests. A taller frame: the part runs past 60 rows.
"$ARI" snapshot --width 80 --height 80 --net-allow "$base" --credential-store "$store" "$main" \
  --instance "$base" --start admin:traffic >"$out/snap-view-admin-traffic.txt" 2>&1
check "ari snapshot: Admin: the traffic, its last minute" "$out/snap-view-admin-traffic.txt" \
  "( ) Log  (*) Traffic" "The minute to 2026-12-04 12:34 UTC, every node's; " \
  "Requests    12.4 a second, 742 requests in the minute" \
  "Status      2xx 700 · 3xx 12 · 4xx 25 · 5xx 5" \
  "Latency     average 18.4 ms, p50 9.2, p95 85, p99 240, peak 412 ms" \
  "Bytes       in 2.1 KB/s, out 47.5 KB/s" \
  "Clients     browser 520 · nicotina 150 · bot 40 · sdk 30 · other 2" \
  "Sign-ins    ok 3 · fail 1" "Refused     rate_limit 5 · country 2 · auth 1" \
  "WebSockets  accepted 4 · refused 1" \
  "Live        42 connections (node-a 20, node-b 22), 17 signed in"
check "ari snapshot: ... the last hour's requests, each node's connections and latency, charted" \
  "$out/snap-view-admin-traffic.txt" "Range: (*) 1 h  ( ) 24 h  ( ) 7 d  ( ) 30 d" \
  "Requests, the last hour to " " UTC." "Requests a second (" \
  "2xx: [" "] 10.33 (10..12)" "4xx: [" "] 0.417 (0.333..0.5)" "5xx: [" "] 0 (0..0.083)" "Live (" \
  "node-a:    [" "] 21 (20..23)" "node-b:    [" "] 22 (22..22)" "signed in: [" "] 18 (17..19)" \
  "Chart: < Latency >" "Latency (ms) (" "average: [" "] 16 (15..19)" "p95:     [" "p99:     ["
# The charts' x is time (x_time: utc, libcvc 4.0.17): each heading is the hour's times in UTC, a
# minute a bucket from its start (on two dates when the hour crosses midnight), never numbers.
hhmm='([A-Z][a-z]{2} [0-9]{2} )?[0-2][0-9]:[0-5][0-9]'
if grep -qE "Requests a second \($hhmm\.\.$hhmm UTC\)" "$out/snap-view-admin-traffic.txt" &&
  grep -qE "[┃│ ]Live \($hhmm\.\.$hhmm UTC\)" "$out/snap-view-admin-traffic.txt" &&
  grep -qE "Latency \(ms\) \($hhmm\.\.$hhmm UTC\)" "$out/snap-view-admin-traffic.txt"; then
  pass "ari snapshot: ... the charts on a time axis, the hour in UTC"
else
  fail "ari snapshot: ... no chart heading with the hour's times in UTC" "$out/snap-view-admin-traffic.txt"
fi
check "ari snapshot: ... the countries with the most requests" "$out/snap-view-admin-traffic.txt" \
  "Most: < Countries >" "3000 requests in the last hour, the most by country:" \
  "US                     1460      48.7%   ██████████" "ZZ                     240       8%      ██" \
  "NO                     2         0.1%" "[ Country policy ][ Public figures ]"
check_not "ari snapshot: ... ten of them" "$out/snap-view-admin-traffic.txt" "SE    "
if grep -F '"user": "ada"' "$out/stub.log" |
  grep -qF '"path": "/admin/traffic/series?name=requests&from='; then
  pass "ari snapshot: ... the requests asked for by status class, from and to"
else
  fail "ari snapshot: ... no GET /admin/traffic/series?name=requests in the stub's log" "$out/stub.log"
fi
for series in "connections.live&.*group_by=node" "latency_ms&"; do
  if grep -F '"user": "ada"' "$out/stub.log" | grep -qE "\"path\": \"/admin/traffic/series\\?name=$series"; then
    pass "ari snapshot: ... the series $series asked for"
  else
    fail "ari snapshot: ... no GET /admin/traffic/series?name=$series in the stub's log" "$out/stub.log"
  fi
done
# The country policy and what the public figures show, each a form an administrator saves whole.
view admin-tpolicy tpolicy
check "ari snapshot: the country policy, as the site has it" "$out/snap-view-admin-tpolicy.txt" \
  "The country policy off: every country is let in." \
  "GeoLite2 is loaded: an address is placed by its country." "Mode: (*) off  ( ) deny  ( ) allow" \
  "Countries: []" "[x] Let in addresses it can't place" "[x] Exempt federation" \
  "[x] Exempt the back channel (OIDC, webhooks)" "Exempt users: []" "[ Save ]"
view admin-tpublic tpublic
check "ari snapshot: what the public figures show, as the site has it" \
  "$out/snap-view-admin-tpublic.txt" "The public figures (GET /stats/public): served whole." \
  "Listed: 10 or more clients, 10 at most; clients counted in each node." \
  "[x] Serve the public figures" "[ ] Hide the rates" "[ ] Hide requests a day" \
  "Fewest clients: [10]" "Countries listed: [10]" "[ Save ]"
# The country policy refusing ada's address (the stub's refuse, as txwtf's 403 CountryRefused,
# no AccessDenied): the traffic isn't shown, and she stays signed in, her session kept.
public_stats_refuse() { # what the stub's country policy refuses ("" nothing)
  curl -s -o /dev/null -X POST -H 'Content-Type: application/json' -d "{\"refuse\": \"$1\"}" \
    "$base/stub/public-stats"
}
public_stats_refuse NO
"$ARI" snapshot --width 80 --height 30 --net-allow "$base" --credential-store "$store" "$main" \
  --instance "$base" --start admin:traffic >"$out/snap-view-admin-traffic-refused.txt" 2>&1
public_stats_refuse ""
check "ari snapshot: the traffic refused by the site's country policy: still signed in" \
  "$out/snap-view-admin-traffic-refused.txt" "$bar"
check_not "ari snapshot: ... not taken for an ended session" \
  "$out/snap-view-admin-traffic-refused.txt" "Sign in to TX.WTF" "session has expired" "Username: ["
if [ -s "$store" ] && grep -q "^txwtf $base " "$store"; then
  pass "ari snapshot: ... and her session still kept"
else
  fail "ari snapshot: ... her session was forgotten" "$out/snap-view-admin-traffic-refused.txt"
fi
# mary is in txwtf's site_admin group (StatsTrafficView), and no administrator: Admin opens the
# traffic alone, without the parts' row or the administrator's settings.
seed_store "$work/snap-siteadmin/credentials" mary
"$ARI" snapshot --width 80 --height 60 --net-allow "$base" \
  --credential-store "$work/snap-siteadmin/credentials" "$main" --instance "$base" --start admin \
  >"$out/snap-view-siteadmin.txt" 2>&1
check "ari snapshot: a site_admin who isn't an administrator: Admin is the traffic" \
  "$out/snap-view-siteadmin.txt" "$bar" "The site's traffic" \
  "Requests    12.4 a second, 742 requests in the minute" "Range: (*) 1 h" "Most: < Countries >"
check_not "ari snapshot: ... no other part, no settings" "$out/snap-view-siteadmin.txt" "Admin: (" \
  "[ Country policy ]" "That's for the instance's administrators."
"$ARI" snapshot --width 80 --height 60 --net-allow "$base" \
  --credential-store "$work/snap-siteadmin/credentials" "$main" --instance "$base" --start profile \
  >"$out/snap-view-siteadmin-profile.txt" 2>&1
check "ari snapshot: ... her profile has Admin" "$out/snap-view-siteadmin-profile.txt" \
  "[ Refresh ][ Sign out ][ Admin ]"
if grep -F '"user": "mary"' "$out/stub.log" | grep -qE '"path": "/(user/list|group/|invite/|logs/|admin/traffic/(country-policy|public))'; then
  fail "the client asked an administrator's routes for a site_admin" "$out/stub.log"
else
  pass "the client asks a site_admin's account for the traffic alone"
fi
# A new account's form where sign-up is invite-only (GET /invite/mode): the code required. Here,
# past the log's snapshot, since the stub logs each switch.
if [ "$(invite_mode true)" = 200 ]; then
  signup_snap signup-invite
  check "ari snapshot: --start signup where sign-up is invite-only, the code required" \
    "$out/snap-signup-invite.txt" "This site is invite-only: an invite code is required."
  invite_mode false >/dev/null
else
  fail "the stub wouldn't make sign-up invite-only"
fi
view auser auser:9
check "ari snapshot: an account, as an administrator sees it" "$out/snap-view-auser.txt" \
  "@eve@$hostport  Eve Example" "Account: active · Administrator: no · Two-step sign-in: on" \
  "Email: eve@example.org, verified" "Joined 2026-04-01 · last signed in 2026-10-30 11:59" \
  "Groups: users" "[ Disable ][ Make admin ][ Two-step off ][ Profile ]"
view auser-self auser:1
check "ari snapshot: ... her own: no Disable, no Remove admin" "$out/snap-view-auser-self.txt" \
  "@ada@$hostport  Ada Lovelace" "Administrator: yes" \
  "Groups: users, analysts (its admin), root (its admin)" \
  "Your own account: Disable and Remove admin aren't offered." "[ Profile ]"
check_not "ari snapshot: ... none of those buttons" "$out/snap-view-auser-self.txt" "[ Disable ]" \
  "[ Remove admin ]" "[ Make admin ]"
view agroup agroup:2
check "ari snapshot: a group: its members, Add and Delete group" "$out/snap-view-agroup.txt" \
  "analysts  ·  1 member" "Reads the engine's tables" "[ Permissions ]  what its members may do" \
  "@ada  Ada Lovelace  · group admin           [ Drop admin ][ Remove ]" \
  "Add member: [" "[ Add ][ Delete group ]"
check_not "ari snapshot: ... asking nothing yet" "$out/snap-view-agroup.txt" "Yes, delete it"
view agperm agperm:3
check "ari snapshot: a group's permissions, by name, a page of ten" "$out/snap-view-agperm.txt" \
  "root: 12 permissions, what its members may do" "Find permission: [" \
  "GroupAddPermission                                    [ Revoke ]" "UserListRead" \
  "[ Load more ]  10 of 12 shown" "Permission: [" "[ Grant ]"
check_not "ari snapshot: ... not the next page" "$out/snap-view-agperm.txt" "UserWrite"
# The Admin view in 80x24: its window whole, its first page filling it (the rest scrolls).
"$ARI" snapshot --width 80 --height 24 --net-allow "$base" --credential-store "$store" "$main" \
  --instance "$base" --start admin >"$out/snap-admin-80x24.txt" 2>&1
grep -v '^ari: ' "$out/snap-admin-80x24.txt" >"$work/frame.txt"
if grep -qF "24 accounts, the newest first" "$work/frame.txt" && grep -qF "@ivy  Ivy Lane" "$work/frame.txt" &&
  [ "$(wc -l <"$work/frame.txt")" -le 24 ] && [ "$(wc -L <"$work/frame.txt")" -le 80 ] &&
  grep -qE '^  [╰┗][─┴━┷]{70}' "$work/frame.txt"; then
  pass "ari snapshot: the Admin view in 80x24: its frame whole, its first rows in it"
else
  fail "ari snapshot: the Admin view runs past 80x24" "$out/snap-admin-80x24.txt"
fi
# Not for anyone else: no Admin on grace's profile, and --start admin opens her feed.
seed_store "$work/snap-nonadmin/credentials" grace
"$ARI" snapshot --width 80 --height 60 --net-allow "$base" \
  --credential-store "$work/snap-nonadmin/credentials" "$main" --instance "$base" --start admin \
  >"$out/snap-view-nonadmin.txt" 2>&1
check "ari snapshot: someone who isn't an administrator: --start admin opens the feed" \
  "$out/snap-view-nonadmin.txt" "$bar" "Show: (*) Following"
check_not "ari snapshot: ... and no Admin view" "$out/snap-view-nonadmin.txt" "Admin: (*)" \
  "accounts, the newest first"
"$ARI" snapshot --width 80 --height 60 --net-allow "$base" \
  --credential-store "$work/snap-nonadmin/credentials" "$main" --instance "$base" --start profile \
  >"$out/snap-view-nonadmin-profile.txt" 2>&1
check "ari snapshot: ... her profile: Refresh and Sign out" "$out/snap-view-nonadmin-profile.txt" \
  "@grace@$hostport  Grace Hopper" "[ Refresh ][ Sign out ]"
check_not "ari snapshot: ... and no Admin" "$out/snap-view-nonadmin-profile.txt" "[ Admin ]"
"$ARI" snapshot --width 80 --height 60 --net-allow "$base" \
  --credential-store "$work/snap-nonadmin/credentials" "$main" --instance "$base" --start post:312 \
  >"$out/snap-view-nonadmin-post.txt" 2>&1
check "ari snapshot: ... someone else's post: Like, Dislike, Repost, Author" \
  "$out/snap-view-nonadmin-post.txt" "[ Like ][ Dislike ][ Repost ][ Author ]"
check_not "ari snapshot: ... and no Delete" "$out/snap-view-nonadmin-post.txt" "[ Delete ]"
if grep -F '"user": "grace"' "$out/stub.log" | grep -qE '"path": "/(user/list|group/|invite/|logs/|admin/)'; then
  fail "the client asked the instance's admin routes for someone who isn't an administrator" \
    "$out/stub.log"
else
  pass "the client never asks the admin routes for someone who isn't an administrator"
fi
# The site's traffic figures (GET /stats/public, tests/stub_txwtf.py), for anyone: grace, no
# administrator, at --start stats. Then a site that hides two sections, one that has turned them
# off (404), and one whose country policy refuses them (403); the stub's /stub/public-stats sets
# which, as an administrator would.
stats_view() { # stats_view NAME: grace's Stats view, in $out/snap-view-NAME.txt
  "$ARI" snapshot --width 80 --height 50 --net-allow "$base" \
    --credential-store "$work/snap-nonadmin/credentials" "$main" --instance "$base" --start stats \
    >"$out/snap-view-$1.txt" 2>&1
}
public_stats() { # public_stats JSON: what /stats/public shows from now on
  curl -s -o /dev/null -X POST -H 'Content-Type: application/json' -d "$1" "$base/stub/public-stats"
}
stats_view stats
check "ari snapshot: Stats, for someone who isn't an administrator: requests a second, who's here" \
  "$out/snap-view-stats.txt" "Site traffic to " " UTC; asked again every minute." \
  "Last minute   12.37 requests a second" "Last hour     8.4 requests a second" \
  "Last day      0.93 requests a second" "Today's peak  35.3 a second, at " \
  " UTC (2,118 requests in the minute)" "Connections   42 live connections" \
  "Online        17 users in the last 5 minutes"
check "ari snapshot: ... the countries over the last day, with their shares" \
  "$out/snap-view-stats.txt" "Countries: (*) Day  ( ) Week" \
  "80,000 requests in the last day, by country (10 or more clients):" \
  "US                     41,000    51.2%   ██████████" "JP                     2,400     3%      █" \
  "Other                  6,000     7.5%    ██"
check "ari snapshot: ... requests a day for 30 days, charted" "$out/snap-view-stats.txt" \
  "Requests a day, the 30 days to " "Today so far 63,600; the busiest day " ", 68,000 requests." \
  "Requests a day (thousands) ($(LC_ALL=C date -u -d '29 days ago' '+%b %d')..$(LC_ALL=C date -u '+%b %d') UTC)" \
  "thousands: [" "] 63.6 (53.6..68)"
check "ari snapshot: ... and the regions with the most, among them" "$out/snap-view-stats.txt" \
  "Regions" "US-TX                  12,400    15.5%   ███" "DE-BY                  4,100     5.1%    █"
check_not "ari snapshot: ... nothing hidden" "$out/snap-view-stats.txt" "This site doesn't show"
if grep -F '"path": "/stats/public"' "$out/stub.log" | grep -qF '"user": "grace"'; then
  pass "ari snapshot: ... asked of GET /stats/public"
else
  fail "ari snapshot: ... no GET /stats/public of grace's in the stub's log" "$out/stub.log"
fi
public_stats '{"hidden_sections": ["live", "daily"]}'
stats_view stats-hidden
check "ari snapshot: Stats where the site hides two sections: the others, and which" \
  "$out/snap-view-stats-hidden.txt" "This site doesn't show who is here now, requests a day." \
  "Last minute   12.37 requests a second" "Countries: (*) Day  ( ) Week"
check_not "ari snapshot: ... not those two" "$out/snap-view-stats-hidden.txt" "Connections " \
  "Online " "Requests a day"
public_stats '{"enabled": false}'
stats_view stats-off
check "ari snapshot: Stats where the site has turned them off (404): said so" \
  "$out/snap-view-stats-off.txt" "This site doesn't publish its traffic figures." "$bar"
check_not "ari snapshot: ... and nothing else" "$out/snap-view-stats-off.txt" "Last minute" \
  "Countries:" "Requests a day" "Couldn't load"
public_stats '{"refuse": "NO"}'
stats_view stats-refused
check "ari snapshot: Stats where the site refuses them (403 CountryRefused): said so, in its words" \
  "$out/snap-view-stats-refused.txt" "The site refused its traffic figures (HTTP 403)." \
  "This server does not accept connections from your country (NO)." "$bar"
check_not "ari snapshot: ... still signed in" "$out/snap-view-stats-refused.txt" "Last minute" \
  "Sign in to TX.WTF" "session has expired"
public_stats '{}'
# Signed out: --start stats with no session kept opens the site's traffic in the sign-in form's
# place (its Site traffic), asked without a session.
mkdir -p "$work/snap-nosession" && chmod 700 "$work/snap-nosession"
"$ARI" snapshot --width 80 --height 50 --net-allow "$base" \
  --credential-store "$work/snap-nosession/credentials" "$main" --instance "$base" --start stats \
  >"$out/snap-view-stats-signed-out.txt" 2>&1
check "ari snapshot: Stats signed out (--start stats, no session): in the sign-in form's place" \
  "$out/snap-view-stats-signed-out.txt" "Site traffic at $hostport" "[ Back ]" \
  "Last minute   12.37 requests a second" "Countries: (*) Day  ( ) Week" "thousands: ["
check_not "ari snapshot: ... the form not beside it" "$out/snap-view-stats-signed-out.txt" \
  "Username: [" "$bar"
if grep -F '"path": "/stats/public"' "$out/stub.log" | grep -qF '"authorization": "none"'; then
  pass "ari snapshot: ... asked of GET /stats/public without a session"
else
  fail "ari snapshot: ... no GET /stats/public without a session in the stub's log" "$out/stub.log"
fi

# The card's first row: the full handle, @user@instance, then the display name cut to fit the
# 65 columns beside the avatar.
store=$work/snap-handles/credentials
seed_store "$store" mary
snap snap-handle-long ftxui "$store" --start profile
long_name="Mary Kenneth Keller of the University of Wisconsin-Madison"
handle="@mary@$hostport"
room=$((65 - ${#handle} - 2))
check "ari snapshot: a long display name is cut to fit beside the full handle" \
  "$out/snap-handle-long.txt" "$handle  ${long_name:0:room-3}..."
check_not "ari snapshot: ... and not drawn whole" "$out/snap-handle-long.txt" "$long_name"
# A brokered account keeps its home instance: txwtf names it bob@peer.example.
seed_store "$store" bob@peer.example
snap snap-handle-brokered ftxui "$store" --start profile
check "ari snapshot: a brokered account shows its home instance, not this one" \
  "$out/snap-handle-brokered.txt" "@bob@peer.example  Bob"
check_not "ari snapshot: ... with nothing added, and no placeholder email" \
  "$out/snap-handle-brokered.txt" "@bob@peer.example@" "fedauth-"
# The instance below a path: the handle and messages name the host alone.
seed_store "$store" ada
"$ARI" snapshot --width 80 --height 24 --net-allow "$base" --credential-store "$store" "$main" \
  --instance "$base/txwtf/" --start profile >"$out/snap-handle-path.txt" 2>&1
check "ari snapshot: an instance URL with a path: the handle names the host" \
  "$out/snap-handle-path.txt" "@ada@$hostport  Ada Lovelace" "Signed in to $hostport."
# A default port is not part of the host: https://example.invalid:443 is example.invalid.
seed_store "$store" ada https://example.invalid
"$ARI" snapshot --width 80 --height 24 --net-allow https://example.invalid \
  --credential-store "$store" "$main" --instance https://example.invalid:443/ \
  >"$out/snap-handle-port.txt" 2>&1
check "ari snapshot: a default port is left out of the host" "$out/snap-handle-port.txt" \
  "Can't reach example.invalid: "

# The whole first page of the feed, in a tall terminal: every kind of card.
seed_store "$store" ada
"$ARI" snapshot --width 80 --height 200 --net-allow "$base" --credential-store "$store" "$main" \
  --instance "$base" >"$out/snap-feed-tall.txt" 2>&1
# A card's text as rich text (text.runs) keeps the rich editor's paragraphs on lines of their own
# and ends a cut one in the host's ellipsis; as plain lines it is one line of words, cut with
# "...".
if [ -n "$runs" ]; then
  long_end="│is to get permission, and the most dangerous phrase in the language…"
  moth=("│Found a moth in relay 70." "│First actual case of bug being found.")
else
  long_end="│is to get permission, and the most dangerous phrase in the language..."
  moth=("Found a moth in relay 70. First actual case of bug being found.")
fi
check "ari snapshot: the feed's first page: attachments, a repost, a paid post, rich text" \
  "$out/snap-feed-tall.txt" "[audio] lecture.ogg · 5 KB · Lecture, part one" \
  "[image] engine-diagram.png · 47 KB · The engine, from the ..." "[video] engine.mp4 · 11 KB" \
  "│⇄ Charles Babbage reposted" " Ada Lovelace  @ada@$hostport" " 2026-10-30 09:15" \
  " Alan Turing  @alan@peer.example" " 2026-10-30 19:30" \
  "│A ship in port is safe, but that's not what ships are built for. Sail" \
  "$long_end" "${moth[@]}" "[image] moth.png · 29 KB · The moth, taped into the log book" \
  "🔒 This post is locked. Pay 5 scrip to unlock." "[file] cobol-notes.pdf · 2 KB" \
  "[image] relay-70.png · 30 KB" "+1 more (Open shows them all)" "[ Load more ]  10 posts" \
  "│↩12 ⇄8 ♥64 · 900 views             [ Open ][ Reply ][ Like ][ Repost ]" \
  "[image] moth.png · 29 KB · The moth, taped into the log book" "[ View ]"
if [ -n "$emoji" ]; then
  check "ari snapshot: ... a post's emoji: a standard one's character, a custom one's :name:" \
    "$out/snap-feed-tall.txt" "Notes on the mill :gear: 💯 at 14:50:47."
else
  check "ari snapshot: ... a post's emoji as their shortcodes (this ari has no text.emoji)" \
    "$out/snap-feed-tall.txt" "Notes on the mill :gear: :100: at 14:50:47."
fi
check_not "ari snapshot: ... not the next page, nor someone ada doesn't follow, nor HTML" \
  "$out/snap-feed-tall.txt" "Good morning, TX.WTF." "Hello from someone you don't follow." \
  "<p>" "<em>" "log-book.png"
seed_store "$store" grace
snap snap-feed-empty ftxui "$store"
check "ari snapshot: following no one: the feed says so" "$out/snap-feed-empty.txt" \
  "Your feed is empty. Follow people, or pick Everyone."

# Pictures, where the host shows them from a URL (image.url, transfix/libcvc#931): the profile's
# avatar and banner and the cards' avatars and pictures are drawn (half-blocks in a snapshot)
# where the placeholders were, and fetched without the session token (txwtf's /uploads needs
# none, and the document never asks the host to send one there).
if [ -z "$pictures" ]; then
  skip "ari snapshot: pictures by URL (this ari has no image.url; transfix/libcvc#931)"
else
  seed_store "$store" ada
  snap snap-pictures-profile ftxui "$store" --start profile
  check_not "ari snapshot: the profile's avatar and banner are pictures, not placeholders" \
    "$out/snap-pictures-profile.txt" "╭──────╮" "│  AL  │" "████████"
  check "ari snapshot: ... drawn in half-blocks" "$out/snap-pictures-profile.txt" "▀" \
    "@ada@$hostport  Ada Lovelace"
  "$ARI" snapshot --width 80 --height 200 --net-allow "$base" --credential-store "$store" "$main" \
    --instance "$base" >"$out/snap-pictures-feed.txt" 2>&1
  check_not "ari snapshot: the cards' avatars are pictures, not initials" \
    "$out/snap-pictures-feed.txt" "(CB) Charles" "(GH) Grace"
  check "ari snapshot: ... but a video avatar keeps its initials" "$out/snap-pictures-feed.txt" \
    "(AT) Alan Turing"
  check "ari snapshot: ... and the cards' text is all there" "$out/snap-pictures-feed.txt" \
    "Charles Babbage  @charles@$hostport" "[image] moth.png · 29 KB" "▀"
  for pic in /uploads/u1/avatar-3f9c.png /uploads/u1/header-77a1.png \
    /uploads/u7/avatar-c4b1.png /static/img/atxcf_logo_small.jpg /uploads/media/moth.png; do
    if grep -F "\"path\": \"$pic\"" "$out/stub.log" | grep -qF '"authorization": "none"' &&
      ! grep -F "\"path\": \"$pic\"" "$out/stub.log" | grep -qvF '"authorization": "none"'; then
      pass "the picture $pic was fetched, without the session token"
    else
      fail "the picture $pic was not fetched, or was sent a token" "$out/stub.log"
    fi
  done
  # A video avatar keeps the placeholder (no video widget yet), and isn't fetched as a picture.
  seed_store "$store" bob@peer.example
  snap snap-pictures-video-avatar ftxui "$store" --start profile
  check "ari snapshot: a video avatar keeps its placeholder" "$out/snap-pictures-video-avatar.txt" \
    "╭──────╮ @bob@peer.example  Bob" "│  B   │"
  check_not "ari snapshot: ... and isn't fetched as a picture" "$out/stub.log" \
    '"path": "/uploads/u5/avatar-loop.mp4"' '"path": "/uploads/u8/avatar-loop.webm"'
fi

# Video and audio, where the host has a player: the third card's recording has its controls, the
# first card's video none (the viewer has them), and both were fetched without the session token.
if [ -z "$media" ]; then
  skip "ari snapshot: video and audio players (this ari has no media.player; ari-media has, ARI=ari-media)"
else
  seed_store "$store" ada
  "$ARI" snapshot --width 80 --height 200 --net-allow "$base" --credential-store "$store" "$main" \
    --instance "$base" >"$out/snap-feed-players.txt" 2>&1
  # (ari snapshot doesn't wait for a player whose URL comes from a reply, so not the durations)
  check "ari snapshot: the card's recording has a player" "$out/snap-feed-players.txt" \
    "[ Play ]" "Mute" "[video] engine.mp4 · 11 KB" "[audio] lecture.ogg · 5 KB"
  # A player with a Loop box beside Mute (libcvc 3.7.13) has a fourth Tab stop.
  grep -qF "] Loop" "$out/snap-feed-players.txt" && player_stops=4
  if [ "$(grep -c '\[ Play \]' "$out/snap-feed-players.txt")" -eq 1 ]; then
    pass "ari snapshot: ... and the video has no controls"
  else
    fail "ari snapshot: a player's controls other than the recording's" "$out/snap-feed-players.txt"
  fi
  for rec in /uploads/media/engine.mp4 /uploads/media/lecture.ogg; do
    if grep -F "\"path\": \"$rec\"" "$out/stub.log" | grep -qF '"authorization": "none"' &&
      ! grep -F "\"path\": \"$rec\"" "$out/stub.log" | grep -qvF '"authorization": "none"'; then
      pass "the recording $rec was fetched, without the session token"
    else
      fail "the recording $rec was not fetched, or was sent a token" "$out/stub.log"
    fi
  done
fi

# The spinner, while a request is out: slowpoke's profile takes the stub 12 s, longer than
# `ari snapshot` waits for requests (10 s), so the frame shows the start-up line still turning.
if lacks spinner; then
  skip "ari snapshot: the spinner (this ari has no spinner widget; transfix/libcvc#915)"
  have_spinner=
else
  have_spinner=1
  seed_store "$store" slowpoke
  snap snap-spinner ftxui "$store"
  if [ -n "$(spinner_glyph "$out/snap-spinner.txt" "Connecting to $hostport ...")" ]; then
    pass "ari snapshot: a spinner turns beside 'Connecting to ...' while the request is out"
  else
    fail "ari snapshot: no spinner beside 'Connecting to ...'" "$out/snap-spinner.txt"
  fi
fi

# An instance that doesn't answer (port 9, discard, is closed here): back to the form, saying so.
seed_store "$work/snap-down/credentials" ada http://127.0.0.1:9
"$ARI" snapshot --width 80 --height 24 --net-allow http://127.0.0.1:9 \
  --credential-store "$work/snap-down/credentials" "$main" --instance http://127.0.0.1:9 \
  >"$out/snap-unreachable.txt" 2>&1
# (No site answers to name the window, so its host does, alone.)
check "ari snapshot: an instance that doesn't answer" "$out/snap-unreachable.txt" \
  "Sign in to 127.0.0.1:9" "Can't reach 127.0.0.1:9"
check_not "ari snapshot: ... the host alone, no \"(...)\"" "$out/snap-unreachable.txt" "(127.0.0.1:9)"

# A site titled by its own host (its admin set it so): the windows name the host once, not
# "127.0.0.1:N (127.0.0.1:N)". A stub of its own, its title its host and port (--title).
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port17" --log "$out/stub17.log" \
  --signed-in ada --title "{host}" 2>"$out/stub17.stderr" &
stub17_pid=$!
for _ in $(seq 100); do [ -s "$work/port17" ] && break; sleep 0.05; done
base17="http://127.0.0.1:$(cat "$work/port17" 2>/dev/null)"
hostport17=${base17#http://}
mkdir -p "$work/snap-title-host" && chmod 700 "$work/snap-title-host"
"$ARI" snapshot --width 80 --height 24 --net-allow "$base17" \
  --credential-store "$work/snap-title-host/none" "$main" --instance "$base17" \
  >"$out/snap-title-host-signin.txt" 2>&1
seed_store "$work/snap-title-host/credentials" ada "$base17"
"$ARI" snapshot --width 80 --height 24 --net-allow "$base17" \
  --credential-store "$work/snap-title-host/credentials" "$main" --instance "$base17" \
  >"$out/snap-title-host-feed.txt" 2>&1
kill "$stub17_pid" 2>/dev/null
check "ari snapshot: a site titled by its host: the sign-in window names it" \
  "$out/snap-title-host-signin.txt" "Sign in to $hostport17" "Site: < $base17 >"
check "ari snapshot: ... and the signed-in window" "$out/snap-title-host-feed.txt" " $hostport17 " \
  "Signed in to $hostport17."
check_not "ari snapshot: ... the host alone in both, no \"(...)\"" "$out/snap-title-host-signin.txt" \
  "($hostport17)"
check_not "ari snapshot: ... (signed in)" "$out/snap-title-host-feed.txt" "($hostport17)"

# --- 4. arigl snapshot ------------------------------------------------------------------------

if [ -n "$ARIGL" ] && [ -x "$ARIGL" ]; then
  # arigl snapshot does not wait for requests as ari's does; 60 frames at 20 fps give them 3 s.
  store=$work/arigl/credentials
  seed_store "$store" ada
  "$ARIGL" snapshot --terminal --frames 60 --width 80 --height 24 --net --net-allow "$base" \
    --credential-store "$store" "$main" --instance "$base" >"$out/arigl-terminal.txt" 2>&1
  check "arigl snapshot --terminal: the feed" "$out/arigl-terminal.txt" \
    "$bar" "Show: (*) Following" " Charles Babbage  @charles@$hostport" \
    "The Difference Engine No. 2, working at last."
  if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || [ -n "${NICOTINA_TEST_PNG:-}" ]; then
    "$ARIGL" snapshot --frames 60 --png "$out/arigl.png" --net --net-allow "$base" \
      --credential-store "$store" "$main" --instance "$base" >"$out/arigl-window.txt" 2>&1
    echo "exit $?" >>"$out/arigl-window.txt"
    if [ -s "$out/arigl.png" ] && grep -q "exit 0" "$out/arigl-window.txt"; then
      pass "arigl snapshot --png: drew the window ($out/arigl.png)"
    else
      fail "arigl snapshot --png: no picture" "$out/arigl-window.txt"
    fi
  else
    skip "arigl snapshot --png: no display (NICOTINA_TEST_PNG=1 tries offscreen anyway)"
  fi
else
  skip "arigl snapshot: no arigl (put it on PATH, or set ARIGL=/path/to/arigl)"
fi

# arigl test: calls (tests/calls_test.ari; components/calls.ari, libcvc 4.0.21's call components), with
# nicotina.ari loaded whole against a stub of its own whose call routes send TX.WTF's events: a
# start refused (403, 409 CallBusy, 429) in words; a call made, its window, Hang up; rung (the
# dialog, the caller's name as the brief has it or looked up, a guest); answered and declined on
# another device, the accept's own echo not taken for one; accepted with video and ended by the
# other side; declined; missed, in the conversation; a group's, warning of a member ada blocked
# (mary, blocked below) and of TX.WTF's blocked_present; a lost link joined again once, then
# lost; a token refused; and the site's own guest rung and accepting with its credential. arigl,
# since ari has no stream-* verbs and a test's load may not warn; it needs a display.
if [ -n "$ARIGL" ] && [ -x "$ARIGL" ] && { [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || [ -n "${NICOTINA_TEST_PNG:-}" ]; }; then
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port-calls" --log "$out/stub-calls.log" \
    --signed-in ada --signed-in grace --signed-in mary 2>"$out/stub-calls.stderr" &
  stub_calls_pid=$!
  for _ in $(seq 100); do [ -s "$work/port-calls" ] && break; sleep 0.05; done
  base_calls="http://127.0.0.1:$(cat "$work/port-calls" 2>/dev/null)"
  curl -s -o /dev/null -X POST -H "Authorization: Bearer $(token ada)" "$base_calls/social/block/4"
  calls_store=$work/calls/credentials
  seed_store "$calls_store" ada "$base_calls"
  mkdir -p "$work/calls/keys" && chmod 700 "$work/calls/keys"
  (cd "$work/calls" && CVC_DEVICE_KEY_FILE="$work/calls/device-key" "$ARIGL" test --timeout 240 \
     --net-allow "$base_calls" --credential-store "$calls_store" --e2ee-store "$work/calls/keys/e2ee" \
     --set "nargs.instance=$base_calls" --set nargs.start= --set nargs.user= \
     "$root/tests/calls_test.ari") >"$out/calls-test.txt" 2>&1
  echo "exit $?" >>"$out/calls-test.txt"
  kill "$stub_calls_pid" 2>/dev/null
  check "arigl test: calls (start refused, made, rung, elsewhere, accepted, declined, missed, a group, blocks, lost, a guest)" \
    "$out/calls-test.txt" "ok   " "exit 0"
  if grep -q '"call": "accept"' "$out/stub-calls.log" &&
     ! grep '"call": "accept"' "$out/stub-calls.log" | grep -qv '"device_key": 43'; then
    pass "arigl test: ... every accept sent this device's key for the relay"
  else
    fail "arigl test: ... an accept with no device key, or none" "$out/stub-calls.log"
  fi
  if grep -q '"skip: ' "$out/calls-test.txt"; then
    skip "arigl test: ... the site's own guest (this arigl signs no guest challenge)"
  elif grep -qE '"path": "/calls/[A-Za-z0-9_-]+/accept", "status": 200, "authorization": "valid", "user": "guest-' \
       "$out/stub-calls.log"; then
    pass "arigl test: ... the guest accepted with its own credential"
  else
    fail "arigl test: ... no accept with the guest's credential" "$out/stub-calls.log"
  fi
  # components/calls.ari mounted twice (tests/calls_two_test.ari; docs/COMPONENTS.md 3.14), as a
  # host on two sites would: ada at one stub, grace at another, each instance its own dialog,
  # window, status line and state; a call by TX.WTF user id ("call 2": the 1:1, then POST /calls).
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port-two-a" --log "$out/stub-two-a.log" \
    --signed-in ada 2>"$out/stub-two-a.stderr" &
  stub_two_a=$!
  python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port-two-b" --log "$out/stub-two-b.log" \
    --signed-in grace 2>"$out/stub-two-b.stderr" &
  stub_two_b=$!
  for _ in $(seq 100); do [ -s "$work/port-two-a" ] && [ -s "$work/port-two-b" ] && break; sleep 0.05; done
  base_two_a="http://127.0.0.1:$(cat "$work/port-two-a" 2>/dev/null)"
  base_two_b="http://127.0.0.1:$(cat "$work/port-two-b" 2>/dev/null)"
  two_store=$work/calls-two/credentials
  seed_store "$two_store" ada "$base_two_a"
  (umask 077 && printf 'txwtf %s %s\n' "$base_two_b" "$(token grace)" >>"$two_store")
  (cd "$work/calls-two" && CVC_DEVICE_KEY_FILE="$work/calls-two/device-key" "$ARIGL" test --timeout 240 \
     --net-allow "$base_two_a" --net-allow "$base_two_b" --credential-store "$two_store" \
     --set "sites.a.instance=$base_two_a" --set "sites.b.instance=$base_two_b" \
     "$root/tests/calls_two_test.ari") >"$out/calls-two-test.txt" 2>&1
  echo "exit $?" >>"$out/calls-two-test.txt"
  kill "$stub_two_a" "$stub_two_b" 2>/dev/null
  check "arigl test: the calls component twice, on two sessions (each its own dialog, window and state; a call by user id)" \
    "$out/calls-two-test.txt" "ok   " "exit 0"
  check "arigl test: ... the call by user id opened the 1:1 first" "$out/stub-two-a.log" \
    '"path": "/social/dm/conversations?other_user_id=2", "status": 200'
  # Its tick stays cheap (tests/calls_tick_test.ari): eight idle ticks within one program's step
  # cap. A shell's mounted app runs nicotina's tick inside a budget of its own, and one cut short
  # runs no command (shell.sh's Orrery step); this counts steps, so it says the same every run.
  "$ARIGL" test --net-allow http://127.0.0.1:1 "$root/tests/calls_tick_test.ari" \
    >"$out/calls-tick-test.txt" 2>&1
  echo "exit $?" >>"$out/calls-tick-test.txt"
  check "arigl test: the calls component's idle tick stays cheap (eight within one program's step cap)" \
    "$out/calls-tick-test.txt" "ok   " "exit 0"
else
  skip "arigl test: calls (no arigl, or no display: put arigl on PATH and give it DISPLAY)"
fi

# --- 5. bin/nicotina in tmux ------------------------------------------------------------------

# fits_80x24 NAME FILE: an 80x24 pane shows the window's bottom edge, nothing wider than 80.
fits_80x24() {
  if grep -qE '[╰┗][─┴━┷]{20}|└─═{20}' "$2" && [ "$(wc -L <"$2")" -le 80 ]; then pass "$1"; else
    fail "$1: the window's frame is cut off at 80x24" "$2"
  fi
}

masked=
if masks_passwords; then masked=1; else
  skip "the password masked as it is typed (this ari has no password fields; transfix/libcvc#906)"
fi
if ! command -v tmux >/dev/null; then
  skip "bin/nicotina in tmux: no tmux"
else
  codes_made=0 # invite codes the Admin steps have made
  # admin_put PATH JSON: a setting put back as ada, through the stub's API
  admin_put() {
    curl -s -o /dev/null -X PUT -H "Authorization: Bearer $(token ada)" \
      -H 'Content-Type: application/json' -d "$2" "$base$1"
  }
  printf 'mail-server-secret' >"$work/mail-pw" # the SMTP password the Mail servers steps type
  # ... which, masked, must appear in no output either (the scan at the end)
  [ -n "$masked" ] && echo mail-server-secret >>"$work/tokens"
  for backend in ftxui tvision; do
    xdg=$work/xdg-$backend
    store=$xdg/nicotina/credentials
    t="nicotina --terminal --backend $backend"
    # The sign-in window's title. tvision cuts a title to its window's width less its icons, and
    # the form is narrower than "Sign in to TX.WTF (127.0.0.1:N)": there the host is checked whole
    # on the form's first line (Site: < ... >).
    signin="Sign in to TX.WTF ($hostport)"
    [ "$backend" = tvision ] && signin="Sign in to TX.WTF (${hostport%%:*}:"

    start "$backend" "$xdg" "$base"
    step "$t: the sign-in form" "$signin" "Site: < $base >"
    form_focus; type_text ada; keys Tab; type_text "correct horse"
    if [ -n "$masked" ]; then # a bullet per character, never the text
      step "$t: the password is masked as it is typed" "Password: [•••••••••••••"
      check_not "$t: ... and not shown" "$out/tmux-$(slug "$t: the password is masked as it is typed").txt" \
        "correct horse"
    fi
    keys Tab; keys Enter
    # The focus, in the TX.WTF window: the bar's eight buttons are the first eight stops (Back,
    # Home, Tags, Search, Alerts, Profile, Post, DMs) in every view, and each new view starts with
    # the focus on Back: Tab k times reaches stop k + 1.
    step "$t: signed in, the home feed" "Home" "$bar" "Show: (*) Following" \
      " Charles Babbage  @charles@$hostport" " 2026-10-30 22:40" \
      "The Difference Engine No. 2, working at last."
    check_store "$t: the host keeps the session, owner-only (0600 in 0700)" "$store"
    # the session's length: an hour, Advanced options untouched
    if grep -qF '"login": "ada", "expire_delta": 3600}' "$out/stub.log"; then
      pass "$t: the session asked for is an hour"
    else
      fail "$t: the session asked for is an hour" "$out/stub.log"
    fi
    check_not "$t: the password is not on the screen" \
      "$out/tmux-$(slug "$t: signed in, the home feed").txt" "correct horse"
    for _ in $(seq 5); do keys Tab; done
    keys Enter # Profile
    step "$t: Profile: the profile" "@ada@$hostport  Ada Lovelace" "admin · Verified · online" \
      "GB · Joined 2025-03-01 · 42 posts · 1234 views" "Groups: users, analysts" \
      "(*) Posts" "Finished the notes on Menabrea's paper." "Page 1"
    # The tabs: Tab past the bar, Refresh, Sign out and Admin (she is the stub's administrator)
    # to them, then Right picks the next one.
    for _ in $(seq 11); do keys Tab; done
    keys Right
    step "$t: the Replies tab" "(*) Replies" "2026-10-29  Agreed: the engine might compose music" \
      "2026-10-25  Thank you, Mr. Babbage."
    check_not "$t: ... and no posts that aren't replies" \
      "$out/tmux-$(slug "$t: the Replies tab").txt" "Finished the notes"
    keys Right
    step "$t: the Balances tab: SCRIP and its value, and no runway" "(*) Balances" \
      "SCRIP    1234.56789" "Value    \$1234.57"
    check_not "$t: ... no runway" "$out/tmux-$(slug "$t: the Balances tab: SCRIP and its value, and no runway").txt" \
      "Runway" "days"
    # Settings: the content filter. Tab to Hide below; Right is the next level, which is saved at
    # once (PUT /social/settings/read-level); Left goes back to the default. BTab is the tabs.
    keys Right
    step "$t: the Settings tab: the content filter" "(*) Settings" \
      "Hide below: < -3  hide flagged (default) >" "Hiding posts scored below -3 (hide flagged), the default."
    keys Tab; keys Right
    step "$t: Hide below -1: saved" "Hiding posts scored below -1 (hide flagged)." \
      "Content filter: hide flagged."
    keys Left
    step "$t: Hide below -3 again: the default" \
      "Hiding posts scored below -3 (hide flagged), the default."
    if grep -F '"path": "/social/settings/read-level"' "$out/stub.log" | grep -qF '"method": "PUT"'; then
      pass "$t: ... each saved on the server"
    else
      fail "$t: ... no PUT /social/settings/read-level in the stub's log" "$out/stub.log"
    fi
    # Calls: who can call you. Tab to Who can call; Right is the next choice, saved at once
    # (PUT /calls/policy); Left goes back to everyone. BTab is the tabs.
    keys BTab
    keys Right
    step "$t: the Calls tab: your call rules" "(*) Calls" "Who can call: < everyone >"
    keys Tab; keys Right
    step "$t: Who can call: accounts, saved" "Who can call: < accounts, not guests >" \
      "Call settings saved."
    keys Left
    step "$t: Who can call: everyone again" "Who can call: < everyone >"
    if grep -F '"path": "/calls/policy"' "$out/stub.log" | grep -qF '"method": "PUT"'; then
      pass "$t: ... each saved on the server"
    else
      fail "$t: ... no PUT /calls/policy in the stub's log" "$out/stub.log"
    fi
    keys BTab
    keys Right # round to Posts again, then past the five rows' Open (and Newer, off on the
    # first page) to Older
    step "$t: back to Posts" "(*) Posts" "Finished the notes on Menabrea's paper."
    for _ in $(seq 6); do keys Tab; done
    keys Enter
    step "$t: Older: the next page" "Page 2" "2026-10-23  Testing, testing."
    keys BTab; keys Enter
    step "$t: Newer: the first page again" "Page 1" "Finished the notes on Menabrea's paper."

    # The site's menu's Maximize the window, where the backend has the title bar's button
    # (ui.maximize: FTXUI; tvision's zoom box is its own): F10 opens the nicotina menu, Right the
    # site's, the next; Down past Show the window (a fresh start has Back and Forward off, which
    # the menu skips), Enter. The button becomes the restore
    # one and the window takes the whole width; the same again, and it goes back to its size.
    if [ "$backend" = ftxui ] && [ -n "$maximize" ]; then
      start "$backend" "$xdg" "$base"
      step "$t: started again, for the menu's Maximize" "$bar" " Charles Babbage"
      keys F10; keys Right; keys Down; keys Down; keys Enter
      step "$t: the menu's Maximize the window: the window fills the terminal" "┏ TX.WTF ($hostport) [↕][x]"
      keys F10; keys Right; keys Down; keys Down; keys Enter
      step "$t: ... and again: back to its size" "  ┏ TX.WTF ($hostport) [↑][x]"
    fi

    # The feed: a card's Open shows the whole post; Back; Load more adds the next page.
    start "$backend" "$xdg" "$base"
    step "$t: started again, still signed in: the feed" "$bar" " Charles Babbage"
    # past the bar, Show, the first card's links (where its text has them) and View to its Open
    for _ in $(seq $((10 + card1_links))); do keys Tab; done
    keys Enter
    # (Its replies are below the fold here: the 80x60 snapshot of post:312 has them.)
    step "$t: Open: the whole post, its hashtags, reactions and attachments" \
      "Reactions: :thumbsup: 12  :heart: 9" " Charles Babbage  @charles@$hostport" \
      " 2026-10-30 22:40" "↩5 ⇄3 ♥21 · 310 views" "Tags: (*) #engines  ( ) #brass" \
      "[image] engine-diagram.png · 47 KB · The engine, from the side" \
      "Link: $base/app/post/312"
    keys Enter # Back: a view just opened has the focus there
    step "$t: Back to the feed" "Show: (*) Following" " Charles Babbage"
    # Back keeps the focus. Load more is stop 54: the bar and Show (9), then ten cards' buttons
    # (Open, Reply, Like, Repost, and View on the four with something to view: 44), and the
    # recording's player more, and the links in the cards' text more.
    for _ in $(seq $((53 + player_stops + page1_links))); do keys Tab; done
    keys Enter
    step "$t: Load more: the next page, below the first" "13 posts; no more" \
      "Good morning, TX.WTF."

    # Like: the first card's Like (its links, View, Open, Reply, Like), its count and mark; again,
    # taken back.
    start "$backend" "$xdg" "$base"
    step "$t: the feed, to like a post" "$bar" " Charles Babbage"
    for _ in $(seq $((12 + card1_links))); do keys Tab; done
    keys Enter
    # (The view scrolls to keep Like in sight, the status line above it out of sight.)
    step "$t: Like: liked, the count one up" "↩5 ⇄3 ♥22 · 310 views · liked"
    keys Enter
    step "$t: Like again: taken back" "↩5 ⇄3 ♥21 · 310 views "
    check_not "$t: ... no mark" "$out/tmux-$(slug "$t: Like again: taken back").txt" "· liked"

    # A hashtag, in a terminal: open the post, pick it in the post's Tags (the arrow keys move a
    # radio's choice there), then Open tag. Back, and Back again.
    keys BTab; keys BTab; keys Enter # Open, two stops before Like
    step "$t: the post again" "Tags: (*) #engines  ( ) #brass  [ Open tag ]"
    for _ in $(seq $((8 + card1_links))); do keys Tab; done # past the bar and its text's links
    keys Right
    step "$t: Tags: #brass picked" "( ) #engines  (*) #brass"
    keys Tab; keys Enter # Open tag
    # (The second, #brass on its own, is below the fold here: the 80x60 snapshots have tags.)
    step "$t: Open tag: the hashtag's posts" "#brass  ·  2 posts" \
      "The Difference Engine No. 2, working at last. #engines #brass"
    check_not "$t: ... and no others" "$out/tmux-$(slug "$t: Open tag: the hashtag's posts").txt" \
      "A ship in port"
    keys Enter # Back
    step "$t: Back: the post" "Reactions: :thumbsup: 12  :heart: 9"
    keys Enter # Back again: it keeps the focus
    step "$t: Back again: the feed" "Show: (*) Following" " Charles Babbage"

    # A post's links, where its text is rich (text.runs): a hashtag opens its posts, a mention
    # its account's profile (GET /user/by-username/{name}), and a URL elsewhere is copied, never
    # opened. The bar and Show are the first nine stops; the first card's #engines is next.
    # 50 rows: a host that draws pictures shows the second #engines post's picture in its card,
    # which takes the third post (grace's, only in #engines) below a 30-row fold; one with a player
    # (ari-media) draws its video's poster too, which takes it below a 40-row one.
    if [ -n "$runs" ]; then
      PANE=100x50 start "$backend" "$xdg" "$base"
      step "$t: the feed, to follow a link" "$bar" " Charles Babbage"
      for _ in $(seq 9); do keys Tab; done
      keys Enter # #engines, in the first card's text
      step "$t: a hashtag link: its posts" "#engines  ·  3 posts" "Nanoseconds, in wire. #engines"
      start "$backend" "$xdg" "$base" -- --start post:306
      step "$t: a post with a mention and a URL" "Can machines think? Ask @ada, or read"
      for _ in $(seq 8); do keys Tab; done
      keys Enter # @ada, past the bar
      step "$t: a mention: the profile" "@ada@$hostport  Ada Lovelace"
      keys Enter # Back: a view just opened has the focus there
      step "$t: Back: the post" "Can machines think? Ask @ada, or read"
      for _ in $(seq 9); do keys Tab; done
      keys Enter # the URL
      step "$t: a URL elsewhere: copied, not opened" \
        "Link copied: https://example.org/computing-machinery"
      start "$backend" "$xdg" "$base"
      step "$t: started again, for a new post" "$bar" " Charles Babbage"
    fi

    # A new post: Post, type, Enter. It opens, yours; Delete takes it away again, back to the feed.
    for _ in $(seq 6); do keys Tab; done
    keys Enter # Post
    step "$t: Post: the new post's view" "Who sees it: (*) Public" "Post: ["
    type_text "Posted from $backend, by hand."
    keys Enter
    step "$t: posted: the new post, yours" "Posted." "Posted from $backend, by hand." \
      "[ Like ][ Dislike ][ Repost ][ Author ][ Delete ]" "No replies yet."
    for _ in $(seq 12); do keys Tab; done
    keys Enter # Delete: past the bar, Like, Dislike, Repost and Author
    step "$t: Delete: gone, back to the feed" "Deleted." "Show: (*) Following" " Charles Babbage"
    check_not "$t: ... and not in the feed" "$out/tmux-$(slug "$t: Delete: gone, back to the feed").txt" \
      "Posted from $backend"

    # A post with a picture and a big file, where the host picks and uploads files: Post, type,
    # Tab to Attach, Enter: the Open file window (a window of its own on the tvision desktop), the
    # focus in its name field. The picture's path and Enter: it is listed, and the focus is in the
    # text again. Tab past its Remove to Attach for the second, the same way. Enter posts it: the
    # picture uploaded first (POST /social/files), then the big file in the resumable upload's
    # chunks. Delete takes it away. It runs in a 40-row pane of its own, started again at the feed
    # as the steps before leave it: a host that draws pictures shows the posted picture (about 14
    # rows) above the file, which takes the file below a 30-row fold.
    if [ -n "$attach" ]; then
      PANE=100x40 start "$backend" "$xdg" "$base"
      step "$t: started again, taller, for a post with files" "$bar" " Charles Babbage"
      for _ in $(seq 6); do keys Tab; done
      keys Enter # Post
      step "$t: Post again: the new post's view, with Attach" "[ Attach ]" "Who sees it: (*) Public"
      type_text "A picture from $backend."
      keys Tab
      keys Enter # Attach
      step "$t: Attach: the Open file window" "Attach to the post" "Name: [" "Folder: "
      type_text "$attach_file"
      keys Enter
      step "$t: attached: the picture, listed, the text kept" "1 file to attach." \
        "[ Remove ]kitten.png · $attach_size B" "[ Attach ][ Post ]" "A picture from $backend."
      keys Tab; keys Tab; keys Enter # past the picture's Remove: Attach
      step "$t: Attach again: the Open file window" "Attach to the post" "Name: ["
      type_text "$attach_big"
      keys Enter
      step "$t: attached: both listed" "2 files to attach." "[ Remove ]kitten.png" \
        "[ Remove ]engine-log.bin · 9 MB"
      keys Enter # the text has the focus again
      STEP_SECONDS=60 step "$t: posted with both" "Posted." "A picture from $backend." \
        "[image] kitten.png · $attach_size B" "engine-log.bin"
      check_upload "$t: ... the instance got the picture, every byte" kitten.png "$attach_file"
      check_upload "$t: ... and the big file, in chunks, every byte" engine-log.bin "$attach_big"
      if grep -q '"method": "PATCH", "path": "/social/files/resumable/' "$out/stub.log"; then
        pass "$t: ... the big one by the resumable upload"
      else
        fail "$t: ... the big one by the resumable upload: no PATCH in the stub's log" "$out/stub.log"
      fi
      for _ in $(seq 12); do keys Tab; done
      keys Enter # Delete
      step "$t: Delete: the post with the picture gone" "Deleted." "Show: (*) Following"
    else
      skip "$t: a post with a picture (this ari has no file-pick; transfix/libcvc#1190)"
    fi

    # A reply: the second card's Reply opens the post with the reply box focused.
    for _ in $(seq $((15 + card1_links))); do keys Tab; done
    keys Enter # past the bar, Show, the first card's five (and links), and Open: Reply
    # (waits for the reply box: the feed shows the post's text too, so its text alone could match
    # before the post has opened)
    step "$t: Reply: the post, and the reply box" "Reply: [" "A ship in port is safe"
    type_text "Aye, from $backend."
    keys Enter
    step "$t: replied: the reply, under the post" "Replied." "Aye, from $backend." \
      "Ada Lovelace  @ada@$hostport"

    # Author, then Unfollow and Follow: ada follows grace.
    for _ in $(seq 11); do keys Tab; done
    keys Enter # Author: past the bar, Like, Dislike and Repost
    step "$t: Author: her profile, followed" "@grace@$hostport  Grace Hopper" "[ Unfollow ]"
    for _ in $(seq 8); do keys Tab; done
    keys Enter
    step "$t: Unfollow" "Stopped following @grace@$hostport." "[ Follow ]"
    # Unfollow is gone, so nothing has the focus: Tab starts at Back.
    for _ in $(seq 9); do keys Tab; done
    keys Enter
    step "$t: Follow again" "Following @grace@$hostport." "[ Unfollow ]"

    # Where the host has a player, the first card's video plays by itself, muted and looping, with
    # no controls. View opens the viewer at the post's picture, and Next goes to the video, which
    # has them there and keeps playing (it loops).
    if [ -n "$media" ]; then
      PANE=100x40 start "$backend" "$xdg" "$base" --media-play always
      step "$t: the feed, with a player: its video has no controls" "$bar" " Charles Babbage"
      check_not "$t: ... none" \
        "$out/tmux-$(slug "$t: the feed, with a player: its video has no controls").txt" "[x] Mute"
      for _ in $(seq $((9 + card1_links))); do keys Tab; done
      keys Enter # View: past the bar, Show and the first card's links
      step "$t: View: the viewer, at the post's picture" "1 of 2" "[ Prev ][ Next ]"
      for _ in $(seq 9); do keys Tab; done
      keys Enter # Next: past the bar and Prev
      step "$t: Next: the video plays, looping, with its controls" "2 of 2" "[ Pause ]" \
        "[ ] Mute"
    fi
    # Dislike, on a post: its mark, a like taking it off and it taking the like off, and taken
    # back. Past the bar, the post's links (where its text has them), Tags, Open tag and Like.
    start "$backend" "$xdg" "$base" -- --start post:312
    step "$t: a post, to dislike" "Reactions: :thumbsup: 12" "[ Like ][ Dislike ]"
    for _ in $(seq $((11 + card1_links))); do keys Tab; done
    keys Enter # Dislike
    step "$t: Dislike: disliked" "Disliked." "↩5 ⇄3 ♥21 · 310 views · disliked"
    keys BTab; keys Enter # Like
    step "$t: Like: liked, the dislike gone" "Liked." "↩5 ⇄3 ♥22 · 310 views · liked"
    check_not "$t: ... no dislike" "$out/tmux-$(slug "$t: Like: liked, the dislike gone").txt" \
      "· disliked"
    keys Tab; keys Enter # Dislike
    step "$t: Dislike: the like gone" "Disliked." "↩5 ⇄3 ♥21 · 310 views · disliked"
    keys Enter
    step "$t: Dislike again: taken back" "Dislike taken back." "↩5 ⇄3 ♥21 · 310 views"
    check_not "$t: ... no mark" "$out/tmux-$(slug "$t: Dislike again: taken back").txt" \
      "· disliked" "· liked"

    # An administrator's Delete, on someone else's post (bob's, made through the API: bob is
    # never signed out here): it asks first. Keep it keeps it; Yes, delete it deletes it, back to
    # the feed. Past the bar, Like, Dislike, Repost and Author.
    gpost=$(curl -s -X POST -H "Authorization: Bearer $(token bob@peer.example)" \
      -H 'Content-Type: application/json' \
      -d "{\"content\": \"Buy engines cheap, from $backend.\", \"visibility\": \"public\"}" \
      "$base/social/posts" | python3 -I -B -c 'import json, sys; print(json.load(sys.stdin)["id"])')
    start "$backend" "$xdg" "$base" -- --start "post:$gpost"
    step "$t: bob's post, for the administrator" "Buy engines cheap, from $backend." \
      "[ Like ][ Dislike ][ Repost ][ Author ][ Delete ]"
    for _ in $(seq 12); do keys Tab; done
    keys Enter # Delete
    step "$t: Delete someone else's post: it asks" \
      "Delete @bob@peer.example's post as an administrator?" \
      "[ Yes, delete it ][ Keep it ]"
    keys Tab; keys Tab; keys Enter # Keep it
    step "$t: Keep it: kept" "Kept." "Buy engines cheap, from $backend."
    check_not "$t: ... and not asking" "$out/tmux-$(slug "$t: Keep it: kept").txt" "[ Yes, delete it ]"
    start "$backend" "$xdg" "$base" -- --start "post:$gpost"
    step "$t: bob's post again" "Buy engines cheap, from $backend." "[ Delete ]"
    for _ in $(seq 12); do keys Tab; done
    keys Enter # Delete
    step "$t: Delete again: it asks" "[ Yes, delete it ][ Keep it ]"
    keys Tab; keys Enter # Yes, delete it
    step "$t: Yes, delete it: gone, back to the feed" "Deleted @bob@peer.example's post." \
      "Show: (*) Following"
    if grep -F '"user": "ada"' "$out/stub.log" | grep -F '"method": "DELETE"' |
      grep -qF "\"path\": \"/social/posts/$gpost\""; then
      pass "$t: ... deleted on the server, by ada"
    else
      fail "$t: ... no DELETE /social/posts/$gpost by ada in the stub's log" "$out/stub.log"
    fi

    # --- the Admin view, for ada (the stub's administrator) ---
    # Each backend acts on an account of its own, since nothing turns the emailed code back on:
    # eve in FTXUI, ivy in tvision. A new view starts with the focus on Back (Tab k reaches stop
    # k + 1); where the focused button goes away (Disable becomes Enable), nothing has the focus
    # and Tab k reaches stop k.
    case $backend in
      ftxui) who=eve who_id=9 who_name="Eve Example" ;;
      *) who=ivy who_id=10 who_name="Ivy Lane" ;;
    esac
    start "$backend" "$xdg" "$base"
    step "$t: the feed, to administer" "$bar" " Charles Babbage"
    for _ in $(seq 5); do keys Tab; done
    keys Enter # Profile
    step "$t: her profile has Admin" "[ Refresh ][ Sign out ][ Admin ]"
    for _ in $(seq 10); do keys Tab; done
    keys Enter # past the bar, Refresh and Sign out: Admin
    step "$t: Admin: the accounts, newest first" "Admin: (*) Users" "24 accounts, the newest first" \
      "@ivy  Ivy Lane" "[ Load more ]  10 of 24 shown"
    for _ in $(seq 8); do keys Tab; done
    keys Right # the parts, past the bar
    step "$t: Right: the groups" "3 groups" "(*) Groups" "root                The administrators"
    keys Left
    step "$t: Left: the accounts again" "(*) Users" "24 accounts, the newest first"
    # The filters: Sort, then Group (each asks again from the first page), then Find user.
    for _ in $(seq 4); do keys Tab; done
    keys Right # Sort, past Find user, In and Group: Oldest
    step "$t: Sort: the oldest first" "24 accounts, the oldest first" "Sort: < Oldest >" \
      "@student01  Student 1"
    keys Left
    step "$t: Sort: the newest first again" "24 accounts, the newest first" "@ivy  Ivy Lane"
    keys BTab; keys Right # Group: users
    step "$t: Group: users' members" "6 accounts in users, the newest first" "Group: < users >" \
      "@ada 👑  Ada Lovelace"
    check_not "$t: ... none other" "$out/tmux-$(slug "$t: Group: users' members").txt" "@linus" \
      "@charles" "@student" " shown"
    keys Left
    step "$t: Group: any again" "24 accounts, the newest first" "Group: < Any >"
    keys BTab; keys BTab # Find user
    type_text "${who:0:2}"
    keys Enter
    step "$t: Find user: the usernames with ${who:0:2} in them" \
      "1 account with \"${who:0:2}\" in the username" "@$who  $who_name"
    for _ in $(seq 4); do keys Tab; done
    keys Enter # its Open, past In, Group and Sort
    step "$t: Open: $who's account" "@$who@$hostport  $who_name" \
      "Account: active · Administrator: no · Two-step sign-in: on" \
      "[ Disable ][ Make admin ][ Two-step off ][ Profile ]"
    for _ in $(seq 8); do keys Tab; done
    keys Enter # Disable, past the bar
    step "$t: Disable" "@$who is disabled: signed out, and can't sign in." "Account: disabled" \
      "[ Enable ][ Make admin ][ Two-step off ][ Profile ]"
    # A disabled account's sign-in: the instance refuses the password, and emails no code (as
    # txwtf's execute_login).
    start "$backend" "$work/xdg-$who" "$base" -- --user "$who"
    step "$t: the form for $who" "Username: [$who"
    form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
    step "$t: disabled: the instance won't sign $who in" \
      "This account is disabled. Ask the site's administrators." "$signin" \
      "Site: < $base >"
    check_not "$t: ... nor ask for a code" \
      "$out/tmux-$(slug "$t: disabled: the instance won't sign $who in").txt" "Two-step verification"
    if [ "$(sessions_in "$work/xdg-$who/nicotina/credentials")" = 0 ]; then
      pass "$t: ... and no session is kept for $who"
    else
      fail "$t: a session was kept for a disabled account"
    fi
    # Back to her account (a deep link): Enable, Two-step off, Make admin and Remove admin.
    start "$backend" "$xdg" "$base" -- --start "auser:$who_id"
    step "$t: --start auser:$who_id: $who's account" "@$who@$hostport  $who_name" "[ Enable ]"
    for _ in $(seq 8); do keys Tab; done
    keys Enter # Enable
    step "$t: Enable" "@$who can sign in again." "Account: active" "[ Disable ]"
    for _ in $(seq 11); do keys Tab; done
    keys Enter # Two-step off: nothing has the focus, so Tab 11 reaches stop 11
    step "$t: Two-step off" "@$who signs in without two-step sign-in now." "Two-step sign-in: off" \
      "[ Disable ][ Make admin ][ Profile ]"
    for _ in $(seq 10); do keys Tab; done
    keys Enter # Make admin
    step "$t: Make admin" "@$who is an administrator now." "Administrator: yes" \
      "[ Disable ][ Remove admin ][ Profile ]"
    for _ in $(seq 10); do keys Tab; done
    keys Enter # Remove admin
    step "$t: Remove admin" "@$who is no longer an administrator." "Administrator: no"
    # Enabled, with the code off: her password alone signs her in, to her (empty) feed.
    start "$backend" "$work/xdg-$who" "$base" -- --user "$who"
    step "$t: the form for $who again" "Username: [$who"
    form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
    step "$t: enabled, the code off: $who signs in with her password" "$bar" \
      "Your feed is empty. Follow people, or pick Everyone."
    check_not "$t: ... and she has no Admin" \
      "$out/tmux-$(slug "$t: enabled, the code off: $who signs in with her password").txt" \
      "Admin" "Two-step verification"
    # Load more: the next ten accounts below the first, then the last four.
    start "$backend" "$xdg" "$base" -- --start admin
    step "$t: --start admin, for Load more" "[ Load more ]  10 of 24 shown"
    for _ in $(seq 23); do keys Tab; done
    keys Enter # Load more, past the bar, the parts, the filters and ten Opens
    step "$t: Load more: the next ten accounts" "[ Load more ]  20 of 24 shown" \
      "@student05  Student 5"
    keys Enter
    step "$t: Load more: the last four" "@student01  Student 1"
    check_not "$t: ... and no more" "$out/tmux-$(slug "$t: Load more: the last four").txt" " shown"
    # Load more again, with nothing left: no request, and the rows stay in view (its "That's
    # all of them." is on the status line, scrolled away above them).
    lists_before=$(grep -c '"path": "/user/list' "$out/stub.log")
    keys Enter
    step "$t: Load more: nothing more, the rows still in view" "@student01  Student 1" \
      "[ Load more ]"
    if [ "$(grep -c '"path": "/user/list' "$out/stub.log")" = "$lists_before" ]; then
      pass "$t: ... and nothing asked"
    else
      fail "$t: Load more asked again with nothing left" "$out/stub.log"
    fi
    # A group: add her, make her its admin and not, remove her.
    start "$backend" "$xdg" "$base" -- --start agroup:2
    step "$t: --start agroup:2: analysts" "analysts  ·  1 member" "[ Add ][ Delete group ]"
    for _ in $(seq 11); do keys Tab; done # the bar, Permissions and ada's two: Add member
    type_text "$who"
    keys Tab; keys Enter # Add
    step "$t: Add member: $who" "Added @$who to analysts." "analysts  ·  2 members" \
      "@$who  $who_name"
    keys BTab; keys BTab; keys BTab; keys Enter # her Make admin: before the field and her Remove
    step "$t: her Make admin" "@$who is an admin of analysts." \
      "@$who  $who_name  · group admin"
    for _ in $(seq 13); do keys Tab; done
    keys Enter # her Remove: the bar, Permissions, ada's two, her Drop admin
    step "$t: her Remove" "@$who is out of analysts." "analysts  ·  1 member"
    # Its permissions: one granted by name, then revoked; a name txwtf doesn't have.
    for _ in $(seq 9); do keys Tab; done
    keys Enter # Permissions (Remove went, so nothing had the focus)
    step "$t: Permissions: what analysts may do" "analysts: 2 permissions, what its members may do" \
      "StatsUserView" "SystemLogReadSelf"
    for _ in $(seq 12); do keys Tab; done # the bar, Find permission, two Revokes, Load more: Permission
    type_text "NoSuchThing"; keys Tab; keys Enter # the Grant button
    step "$t: Grant: a name txwtf doesn't have" "No permission is called NoSuchThing."
    keys BTab; for _ in $(seq 11); do keys BSpace; done
    type_text "userlistread"; keys Tab; keys Enter
    step "$t: Grant: UserListRead" "analysts grants UserListRead now." \
      "analysts: 3 permissions" "UserListRead"
    keys BTab; keys BTab; keys BTab; keys Enter # its Revoke, the last row's (sorted by name)
    step "$t: Revoke: UserListRead" "analysts no longer grants UserListRead." \
      "analysts: 2 permissions"
    start "$backend" "$xdg" "$base" -- --start agperm:3
    step "$t: --start agperm:3: root's" "root: 12 permissions" "[ Load more ]  10 of 12 shown"
    for _ in $(seq 8); do keys Tab; done
    type_text "group"; keys Enter # Find permission
    step "$t: Find permission: group" "root: 7 of 12 permissions with \"group\" in the name" \
      "GroupsRead"
    check_not "$t: ... none other" \
      "$out/tmux-$(slug "$t: Find permission: group").txt" "SiteTitleSet" " shown"
    # A new group, opened, and deleted: Delete group asks first, Keep it keeps it.
    start "$backend" "$xdg" "$base" -- --start admin:groups
    step "$t: --start admin:groups" "(*) Groups" "3 groups" "[ Create ]"
    for _ in $(seq 9); do keys Tab; done # the bar, the parts: Find group
    type_text "admin"; keys Enter
    step "$t: Find group: admin" "1 group with \"admin\" in the name or description" \
      "root                The administrators"
    check_not "$t: ... the other two not" "$out/tmux-$(slug "$t: Find group: admin").txt" \
      "The default user group"
    for _ in $(seq 5); do keys BSpace; done
    keys Enter
    step "$t: Find group: all again" "3 groups" "users               The default user group"
    for _ in $(seq 5); do keys Tab; done # three Opens and Load more: New group
    type_text "lecturers"; keys Tab; type_text "Give the talks"; keys Tab; keys Enter # Create
    step "$t: Create: a new group" "Created the group lecturers." "4 groups" \
      "lecturers           Give the talks"
    for _ in $(seq 4); do keys BTab; done
    keys Enter # its Open, before Load more, New group and About it
    step "$t: its Open: no members" "lecturers  ·  0 members" "Give the talks"
    for _ in $(seq 11); do keys Tab; done
    keys Enter # Delete group: past the bar, Permissions, Add member and Add
    step "$t: Delete group asks first" "Delete lecturers? Its members' accounts stay." \
      "[ Delete group ][ Yes, delete it ][ Keep it ]"
    keys Tab; keys Tab; keys Enter # Keep it
    step "$t: Keep it" "Kept it." "lecturers  ·  0 members"
    check_not "$t: ... and it asks no more" "$out/tmux-$(slug "$t: Keep it").txt" "Yes, delete it"
    for _ in $(seq 12); do keys Tab; done
    keys Enter # Delete group again
    step "$t: Delete group again" "[ Yes, delete it ][ Keep it ]"
    keys Tab; keys Enter # Yes, delete it
    step "$t: Yes, delete it: the groups, without it" "Deleted the group lecturers." "3 groups"
    check_not "$t: ... gone" "$out/tmux-$(slug "$t: Yes, delete it: the groups, without it").txt" \
      "Give the talks"
    # Invites: who may sign up, a new code, and the code turned off.
    start "$backend" "$xdg" "$base" -- --start admin:invites
    step "$t: --start admin:invites" "Sign-up: (*) Open  ( ) Invite only" "[ New code ]"
    for _ in $(seq 9); do keys Tab; done
    keys Right # Sign-up: Invite only, past the bar and the parts
    step "$t: Sign-up: invite only" "Signing up takes an invite code now." \
      "Sign-up: ( ) Open  (*) Invite only"
    keys Left
    step "$t: Sign-up: open again" "Anyone may sign up now." "Sign-up: (*) Open  ( ) Invite only"
    # past each code's button (the stub's two, and one a backend before this made): Uses
    # past Codes, each code's button (the stub's three, and one a backend before this made) and
    # Load more
    for _ in $(seq $((6 + codes_made))); do keys Tab; done
    type_text 5; keys Tab; type_text "workshop"; keys Tab; keys Enter # New code
    step "$t: New code" "New code: NEW-000" "0 of 5 used  on               workshop"
    codes_made=$((codes_made + 1))
    start "$backend" "$xdg" "$base" -- --start admin:invites
    step "$t: the codes again, the new one first" "Sign-up: (*) Open" "[ Turn off ]"
    for _ in $(seq 11); do keys Tab; done
    keys Enter # the first code's Turn off, past the bar, the parts, Sign-up and Codes
    step "$t: Turn off" "That code is off: it signs no one up now." \
      "0 of 5 used  off              workshop"
    # Codes: those on (the ones txwtf calls on but are used up or past their end aren't), then
    # those past their end.
    start "$backend" "$xdg" "$base" -- --start admin:invites
    step "$t: the codes again, for Codes" "Codes: < All >" "[ New code ]"
    for _ in $(seq 10); do keys Tab; done
    keys Right # Codes, past the bar, the parts and Sign-up: On
    # (its uses grow as the walk signs accounts up with it)
    step "$t: Codes: on" "Your 1 code, on:" "ENGINE-7Q2X  " " of 10 used until 2099-12-31"
    check_not "$t: ... no other" "$out/tmux-$(slug "$t: Codes: on").txt" "LOOM-4K9D" "OLD-2B8C" \
      "workshop"
    keys Right; keys Right; keys Right # Off, Used up: Expired
    step "$t: Codes: expired" "Your 1 code, expired:" "OLD-2B8C     0 used       ended 2026-01-01"
    check_not "$t: ... no other" "$out/tmux-$(slug "$t: Codes: expired").txt" "ENGINE-7Q2X" \
      "LOOM-4K9D"
    # Site: the title saved (the window takes it), and back.
    # Its stops, past the bar and the parts: Title 9, About, Time zone, (Place, where the zone
    # has one), Find zone, the two groups, the two lengths' boxes and fields, the four rules,
    # Symbols, the email check, Save (25, or 26 with Place).
    start "$backend" "$xdg" "$base" -- --start admin:site
    step "$t: --start admin:site" "Title: [TX.WTF]" "Time zone: < UTC >"
    for _ in $(seq 9); do keys Tab; done # Title
    keys End; for _ in $(seq 6); do keys BSpace; done
    type_text "Analytical Engines"
    for _ in $(seq 16); do keys Tab; done
    keys Enter # Save
    step "$t: the title saved" "Saved the title." " Analytical Engines ($hostport) " \
      "Title: [Analytical Engines]"
    for _ in $(seq 16); do keys BTab; done
    keys End; for _ in $(seq 18); do keys BSpace; done
    type_text "TX.WTF"
    for _ in $(seq 16); do keys Tab; done
    keys Enter # Save
    step "$t: ... and back" "Saved the title." " TX.WTF ($hostport) " "Title: [TX.WTF]"
    # The time zone, found by name: its region and place picked, and saved; then UTC again.
    for _ in $(seq 13); do keys BTab; done # Find zone
    type_text "chicago"; keys Enter
    step "$t: Find zone: chicago" "Time zone: America/Chicago. Save saves it." \
      "Time zone: < America >  Place: < Chicago >"
    for _ in $(seq 13); do keys Tab; done
    keys Enter # Save, Place before it now
    step "$t: the time zone saved" "Saved the time zone." "Place: < Chicago >"
    if [ "$(curl -s "$base/site/timezone")" = '"America/Chicago"' ]; then
      pass "$t: ... the site has America/Chicago"
    else
      fail "$t: the site's time zone isn't America/Chicago: $(curl -s "$base/site/timezone")"
    fi
    for _ in $(seq 13); do keys BTab; done # Find zone
    type_text "utc"; keys Enter
    step "$t: Find zone: utc" "Time zone: UTC. Save saves it." "Time zone: < UTC >"
    for _ in $(seq 13); do keys Tab; done
    keys Enter # Save, no Place now
    step "$t: UTC saved" "Saved the time zone." "Time zone: < UTC >"
    # A shortest length over the longest: the form says so, and sends nothing.
    puts_before=$(grep -c '"method": "PUT", "path": "/site/' "$out/stub.log")
    for _ in $(seq 9); do keys BTab; done # Shortest
    keys End; keys BSpace; type_text "200"
    keys Tab; keys Space # the longest length's box, ticked
    for _ in $(seq 8); do keys Tab; done
    keys Enter # Save
    step "$t: Save: a shortest length over the longest" \
      "The shortest password can't be longer than the longest." "Shortest: [200]" \
      "[x] A longest length"
    if [ "$(grep -c '"method": "PUT", "path": "/site/' "$out/stub.log")" = "$puts_before" ]; then
      pass "$t: ... and nothing sent"
    else
      fail "$t: the form sent a setting it should have refused" "$out/stub.log"
    fi
    # The mail servers: a port that is no number is refused; then the SMTP password set (never
    # shown again). Each backend starts from the stub's own settings.
    admin_put /email/settings '{"smtp_port": 587, "smtp_use_tls": true, "smtp_use_ssl": false}'
    admin_put /admin/federation/settings \
      '{"enabled": false, "local_domain": "", "peering_policy": "allowlist"}'
    start "$backend" "$xdg" "$base" -- --start aemail
    step "$t: --start aemail" "SMTP server: [smtp.analytical.example]" "[ Save ]"
    for _ in $(seq 10); do keys Tab; done # SMTP port, past the bar, Send email and SMTP server
    keys End; for _ in $(seq 3); do keys BSpace; done; type_text "smtp"
    keys Tab; keys Tab; type_secret "$work/mail-pw"
    for _ in $(seq 10); do keys Tab; done
    keys Enter # Save, past STARTTLS, SSL, From, the IMAP fields
    step "$t: Mail servers: a port that is no number" "The SMTP port is a number, 1 to 65535."
    for _ in $(seq 12); do keys BTab; done # SMTP port
    keys End; for _ in $(seq 4); do keys BSpace; done; type_text "465"
    keys Tab; keys Tab; keys Tab; keys Space; keys Tab; keys Space # STARTTLS off, SSL on
    for _ in $(seq 8); do keys Tab; done
    keys Enter # Save
    step "$t: Mail servers saved" "Saved the mail servers' settings." "SMTP port: [465]" \
      "SMTP password: []" "[ ] STARTTLS  [x] SMTP over SSL"
    # Federation: on without a domain is refused here; then on, as tx.example, peering closed.
    start "$backend" "$xdg" "$base" -- --start afed
    step "$t: --start afed" "Federation is " "[ Save ]"
    for _ in $(seq 8); do keys Tab; done # its box, past the bar
    keys Space; keys Tab; keys Tab; keys Tab; keys Enter # Save, past Domain and Peering
    step "$t: Federation: on, with no domain" \
      "To federate, set the domain other servers know this one by."
    keys BTab; keys BTab # Domain
    type_text "TX.Example"; keys Tab; keys Right; keys Tab; keys Enter # Peering: closed; Save
    step "$t: Federation saved" "Saved federation's settings." \
      "Federation is on, as tx.example. Peering: closed."
    # The log: the changes just made at its top; one kind of event; the next page.
    start "$backend" "$xdg" "$base" -- --start admin:log
    step "$t: --start admin:log: nothing asked yet" "(*) Log" "[ Show all ]"
    for _ in $(seq 12); do keys Tab; done
    keys Enter # Show all, past the bar, the parts, Events, User and Order
    step "$t: Show all: the changes at its top" "events, the newest first" \
      "ada          Setting Change     site title cha..." "[ Load more ]  10 of "
    # (Show all went, so nothing has the focus: Tab 10 reaches Events, stop 9)
    for _ in $(seq 10); do keys Tab; done
    keys Right # Events, past the bar and the parts: User Login
    step "$t: Events: sign-ins alone" "4 events: User Login, the newest first"
    keys Left
    step "$t: Events: all again, nothing asked" "Nothing asked yet" "[ Show all ]"
    for _ in $(seq 3); do keys Tab; done
    keys Enter # Show all, past User and Order
    step "$t: Show all again" "events, the newest first" "Setting Change"
    for _ in $(seq 12); do keys Tab; done
    keys Right # Order, stop 11 (nothing had the focus): the oldest first
    step "$t: Order: the oldest first" "events, the oldest first" \
      "2026-10-24 04:30 -            Job Completed      Retention swee..."
    check_not "$t: ... ten of them" "$out/tmux-$(slug "$t: Order: the oldest first").txt" \
      "Password chang"
    keys Tab; keys Enter # Load more
    step "$t: Load more: the next ten" "Password chang..." "[ Load more ]"
    keys BTab; keys BTab # User
    type_text "grace"; keys Enter
    step "$t: User: grace's" "2 events, by grace, the oldest first" "Signed out" \
      "Signed in with..."
    check_not "$t: ... no one else's" "$out/tmux-$(slug "$t: User: grace's").txt" "Password chang"
    # Traffic: the last hour, its minute then pushed on the site's socket (traffic.live, while
    # the part shows), and no GET of it while pushes come; each chart Chart picks; Range: 24 h
    # (1440 buckets a curve, the slowest to load); Most: each label; and with the pushes held,
    # the minute asked for again by itself, once none came for 15 s.
    traffic_stub() { # traffic_stub JSON: the stub's traffic.live (pause, deny, push, fail_series)
      curl -s -o /dev/null -X POST -H 'Content-Type: application/json' -d "$1" "$base/stub/traffic"
    }
    lives_now() { grep -c '"/admin/traffic/live"' "$out/stub.log"; }
    start "$backend" "$xdg" "$base" -- --start admin:traffic
    step "$t: --start admin:traffic" "Range: (*) 1 h" "(*) Traffic" \
      "Requests    12.4 a second, 742 requests in the minute" "Requests, the last hour to "
    STEP_SECONDS=15 step "$t: the minute pushed on the site's socket" \
      "The minute to 2026-12-04 12:34 UTC, every node's; pushed every 10 s." \
      "Latency     average 18.4 ms, p50 9.2, p95 85, p99 240, peak 412 ms"
    if tail -n 400 "$out/stub.log" | grep -F '"ws_traffic": "subscribed"' | grep -qF '"user": "ada"'; then
      pass "$t: ... traffic.live subscribed on the socket"
    else
      fail "$t: ... no traffic.live subscription in the stub's log" "$out/stub.log"
    fi
    lives=$(lives_now)
    for _ in $(seq 10); do keys Tab; done
    keys Right # Chart, past the bar, the parts and Range: Bytes
    step "$t: Chart: Bytes" "Bytes a second (KB) (" "Chart: < Bytes >" "in:  [" "] 2 (2..2)" \
      "out: ["
    keys Right
    step "$t: Chart: Sign-ins" "Sign-ins and refusals a minute (" "sign-ins:   [" "failed:     [" \
      "rate_limit: [" "] 5 (5..5)"
    keys Right
    step "$t: Chart: WebSockets" "WebSockets a minute (" "accepted:     [" "messages in:  [" \
      "] 12 (12..12)" "messages out: ["
    keys Right
    step "$t: Chart: Federation" "Federation (" "in:    [" "] 6 (6..6)" "out:   [" "peers: ["
    keys BTab; keys Right # Range: 24 h
    STEP_SECONDS=30 step "$t: Range: 24 h" "Requests, the last 24 hours to " \
      "Range: ( ) 1 h  (*) 24 h" " UTC." "Requests a second ($(LC_ALL=C date -u -d '1 day ago' '+%b %d') " \
      "2xx: ["
    keys Tab; keys Tab; keys Right # Most, past Chart: Groups
    step "$t: Most: Groups" "72000 requests in the last 24 hours, the most by group:" \
      "social                 43200     60%     ████████████"
    for _ in 1 2 3; do keys Right; done # past Refusals and Sign-ins: Regions
    step "$t: Most: Regions" "41520 requests in the last 24 hours, the most by region:" \
      "US-TX                  16800     40.5%   ████████"
    keys Right
    step "$t: Most: Clients" "the most by client:" "nicotina               14400     20%     ████"
    keys Right
    step "$t: Most: Status" "the most by status class:" "2xx                    67200     93.3%"
    if [ "$(lives_now)" = "$lives" ]; then
      pass "$t: ... the minute not asked for while it was pushed"
    else
      fail "$t: ... GET /admin/traffic/live while the pushes came" "$out/stub.log"
    fi
    traffic_stub '{"pause": true}'
    for _ in $(seq 300); do
      [ "$(lives_now)" -gt "$lives" ] && break
      sleep 0.1
    done
    traffic_stub '{"pause": false}'
    if [ "$(lives_now)" -gt "$lives" ]; then
      pass "$t: ... with no push for 15 s, the minute asked for by itself"
    else
      fail "$t: ... the minute not asked for in 30 s without pushes" "$out/stub.log"
    fi
    # The country policy: deny two countries, a field's checkbox off, an exempt account; then a
    # code the site refuses (400), in its words. The stub's policy back as it was after.
    policy_put() { # policy_put JSON: the country policy, through the stub's API
      curl -s -o /dev/null -X PUT -H "Authorization: Bearer $(token ada)" \
        -H 'Content-Type: application/json' -d "$1" "$base/admin/traffic/country-policy"
    }
    start "$backend" "$xdg" "$base" -- --start tpolicy
    step "$t: --start tpolicy" "Mode: (*) off" "The country policy off: every country is let in."
    for _ in $(seq 8); do keys Tab; done # Mode, past the bar
    keys Right # deny
    keys Tab; type_text "no, se"
    keys Tab; keys Space # Let in addresses it can't place: off
    for _ in 1 2 3; do keys Tab; done; type_text "grace" # Exempt users
    keys Tab; keys Enter # Save
    step "$t: the country policy saved" "Saved the country policy." \
      "The country policy refuses requests from NO, SE." "Countries: [NO, SE]" \
      "[ ] Let in addresses it can't place" "Exempt users: [grace]"
    for _ in 1 2 3 4 5; do keys BTab; done # Countries
    keys End; type_text ", xyz"
    for _ in 1 2 3 4 5; do keys Tab; done; keys Enter # Save
    step "$t: a code the site refuses: said so, in its words" \
      "not ISO 3166-1 alpha-2 country codes: XYZ" "Couldn't save the country policy"
    policy_put '{"mode": "off"}'
    # What the public figures show: the rates hidden; a threshold that's no number (FastAPI's
    # 422, its list's words), then 20. The stub's back as it was after.
    public_put() { # public_put JSON: what the public figures show, through the stub's API
      curl -s -o /dev/null -X PUT -H "Authorization: Bearer $(token ada)" \
        -H 'Content-Type: application/json' -d "$1" "$base/admin/traffic/public"
    }
    start "$backend" "$xdg" "$base" -- --start tpublic
    step "$t: --start tpublic" "Fewest clients: [10]" "[x] Serve the public figures"
    for _ in $(seq 9); do keys Tab; done; keys Space # Hide the rates, past the bar and Serve
    for _ in 1 2 3 4; do keys Tab; done # Fewest clients
    keys End; keys BSpace; keys BSpace; type_text "abc"
    keys Tab; keys Tab; keys Enter # Save
    step "$t: a threshold that's no number: the site's words" \
      "Input should be a valid integer, unable to parse string as an integer" \
      "Couldn't save what the public figures show (HTTP 422)."
    keys BTab; keys BTab; keys End; for _ in 1 2 3; do keys BSpace; done; type_text "20"
    keys Tab; keys Tab; keys Enter # Save
    step "$t: what the public figures show, saved" "Saved what the public figures show." \
      "The public figures (GET /stats/public): served, without rates." \
      "Listed: 20 or more clients, 10 at most" "[x] Hide the rates"
    public_put '{"enabled": true, "hidden_sections": [], "min_clients": 10, "max_countries": 10}'
    # Stats (GET /stats/public, for anyone): --start stats; Countries: Week, made with the day's
    # (the chart is below the pane in tvision; the snapshots above check it); and in FTXUI, the nicotina menu's Stats from the feed: down past Show the window,
    # Maximize the window (where the backend has it), New post, Messages, Mail and Your profile
    # (a fresh start has Back and Forward off, which FTXUI's menu skips; tvision's doesn't).
    start "$backend" "$xdg" "$base" -- --start stats
    step "$t: --start stats" "Countries: (*) Day" "Last minute   12.37 requests a second" \
      "80,000 requests in the last day, by country (10 or more clients):"
    for _ in $(seq 8); do keys Tab; done
    keys Right # Countries, past the bar: Week
    step "$t: Countries: Week" "540,000 requests in the last week, by country (10 or more clients):" \
      "Countries: ( ) Day  (*) Week" "US                     251,000   46.5%   █████████" \
      "CA                     9,000     1.7%" "Other                  24,400    4.5%    █"
    if [ "$backend" = ftxui ]; then
      start "$backend" "$xdg" "$base"
      step "$t: started again, for the menu's Stats" "$bar" " Charles Babbage"
      keys F10; keys Right
      for _ in $(seq $((6 + ${maximize:-0}))); do keys Down; done
      keys Enter
      step "$t: the menu's Stats" "Site traffic to " "Today's peak  35.3 a second, at "
    fi
    # The traffic part opened in place where the site fails a series once (a 500): said so, and
    # the part's 10 s tick loads the charts by itself after. Then the site's country policy
    # refusing ada (403 CountryRefused, no AccessDenied): said so, and she stays signed in.
    # (From Log, one key each way: keys pressed while a part loads can load the next twice.)
    start "$backend" "$xdg" "$base" -- --start admin:log
    step "$t: --start admin:log, for the traffic" "(*) Log" "Nothing asked yet"
    traffic_stub '{"fail_series": 1}'
    for _ in $(seq 8); do keys Tab; done # the parts, past the bar
    keys Right # Traffic
    step "$t: the traffic, a series failing: said so" \
      "Couldn't load the requests and connections (HTTP 500)." "(*) Traffic"
    STEP_SECONDS=20 step "$t: ... and the charts loaded by the next tick" \
      "Requests, the last hour to " "(*) Traffic"
    public_stats_refuse NO
    keys Left # Log
    step "$t: Log again" "( ) Users  ( ) Groups  ( ) Invites  ( ) Site  (*) Log" \
      "Nothing asked yet"
    keys Right # the traffic again
    step "$t: the country policy refusing her: said so, still signed in" \
      "The site's country policy refuses requests from NO." "$bar" "(*) Traffic"
    public_stats_refuse ""
    # An administrator whose rights go while the view is open: the instance refuses (401
    # AccessDenied), and the client says so and stays signed in. First on the traffic, whose
    # pushes txwtf takes away (unsubscribed, reason permission) once the permission is gone; then
    # the accounts. bob (his session live in the stub) puts them back.
    sysadmin() { # sysadmin AS USER_ID IS_ADMIN, through the stub's API
      curl -s -o /dev/null -X PUT -H "Authorization: Bearer $(token "$1")" \
        -H 'Content-Type: application/json' -d "{\"user_id\": $2, \"is_admin\": $3}" \
        "$base/group/user/sysadmin"
    }
    start "$backend" "$xdg" "$base" -- --start admin:traffic
    STEP_SECONDS=15 step "$t: --start admin:traffic, pushed" "every node's; pushed every 10 s."
    sysadmin ada 5 true && sysadmin ada 1 false
    traffic_stub '{"push": true}'
    STEP_SECONDS=15 step "$t: rights gone: the pushes taken away, said so, still signed in" \
      "This account may not see the traffic here." "$bar" "(*) Traffic"
    if tail -n 400 "$out/stub.log" | grep -F '"reason": "permission"' | grep -qF '"user": "ada"'; then
      pass "$t: ... traffic.live unsubscribed for want of the permission"
    else
      fail "$t: ... no unsubscribe for the permission in the stub's log" "$out/stub.log"
    fi
    for _ in $(seq 8); do keys Tab; done # the parts, past the bar
    for _ in $(seq 5); do keys Left; done # past Log, Site, Invites and Groups: Users
    step "$t: ... and the accounts" "This account may not see the accounts here." "$bar" \
      "Admin: (*) Users"
    # ... and the site's settings: public to read, refused to save, in the site's words.
    keys Right; keys Right; keys Right # Groups, Invites: Site
    step "$t: ... the site's settings, to read" "Title: [TX.WTF]" "(*) Site"
    keys Tab; keys End; type_text "!" # Title
    for _ in $(seq 16); do keys Tab; done
    keys Enter # Save
    # (under Save; the status line above may have scrolled away)
    step "$t: ... Save refused, in the site's words" \
      "The title: Access Denied!! (AccessDenied)" "Title: [TX.WTF!]"
    sysadmin bob@peer.example 1 true && sysadmin ada 5 false

    # Everyone: the public feed, with someone ada doesn't follow.
    start "$backend" "$xdg" "$base"
    step "$t: the feed again" "Show: (*) Following" " Charles Babbage"
    for _ in $(seq 8); do keys Tab; done
    keys Right
    # (waits for the post: the choice shows before the public feed has loaded)
    step "$t: Show: Everyone" "Hello from someone you don't follow." "(*) Everyone"

    # Direct messages: DMs (the bar's last stop), grace's conversation (past Refresh, its Open),
    # whose box has the focus; a message, sent and shown below the others.
    start "$backend" "$xdg" "$base"
    step "$t: the feed, for DMs" "$bar" " Charles Babbage"
    for _ in $(seq 7); do keys Tab; done
    keys Enter # DMs
    step "$t: DMs: the conversations" "3 conversations" "@grace@$hostport  Grace Hopper"
    for _ in $(seq 9); do keys Tab; done
    keys Enter # Open: past the bar and Refresh
    step "$t: Open: grace's conversation, its box focused" "Lunch on Thursday?" "Message: ["
    type_text "Thursday works, from $backend."
    keys Enter
    step "$t: sent: the message, below the others" "Sent." "  Thursday works, from $backend."

    # Mail (ui/mail.ari), which a terminal's bar has no room for: --start mail. Past the bar, the
    # mailbox combo, Write, Refresh and the folders to the newest message's Open (grace's), then
    # Reply, the first of its buttons: the form, the text focused under the quote. A line typed
    # there, then past Attach to Send: back at the message, and the stub has it, as a reply.
    start "$backend" "$xdg" "$base" -- --start mail
    step "$t: Mail: the inbox" "Inbox: 12 messages" \
      "Grace Hopper       Engine drawings and the test run"
    for _ in $(seq 12); do keys Tab; done
    keys Enter # the first message's Open
    step "$t: Mail: Open: grace's message" "From: Grace Hopper <grace@navy.example>" \
      "[ Reply ][ Reply all ][ Forward ]" "3 attachments:"
    for _ in $(seq 8); do keys Tab; done
    keys Enter # Reply
    step "$t: Mail: Reply: the form, to her" "Replying to Grace Hopper." \
      "To: [Grace Hopper <grace@navy.example>" "Subject: [Re: Engine drawings and the test run"
    type_text "The cards check out, from $backend."
    keys Tab
    [ -n "$attach" ] && keys Tab
    keys Enter # Send
    step "$t: Mail: Send: back at the message, sent" "Sent to Grace Hopper." \
      "From: Grace Hopper <grace@navy.example>"
    if grep -F '"mail_send"' "$out/stub.log" | grep -F '"to": ["grace@navy.example"]' |
      grep -F '"subject": "Re: Engine drawings and the test run"' |
      grep -F '"in_reply_to": "<engine-112@navy.example>"' | grep -F "> Ada," |
      grep -qF "The cards check out, from $backend."; then
      pass "$t: Mail: ... the stub got it: to grace, a reply to hers, quoting it, with the line"
    else
      fail "$t: Mail: ... the stub has no such reply" "$out/stub.log"
    fi
    # Back to the inbox, Write (past the bar and the combo): To has the focus. An address in To
    # and one in Cc, a Subject, the text; past Attach and Send to Save draft (the drafts route Mail
    # proposes); then back to Send, which sends it and drops the draft.
    keys Enter # Back, which a new view focuses
    step "$t: Mail: Back: the inbox" "Inbox: 12 messages"
    for _ in $(seq 9); do keys Tab; done
    keys Enter # Write
    step "$t: Mail: Write: the form, To focused" "Message: [Write your email (Send sends it)"
    type_text "mary@somerville.example"
    keys Tab; type_text "charles@engine.example"
    keys Tab; type_text "Lunch, $backend"
    keys Tab; type_text "One o'clock, from $backend."
    # Where the host picks files, the picture attached (the Open file window, as a post's), the
    # focus back in the text: past its Remove, Attach and Send to Save draft.
    mail_files='"files": []'
    if [ -n "$attach" ]; then
      keys Tab; keys Enter # Attach
      step "$t: Mail: Attach: the Open file window" "Attach to the email" "Name: ["
      type_text "$attach_file"
      keys Enter
      step "$t: Mail: attached: the picture, listed, the text kept" "1 file to attach." \
        "[ Remove ]kitten.png · $attach_size B" "One o'clock, from $backend."
      for _ in $(seq 4); do keys Tab; done
      mail_files='"files": ["kitten.png"]'
    else
      keys Tab; keys Tab
    fi
    keys Enter # Save draft
    step "$t: Mail: Save draft" "Draft saved, in Drafts."
    if grep -F '"mail_draft"' "$out/stub.log" | grep -F '"to": ["mary@somerville.example"]' |
      grep -F "$mail_files" | grep -qF "\"subject\": \"Lunch, $backend\""; then
      pass "$t: Mail: ... the stub has the draft, with its file"
    else
      fail "$t: Mail: ... the stub has no such draft" "$out/stub.log"
    fi
    keys BTab; keys Enter # Send
    step "$t: Mail: Send: back at the inbox, sent" \
      "Sent to mary@somerville.example and the others." "Inbox: 12 messages"
    if grep -F '"mail_send"' "$out/stub.log" |
      grep -F '"to": ["mary@somerville.example"], "cc": ["charles@engine.example"]' |
      grep -F "$mail_files" | grep -qF "One o'clock, from $backend."; then
      pass "$t: Mail: ... the stub got it, to and cc each as written, with its file"
    else
      fail "$t: Mail: ... the stub got no such email" "$out/stub.log"
    fi
    if grep -F '"mail_delete"' "$out/stub.log" | grep -qF '"folder": "Drafts"'; then
      pass "$t: Mail: ... and its draft is gone"
    else
      fail "$t: Mail: ... its draft is still there" "$out/stub.log"
    fi

    # The second site, as txwtf 0.4.0 answers: grace's message has a picture with no URL. Save to
    # files (past the bar and the three buttons, the picture's) copies it into her files, and the
    # message shows it, with View.
    xdg04=$work/xdg-mail04-$backend
    seed_store "$xdg04/nicotina/credentials" grace "$base2"
    start "$backend" "$xdg04" "$base2" -- --start mail:inbox:7
    step "$t: Mail on txwtf 0.4.0: a message, its attachments' rows" "The punched cards" \
      "To see one here, Save to files: it shows from your files."
    for _ in $(seq 11); do keys Tab; done
    keys Enter # Save to files
    # (the window keeps the focused button in view, which may scroll the status line out of it)
    step "$t: Mail on txwtf 0.4.0: Save to files: View, and the picture" "[ View ]"
    check_line "$t: Mail on txwtf 0.4.0: ... on the picture's row" \
      "$out/tmux-$(slug "$t: Mail on txwtf 0.4.0: Save to files: View, and the picture").txt" \
      "[image] cards.png · 456 B" "$mail_btns"
    if grep -qF '"mail_save_to_files": {"account": 41, "folder": "INBOX", "uid": 7, "index": 0' \
      "$out/stub2.log"; then
      pass "$t: Mail on txwtf 0.4.0: ... through POST .../attachments/0/save-to-files"
    else
      fail "$t: Mail on txwtf 0.4.0: ... the stub saved nothing" "$out/stub2.log"
    fi

    start "$backend" "$xdg" "$base"
    step "$t: started again, still signed in" "$bar" " Charles Babbage"
    keys Tab; keys Enter # Home, on the feed: it again
    step "$t: Home loads the feed again" "Updated. Signed in to $hostport." \
      " Charles Babbage"
    for _ in $(seq 5); do keys Tab; done
    keys Enter # Profile
    step "$t: Profile, to sign out" "@ada@$hostport  Ada Lovelace" "[ Sign out ]"
    for _ in $(seq 9); do keys Tab; done
    keys Enter # past the bar and Refresh to Sign out
    step "$t: signed out" "Signed out." "$signin" "Site: < $base >" "Username: [ada"
    if [ "$(sessions_in "$store")" = 0 ]; then pass "$t: sign-out drops the session"; else
      fail "$t: the session is still in the store after signing out"
    fi

    form_focus; keys Tab; type_text "not the password"; keys Tab; keys Enter
    step "$t: a wrong password" "Wrong username or password." "$signin" "Site: < $base >"

    start "$backend" "$xdg" "$base" -- --user grace
    step "$t: --user fills in the form" "Username: [grace"
    form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
    step "$t: the emailed code is asked for" "Two-step verification" "Signing in as grace" \
      "We emailed you a code. It expires in 5 minutes."
    form_focus; type_text 000000; keys Tab; keys Enter
    step "$t: a wrong code" "That code didn't work. Try again, or go Back." "Code: []"
    keys BTab; type_text 123456; keys Tab; keys Enter
    step "$t: the right code signs in: her feed, empty" "$bar" \
      "Your feed is empty. Follow people, or pick Everyone."
    for _ in $(seq 5); do keys Tab; done
    keys Enter # Profile
    step "$t: grace's profile" "@grace@$hostport  Grace Hopper" "Nanoseconds, in wire. #engines"
    for _ in $(seq 10); do keys Tab; done
    keys Right; keys Right # the tabs: Balances
    step "$t: grace's balance" "(*) Balances" "SCRIP    25" "Value    \$25.00"
    keys BTab; keys Enter # back from the tabs to Sign out
    step "$t: grace signs out" "Signed out."

    # mary's profile takes the stub 3 s: the spinner turns beside "Signing in..." meanwhile,
    # by the host's clock, while the client waits on the request.
    if [ -n "$have_spinner" ]; then
      start "$backend" "$xdg" "$base" -- --user mary
      step "$t: the form for mary" "Username: [mary"
      form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
      if wait_for "$t: the spinner" "Signing in..." 5; then
        if seen=$(spinner_turns "$t: the spinner, later" "Signing in..."); then
          pass "$t: a spinner turns beside 'Signing in...' while the request is out ($seen)"
        else
          fail "$t: no turning spinner beside 'Signing in...' ($seen)" \
            "$out/tmux-$(slug "$t: the spinner, later").txt"
        fi
      else
        fail "$t: no 'Signing in...' while mary's profile loads" \
          "$out/tmux-$(slug "$t: the spinner").txt"
      fi
      step "$t: and then mary's feed" "$bar" "Your feed is empty."
      check_not "$t: no spinner once the requests are back" \
        "$out/tmux-$(slug "$t: and then mary's feed").txt" "Signing in..."
      for _ in $(seq 5); do keys Tab; done
      keys Enter # Profile (it takes the stub 3 s)
      step "$t: mary's profile" "@mary@$hostport" "[ Sign out ]"
      for _ in $(seq 9); do keys Tab; done
      keys Enter # past the bar and Refresh to Sign out
      step "$t: mary signs out" "Signed out."
    fi

    # The whole profile in an 80x24 terminal: the frame's bottom edge and the status row are on
    # the screen (the tvision desktop has a status line below it too).
    PANE=80x24 start "$backend" "$xdg" "$base" -- --user ada
    step "$t: the form for ada at 80x24" "Username: [ada"
    form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
    step "$t: the feed fits an 80x24 terminal" "Signed in to $hostport." "$bar" " Charles Babbage"
    fits_80x24 "$t: ... its frame whole, within 80 columns" \
      "$out/tmux-$(slug "$t: the feed fits an 80x24 terminal").txt"
    for _ in $(seq 5); do keys Tab; done
    keys Enter # Profile
    step "$t: the profile fits an 80x24 terminal" "@ada@$hostport  Ada Lovelace" "Show: (*) Posts" \
      "[ Newer ][ Older ]  Page 1"
    fits_80x24 "$t: ... its frame whole, within 80 columns" \
      "$out/tmux-$(slug "$t: the profile fits an 80x24 terminal").txt"
    for _ in $(seq 9); do keys Tab; done
    keys Enter # past the bar and Refresh to Sign out
    step "$t: ada signs out at 80x24" "Signed out."

    # The site's traffic before signing in: the sign-in form's Site traffic (past the password,
    # Sign in, Advanced options and Create an account), in the form's place; Back, the form again
    # with its Username focused.
    start "$backend" "$work/xdg-outstats-$backend" "$base"
    step "$t: the sign-in form, for its Site traffic" "How busy is it? [ Site traffic ]"
    form_focus
    for _ in $(seq 5); do keys Tab; done
    keys Enter # Site traffic
    step "$t: Site traffic, signed out" "Site traffic to " "[ Back ]" \
      "Last minute   12.37 requests a second" \
      "80,000 requests in the last day, by country (10 or more clients):"
    check_not "$t: ... in the form's place" \
      "$out/tmux-$(slug "$t: Site traffic, signed out").txt" "Username: ["
    keys Enter # Back
    step "$t: Back: the sign-in form" "Username: [" "How busy is it? [ Site traffic ]"
    type_text ada
    step "$t: ... its Username focused" "Username: [ada"
    # A new account, where sign-up is invite-only: the sign-in form's Create an account (past
    # the password, Sign in and Advanced options), the form filled in with an invite code, then
    # signed in to it at Settings, where a code was "emailed" at sign-up, as txwtf does. Send code
    # (past the bar, Refresh, Sign out, the tabs and Hide below) for another, typed in, Verify.
    newbie=joan-$backend
    [ "$(invite_mode true)" = 200 ] || fail "$t: the stub wouldn't make sign-up invite-only"
    signup_xdg=$work/xdg-signup-$backend
    start "$backend" "$signup_xdg" "$base"
    step "$t: the sign-in form, for a new account" "No account here? [ Create an account ]"
    form_focus
    for _ in $(seq 4); do keys Tab; done
    keys Enter # Create an account
    # (tvision cuts a window's title short: the site is checked on the form's first line)
    step "$t: Create an account: the form" "At TX.WTF ($hostport)" \
      "This site is invite-only: an invite code is required."
    type_text "$newbie"; keys Tab; type_text "Joan Clarke"; keys Tab
    type_text "$newbie@example.org"; keys Tab
    type_text "correct horse"; keys Tab; type_text "correct horse"; keys Tab
    type_text "ENGINE-7Q2X"; keys Tab; keys Enter # Create account
    STEP_SECONDS=20 step "$t: the new account, signed in, at Settings" \
      "Welcome! Type in the code from your email, then Verify." \
      "Email: $newbie@example.org  · not verified yet" "@$newbie@$hostport  Joan Clarke" \
      "Sent to $newbie@example.org at sign-up. Send code sends another."
    if grep -F '"register"' "$out/stub.log" | grep -F "\"username\": \"$newbie\"" |
      grep -qF '"invite_code": "ENGINE-7Q2X"'; then
      pass "$t: ... made with its invite code (POST /user/register)"
    else
      fail "$t: ... the stub made no such account" "$out/stub.log"
    fi
    invite_mode false >/dev/null
    for _ in $(seq 12); do keys Tab; done
    keys Enter # Send code
    step "$t: Send code" "Code sent. It's in your email." "A code went to $newbie@example.org"
    keys Tab; type_text 246810; keys Tab; keys Enter # the code, Verify
    step "$t: Verify: the address is verified" "Your email address is verified." \
      "Email: $newbie@example.org  · verified"
    if grep -qF "{\"email_verified\": \"$newbie\"}" "$out/stub.log"; then
      pass "$t: ... through POST /email/verify"
    else
      fail "$t: ... the stub verified no address for $newbie" "$out/stub.log"
    fi

    start "$backend" "$xdg" "$base" -- --user linus
    step "$t: the form for linus" "Username: [linus"
    form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
    step "$t: a password that must change first" "Change your password at 127.0.0.1" \
      "$signin" "Site: < $base >"
    if [ "$(sessions_in "$store")" = 0 ]; then pass "$t: and no session is kept"; else
      fail "$t: a session was kept for an account that must change its password"
    fi
    stop
  done

  # Two sites at once (FTXUI): signed in here, the Sites menu's Sign in to another site opens
  # a second sign-in form, at the next site (the second stub, --sites); signed in there too, each
  # has its menu. The second's own Sign out closes its window and its menu; opened again, it
  # signs in again; Sign out of every site leaves this site's form. The Site combo moves a form
  # to another site.
  t="nicotina --terminal: two sites"
  xdg=$work/xdg-two
  store=$xdg/nicotina/credentials
  start ftxui "$xdg" "$base" --net-allow "$base2" -- --sites "$base2" --user ada
  step "$t: the sign-in form, at --instance's site" "Site: < $base >" "Username: [ada"
  form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
  step "$t: signed in to the first" "Signed in to $hostport." "$bar"
  keys F10; keys Enter # the Sites menu's first item
  step "$t: Sign in to another site: a form at the next site" "Site: < $base2 >"
  form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
  step "$t: signed in to the second as well: a menu each" "Signed in to $hostport2." \
    "$two_menus"
  if [ "$(sessions_in "$store")" = 2 ]; then pass "$t: the host keeps a session each"; else
    fail "$t: the store keeps $(sessions_in "$store") sessions, not 2"
  fi
  # The second's menu: up from its first item past those the host adds at its end (Quit, then
  # Restart, which would keep the session; from libcvc 4.0.12 Permissions... before them too, and
  # from 4.0.14 Bring to front before those, SH19a) to its own last, Sign out.
  keys F10; keys Right; keys Right; keys Up; keys Up; keys Up
  case "$("$ARI" info 2>/dev/null | head -1)" in
    *"libcvc 4.0."[0-9]")"*|*"libcvc 4.0.1"[01]")"*|*"libcvc 3."*) ;;
    *"libcvc 4.0.1"[23]")"*) keys Up ;;
    *) keys Up; keys Up ;;
  esac
  keys Enter
  step "$t: the second's Sign out: its window and menu go" "Signed in to $hostport." "$bar"
  check_not "$t: ... the first stays signed in, alone" \
    "$out/tmux-$(slug "$t: the second's Sign out: its window and menu go").txt" "$two_menus" \
    "Sign in to"
  if [ "$(sessions_in "$store")" = 1 ]; then pass "$t: ... and its session is dropped"; else
    fail "$t: the store keeps $(sessions_in "$store") sessions, not 1"
  fi
  keys F10; keys Enter
  step "$t: Sign in to another site again" "Site: < $base2 >"
  form_focus; keys Tab; type_text "correct horse"; keys Tab; keys Enter
  step "$t: ... signed in there again" "Signed in to $hostport2." "$two_menus"
  keys F10; keys Down; keys Enter # Sign out of every site
  step "$t: Sign out of every site: the first site's form" "Site: < $base >" "Signed out."
  check_not "$t: ... one form, one menu" \
    "$out/tmux-$(slug "$t: Sign out of every site: the first site's form").txt" "$two_menus"
  if [ "$(sessions_in "$store")" = 0 ]; then pass "$t: ... and no session is kept"; else
    fail "$t: the store keeps $(sessions_in "$store") sessions after signing out of every site"
  fi
  keys BTab; keys Enter; keys Down; keys Enter # Username back to the Site combo: the next site
  step "$t: the Site combo moves the form to the second site" "Site: < $base2 >"
  stop
fi

# --- the tokens -------------------------------------------------------------------------------

no_secrets_in_output "$work/tokens"
check "the stub refused the expired token and took the valid ones" "$out/stub.log" \
  '"authorization": "rejected"' '"authorization": "valid"'
finish
