#!/bin/sh
# Mirror preset: switch the 21:9 monitor to 16:9 at its native height and
# stream it as is. With no "sunshine" output present, Sunshine falls back to
# capturing the first monitor, DP-1. The mode is a runtime override, so a
# compositor restart also brings back the configured mode.
#   mirror-output.sh prepare | restore
set -eu

src=DP-1
rules="${XDG_CONFIG_HOME:-$HOME/.config}/umbriel/sunshine.toml"

current_mode() {
  umbriel outputs --json | jq -r --arg out "$src" \
    '.[] | select(.name == $out) | .modes[] | select(.current) | "\(.width)x\(.height)@\(.refresh_mhz / 1000 | round)"'
}

case "${1:-}" in
prepare)
  # Leftovers of a virtual session that ended without cleanup: its output
  # would be captured instead of DP-1, its rules would move windows.
  umbriel output-destroy sunshine >/dev/null 2>&1 || true
  if [ -s "$rules" ]; then
    : >"$rules"
    umbriel msg config-reload >/dev/null || true
  fi

  height="$(umbriel outputs --json | jq -r --arg out "$src" \
    '.[] | select(.name == $out) | [.modes[] | select(.preferred) | .height] | first // empty')"
  [ -n "$height" ] || { echo "$src not found" >&2; exit 1; }
  width=$((height * 16 / 9))
  fps="${SUNSHINE_CLIENT_FPS:-60}"
  fps="${fps%%.*}"
  [ "$fps" -le 144 ] || fps=144
  mode="${width}x${height}@${fps}"

  umbriel config set "output.$src.mode" "\"$mode\"" >/dev/null
  # Wait for the modeset, so capture starts at the new size
  i=0
  until [ "$(current_mode)" = "$mode" ]; do
    if [ "$i" -ge 50 ]; then
      echo "$src did not switch to $mode" >&2
      umbriel config unset "output.$src.mode" >/dev/null 2>&1 || true
      exit 1
    fi
    sleep 0.1
    i=$((i + 1))
  done

  # Big Picture and anything else launched opens on the mirrored monitor.
  # Skipped when DP-1 has focus: with workspaces.back_and_forth, switching
  # to the current workspace would jump back to the previous one.
  if ! umbriel outputs --json | jq -e --arg out "$src" 'any(.[]; .name == $out and .focused)' >/dev/null; then
    ws="$(umbriel workspaces --json |
      jq -r --arg out "$src" '[.[] | select(.output == $out and .active) | .index] | first // 1')"
    umbriel msg workspace-switch --index "$ws" --output "$src" >/dev/null || true
  fi
  ;;
restore)
  umbriel config unset "output.$src.mode" >/dev/null 2>&1 || true
  ;;
*)
  echo "usage: $0 prepare | restore" >&2
  exit 2
  ;;
esac
