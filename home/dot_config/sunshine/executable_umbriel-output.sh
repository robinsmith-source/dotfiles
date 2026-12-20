#!/bin/sh
# Virtual preset: stream a headless output sized to the client, so nothing
# shows on the physical monitors. Run by sunshine.conf's global_prep_cmd.
#   umbriel-output.sh create | remove
#   umbriel-output.sh pull <app_id regex>   move open windows onto the stream
set -eu

name=sunshine
rules="${XDG_CONFIG_HOME:-$HOME/.config}/umbriel/sunshine.toml"

# Windows on the stream; with an argument, those whose app_id does not match it
stream_windows() {
  umbriel windows --json | jq -r --arg out "$name" --arg skip "${1:-^$}" \
    '.[] | select(.output == $out and ((.app_id // "") | test($skip) | not)) | .id'
}

# Focus an output's active workspace. Skipped when it already has focus:
# with workspaces.back_and_forth, switching to the current workspace would
# jump back to the previous one.
focus_output() {
  umbriel outputs --json | jq -e --arg out "$1" 'any(.[]; .name == $out and .focused)' >/dev/null && return 0
  ws="$(umbriel workspaces --json |
    jq -r --arg out "$1" '[.[] | select(.output == $out and .active) | .index] | first // 1')"
  umbriel msg workspace-switch --index "$ws" --output "$1" >/dev/null || true
}

move_window() { # <id> <workspace index> <output>
  umbriel msg window-focus "$1" >/dev/null 2>&1 &&
    umbriel msg window-move-to-workspace-silent --index "$2" --output "$3" >/dev/null 2>&1 || true
}

case "${1:-}" in
create)
  umbriel output-destroy "$name" >/dev/null 2>&1 || true
  umbriel output-create "$name" \
    "${SUNSHINE_CLIENT_WIDTH:-1920}x${SUNSHINE_CLIENT_HEIGHT:-1080}@${SUNSHINE_CLIENT_FPS:-60}" >/dev/null

  # Wait until the compositor has registered the output
  i=0
  until umbriel outputs --json | jq -e --arg out "$name" 'any(.[]; .name == $out)' >/dev/null 2>&1; do
    [ "$i" -ge 50 ] && { echo "output $name did not appear" >&2; exit 1; }
    sleep 0.05
    i=$((i + 1))
  done

  # Only while streaming: games, Big Picture and Heroic open on the stream.
  cat >"$rules" <<'RULES'
# Closing Big Picture maps Steam's main window again; keep it from stealing
# focus and switching a physical monitor's workspace.
[[window_rule]]
match.app_id = "^steam$"
match.title = "^[Ss]team$"
default_focused = false

[[window_rule]]
match.app_id = "^steam$"
match.title = "[Bb]ig [Pp]icture"
default_output = "sunshine"

[[window_rule]]
match.app_id = ["^steam_app_", "^heroic$"]
default_output = "sunshine"

[[window_rule]]
match.content_type = "game"
default_output = "sunshine"
RULES
  umbriel msg config-reload >/dev/null || true

  # Windows without a rule (games started from Heroic) open on the focused
  # output, so focus the stream.
  focus_output "$name"
  ;;
pull)
  for id in $(umbriel windows --json | jq -r --arg out "$name" --arg re "${2:?app_id regex}" \
    '.[] | select(.output != $out and ((.app_id // "") | test($re))) | .id'); do
    move_window "$id" 1 "$name"
  done
  focus_output "$name"
  ;;
remove)
  # Give windows that an app's undo command is closing (Big Picture, games)
  # up to 5 seconds to go away, so they do not flash onto a physical monitor.
  # Heroic stays open and comes back.
  i=0
  while [ -n "$(stream_windows '^heroic$')" ] && [ "$i" -lt 25 ]; do
    sleep 0.2
    i=$((i + 1))
  done
  # Move what is left to the focused workspace of another output, so it does
  # not return to the next session's output: umbriel remembers the output a
  # window came from and moves it back when one with the same name reappears.
  target="$(umbriel workspaces --json |
    jq -r --arg out "$name" '[.[] | select(.output != $out and .active)]
                | (map(select(.focused)) + .) | first // empty | "\(.index) \(.output)"')" || target=
  if [ -n "$target" ]; then
    for id in $(stream_windows); do
      move_window "$id" "${target% *}" "${target#* }"
    done
  fi
  umbriel output-destroy "$name" >/dev/null 2>&1 || true

  : >"$rules"
  umbriel msg config-reload >/dev/null
  ;;
*)
  echo "usage: $0 create | remove | pull <app_id regex>" >&2
  exit 2
  ;;
esac
