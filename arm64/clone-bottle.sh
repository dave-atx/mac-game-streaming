#!/bin/sh
# Starts the arm64 engine's bottle as an APFS clone of another bottle: instant, and it takes no disk space until
# a file changes. It brings Steam (signed in), the games, the Visual C++ runtimes and the EA app with it.
#
# Why not a fresh bottle: the arm64 engine runs no 32-bit programs yet, and Steam's installer, the Visual C++
# installers and EA's installer, which Steam runs before Mass Effect's first start, are all 32-bit.
#
# Afterwards, refresh Wine's own files in it with the arm64 engine (gs run wineboot -u, with the same GS_CONFIG),
# then set up Direct3D as usual: scripts/install.sh and the example's setup-d3d.sh put the arm64 engine's DXVK
# and DXMT in place of the Rosetta engine's.
#
#   GS_CONFIG=~/.config/mac-game-streaming/arm64.env arm64/clone-bottle.sh FROM_BOTTLE
set -eu
GS_HOME=$(cd "$(dirname "$(realpath "$0")")/.." && pwd)
# shellcheck source=scripts/wine-env.sh
. "$GS_HOME/scripts/wine-env.sh"
FROM=${1:?usage: clone-bottle.sh FROM_BOTTLE}
die() {
  echo "clone-bottle: $*" >&2
  exit 1
}
FROM=$(cd "$FROM" && pwd)
[ -f "$FROM/system.reg" ] || die "$FROM isn't a bottle (no system.reg)"
[ ! -e "$WINEPREFIX" ] || die "$WINEPREFIX already exists"
# A running bottle is mid-write: its registry and Steam's files could be cloned half-saved.
if pgrep -qx wineserver; then die "a bottle is running; quit it first (gs quit)"; fi
mkdir -p "$(dirname "$WINEPREFIX")"
[ "$(stat -f %d "$FROM")" = "$(stat -f %d "$(dirname "$WINEPREFIX")")" ] ||
  die "the bottles would be on different volumes, so a clone isn't possible"

# cp -c clones each file (clonefile), and fails instead of quietly copying 100 GB when it can't.
cp -c -R "$FROM" "$WINEPREFIX"
echo "ok   bottle: $WINEPREFIX, cloned from $FROM"
echo "Next, with the same GS_CONFIG: gs run wineboot -u, then scripts/install.sh"
