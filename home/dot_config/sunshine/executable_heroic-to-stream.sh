#!/bin/sh
# While a Sunshine stream runs, move Steam Big Picture and every window that
# belongs to a game launched by Heroic (any store, any runner: Proton, Wine or native) onto the
# streamed virtual output. Heroic marks game processes with HEROIC_APP_NAME.
# Started/stopped by umbriel-output.sh.
set -u

out=sunshine

is_heroic_game() {
  [ -r "/proc/$1/environ" ] && tr '\0' '\n' <"/proc/$1/environ" 2>/dev/null |
    grep -q '^HEROIC_APP_NAME='
}

move_games() {
  umbriel windows --json 2>/dev/null |
    jq -r --arg out "$out" '.[] | select(.output != $out and .app_id != "heroic")
        | "\(.id) \(.pid // 0) \(if .app_id == "steam" and (.title | test("[Bb]ig [Pp]icture")) then "bp" else "-" end)"' |
    while read -r id pid kind; do
      if [ "$kind" != bp ]; then
        [ "$pid" -gt 0 ] 2>/dev/null || continue
        is_heroic_game "$pid" || continue
      fi
      umbriel msg window-focus "$id" &&
        umbriel msg window-move-to-workspace-silent --index 1 --output "$out"
    done
}

move_games
umbriel subscribe windows 2>/dev/null | while read -r _; do move_games; done
