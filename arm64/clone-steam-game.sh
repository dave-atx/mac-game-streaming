#!/bin/sh
# Copies a Steam game from another bottle into this config's bottle as an APFS clone: instant, and it takes no
# disk space until one copy changes. Each bottle then has its own game folder, so each engine's DXMT can sit next
# to the game's .exe, and Steam in each bottle sees the game installed without downloading it.
#
# Both bottles must be on the same volume, Steam must be installed in this one (gs steam), and neither
# bottle's Steam may be running.
#
#   GS_CONFIG=~/.config/mac-game-streaming/arm64.env arm64/clone-steam-game.sh FROM_BOTTLE APPID
#   (Mass Effect Legendary Edition is 1328670)
set -eu
GS_HOME=$(cd "$(dirname "$(realpath "$0")")/.." && pwd)
# shellcheck source=scripts/wine-env.sh
. "$GS_HOME/scripts/wine-env.sh"
FROM=${1:?usage: clone-steam-game.sh FROM_BOTTLE APPID}
APPID=${2:?usage: clone-steam-game.sh FROM_BOTTLE APPID}
die() {
  echo "clone-steam-game: $*" >&2
  exit 1
}

src="$FROM/drive_c/Program Files (x86)/Steam/steamapps"
dst="$WINEPREFIX/drive_c/Program Files (x86)/Steam/steamapps"
manifest="appmanifest_$APPID.acf"
[ -f "$src/$manifest" ] || die "no $manifest in $src"
[ -f "$WINEPREFIX/drive_c/Program Files (x86)/Steam/steam.exe" ] || die "Steam isn't installed in $WINEPREFIX yet (gs steam)"
# Steam rewrites manifests while it runs, in either bottle.
if pgrep -qf 'steam\.exe'; then die "quit Steam first (in both bottles)"; fi
[ "$(stat -f %d "$FROM")" = "$(stat -f %d "$WINEPREFIX")" ] || die "the bottles are on different volumes, so a clone isn't possible"

installdir=$(sed -n 's/^[[:space:]]*"installdir"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$src/$manifest")
[ -n "$installdir" ] || die "no installdir in $src/$manifest"
[ -d "$src/common/$installdir" ] || die "no $src/common/$installdir"
[ ! -e "$dst/common/$installdir" ] || die "$dst/common/$installdir already exists"

mkdir -p "$dst/common"
# cp -c clones each file (clonefile), and fails instead of quietly copying 100 GB when it can't.
cp -c -R "$src/common/$installdir" "$dst/common/"
cp "$src/$manifest" "$dst/"
echo "ok   $installdir cloned into $WINEPREFIX"
