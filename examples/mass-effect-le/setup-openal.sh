#!/bin/sh
# One-time audio fix for ME1: replace its OpenAL with OpenAL Soft.
# ME1 ships Creative's OpenAL router (OpenAL32.dll) and wrap_oal.dll, which mixes through DirectSound, so under Wine
# its sound goes OpenAL -> DirectSound -> Wine's dsound -> mmdevapi -> CoreAudio. On 2026-12-02 that crackled on the
# Mac's own speakers, with nothing streaming, while winecoreaudio saw no underruns. OpenAL Soft renders to mmdevapi
# directly (wrap_oal.dll is left in place but no longer loaded) and the crackle went away. ME2 and ME3 don't use
# OpenAL. Wine has no builtin openal32, so the DLL in the game's folder is the one that loads.
# Steam's "Verify integrity of game files" puts the Creative DLL back; run this again afterwards.
#   setup-openal.sh            download the pinned OpenAL Soft release and install it
#   setup-openal.sh --revert   put the Creative DLL back
# OPENAL_SOFT_ZIP=path uses an already downloaded release zip instead (it must still match the pinned hash).
GS_HOME="$(cd "$(dirname "$(realpath "$0")")/../.." && pwd)"
. "$GS_HOME/scripts/wine-env.sh"
VERSION=1.25.2
URL="https://github.com/kcat/openal-soft/releases/download/$VERSION/openal-soft-$VERSION-bin.zip"
ZIP_SHA256=67a0c4b800bd860c93c04f38caf8cbe4875f9c84700ac430efc451f70e265434
DLL_SHA256=3963b06e319180700be0bcc0d027336664bb3a4975876b4a5442f10746fab5b4
DIR="$WINEPREFIX/drive_c/Program Files (x86)/Steam/steamapps/common/Mass Effect Legendary Edition/Game/ME1/Binaries/Win64"
DLL="$DIR/OpenAL32.dll"
BACKUP="$DIR/OpenAL32.dll.creative"

sha() { shasum -a 256 "$1" | awk '{ print $1 }'; }

if [ ! -f "$DLL" ]; then
  echo "setup-openal: no $DLL (is ME LE installed in this prefix?)" >&2
  exit 1
fi
if pgrep -qf "MassEffect1.exe"; then
  echo "setup-openal: ME1 is running; quit it first" >&2
  exit 1
fi

if [ "${1:-}" = --revert ]; then
  [ -f "$BACKUP" ] || {
    echo "setup-openal: no $BACKUP to restore" >&2; exit 1
  }
  cp -p "$BACKUP" "$DLL" && echo "setup-openal: restored Creative's OpenAL32.dll"
  exit
fi

if [ "$(sha "$DLL")" = "$DLL_SHA256" ]; then
  echo "setup-openal: OpenAL Soft $VERSION is already installed"
  exit 0
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/setup-openal.XXXXXX")" || exit 1
trap 'rm -rf "$WORK"' EXIT
ZIP="${OPENAL_SOFT_ZIP:-$WORK/openal-soft.zip}"
if [ -z "${OPENAL_SOFT_ZIP:-}" ]; then
  curl -fsSL -o "$ZIP" "$URL" || {
    echo "setup-openal: download failed: $URL" >&2; exit 1
  }
fi
if [ "$(sha "$ZIP")" != "$ZIP_SHA256" ]; then
  echo "setup-openal: $ZIP doesn't match the pinned SHA-256 for OpenAL Soft $VERSION; nothing changed" >&2
  exit 1
fi
unzip -q -j -d "$WORK" "$ZIP" "openal-soft-$VERSION-bin/bin/Win64/soft_oal.dll" || exit 1
[ "$(sha "$WORK/soft_oal.dll")" = "$DLL_SHA256" ] || {
  echo "setup-openal: unexpected soft_oal.dll in the zip" >&2; exit 1
}

# Keep the first DLL we replace: after a Steam verify it's Creative's again, and the backup is the same file.
[ -f "$BACKUP" ] || cp -p "$DLL" "$BACKUP" || exit 1
# The 64-bit DLL is still named OpenAL32.dll (OpenAL Soft's readme).
cp "$WORK/soft_oal.dll" "$DLL" && echo "setup-openal: installed OpenAL Soft $VERSION for ME1 (backup: OpenAL32.dll.creative)"
