#!/bin/bash
# Preview the greeter in a nested Hyprland (never the live session). Same
# mechanics as ../scripts/test-harness.sh; the greeter runs in demo mode
# because no greetd socket is present. Password "pass" succeeds.
#
#   greeter/harness.sh [script-file] [out-dir]
#     shot NAME · key ARGS (wtype) · click X Y · hyp ARGS (nested hyprctl)
set -u
BODY=${1:-}
OUT=${2:-$(mktemp -d /tmp/greeter-test.XXXX)}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"
for tool in Hyprland qs grim wtype wlrctl; do command -v "$tool" >/dev/null || { echo "missing $tool" >&2; exit 1; }; done

Hyprland --config "$HERE/hyprland-test.lua" >"$OUT/hyprland.log" 2>&1 &
HYPR_PID=$!

# Ours, by its own word: each instance's hyprland.lock holds the PID that
# made it and the wayland socket it serves. Anything weaker ("the instance
# or socket that appeared after launch") picks up another session's nested
# compositor when two start together, and grim, wtype and wlrctl then
# drive that session instead.
HIS="" NWL=""
for _ in $(seq 1 50); do
    sleep 0.2
    for lock in "$XDG_RUNTIME_DIR"/hypr/*/hyprland.lock; do
        [ "$(sed -n 1p "$lock" 2>/dev/null)" = "$HYPR_PID" ] || continue
        HIS=$(basename "$(dirname "$lock")")
        NWL=$(sed -n 2p "$lock")
        [ -n "$NWL" ] && [ -S "$XDG_RUNTIME_DIR/$NWL" ] && break 2
    done
done
[ -n "$HIS" ] && [ -n "$NWL" ] || { echo "nested Hyprland never registered (no lock with pid $HYPR_PID)" >&2; kill $HYPR_PID; exit 1; }

hyp() { HYPRLAND_INSTANCE_SIGNATURE=$HIS hyprctl "$@"; }

echo "nested: HIS=$HIS WAYLAND_DISPLAY=$NWL out=$OUT"

# GREETER_WRAP=/path/to/fakegreet runs the greeter against greetd's fake
# socket (user "user", password "password", then answer "9" to "7 + 2:").
env WAYLAND_DISPLAY="$NWL" HYPRLAND_INSTANCE_SIGNATURE="$HIS" \
    LASTSHELL_GREETER_STATE="$OUT/state.json" \
    ${GREETER_WRAP:-} qs -p "$HERE/../greeter.qml" >"$OUT/qs.log" 2>&1 &
QS_PID=$!
cleanup() { kill $QS_PID 2>/dev/null; hyp dispatch 'hl.dsp.exit()' >/dev/null 2>&1 || hyp dispatch exit >/dev/null 2>&1; sleep 0.5; kill $HYPR_PID 2>/dev/null; }
trap cleanup EXIT INT TERM
sleep 2.5
hyp dismissnotify >/dev/null 2>&1

shot()  { WAYLAND_DISPLAY=$NWL grim "$OUT/$1.png" && echo "shot: $OUT/$1.png"; }
key()   { WAYLAND_DISPLAY=$NWL wtype "$@"; }
hover() { WAYLAND_DISPLAY=$NWL wlrctl pointer move -20000 -20000 2>/dev/null; WAYLAND_DISPLAY=$NWL wlrctl pointer move "$1" "$2" 2>/dev/null; }
click() { hover "$1" "$2"; WAYLAND_DISPLAY=$NWL wlrctl pointer click left; }

if [ -n "$BODY" ]; then source "$BODY"; else echo "interactive; Ctrl-C tears down"; wait $QS_PID; fi
