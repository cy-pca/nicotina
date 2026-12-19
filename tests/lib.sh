# shellcheck shell=bash
# tests/lib.sh: what tests/run.sh and tests/live.sh share. Sourced, not run.
#
# After sourcing: $root, $main, $ARI, $ARIGL, $out (outputs, kept), $work (credential stores and
# secrets, removed on exit) and $sock (a tmux server of our own, never the user's). A script that
# starts more (a server) names a function to run at exit with on_exit.

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
root=$(dirname "$here")
# shellcheck disable=SC2034 # the scripts that source this use it
main=$root/share/nicotina/main.ari

ARI=${ARI:-$(command -v ari || true)}
ARIGL=${ARIGL:-$(command -v arigl || true)}
if [ -z "$ARI" ] || [ ! -x "$ARI" ]; then
  echo "tests: no ari (put it on PATH, or set ARI=/path/to/ari)" >&2
  exit 2
fi
case $ARI in /*) ;; *) ARI=$PWD/$ARI ;; esac
case $ARIGL in /* | '') ;; *) ARIGL=$PWD/$ARIGL ;; esac
export LC_ALL=C.UTF-8 LANG=C.UTF-8 # FTXUI and tvision draw box glyphs only in a UTF-8 locale

out=${NICOTINA_TEST_OUT:-$(mktemp -d "${TMPDIR:-/tmp}/nicotina-test.XXXXXX")}
mkdir -p "$out" && out=$(cd "$out" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/nicotina-work.XXXXXX")
sock="nicotina-test-$$"

on_exit_hooks=()
on_exit() { on_exit_hooks+=("$1"); } # on_exit FUNCTION
cleanup() {
  local h
  for h in "${on_exit_hooks[@]}"; do "$h"; done
  tmux -L "$sock" kill-server 2>/dev/null || true
  rm -f "${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)/$sock" # a killed server can leave its socket
  rm -rf "$work"
}
trap cleanup EXIT

passed=0 failed=0 skipped=0
pass() { passed=$((passed + 1)); printf 'ok    %s\n' "$1"; }
fail() { failed=$((failed + 1)); printf 'FAIL  %s\n' "$1"; [ -n "${2:-}" ] && sed 's/^/      | /' "$2"; }
skip() { skipped=$((skipped + 1)); printf 'skip  %s\n' "$1"; }

# check NAME FILE TEXT...: FILE contains every TEXT, as fixed strings.
check() {
  local name=$1 file=$2 missing='' t
  shift 2
  for t in "$@"; do
    grep -qF -- "$t" "$file" || missing="$missing [$t]"
  done
  if [ -z "$missing" ]; then pass "$name"; else
    fail "$name: missing$missing" "$file"
  fi
}
# check_not NAME FILE TEXT...: FILE contains none of them.
check_not() {
  local name=$1 file=$2 found='' t
  shift 2
  for t in "$@"; do
    grep -qF -- "$t" "$file" && found="$found [$t]"
  done
  if [ -z "$found" ]; then pass "$name"; else fail "$name: found$found" "$file"; fi
}

sessions_in() { # sessions_in STORE: how many credentials the host keeps there
  [ -f "$1" ] || { echo 0; return; }
  grep -cv '^#' "$1" || true
}
mode_of() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }
check_store() { # check_store NAME STORE: one session, owner-only (0600 in a 0700 directory)
  if [ "$(sessions_in "$2")" = 1 ] && [ "$(mode_of "$2")" = 600 ] &&
    [ "$(mode_of "$(dirname "$2")")" = 700 ]; then
    pass "$1"
  else
    fail "$1: the store is not one owner-only session ($(mode_of "$2"))"
  fi
}

# --- the client in tmux -----------------------------------------------------------------------

pane() { tmux -L "$sock" capture-pane -p -t app 2>/dev/null; }
slug() { printf '%s' "$1" | tr -cs 'A-Za-z0-9' '-'; }
keys() { tmux -L "$sock" send-keys -t app "$@"; sleep 0.3; }
# Typed text arrives all at once, and tvision takes a run of keys that come together for a paste:
# a Tab or Enter still waiting behind them is pasted too, as a tab or a new line, not a key
# (TEventQueue::getKeyOrPasteEvent). So typing waits until the client has taken the text: the
# screen has changed and then held still, at most 6 s. On a busy machine a fixed pause was too
# short, and the next Tab or Enter went into the field.
settle() { # settle BEFORE: until the pane differs from BEFORE and then holds still for 0.3 s
  local before=$1 prev=$1 cur changed=0 still=0 _
  for _ in $(seq 40); do
    sleep 0.15
    cur=$(pane)
    [ "$cur" != "$before" ] && changed=1
    if [ "$cur" = "$prev" ]; then still=$((still + 1)); else still=0; fi
    prev=$cur
    [ "$changed" = 1 ] && [ "$still" -ge 2 ] && return 0
  done
  return 0
}
type_text() {
  local before
  before=$(pane)
  tmux -L "$sock" send-keys -t app -l "$1"
  settle "$before"
}
# type_secret FILE: type FILE's contents through a tmux buffer, so they are in no command line.
type_secret() {
  local before
  before=$(pane)
  tmux -L "$sock" load-buffer -b secret "$1" &&
    tmux -L "$sock" paste-buffer -d -b secret -t app
  settle "$before"
}
# start BACKEND XDG INSTANCE [nicotina args...]: the client in a 100x30 pane (PANE=80x24 for
# another size), as a person runs it.
start() {
  local backend=$1 xdg=$2 instance=$3 cmd _
  local PANE=${PANE:-100x30}
  shift 3
  stop
  cmd=$(printf '%q ' env TERM=xterm-256color XDG_CONFIG_HOME="$xdg" NICOTINA_ARI="$ARI" \
    sh "$root/bin/nicotina" --terminal --backend "$backend" --instance "$instance" "$@")
  # Keep the pane after the client exits, so a crash shows on the screen.
  for _ in 1 2 3; do
    tmux -L "$sock" -f /dev/null new-session -d -s app -x "${PANE%x*}" -y "${PANE#*x}" \
      "$cmd; echo \"[nicotina exited \$?]\"; sleep 60" 2>/dev/null && return 0
    sleep 0.5
  done
  echo "tests: tmux would not start a session" >&2
}
stop() { # end the client and its tmux server, and wait until the server has gone
  local _
  tmux -L "$sock" kill-server 2>/dev/null || return 0
  for _ in $(seq 50); do
    tmux -L "$sock" has-session 2>/dev/null || return 0
    sleep 0.1
  done
}
# wait_for NAME TEXT [SECONDS]: until the pane shows TEXT; the screen goes to $out/tmux-NAME.txt.
wait_for() {
  local file text=$2 limit=${3:-10} _
  file=$out/tmux-$(slug "$1").txt
  for _ in $(seq $((limit * 10))); do
    pane >"$file"
    grep -qF -- "$text" "$file" && { sleep 0.3; pane >"$file"; return 0; }
    sleep 0.1
  done
  return 1
}
step() { # step NAME TEXT CHECK-TEXT...: wait for TEXT, then check the screen
  local name=$1 text=$2 file
  file=$out/tmux-$(slug "$1").txt
  shift 2
  if wait_for "$name" "$text" "${STEP_SECONDS:-10}"; then check "$name" "$file" "$text" "$@"; else
    fail "$name: no [$text] on the screen" "$file"
  fi
}

# masks_passwords: whether this ari draws an input_text with password: true masked
# (transfix/libcvc#906). An older ari ignores the key and shows the text.
masks_passwords() {
  printf '%s\n' 'init: (state-set "p" "probe-text")' 'windows:' '  - window: P' '    children:' \
    '      - input_text: P' '        bind: p' '        password: true' >"$work/password-probe.ari"
  grep -qF '••••' <<<"$("$ARI" snapshot --width 40 --height 6 "$work/password-probe.ari" 2>/dev/null)"
}

# lacks NAME: ari check says main.ari's optional requirement NAME is one this ari doesn't provide.
# Its output is read whole, once: grep -q on a pipe can SIGPIPE ari under pipefail, and the pipe's
# failure then reads as the host having NAME.
lacks() {
  [ -n "${ari_check+x}" ] || ari_check=$("$ARI" check --net "$main" 2>&1 || true)
  grep -qF -- "optional requirement $1" <<<"$ari_check"
}

# form_focus: give the form's first field the focus. A host with transfix/libcvc#906 does it
# (autofocus: true on Username and Code); an older one needs a Tab. #906 brought password
# masking too, so masks_passwords answers for both.
form_focus() {
  [ -n "${autofocus_probed:-}" ] || { autofocus_probed=1; masks_passwords && autofocus=1; }
  [ -n "${autofocus:-}" ] || keys Tab
}

# spinner_turns NAME LABEL: whether the spinner beside LABEL turns. The pane is read every 0.2 s,
# 1.8 s at most (into $out/tmux-NAME.txt), until two reads show different glyphs; it says the
# first glyph and the other. libcvc's spinner goes round in about a second, so two reads a fixed
# half second apart could land a whole turn apart on a busy machine and match (one time in a
# dozen); a spinner that has stopped still never shows two.
spinner_turns() {
  local file first="" g="" _
  file=$out/tmux-$(slug "$1").txt
  for _ in $(seq 10); do
    pane >"$file"
    g=$(spinner_glyph "$file" "$2")
    if [ -n "$g" ]; then
      if [ -z "$first" ]; then
        first=$g
      elif [ "$g" != "$first" ]; then
        printf '%s then %s' "$first" "$g"
        return 0
      fi
    fi
    sleep 0.2
  done
  printf '%s then %s' "${first:-none}" "${g:-none}"
  return 1
}
# spinner_glyph FILE LABEL: the spinner glyph drawn just before LABEL in FILE, if there is one
# (libcvc's spinner: braille dots, or | / - \ on a terminal without them).
spinner_glyph() {
  local line before g
  line=$(grep -F -- "$2" "$1" | head -n 1) || return 0
  before=${line%%"$2"*}
  [ "${#before}" -ge 2 ] || return 0
  g=${before: -2:1}
  case $g in ⠋ | ⠙ | ⠹ | ⠸ | ⠼ | ⠴ | ⠦ | ⠧ | ⠇ | ⠏ | '|' | / | - | \\) printf '%s' "$g" ;; esac
}

# --- the end ----------------------------------------------------------------------------------

# no_secrets_in_output SECRETS: no file in $out holds any line of SECRETS (tokens, passwords).
no_secrets_in_output() {
  if grep -rlF -f "$1" "$out" >"$work/leaks" 2>/dev/null; then
    fail "no secret in any output: found in $(tr '\n' ' ' <"$work/leaks")"
  else
    pass "no secret in any output ($(find "$out" -type f | wc -l | tr -d ' ') files)"
  fi
}
finish() {
  echo
  echo "$passed passed, $failed failed, $skipped skipped; outputs in $out"
  [ "$failed" = 0 ]
}
