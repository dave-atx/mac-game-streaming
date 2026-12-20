#!/bin/sh
# Runs the arm64 engine's x86_64 programs in Apple's CrossArchitecture instead of FEX. It comes with Game Porting
# Toolkit 4.0 beta 4 and later ("Evaluation environment for Windows games"), and needs macOS 27.
#
# It copies CrossArchitecture into the engine as Apple signed it, names it as the bottle's emulator, and gives the
# bottle a kernel32.dll that EA's activation can read (arm64/kernel32-exports.py). Run it again after installing
# another engine or after `wineboot -u`, which puts Wine's kernel32.dll back.
#
#   GS_CONFIG=~/.config/mac-game-streaming/arm64.env arm64/crossarch.sh "/Volumes/Evaluation environment ..."
#   GS_CONFIG=... arm64/crossarch.sh --remove     go back to FEX
set -eu
GS_HOME=$(cd "$(dirname "$(realpath "$0")")/.." && pwd)
# shellcheck source=scripts/wine-env.sh
. "$GS_HOME/scripts/wine-env.sh"
LOG="${TMPDIR:-/tmp}/gs-crossarch.log"
LIB="$GS_RUNTIME/Wine/lib"
WIN="$LIB/wine/aarch64-windows"
SYSTEM32="$WINEPREFIX/drive_c/windows/system32"
die() {
  echo "crossarch: $*" >&2
  exit 1
}
[ $# = 1 ] || die "usage: crossarch.sh EVALUATION_ENVIRONMENT | --remove"
[ -d "$WIN" ] || die "$GS_RUNTIME isn't an arm64 engine (is GS_CONFIG set?)"
[ -f "$WINEPREFIX/system.reg" ] || die "no bottle at $WINEPREFIX (arm64/clone-bottle.sh)"
# The emulator is chosen when a program starts, and stopping a bottle here could cut off EA's cloud sync.
if pgrep -qx wineserver; then die "a bottle is running; quit it first (gs quit)"; fi

if [ "$1" = --remove ]; then
  emulator=libarm64ecfex.dll
  cp "$WIN/kernel32.dll" "$SYSTEM32/kernel32.dll"
else
  emulator=libcrossarchitecture.dll
  src=$1
  [ ! -d "$src/redist/lib" ] || src="$src/redist/lib"
  for f in external/CrossArchitecture.framework wine/aarch64-unix/libcrossarchitecture.so; do
    codesign --verify --strict -R='anchor apple' "$src/$f" 2>/dev/null ||
      die "$src/$f is missing or not as Apple signed it"
  done
  # --noqtn: a downloaded disk image quarantines what's copied from it.
  rm -rf "$LIB/external/CrossArchitecture.framework"
  mkdir -p "$LIB/external"
  ditto --noqtn "$src/external/CrossArchitecture.framework" "$LIB/external/CrossArchitecture.framework"
  ditto --noqtn "$src/wine/aarch64-unix/libcrossarchitecture.so" "$LIB/wine/aarch64-unix/libcrossarchitecture.so"
  ditto --noqtn "$src/wine/aarch64-windows/libcrossarchitecture.dll" "$WIN/libcrossarchitecture.dll"
  # The loader looks for the emulator in system32.
  cp "$WIN/libcrossarchitecture.dll" "$SYSTEM32/"
  echo "ok   CrossArchitecture is in the engine"
  # Wine runs the engine's kernel32.dll; only programs that read the file see this one.
  python3 -I "$GS_HOME/arm64/kernel32-exports.py" "$WIN/kernel32.dll" "$SYSTEM32/kernel32.dll"
  echo "ok   the bottle's kernel32.dll lists x64 addresses"
fi

# This also starts whatever the bottle starts by itself, such as Steam; it keeps running.
gs_clean_env wine reg add 'HKLM\Software\Microsoft\Wow64\amd64' /ve /t REG_SZ /d "$emulator" /f >>"$LOG" 2>&1 ||
  die "naming the emulator failed; see $LOG"
echo "ok   x86_64 emulator: $emulator"
