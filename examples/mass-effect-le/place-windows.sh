#!/bin/sh
# Sunshine detached helper: while the streaming display exists, keep the ME LE launcher, the games and the EA
# app's Steam hand-off window ("EA Steam Launcher", e.g. its cloud-save dialog) at its top-left corner.
# The launcher has no monitor setting and always opens on the primary display. The games pick the display by
# MonitorIndex in their GamerSettings.ini, but don't always land at its origin: on 2026-11-29, laptop only, ME1
# opened at the right size (2420x1668) at x=3024, y=-32 on a display that starts at x=1512, so half the game was
# off the stream. Moving it with System Events stuck.
# Needs Sunshine's Automation permission for System Events (already granted for menubar.sh).
PATH="$HOME/.local/bin:$PATH"
sleep 2
while vdisplay status >/dev/null 2>&1; do
  origin=$(vdisplay list | awk '/vendor 0x5644/ { for (i = 1; i <= NF; i++) if ($i == "at") print $(i + 1) }' | tr -d '()')
  x=${origin%,*}; y=${origin#*,}
  if [ -n "$origin" ]; then
    # "try" per process: Wine processes come and go, and one exiting mid-loop would otherwise end the pass.
    /usr/bin/osascript >/dev/null 2>&1 <<OSA
tell application "System Events"
  -- CrossOver names the process MassEffectLauncher.exe; the free engine leaves it as "wine".
  repeat with p in (every process whose name contains "MassEffectLauncher" or name is "wine")
    try
      repeat with w in (every window of p whose name starts with "Mass Effect" or name is "EA Steam Launcher")
        set {wx, wy} to position of w
        if wx is not $x or wy is not $y then
          set position of w to {$x, $y}
          set frontmost of p to true
        end if
      end repeat
    end try
  end repeat
end tell
OSA
  fi
  sleep 2
done
