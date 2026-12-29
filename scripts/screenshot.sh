#!/usr/bin/env bash
# Usage: screenshot.sh              capture and print the image path
#        screenshot.sh --publish    push the captured image to the screenshots branch
set -euo pipefail

REPO=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
SHOT=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/screenshot.png
OUTPUT=DP-1
SETTLE=0.5

if [[ ${1:-} == --publish ]]; then
    [[ -s $SHOT ]] || { echo "nothing to publish, capture one first" >&2; exit 1; }
    blob=$(git -C "$REPO" hash-object -w "$SHOT")
    tree=$(printf '100644 blob %s\tscreenshot.png\n' "$blob" | git -C "$REPO" mktree)
    commit=$(git -C "$REPO" commit-tree "$tree" -m "chore: update screenshot")
    git -C "$REPO" push -f -q origin "$commit:refs/heads/screenshots"
    exit 0
fi

IDS=()
SONORA_RETURN=() # id output ws_index

if [[ -n ${UMBRIEL_SOCKET:-} || ${XDG_CURRENT_DESKTOP:-} == umbriel ]]; then
    wm_workspaces() { umbriel workspaces --json; }
    wm_windows() { umbriel windows --json; }
    close_window() { umbriel msg window-close "$1"; }
    focus_workspace() { umbriel msg workspace-switch --index "$2" --output "$1"; }
    move_to() {
        local id=$1 out=$2 ws=$3 sp flt
        read -r sp flt <<<"$(wm_windows | jq -r --arg id "$id" '.[] | select(.id == $id) | "\(if (.scratchpad // "") == "" then "-" else .scratchpad end) \(.floating)"')"
        umbriel msg window-focus "$id"
        if [[ $sp != - && -n $sp ]]; then umbriel msg window-toggle-scratchpad "$sp"; fi
        if [[ $flt == true ]]; then umbriel msg window-toggle-floating "$id"; fi
        umbriel msg window-move-to-workspace --index "$ws" --output "$out"
        umbriel msg window-focus "$id"
    }
    run() { umbriel msg spawn "$(printf '%q ' "$@")"; }
    third_width() { umbriel msg window-set-primary-extent 0.33333; }
    quarter_height() { umbriel msg window-set-secondary-extent 0.25; }
    stack_left() { umbriel msg window-consume-or-expel-left; }
    to_last() { umbriel msg column-move-to-last; }
    focus_first() { umbriel msg column-focus-first; }
    capture() {
        local tmp
        tmp=$(mktemp -d)
        noctalia msg screenshot-fullscreen --save-to-file --no-copy-to-clipboard \
            --no-pipe-to-command --no-freeze-screen --no-show-cursor --no-annotate \
            --directory "$tmp" --format png "$OUTPUT"
        for _ in {1..50}; do compgen -G "$tmp/*.png" >/dev/null && break; sleep 0.1; done
        sleep 0.5
        mv "$tmp"/*.png "$SHOT" && rmdir "$tmp"
    }
else
    wm_workspaces() { niri msg -j workspaces | jq 'map(.index = .idx | .focused = .is_focused)'; }
    wm_windows() { niri msg -j windows | jq 'map(.id = (.id | tostring) | .workspace = .workspace_id)'; }
    close_window() { niri msg action close-window --id "$1"; }
    focus_workspace() { niri msg action focus-monitor "$1"; niri msg action focus-workspace "$2"; }
    move_to() {
        niri msg action focus-window --id "$1"
        niri msg action move-window-to-tiling --id "$1"
        niri msg action move-window-to-monitor "$2"
        niri msg action move-window-to-workspace --focus true "$3"
    }
    run() { niri msg action spawn -- "$@"; }
    third_width() { niri msg action set-column-width 33.333%; }
    quarter_height() { niri msg action set-window-height 25%; }
    stack_left() { niri msg action consume-or-expel-window-left; }
    to_last() { niri msg action move-column-to-last; }
    focus_first() { niri msg action focus-column-first; niri msg action center-visible-columns; }
    capture() { niri msg action screenshot-screen --show-pointer false --path "$SHOT"; }
fi

prev_output=$(wm_workspaces | jq -r '.[] | select(.focused) | .output')
prev_ws=$(wm_workspaces | jq -r '.[] | select(.focused) | .index')

# A short symlink keeps the long checkout path out of Luciole's breadcrumb
LINK=$HOME/dotfiles
ln -sfn "$REPO" "$LINK"

cleanup() {
    rm -f "$LINK"
    for id in "${IDS[@]}"; do close_window "$id"; done
    if ((${#SONORA_RETURN[@]})); then move_to "${SONORA_RETURN[@]}"; fi
    focus_workspace "$prev_output" "$prev_ws"
}
trap cleanup EXIT

settle() { sleep "$SETTLE"; }

spawn_app() {
    local before new_id=""
    before=$(wm_windows | jq '[.[].id]')
    run "$@"
    for _ in {1..150}; do
        new_id=$(wm_windows | jq -r --argjson b "$before" '([.[].id] - $b)[0] // empty')
        [[ -n $new_id ]] && break
        sleep 0.1
    done
    [[ -n $new_id ]] || { echo "screenshot: timed out waiting for: $*" >&2; exit 1; }
    move_to "$new_id" "$OUTPUT" "$TARGET_WS"
    IDS+=("$new_id")
    settle
}

spawn() { spawn_app alacritty --working-directory "$REPO" "$@"; }

TARGET_WS=$(wm_workspaces | jq --arg o "$OUTPUT" '[.[] | select(.output == $o) | .index] | max')
focus_workspace "$OUTPUT" "$TARGET_WS"

spawn --class showcase-nvim -e nvim; third_width; settle
spawn; third_width; settle
spawn --class showcase-btop -e btop; stack_left; settle

# ShowItems opens Luciole with README.md selected so its preview is shown
spawn_app gdbus call --session --dest org.freedesktop.FileManager1 \
    --object-path /org/freedesktop/FileManager1 \
    --method org.freedesktop.FileManager1.ShowItems "['file://$LINK/README.md']" ""
to_last; settle
third_width; settle

# Borrow an existing Sonora window (and return it in cleanup) or spawn a fresh one
if sonora_id=$(wm_windows | jq -r 'first(.[] | select(.app_id == "sonora") | .id) // empty') && [[ -n $sonora_id ]]; then
    read -r s_out s_ws <<<"$(wm_windows | jq -r --arg id "$sonora_id" --argjson ws "$(wm_workspaces)" \
        '.[] | select(.id == $id) | .workspace as $w | "\(.output) \($ws[] | select(.id == $w) | .index)"')"
    SONORA_RETURN=("$sonora_id" "$s_out" "$s_ws")
    move_to "$sonora_id" "$OUTPUT" "$TARGET_WS"; settle
else
    spawn_app sonora
fi
to_last; settle
stack_left; settle
quarter_height; settle

focus_first; settle

sleep 2
mkdir -p "$(dirname "$SHOT")"
rm -f "$SHOT"
capture
[[ -s $SHOT ]]
echo "$SHOT"
