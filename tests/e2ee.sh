#!/usr/bin/env bash
# tests/e2ee.sh: an end-to-end encrypted conversation between nicotina, on a host that keeps the
# keys (libcvc 3.7.14's --e2ee-store, the e2ee-* verbs), and TX.WTF's own web client crypto
# (txwtf-spa's js/e2ee.js, in tests/e2ee_peer.js), through the stub instance.
#
#   ARI=/path/to/ari TXWTF_SPA=<prefix> tests/e2ee.sh
#
# The web client's scripts come from txwtf-spa (cy-pca/txwtf-spa), the TX.WTF web app:
# TXWTF_SPA names a prefix it is installed in (cvcpkg install cy-pca/txwtf-spa --prefix ...) or
# a cy-pca/txwtf-spa checkout; TXWTF_JS still names the js/ directory itself.
#
# ada is nicotina; mary is e2ee.js, in conversation 902 (encrypted, empty at the start):
#  1. ada opens it: the host makes her keys and publishes them, and it is empty, with a box.
#  2. mary (e2ee.js) writes first: X3DH from ada's bundle, a Double Ratchet message.
#  3. ada opens it again: the host opens mary's message.
#  4. ada answers in a tmux pane, as a person types (bin/nicotina --terminal): the host seals it.
#  5. mary (e2ee.js) opens ada's answer.
#  6. A second site (another stub), the same key store (docs/COMPONENTS.md 4.1): ada opens its
#     conversation 902 and the store holds a handle for each site; mary writes there with e2ee.js;
#     one nicotina signed in to both sites opens both sites' messages; ada answers on the second
#     site in a tmux pane, and mary there opens it; the second server holds ciphertext only.
# And what may never happen: the stub (the server) holding either text, an output or the screen
# showing a private key or a token, the key store open to others.
#
# It needs a host with --e2ee-store, node 18+ with libsodium-wrappers-sumo 0.7.15 on NODE_PATH
# (the build TX.WTF's page loads), txwtf-spa's scripts (TXWTF_SPA or TXWTF_JS), and tmux; without
# one of them it says so and skips.
set -uo pipefail

# shellcheck source=tests/lib.sh
. "$(dirname "$0")/lib.sh"
stub_pid=
stop_stub() { [ -z "$stub_pid" ] || kill "$stub_pid" 2>/dev/null; }
on_exit stop_stub

why_not=
ari_help=$("$ARI" --help 2>&1 || true) # whole: grep -q on a pipe can SIGPIPE ari under pipefail
grep -q -- '--e2ee-store' <<<"$ari_help" || why_not="this ari has no --e2ee-store (libcvc 3.7.14)"
command -v node >/dev/null || why_not="no node"
if [ -z "${TXWTF_JS:-}" ] && [ -n "${TXWTF_SPA:-}" ]; then
  for d in "$TXWTF_SPA/share/txwtf-spa/web/js" "$TXWTF_SPA/web/js" "$TXWTF_SPA/js"; do
    [ -f "$d/e2ee.js" ] && { TXWTF_JS=$d; break; }
  done
fi
[ -n "${TXWTF_JS:-}" ] && [ -f "$TXWTF_JS/e2ee.js" ] \
  || why_not="no txwtf-spa scripts (TXWTF_SPA names no txwtf-spa prefix or checkout, TXWTF_JS no js/)"
node -e "require('libsodium-wrappers-sumo')" 2>/dev/null || why_not="node has no libsodium-wrappers-sumo"
command -v tmux >/dev/null || why_not="no tmux"
if [ -n "$why_not" ]; then
  skip "the encrypted round trip: $why_not"
  finish
  exit
fi

python3 -I -B -c "
import sys; sys.path.insert(0, sys.argv[1]); import stub_txwtf as s
for name, token in s.TOKENS.items(): print(name, token)" "$here" >"$work/token-names"
awk '{ print $2 }' "$work/token-names" >"$work/tokens"
token_file() { # token_file NAME: a file holding NAME's token, owner-only
  (umask 077 && awk -v n="$1" '$1 == n { print $2 }' "$work/token-names" >"$work/token-$1")
  printf '%s' "$work/token-$1"
}
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port" --log "$out/stub.log" \
  --signed-in ada --signed-in mary 2>"$out/stub.stderr" &
