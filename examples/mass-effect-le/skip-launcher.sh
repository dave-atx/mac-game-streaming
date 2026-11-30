#!/bin/sh
# me-launch.sh helper: get past the ME LE launcher without anyone pressing a button. With Steam's launch options
# set to `-game N -autoterminate` (set-launch-options.sh), the launcher shows "Press any key" and then game N's card
# with Resume selected, so two presses of Return start the game. This brings the launcher to the front and presses
# Return every few seconds until the game's process shows up, the launcher exits, or SKIP_LAUNCHER_TIMEOUT runs out.
# The keys go to the launcher's process only (CGEventPostToPid), so a late press can't reach the game or other apps.
# The launcher can't be skipped any other way with the Steam copy: started directly, a game hands its launch to the
# EA app, which sends it back through Steam to the launcher.
# Needs Accessibility (Device Control and Data Access on macOS 27) for the app that runs it, i.e. Sunshine, and an
# unlocked Mac: behind the lock screen the launcher can't come to the front and ignores the keys.
GAME="${1:-?}"
TIMEOUT="${SKIP_LAUNCHER_TIMEOUT:-120}"

# Wine processes show up in ps by their Windows command line, so match on that.
game_running() { pgrep -qf 'SeekFreeLoadingPCConsole'; }
launcher_pid() { pgrep -f 'Launcher.MassEffectLauncher\.exe' | head -n 1; }

press_return() {  # PID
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
  if game_running; then
    echo "skip-launcher: ME$GAME started after $presses presses"
    exit 0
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
