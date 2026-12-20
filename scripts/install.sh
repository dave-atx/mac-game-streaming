#!/bin/sh
# Set up what part 1 of the guide needs; safe to run again, it keeps what's already there:
#   - Rosetta (the engine is an Intel program), the gs command in ~/.local/bin and the config file
#   - the Wine engine, downloaded with curl (a browser download gets quarantined, and macOS then blocks Wine's
#     unsigned programs) and checked against its pinned SHA-256
#   - a bottle, with DXVK set up for Steam's web helper only (Steam's window is black without it)
# It doesn't install or start Steam: that's `gs steam`, which installs Steam the first time.
#
#   scripts/install.sh
#   scripts/install.sh --d3dmetal PATH   also copy Apple's D3DMetal into the engine, from the mounted
#                                        "Evaluation environment for Windows games" disk image (or a folder with
#                                        its redist/lib), with Wine's own files kept to undo it
#   scripts/install.sh --remove-d3dmetal put Wine's own files back
set -eu
GS_HOME="$(cd "$(dirname "$(realpath "$0")")/.." && pwd)"
ENGINE_URL="${GS_ENGINE_URL:-https://github.com/dappermint/winecx-gptk/releases/download/runtime-v4.9.0/Libraries.tar.gz}"
ENGINE_SHA256="${GS_ENGINE_SHA256:-9842da3ec082536a8b872dced01575eeb67fab42a2834bf9b00db82bdeba1717}"
GS_CONFIG="${GS_CONFIG:-$HOME/.config/mac-game-streaming/config.env}"
BIN="$HOME/.local/bin"
LOG="${TMPDIR:-/tmp}/gs-install.log"

die() {
  echo "install: $*" >&2
  exit 1
}

D3DMETAL=""
REMOVE_D3DMETAL=0
while [ $# -gt 0 ]; do
  case "$1" in
    --d3dmetal)
      [ $# -ge 2 ] || die "--d3dmetal needs the path of the mounted evaluation environment"
      D3DMETAL=$2
      shift 2
      ;;
    --remove-d3dmetal)
      REMOVE_D3DMETAL=1
      shift
      ;;
    -h | --help)
      sed -n '2,14s/^# \{0,1\}//p' "$0"
      exit 0
      ;;
    *) die "unknown option '$1' (install.sh --help)" ;;
  esac
done

[ "$(uname -m)" = arm64 ] || die "this needs a Mac with Apple silicon"

if arch -x86_64 /usr/bin/true 2>/dev/null; then
  echo "ok   Rosetta"
else
  echo "...  installing Rosetta"
  softwareupdate --install-rosetta --agree-to-license
fi

mkdir -p "$BIN"
ln -sf "$GS_HOME/scripts/gs" "$BIN/gs"
echo "ok   gs command in $BIN"
case ":$PATH:" in
  *":$BIN:"*) ;;
  *)
    echo "     $BIN isn't on your PATH yet. To fix it for new Terminal windows:"
    echo "       echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
    ;;
esac

if [ -f "$GS_CONFIG" ]; then
  echo "ok   config: keeping $GS_CONFIG"
else
  mkdir -p "$(dirname "$GS_CONFIG")"
  cat "$GS_HOME/config.env.example" >"$GS_CONFIG"
  echo "ok   config: created $GS_CONFIG"
fi
export GS_CONFIG
. "$GS_HOME/scripts/wine-env.sh"

# The engine.
if [ -x "$GS_RUNTIME/Wine/bin/wine" ]; then
  echo "ok   engine: keeping $GS_RUNTIME"
else
  [ "$(basename "$GS_RUNTIME")" = Libraries ] || die "GS_RUNTIME in $GS_CONFIG should end in /Libraries"
  dir=$(dirname "$GS_RUNTIME")
  mkdir -p "$dir"
  download="$dir/.Libraries.tar.gz.download"
  trap 'rm -f "$download"' EXIT
  echo "...  downloading the engine (about 480 MB)"
  curl -fL --progress-bar -o "$download" "$ENGINE_URL" || die "the download failed; run this again to retry"
  sum=$(shasum -a 256 "$download" | cut -d' ' -f1)
  [ "$sum" = "$ENGINE_SHA256" ] || die "the engine download doesn't match its SHA-256 (got $sum), so it wasn't used"
  tar -xzf "$download" -C "$dir"
  rm -f "$download"
  [ -x "$GS_RUNTIME/Wine/bin/wine" ] || die "the engine unpacked, but $GS_RUNTIME/Wine/bin/wine isn't there"
  echo "ok   engine: $GS_RUNTIME"
fi

