#!/bin/sh
set -eu

src=DP-1
rules="${XDG_CONFIG_HOME:-$HOME/.config}/umbriel/sunshine-mirror.toml"

# Largest 16:9 mode DP-1 offers, at the refresh rate closest to the client's
# (capped at 120). Prints "WIDTHxHEIGHT@HZ" as cfg/outputs.toml expects.
best_16_9_mode() {
  umbriel outputs --json | jq -r --arg out "$src" --argjson fps "$1" '
    [.[] | select(.name == $out) | .modes[] | select(.width * 9 == .height * 16)]
    | max_by(.width) as $top | if $top == null then empty else
      [.[] | select(.width == $top.width)]
      | min_by((.refresh_mhz / 1000 - $fps) | fabs)
      | "\(.width)x\(.height)@\(.refresh_mhz / 1000 * 1000 | round / 1000)" end'
}

current_width() {
  umbriel outputs --json | jq -r --arg out "$src" '.[] | select(.name == $out) | .logical_size.width'
}

case "$1" in
prepare)
  # A leftover virtual output would be captured instead of DP-1
  umbriel output-destroy sunshine >/dev/null 2>&1 || true

  fps="${SUNSHINE_CLIENT_FPS:-60}"
  [ "$fps" -gt 120 ] && fps=120
  mode="$(best_16_9_mode "$fps")"
  [ -n "$mode" ] || { echo "no 16:9 mode on $src" >&2; exit 1; }
  width="${mode%%x*}"
  printf '[output.%s]\nmode = "%s"\n' "$src" "$mode" >"$rules"
  umbriel msg config-reload >/dev/null
  # Wait for the modeset, so capture starts at the new size
  i=0
  while [ "$i" -lt 50 ]; do
    [ "$(current_width)" = "$width" ] && break
    sleep 0.1
    i=$((i + 1))
  done
  ;;
restore)
  : >"$rules"
  umbriel msg config-reload >/dev/null
  ;;
esac
