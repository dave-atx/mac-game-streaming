#!/bin/sh
# me-launch.sh helper: get past the ME LE launcher without anyone pressing a button. The launcher shows "Press any
# key" and then the last-played game's card with Resume selected, so two presses of Return start that game; me-launch
# only calls this when that's game N. (It ignores `-game N`, and the cards wrap around, and a card moved to with the
# arrow keys showed only Start, a new game, so it can't be steered to another game.) This brings the launcher to the front and presses
# Return every few seconds until a game starts (if the wrong one, it stops and says so), the launcher exits, or
# SKIP_LAUNCHER_TIMEOUT runs out.
# The keys go to the launcher's process only (CGEventPostToPid), so a late press can't reach the game or other apps.
# The launcher can't be skipped any other way with the Steam copy: started directly, a game hands its launch to the
# EA app, which sends it back through Steam to the launcher.
# Needs Accessibility (Device Control and Data Access on macOS 27) for the app that runs it, i.e. Sunshine, and an
# unlocked Mac: behind the lock screen the launcher can't come to the front and ignores the keys.
GAME="${1:-?}"
TIMEOUT="${SKIP_LAUNCHER_TIMEOUT:-120}"

# Wine processes show up in ps by their Windows command line, so match on that. A game's has no exe name, only
# `-NoHomeDir -SeekFreeLoadingPCConsole ... -game N` with the launcher's N, so its open files say which game it is.
# Which game matters: on the arm64 engine the launcher once kept ME1 focused despite `-game 2`, and the presses
# started ME1, which a check for any game took for ME2 (2026-12-20).
running_game() {
  for gpid in $(pgrep -f 'SeekFreeLoadingPCConsole'); do
    n=$(lsof -p "$gpid" -Fn 2>/dev/null | grep -m 1 -o 'MassEffect[123]\.exe' | tr -dc 123)
    [ -n "$n" ] && echo "$n" && return
  done
}
launcher_pid() { pgrep -f 'Launcher.MassEffectLauncher\.exe' | head -n 1; }

press_return() { # PID
  /usr/bin/osascript -l JavaScript >/dev/null 2>&1 <<JXA
ObjC.import('AppKit');
ObjC.import('CoreGraphics');
const app = \$.NSRunningApplication.runningApplicationWithProcessIdentifier($1);
if (!app.isNil()) app.activateWithOptions(\$.NSApplicationActivateAllWindows);
delay(0.3);
for (const down of [true, false]) {
  \$.CGEventPostToPid($1, \$.CGEventCreateKeyboardEvent(null, 36, down));
  delay(0.05);
}
JXA
}

start=$(date +%s)
presses=0
while [ $(($(date +%s) - start)) -lt "$TIMEOUT" ]; do
  running=$(running_game)
  if [ -n "$running" ]; then
    case "$GAME" in
      "$running" | \?)
        echo "skip-launcher: ME$running started after $presses presses"
        exit 0
        ;;
    esac
    # Leave it running: quitting it here could cut off EA's cloud sync (see me-quit.sh).
    echo "skip-launcher: the launcher started ME$running, not ME$GAME, after $presses presses; stopped pressing"
    exit 1
  fi
  pid=$(launcher_pid)
  if [ -n "$pid" ]; then
    press_return "$pid"
    presses=$((presses + 1))
  elif [ $presses -gt 0 ]; then
    echo "skip-launcher: the launcher exited without starting ME$GAME"
    exit 1
  fi
  sleep 4
done
echo "skip-launcher: ME$GAME didn't start within ${TIMEOUT} s ($presses presses)"
exit 1