stub_pid=$!
for _ in $(seq 100); do [ -s "$work/port" ] && break; sleep 0.05; done
[ -s "$work/port" ] || { echo "tests: the stub did not start" >&2; exit 2; }
base="http://127.0.0.1:$(cat "$work/port")"
hostport=${base#http://}

# ada's config, as bin/nicotina keeps it: the session and, beside it, the host's key store.
xdg=$work/xdg
mkdir -p "$xdg/nicotina" && chmod 700 "$xdg/nicotina"
(umask 077 && printf 'txwtf %s %s\n' "$base" "$(cat "$(token_file ada)")" >"$xdg/nicotina/credentials")
keys=$xdg/nicotina/e2ee
dm_snap() { # dm_snap NAME: ada's conversation 902, a 80x40 frame
  "$ARI" snapshot --width 80 --height 40 --net-allow "$base" \
    --credential-store "$xdg/nicotina/credentials" --e2ee-store "$keys" "$main" \
    --instance "$base" --start dm:902 >"$out/e2ee-$1.txt" 2>&1
}
peer() { # peer ARGS...: mary, through e2ee.js
  node "$here/e2ee_peer.js" --base "$base" --token-file "$(token_file mary)" --js "$TXWTF_JS" \
    --state "$work/mary-e2ee.json" "$@"
}

# 1. ada first: her keys made and published, the conversation empty.
dm_snap empty
check "e2ee: ada opens the encrypted conversation: empty, with a box" "$out/e2ee-empty.txt" \
  "@mary@$hostport" "End-to-end encrypted: the server sees ciphertext only." "No messages yet." \
  "Message: ["
check "e2ee: ... the host published her keys" "$out/stub.log" '"path": "/e2ee/keys", "status": 200'
if [ "$(mode_of "$keys")" = 600 ] && [ "$(mode_of "$(dirname "$keys")")" = 700 ]; then
  pass "e2ee: the key store is owner-only (0600 in 0700)"
else
  fail "e2ee: the key store is $(mode_of "$keys")"
fi

# 2. mary writes, with TX.WTF's own client.
first="Hello Ada, sealed by TX.WTF's own e2ee.js. ✓"
peer send 902 1 "$first" >"$out/e2ee-peer-send.txt" 2>&1
check "e2ee: mary (e2ee.js) seals and sends the first message" "$out/e2ee-peer-send.txt" "sent "

# 3. ada opens it.
dm_snap opened
check "e2ee: the host opens e2ee.js's message" "$out/e2ee-opened.txt" "@mary@$hostport" \
  "  Hello Ada, sealed by TX.WTF's own e2ee.js. ✓" "Message: ["
check_not "e2ee: ... nothing it could not open" "$out/e2ee-opened.txt" "could not be decrypted" \
  "another device"

# 4. ada answers, typed in the client.
answer="Hi Mary, sealed by nicotina's host."
start ftxui "$xdg" "$base" -- --start dm:902
step "e2ee: nicotina in a terminal, the conversation" "Hello Ada, sealed by" "Message: ["
type_text "$answer"
keys Enter
step "e2ee: ada's answer, sealed and sent" "Sent." "  $answer"
stop

# 5. mary opens it.
peer recv 902 >"$out/e2ee-peer-recv.txt" 2>&1
check "e2ee: mary (e2ee.js) opens ada's answer" "$out/e2ee-peer-recv.txt" "ok $first" "ok $answer"

# 6. a second site, the same key store
stub2_pid=
stop_stub2() { [ -z "$stub2_pid" ] || kill "$stub2_pid" 2>/dev/null; }
on_exit stop_stub2
python3 -I -B "$here/stub_txwtf.py" --port 0 --port-file "$work/port2" --log "$out/stub2.log" \
  --signed-in ada --signed-in mary 2>"$out/stub2.stderr" &
stub2_pid=$!
for _ in $(seq 100); do [ -s "$work/port2" ] && break; sleep 0.05; done
[ -s "$work/port2" ] || { echo "tests: the second stub did not start" >&2; exit 2; }
base2="http://127.0.0.1:$(cat "$work/port2")"
hostport2=${base2#http://}
# the second site's session under its own name (site.ari's site-cred-name: txwtf.<host>, a : made
# -), as nicotina keeps each site's: both stubs issue the same tokens, so the names keep them apart
name2="txwtf.${hostport2//:/-}"
(umask 077 && printf '%s %s %s\n' "$name2" "$base2" "$(cat "$(token_file ada)")" \
  >>"$xdg/nicotina/credentials")
dm_snap2() { # dm_snap2 NAME: ada's conversation 902 on the second site
  "$ARI" snapshot --width 80 --height 40 --net-allow "$base2" \
    --credential-store "$xdg/nicotina/credentials" --e2ee-store "$keys" "$main" \
    --instance "$base2" --start dm:902 >"$out/e2ee-$1.txt" 2>&1
}
peer2() { # peer2 ARGS...: mary on the second site, through e2ee.js, with keys of her own there
  node "$here/e2ee_peer.js" --base "$base2" --token-file "$(token_file mary)" --js "$TXWTF_JS" \
    --state "$work/mary2-e2ee.json" "$@"
}
dm_snap2 two-empty
check "e2ee, a second site: ada opens its encrypted conversation: empty, with a box" \
  "$out/e2ee-two-empty.txt" "@mary@$hostport2" "No messages yet." "Message: ["
check "e2ee, a second site: ... the host published her keys there" "$out/stub2.log" \
  '"path": "/e2ee/keys", "status": 200'
handles=$(python3 -I -B -c 'import json, sys; print(" ".join(sorted(json.load(open(sys.argv[1]))["handles"])))' "$keys")
h1="txwtf.${hostport//:/-}.1" h2="txwtf.${hostport2//:/-}.1" # ada's handle at each (site-name)
if printf '%s\n' $handles | grep -qxF "$h1" && printf '%s\n' $handles | grep -qxF "$h2"; then
  pass "e2ee, a second site: one key store, a handle for each site ($handles)"
else
  fail "e2ee, a second site: the store's handles are [$handles], not $h1 and $h2"
fi
second="Hello Ada, from the second site."
peer2 send 902 1 "$second" >"$out/e2ee-two-peer-send.txt" 2>&1
check "e2ee, a second site: mary (e2ee.js) seals and sends there" "$out/e2ee-two-peer-send.txt" "sent "
# both sites at once, in one app with the one store: a DMs component a site, side by side
"$ARI" snapshot --width 160 --height 40 --net-allow "$base" --net-allow "$base2" \
  --credential-store "$xdg/nicotina/credentials" --e2ee-store "$keys" "$root/tests/host_two_dm.ari" \
  --one "$base" --two "$base2" >"$out/e2ee-two-both.txt" 2>&1
check "e2ee, both sites in one app: each site's message opened, from one store" \
  "$out/e2ee-two-both.txt" "Hello Ada, sealed by TX.WTF's own e2ee.js." "$second"
check_not "e2ee, both sites: ... nothing it could not open" "$out/e2ee-two-both.txt" \
  "could not be decrypted" "another device" "is in use by another process"
answer2="Hi Mary, on the second site too."
start ftxui "$xdg" "$base2" -- --start dm:902
step "e2ee, a second site: nicotina in a terminal, its conversation" "$second" "Message: ["
type_text "$answer2"
keys Enter
step "e2ee, a second site: ada's answer, sealed and sent" "Sent." "  $answer2"
stop
peer2 recv 902 >"$out/e2ee-two-peer-recv.txt" 2>&1
check "e2ee, a second site: mary (e2ee.js) opens ada's answer there" "$out/e2ee-two-peer-recv.txt" \
  "ok $second" "ok $answer2"
curl -s -H "Authorization: Bearer $(cat "$(token_file mary)")" \
  "$base2/e2ee/dm/conversations/902/messages" >"$out/e2ee-two-server-view.json"
check "e2ee, a second site: its server holds the conversation as ciphertext only" \
  "$out/e2ee-two-server-view.json" '"ciphertext"'
check_not "e2ee, a second site: ... never the text" "$out/e2ee-two-server-view.json" \
  "Hello Ada" "Hi Mary"

# The server never had either text, and no key or token was shown anywhere.
curl -s -H "Authorization: Bearer $(cat "$(token_file mary)")" \
  "$base/e2ee/dm/conversations/902/messages" >"$out/e2ee-server-view.json"
check "e2ee: the server holds the conversation" "$out/e2ee-server-view.json" '"ciphertext"'
check_not "e2ee: ... as ciphertext only" "$out/e2ee-server-view.json" "Hello Ada" "Hi Mary"
grep -o 'priv": *"[^"]*"\|"RK": *"[^"]*"' "$keys" | sed 's/.*"\([^"]*\)"$/\1/' |
  awk 'length >= 40' >"$work/secrets"
if [ -s "$work/secrets" ]; then pass "e2ee: the host's store holds ada's keys"; else
  fail "e2ee: no keys in the host's store"
fi
cat "$work/tokens" >>"$work/secrets"
no_secrets_in_output "$work/secrets"
finish
