#!/usr/bin/env bash
# ci/check-packages.sh: the nicotina-components and nicotina packages, built into PREFIX beside the
# packaged ari (cvcpkg build ... --local --platform any --prefix PREFIX), used as an installed host
# uses them:
#
#   ci/check-packages.sh PREFIX
#
#  1. the files: the components and their libraries under share/nicotina, each component again
#     under share/libcvc/ariadne/components/nicotina, and the app with its launcher;
#  2. tests/host_cvc.ari, a host that names the components only by cvc://components/nicotina/...,
#     run by PREFIX's ari with no --component-path: it resolves them and loads with no warning
#     but the optional requirements a component lists that this host lacks (request.open, which
#     only a shell grants: docs/COMPONENTS.md 2.1), given --e2ee-store as the views' DMs need; with
#     a kept session against the stub it
#     shows the session in, the sign-in's who, and the feed;
#  3. the installed app: bin/nicotina --dry-run runs PREFIX's host on PREFIX's main.ari and
#     fleet.policy; ari check of it is clean; a kept session opens the TX.WTF window.
set -uo pipefail

[[ $# -eq 1 ]] || { echo "usage: $0 PREFIX" >&2; exit 2; }
prefix=$(cd "$1" && pwd)
repo=$(cd "$(dirname "$0")/.." && pwd)
ARI=$prefix/bin/ari
export NICOTINA_TEST_OUT=${NICOTINA_TEST_OUT:-$(mktemp -d)}
# shellcheck source=tests/lib.sh
. "$repo/tests/lib.sh"

# 1. the files
missing=
for f in share/nicotina/site.ari share/nicotina/main.ari share/nicotina/nicotina.ari \
         share/nicotina/fleet.policy bin/nicotina bin/nicotina.cmd \
         share/nicotina/ui/views.ari share/nicotina/ui/signin.ari; do
  [ -e "$prefix/$f" ] || missing="$missing $f"
done
for c in "$repo"/share/nicotina/components/*.ari; do
  n=$(basename "$c")
  [ -e "$prefix/share/nicotina/components/$n" ] || missing="$missing share/nicotina/components/$n"
  [ -e "$prefix/share/libcvc/ariadne/components/nicotina/$n" ] || \
    missing="$missing share/libcvc/ariadne/components/nicotina/$n"
done
if [ -z "$missing" ]; then pass "packages: every file installed"
else fail "packages: missing$missing"; fi

# the stub, a kept session for ada
python3 -I -B "$repo/tests/stub_txwtf.py" --port 0 --port-file "$work/port" --log "$out/stub.log" \
  --signed-in ada 2>"$out/stub.stderr" &
stub_pid=$!
stop_stub() { kill "$stub_pid" 2>/dev/null; }
on_exit stop_stub
for _ in $(seq 100); do [ -s "$work/port" ] && break; sleep 0.05; done
base="http://127.0.0.1:$(cat "$work/port")"
store=$work/credentials
mkdir -p "$(dirname "$store")" && chmod 700 "$(dirname "$store")"
name="txwtf.${base#http://}"
(umask 077 && printf '%s %s %s\n' "${name//:/-}" "$base" \
  "$(python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import stub_txwtf as s; print(s.TOKENS["ada"])' "$repo/tests")" >"$store")
mkdir -p "$work/keys" && chmod 700 "$work/keys"

# 2. by cvc://, as an installed host
"$ARI" check --net-allow "$base" --e2ee-store "$work/keys/e2ee" "$repo/tests/host_cvc.ari" \
  --instance "$base" >"$out/check-cvc.txt" 2>&1
echo "exit $?" >>"$out/check-cvc.txt"
check "packages: cvc://components/nicotina/... resolve in the prefix, with no --component-path" \
  "$out/check-cvc.txt" "exit 0"
grep -v "optional requirement " "$out/check-cvc.txt" >"$out/check-cvc-warnings.txt"
check_not "packages: ... and load with no warning but optional ones" "$out/check-cvc-warnings.txt" \
  "warning" "not found"
"$ARI" snapshot --width 100 --height 24 --net-allow "$base" --credential-store "$store" \
  "$repo/tests/host_cvc.ari" --instance "$base" >"$out/snap-cvc.txt" 2>&1
check "packages: ... a kept session: the session in, the sign-in's who, the feed" "$out/snap-cvc.txt" \
  "Installed: the components by cvc://." "session: in" "Signed in to ${base#http://} as ada" \
  "Show: (*) Following"

# 3. the installed app
NICOTINA_ARI= NICOTINA_ARIGL= DISPLAY=:1 sh "$prefix/bin/nicotina" --dry-run --instance "$base" \
  >"$out/dry-run.txt" 2>&1
check "packages: bin/nicotina runs the prefix's host on the prefix's documents" "$out/dry-run.txt" \
  "$prefix/bin/arigl" "$prefix/share/nicotina/fleet.policy" "$prefix/share/nicotina/main.ari"
"$ARI" check --net --e2ee-store "$work/keys/e2ee2" "$prefix/share/nicotina/main.ari" \
  >"$out/check-main.txt" 2>&1
echo "exit $?" >>"$out/check-main.txt"
grep -v "optional requirement" "$out/check-main.txt" >"$out/check-main-warnings.txt"
check "packages: the installed main.ari loads" "$out/check-main.txt" "exit 0"
check_not "packages: ... with no warning but optional ones" "$out/check-main-warnings.txt" "warning"
"$ARI" snapshot --width 100 --height 10 --net-allow "$base" --credential-store "$store" \
  "$prefix/share/nicotina/main.ari" --instance "$base" >"$out/snap-main.txt" 2>&1
check "packages: ... a kept session opens the TX.WTF window" "$out/snap-main.txt" \
  "[ Back ][ Home ]" "Signed in to ${base#http://}."

finish
