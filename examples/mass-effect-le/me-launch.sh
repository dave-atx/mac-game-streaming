#!/bin/sh
# Sunshine detached command: start ME LE through Windows Steam in the bottle, on the free engine.
# `me-launch.sh N` (1, 2 or 3) goes straight into that game: it sets Steam's launch options to `-game N
# -autoterminate`, then skip-launcher.sh presses through the launcher. The launcher focuses the last-played game's
# card whatever `-game` says, so when that isn't N it waits for you to pick. Without N the launcher always waits.
# A cold-starting Steam sometimes drops the steam:// URL (2026-11-21: Steam came up on its store
# page and nothing launched), so ask again until EA's Steam launcher shows up.
GS_HOME="$(cd "$(dirname "$(realpath "$0")")/../.." && pwd)"
. "$GS_HOME/scripts/wine-env.sh"
EX="$GS_HOME/examples/mass-effect-le"
LOG="${TMPDIR:-/tmp}/me-launch.log"
URL=steam://rungameid/1328670
GAME="${1:-}"
cd "$WINEPREFIX/drive_c/Program Files (x86)/Steam" || exit 1

# The game the launcher will focus: the one played last, going by the newest file in the saves. The launcher ignored
# `-game 2` and pressing started ME1, the last played (2026-12-20, arm64 engine). Empty if there are no saves.
last_played() {
  newest=$(find "$WINEPREFIX"/drive_c/users/*/Documents/BioWare/"Mass Effect Legendary Edition"/Save/ME[123] \
    -type f -exec ls -t {} + 2>/dev/null | head -n 1)
  case "$newest" in
    */Save/ME1/*) echo 1 ;;
    */Save/ME2/*) echo 2 ;;
    */Save/ME3/*) echo 3 ;;
  esac
}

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
# Saves live in the bottle user's Documents, which links to ~/Documents. With iCloud's Desktop & Documents and
# Optimize Mac Storage on, macOS offloads them, and Wine can't open an offloaded file (EDEADLK), so Resume and Load
# do nothing (2026-12-05: every ME1 save offloaded). Download them first; brctl ignores folders outside iCloud.
for docs in "$WINEPREFIX"/drive_c/users/*/Documents/BioWare; do
  [ -d "$docs" ] || continue
  docs=$(cd "$docs" && pwd -P)
  [ -n "$(find "$docs" -type f -flags +dataless 2>/dev/null | head -1)" ] || continue
  echo "me-launch: downloading offloaded saves in $docs" >>"$LOG"
  find "$docs" -type f -flags +dataless -exec brctl download {} \; >>"$LOG" 2>&1
  i=0
  while [ -n "$(find "$docs" -type f -flags +dataless 2>/dev/null | head -1)" ] && [ $i -lt 60 ]; do
    sleep 1
    i=$((i + 1))
  done
  [ $i -ge 60 ] && echo "me-launch: some saves are still offloaded after 60 s" >>"$LOG"
done
"$EX/set-display.sh" >>"$LOG" 2>&1
skip=0
if [ -n "$GAME" ]; then
  # Steam rewrites its config while it runs, so this only works with Steam closed, as me-quit.sh leaves it.
  # Pressing through the launcher with another game's options or card would start the wrong one, so don't.
  last=$(last_played)
  if ! "$EX/set-launch-options.sh" "$GAME" >>"$LOG" 2>&1; then
    echo "me-launch: couldn't set the launch options for ME$GAME; the launcher will wait for a press" >>"$LOG"
  elif [ -n "$last" ] && [ "$last" != "$GAME" ]; then
    echo "me-launch: the launcher will focus ME$last, the last played, not ME$GAME; it will wait for a press" >>"$LOG"
  else
    skip=1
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
