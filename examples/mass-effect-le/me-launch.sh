#!/bin/sh
# Sunshine detached command: start ME LE through Windows Steam in the bottle, on the free engine.
# `me-launch.sh N` (1, 2 or 3) goes straight into that game: it sets Steam's launch options so the launcher
# preselects game N, then skip-launcher.sh presses through the launcher. Without N the launcher waits for you.
# A cold-starting Steam sometimes drops the steam:// URL (2026-11-21: Steam came up on its store
# page and nothing launched), so ask again until EA's Steam launcher shows up.
GS_HOME="$(cd "$(dirname "$(realpath "$0")")/../.." && pwd)"
. "$GS_HOME/scripts/wine-env.sh"
EX="$GS_HOME/examples/mass-effect-le"
LOG="${TMPDIR:-/tmp}/me-launch.log"
URL=steam://rungameid/1328670
GAME="${1:-}"
cd "$WINEPREFIX/drive_c/Program Files (x86)/Steam" || exit 1

launched() {
  wine winedbg --command "info proc" 2>/dev/null | grep -qE "EASteamLauncher|MassEffect"
}
# me-quit.sh's detached half waits for EA's cloud sync, then runs wineserver -k. A launch started during
# that wait got killed by it (2026-11-30: quit, relaunch 30 s later, black stream with nothing running).
quit_pending() {
  pid=$(cat "${TMPDIR:-/tmp}/me-quit.pid" 2>/dev/null) && [ -n "$pid" ] &&
    ps -p "$pid" -o command= 2>/dev/null | grep -q 'me-quit\.sh --finish'
}

: >"$LOG"
# Wait for it, so the bottle (and Steam) start fresh. Its own waits are bounded, so this is a backstop.
i=0
while quit_pending && [ $i -lt 300 ]; do
  [ $i = 0 ] && echo "me-launch: waiting for the last quit to stop the bottle" >>"$LOG"
  sleep 1
  i=$((i + 1))
done
quit_pending && echo "me-launch: the last quit is still running after 300 s, launching anyway" >>"$LOG"
"$EX/set-display.sh" >>"$LOG" 2>&1
skip=0
if [ -n "$GAME" ]; then
  # Steam rewrites its config while it runs, so this only works with Steam closed, as me-quit.sh leaves it.
  # Pressing through the launcher with another game preselected would start the wrong one, so don't.
  if "$EX/set-launch-options.sh" "$GAME" >>"$LOG" 2>&1; then
    skip=1
  else
    echo "me-launch: couldn't preselect ME$GAME; the launcher will wait for a press" >>"$LOG"
  fi
fi
# -silent: start without Steam's window, whose store page and ads otherwise animate on the host's screen all stream.
wine "C:\\Program Files (x86)\\Steam\\steam.exe" -silent "$URL" >>"$LOG" 2>&1 &
for attempt in 1 2 3; do
  i=0
  while [ $i -lt 20 ]; do
    sleep 3
    if launched; then
      [ $skip = 1 ] && exec "$EX/skip-launcher.sh" "$GAME" >>"$LOG" 2>&1
      exit 0
    fi
    i=$((i + 1))
  done
  echo "me-launch: no launcher after 60 s, asking Steam again ($attempt)" >>"$LOG"
  # With Steam running this just hands the URL to it and exits.
  wine "C:\\Program Files (x86)\\Steam\\steam.exe" "$URL" >>"$LOG" 2>&1
done
echo "me-launch: gave up" >>"$LOG"
exit 1
