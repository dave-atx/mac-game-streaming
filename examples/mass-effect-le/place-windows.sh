#!/bin/sh
# Sunshine detached helper: while the streaming display exists, keep the ME LE launcher, the games and the EA
# app's Steam hand-off window ("EA Steam Launcher", e.g. its cloud-save dialog) at its top-left corner.
# The launcher has no monitor setting and always opens on the primary display. The games pick the display by
# MonitorIndex in their GamerSettings.ini, but don't always land at its origin: on 2026-11-29, laptop only, ME1
# opened at the right size (2420x1668) at x=3024, y=-32 on a display that starts at x=1512, so half the game was
# off the stream. Moving it with System Events stuck.
# Needs Sunshine's Automation permission for System Events (already granted for menubar.sh), and Screen Recording
# (which Sunshine has for capture) for window titles in the window list.
#
# Each pass reads window positions from the window server (CGWindowListCopyWindowInfo), which doesn't involve
# the apps, and asks System Events only when a window is out of place. On 2026-12-01 asking System Events for
# the windows of every Wine process every 2 s kept it at ~70% of a core for the whole stream, and pausing the
# loop made the stream's audio crackle less. System Events can't pick one Wine process out: it reports every
# process named "wine" with the first one's pid, so the move still walks all of them.
PATH="$HOME/.local/bin:$PATH"
sleep 2
while vdisplay status >/dev/null 2>&1; do
  origin=$(vdisplay list | awk '/vendor 0x5644/ { for (i = 1; i <= NF; i++) if ($i == "at") print $(i + 1) }' | tr -d '()')
  x=${origin%,*}; y=${origin#*,}
  if [ -n "$origin" ]; then
    misplaced=$(/usr/bin/osascript -l JavaScript - "$x" "$y" 2>/dev/null <<'JS'
ObjC.import('CoreGraphics');
function run(argv) {
  const x = Number(argv[0]), y = Number(argv[1]);
  const list = ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly, 0));
  for (let i = 0; i < list.count; i++) {
    const w = list.objectAtIndex(i);
    const name = ObjC.unwrap(w.objectForKey('kCGWindowName')) || '';
    if (!/^Mass Effect|^EA Steam Launcher$/.test(name)) continue;
    const b = w.objectForKey('kCGWindowBounds');
    if (ObjC.unwrap(b.objectForKey('X')) !== x || ObjC.unwrap(b.objectForKey('Y')) !== y) return 'yes';
  }
  return '';
}
JS
)
    if [ -n "$misplaced" ]; then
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
  fi
  sleep 2
done
