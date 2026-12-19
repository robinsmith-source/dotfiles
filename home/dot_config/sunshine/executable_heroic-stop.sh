#!/bin/sh
# Stop a game launched by Heroic: every process carrying HEROIC_APP_NAME=<app>
# in its environment (any store, any runner). Used as the "undo" of the
# per-game apps in apps.json.
#   heroic-stop.sh <heroic app name>
set -u
app="${1:?usage: heroic-stop.sh <heroic app name>}"

for env in /proc/[0-9]*/environ; do
  [ -r "$env" ] || continue
  pid="${env#/proc/}"
  pid="${pid%/environ}"
  tr '\0' '\n' <"$env" 2>/dev/null | grep -qx "HEROIC_APP_NAME=$app" &&
    kill "$pid" 2>/dev/null
done
exit 0
