#!/usr/bin/env bash
# jshot wayland screenshot tool (grim + slurp + swayimg)
# Usage: jshot [region|screen|window]
# Saves to ~/picjar/shotbin with a date/timestamp filename (matches niri's path).
# Also copies the shot to the clipboard (via wl-copy).
set -eu

# Single instance: spamming the bind must not stack freeze overlays and slurp
# dim layers. Re-exec under `flock -o` so no descendant can inherit the lock
# fd; wl-copy forks a daemon that would otherwise hold it after we exit.
lock="${XDG_RUNTIME_DIR:-/tmp}/jshot.lock"
if [ "${JSHOT_LOCKED:-0}" != 1 ] && command -v flock >/dev/null 2>&1; then
  JSHOT_LOCKED=1 exec flock -n -o "$lock" bash "$0" "$@"
fi

SHOT_DIR="$HOME/picjar/shotbin"
mkdir -p "$SHOT_DIR"
TS="$(date +'%Y-%m-%d_%H-%M-%S')"
OUT="$SHOT_DIR/shot_${TS}.png"

mode="${1:-region}"
freeze=""
viewer=""

stop_viewer() {
  if [ -n "$viewer" ]; then
    kill "$viewer" 2>/dev/null || true
    wait "$viewer" 2>/dev/null || true
    viewer=""
  fi
}

cleanup_freeze() {
  stop_viewer
  if [ -n "$freeze" ]; then
    rm -f "$freeze"
    freeze=""
  fi
}

# Drag a region on the live screen and capture it directly (legacy path).
live_region() {
  local geo
  # transparent outline (no blue border), dimmed backdrop; settle before grim
  # so slurp's overlay can't be captured into the shot.
  geo="$(slurp -b '#1e1e2e80' -c '#00000000')" || exit 0
  [ -n "$geo" ] || exit 0
  sleep 0.08
  grim -g "$geo" "$OUT"
}

# Freeze the cursor's monitor first, drag the selection on the frozen frame,
# then crop from that file. The frame is a still image served by swayimg in
# fullscreen, so a late selection always shows the moment the key was pressed.
freeze_region() {
  local mon geom mx my geo xy wh x y w h dims mw mh
  mon="$(mmsg get cursorpos 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null || true)"
  if [ -z "$mon" ] || ! command -v swayimg >/dev/null 2>&1; then
    live_region
    return
  fi
  geom="$(mmsg get all-monitors 2>/dev/null \
    | jq -r --arg n "$mon" '.monitors[] | select(.name == $n) | "\(.x) \(.y)"' 2>/dev/null \
    | head -n1 || true)"
  case "$geom" in
    *' '*)
      mx="${geom%% *}"
      my="${geom##* }"
      ;;
    *)
      live_region
      return
      ;;
  esac
  freeze="$(mktemp "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/jshot-freeze-XXXXXX.png")"
  trap cleanup_freeze EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  # -s 1 captures the monitor in logical pixels, matching slurp's coordinates.
  grim -o "$mon" -s 1 "$freeze"
  # swayimg 4.x: -f fullscreen, -c section.key=value overrides; -a gives the
  # window a stable app_id so mango rule.conf can keep it floating.
  swayimg -f -a jshot-freeze -c 'info.show=no' "$freeze" >/dev/null 2>&1 &
  viewer=$!
  sleep 0.15
  geo="$(slurp -b '#1e1e2e80' -c '#00000000')" || exit 0
  [ -n "$geo" ] || exit 0
  stop_viewer
  xy="${geo%% *}"
  wh="${geo##* }"
  x="${xy%%,*}"
  y="${xy##*,}"
  w="${wh%%x*}"
  h="${wh##*x}"
  dims="$(magick identify -format '%w %h' "$freeze")"
  mw="${dims%% *}"
  mh="${dims##* }"
  # The freeze only holds this monitor's pixels; a selection off it has no shot.
  if [ "$x" -lt "$mx" ] || [ "$y" -lt "$my" ] \
    || [ $((x + w)) -gt $((mx + mw)) ] || [ $((y + h)) -gt $((my + mh)) ]; then
    exit 0
  fi
  magick "$freeze" -crop "${w}x${h}+$((x - mx))+$((y - my))" +repage "$OUT"
}

case "$mode" in
  region)
    freeze_region
    ;;
  screen)
    grim "$OUT"
    ;;
  window)
    # geometry of the focused window via mango IPC (fallback: full screen).
    # uses `jq` to build a grim "x,y WxH" string (same WxH as screen on failure).
    geo="$(mmsg get focusing-client 2>/dev/null \
      | jq -r '"\(.x),\(.y) \(.width)x\(.height)"' 2>/dev/null || true)"
    if [[ -n "$geo" && "$geo" != "null" ]]; then
      grim -g "$geo" "$OUT"
    else
      grim "$OUT"
    fi
    ;;
  *)
    echo "usage: jshot [region|screen|window]" >&2
    exit 1
    ;;
esac

# copy to clipboard as PNG
wl-copy --type image/png < "$OUT"

notify-send "Screenshot" "Saved to $OUT (copied to clipboard)" -i camera-photo 2>/dev/null || true
