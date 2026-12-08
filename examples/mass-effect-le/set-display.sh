#!/bin/sh
# Point ME1/2/3 at the streaming display before a launch, at its size.
#
# Monitor: the games pick one by MonitorIndex in GamerSettings.ini, which counts Wine's monitors: the main display
# first, then the others in macOS's order. Seen 2026-11-21 (LG main: 0=LG, 1=built-in, 2=virtual) and 2026-11-24
# (no LG: 0=built-in, 1=virtual). A fixed index breaks as soon as a display is plugged or unplugged: the game falls
# back to the main display, and the stream shows an empty desktop.
#
# Size: ResX / ResY follow the streaming display, which Sunshine creates at the size the Moonlight client asked for
# (1920x1080 for an Apple TV set to 1080p, the iPad's own pixel size for an iPad). A fixed 1920x1080 leaves a
# borderless window smaller than the display, so the stream shows desktop around the game. The display isn't
# HiDPI, so its points (what Wine reports without RetinaMode) and pixels are the same.
#
# Sunshine (the fork, with the app's "display": "virtual-move") passes the display's index, counted the way Wine
# counts monitors, in SUNSHINE_VIRTUAL_DISPLAY_INDEX, and the client's size in SUNSHINE_CLIENT_WIDTH / HEIGHT.
#
# Only files that already have the keys are changed: MonitorIndex alone, ResX / ResY only as a pair.
GS_HOME="$(cd "$(dirname "$(realpath "$0")")/../.." && pwd)"
. "$GS_HOME/scripts/wine-env.sh"
GAME="$WINEPREFIX/drive_c/Program Files (x86)/Steam/steamapps/common/Mass Effect Legendary Edition/Game"

found=""
if [ -n "${SUNSHINE_VIRTUAL_DISPLAY_INDEX:-}" ] && [ -n "${SUNSHINE_CLIENT_WIDTH:-}" ] && [ -n "${SUNSHINE_CLIENT_HEIGHT:-}" ]; then
  found="$SUNSHINE_VIRTUAL_DISPLAY_INDEX $SUNSHINE_CLIENT_WIDTH $SUNSHINE_CLIENT_HEIGHT"
fi
if [ -z "$found" ]; then
  # Launched by hand, not by Sunshine: play on the main display, which Wine counts first, at its full size.
  # Wine reports the display in points, or in pixels when the bottle has RetinaMode on.
  scale=points
  grep -q '^"RetinaMode"="y"' "$WINEPREFIX/user.reg" 2>/dev/null && scale=pixels
  found=$(osascript -l JavaScript -e '
    ObjC.import("AppKit");
    var s = $.NSScreen.screens.objectAtIndex(0), f = s.frame, k = "'$scale'" === "pixels" ? s.backingScaleFactor : 1;
    "0 " + Math.round(f.size.width * k) + " " + Math.round(f.size.height * k);' 2>/dev/null)
  if [ -z "$found" ]; then
    echo "set-display: no streaming display and couldn't read the main display, leaving the settings alone"
    exit 0
  fi
  echo "set-display: no streaming display, using the main display ($scale)"
fi
# shellcheck disable=SC2086 # split "index width height" on purpose
set -- $found
index=$1 width=$2 height=$3

# set_key FILE GAME KEY VALUE: replace an existing KEY=digits line, keeping the file's CRLF line endings.
set_key() {
  old=$(sed -n "s/^$3=\([0-9]*\).*/\1/p" "$1" 2>/dev/null)
  if [ "$old" != "$4" ]; then
    sed -i '' "s/^$3=[0-9]*/$3=$4/" "$1"
    echo "set-display: ME$2 $3 $old -> $4"
  else
    echo "set-display: ME$2 $3 already $4"
  fi
}

for n in 1 2 3; do
  f="$GAME/ME$n/BioGame/Config/GamerSettings.ini"
  [ -f "$f" ] || continue
  grep -q '^MonitorIndex=' "$f" && set_key "$f" "$n" MonitorIndex "$index"
  if grep -q '^ResX=' "$f" && grep -q '^ResY=' "$f"; then
    set_key "$f" "$n" ResX "$width"
    set_key "$f" "$n" ResY "$height"
  fi
done