# Apple's D3DMetal: its external/ framework and dylib, and its Wine modules over the engine's (the PE forwarders in
# x86_64-windows and the .so links in x86_64-unix, which point into external/). Wine's own files are kept in
# wine-originals/ the first time each is replaced, and the ones D3DMetal adds are listed in wine-originals/added,
# so --remove-d3dmetal can put the engine back as it was, however many times D3DMetal was copied in.
LIB="$GS_RUNTIME/Wine/lib"
ORIGINALS="$(dirname "$GS_RUNTIME")/wine-originals"
SYSTEM32="$WINEPREFIX/drive_c/windows/system32"
exists() { [ -e "$1" ] || [ -L "$1" ]; }
# A DLL that Wine (or Apple, whose D3DMetal DLLs are marked the same way) built: it, or the placeholder a new bottle
# gets, has "Wine builtin DLL" / "Wine placeholder DLL" at byte 64. DXVK's and DXMT's DLLs don't.
wine_made() { [ -f "$1" ] && dd if="$1" bs=1 skip=64 count=32 2>/dev/null | LC_ALL=C grep -aqE '^Wine (builtin|placeholder) DLL'; }
copy() { # SRC DEST: a file or folder, or a link as a link (ditto would copy what it points to)
  rm -rf "$2"
  if [ -L "$1" ]; then ln -s "$(readlink "$1")" "$2"; else ditto "$1" "$2"; fi
}
if [ "$REMOVE_D3DMETAL" = 1 ]; then
  [ -d "$ORIGINALS" ] || die "D3DMetal isn't installed in this engine (no $ORIGINALS)"
  for arch in x86_64-windows x86_64-unix; do
    for f in "$ORIGINALS/$arch"/*; do
      exists "$f" || continue
      copy "$f" "$LIB/wine/$arch/$(basename "$f")"
    done
  done
  if [ -f "$ORIGINALS/added" ]; then
    while read -r added; do rm -f "$LIB/wine/$added"; done <"$ORIGINALS/added"
  fi
  # The bottle's own copies of Apple's DLLs: back to Wine's, or gone where Wine has none.
  for f in "$ORIGINALS"/x86_64-windows/* $(sed -n 's#^x86_64-windows/##p' "$ORIGINALS/added" 2>/dev/null); do
    name=$(basename "$f")
    wine_made "$SYSTEM32/$name" || continue
    if [ -f "$LIB/wine/x86_64-windows/$name" ]; then
      copy "$LIB/wine/x86_64-windows/$name" "$SYSTEM32/$name"
    else
      rm -f "$SYSTEM32/$name"
    fi
  done
  rm -rf "$LIB/external/D3DMetal.framework" "$LIB/external/libd3dshared.dylib" "$ORIGINALS"
  echo "ok   D3DMetal removed; Wine's own Direct3D is back"
fi
if [ -n "$D3DMETAL" ]; then
  # The arm64 engine (arm64/) has no x86_64 side; copying one in would mix two engines.
  [ -d "$LIB/wine/x86_64-windows" ] || die "--d3dmetal only works with the Rosetta engine, and $GS_RUNTIME isn't one"
  if [ -d "$D3DMETAL/redist/lib" ]; then src="$D3DMETAL/redist/lib"; else src="$D3DMETAL"; fi
  for need in external/D3DMetal.framework external/libd3dshared.dylib wine/x86_64-windows wine/x86_64-unix; do
    exists "$src/$need" || die "$D3DMETAL doesn't look like Apple's evaluation environment (no redist/lib/$need)"
  done
  mkdir -p "$LIB/external"
  copy "$src/external/D3DMetal.framework" "$LIB/external/D3DMetal.framework"
  copy "$src/external/libd3dshared.dylib" "$LIB/external/libd3dshared.dylib"
  mkdir -p "$ORIGINALS"
  touch "$ORIGINALS/added"
  for arch in x86_64-windows x86_64-unix; do
    mkdir -p "$ORIGINALS/$arch"
    for f in "$src/wine/$arch"/*; do
      exists "$f" || continue
      name=$(basename "$f")
      # Apple's DLSS-to-MetalFX bridge ships under another name; games load nvngx.dll (Apple's Read Me: rename it).
      case "$name" in nvngx-on-metalfx.*) name="nvngx.${name##*.}" ;; esac
      if ! exists "$ORIGINALS/$arch/$name" && ! grep -qx "$arch/$name" "$ORIGINALS/added"; then
        if exists "$LIB/wine/$arch/$name"; then
          copy "$LIB/wine/$arch/$name" "$ORIGINALS/$arch/$name"
        else
          echo "$arch/$name" >>"$ORIGINALS/added"
        fi
      fi
      copy "$f" "$LIB/wine/$arch/$name"
    done
  done
  echo "ok   D3DMetal installed in the engine (undo: install.sh --remove-d3dmetal)"
fi

# The bottle.
if [ -f "$WINEPREFIX/system.reg" ]; then
  echo "ok   bottle: keeping $WINEPREFIX"
else
  echo "...  creating the bottle (a minute or two; windows may flash up)"
  mkdir -p "$WINEPREFIX"
  # Wine and MoltenVK report a lot while a bottle starts; keep it out of the way.
  gs_clean_env wine wineboot >>"$LOG" 2>&1 || die "creating the bottle failed; see $LOG"
  wineserver -w
  echo "ok   bottle: $WINEPREFIX"
fi

# A bottle has its own copies of Wine's DLLs in system32, and Wine loads those, so D3DMetal's have to go there too
# (frankea/Whisky#463: games failed on copies left from an older D3DMetal). Anything Wine or Apple didn't build, such
# as DXVK's d3d11.dll for Steam, stays.
if [ -d "$ORIGINALS" ]; then
  for f in "$ORIGINALS"/x86_64-windows/* $(sed -n 's#^x86_64-windows/##p' "$ORIGINALS/added" 2>/dev/null); do
    name=$(basename "$f")
    [ -f "$LIB/wine/x86_64-windows/$name" ] || continue
    if [ ! -e "$SYSTEM32/$name" ] || wine_made "$SYSTEM32/$name"; then
      mkdir -p "$SYSTEM32"
      copy "$LIB/wine/x86_64-windows/$name" "$SYSTEM32/$name"
    fi
  done
  echo "ok   bottle: D3DMetal's DLLs are up to date"
fi

# Steam's web helper draws with DXVK; everything else keeps the defaults. Per program, never bottle-wide: a global
# d3d11 / dxgi override breaks either Steam or the games.
for dll in d3d11 d3d10core; do
  cp "$GS_RUNTIME/DXVK/x64/$dll.dll" "$WINEPREFIX/drive_c/windows/system32/"
  # The experimental arm64 engine (arm64/) runs no 32-bit programs and ships no 32-bit DXVK.
  [ ! -d "$GS_RUNTIME/DXVK/x32" ] || cp "$GS_RUNTIME/DXVK/x32/$dll.dll" "$WINEPREFIX/drive_c/windows/syswow64/"
  gs_clean_env wine reg add 'HKCU\Software\Wine\AppDefaults\steamwebhelper.exe\DllOverrides' /v $dll /t REG_SZ \
    /d native /f >>"$LOG" 2>&1 || die "setting up Steam's window failed; see $LOG"
done
# With Apple's dxgi under DXVK's d3d11 that window is black (2026-12-19, D3DMetal 4.0 beta 4), so the helper gets Wine's
# own, next to it, with Wine's marker blanked: Wine would load the engine's for a DLL that has it. And no nvapi64:
# Apple's crashes the helper when the dxgi isn't Apple's too.
CEF="$WINEPREFIX/drive_c/Program Files (x86)/Steam/bin/cef/cef.win64"
HELPER='HKCU\Software\Wine\AppDefaults\steamwebhelper.exe\DllOverrides'
if [ -f "$ORIGINALS/x86_64-windows/dxgi.dll" ] && [ -d "$CEF" ]; then
  copy "$ORIGINALS/x86_64-windows/dxgi.dll" "$CEF/dxgi.dll"
  dd if=/dev/zero of="$CEF/dxgi.dll" bs=1 seek=64 count=32 conv=notrunc 2>/dev/null
  gs_clean_env wine reg add "$HELPER" /v dxgi /t REG_SZ /d native /f >>"$LOG" 2>&1 &&
    gs_clean_env wine reg add "$HELPER" /v nvapi64 /t REG_SZ /d "" /f >>"$LOG" 2>&1 ||
    die "setting up Steam's window failed; see $LOG"
elif [ "$REMOVE_D3DMETAL" = 1 ]; then
  rm -f "$CEF/dxgi.dll"
  for dll in dxgi nvapi64; do gs_clean_env wine reg delete "$HELPER" /v $dll /f >>"$LOG" 2>&1 || true; done
elif [ -d "$ORIGINALS" ]; then
  echo "     D3DMetal is in the engine: once Steam is installed, run this again or its window will be black"
fi
pgrep -qf 'steam\.exe' || wineserver -w
echo "ok   Steam's window set up to draw with DXVK"

if [ ! -f "$WINEPREFIX/drive_c/Program Files (x86)/Steam/steam.exe" ]; then
  echo
  echo "Next: gs steam (it installs Steam in the bottle, then starts it)"
fi
