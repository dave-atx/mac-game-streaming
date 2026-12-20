#!/bin/sh
# Assembles an arm64 runtime laid out like winecx-gptk's Libraries folder, so GS_RUNTIME can point at it:
#   Wine/          from build-wine.sh, with FEX, DXMT's winemetal, Wine Mono and the dylibs Wine dlopens
#   DXMT/x64/      DXMT's ARM64X d3d11 / dxgi / d3d10core, which x86_64 games load as ARM64EC. Named x64
#                  because that's the folder gs d3d and the examples copy from.
#   DXVK/x64/      Gcenx's x86_64 DXVK for Steam's web helper, as in winecx-gptk. No x32: nothing 32-bit runs.
#
# Usage: arm64/package.sh WINE_OUT FEX_OUT LIBRARIES
set -eu
WINE_OUT=${1:?usage: package.sh WINE_OUT FEX_OUT LIBRARIES}
FEX_OUT=${2:?usage: package.sh WINE_OUT FEX_OUT LIBRARIES}
OUT=${3:?usage: package.sh WINE_OUT FEX_OUT LIBRARIES}
. "$(dirname "$(realpath "$0")")/toolchain.sh"
BREW=$(brew --prefix)

rm -rf "$OUT"
mkdir -p "$OUT"
ditto "$WINE_OUT/Wine" "$OUT/Wine"
LIB="$OUT/Wine/lib"
UNIX="$LIB/wine/aarch64-unix"
WIN="$LIB/wine/aarch64-windows"

echo "== FEX"
cp "$FEX_OUT/aarch64-windows/libarm64ecfex.dll" "$WIN/"
cp "$FEX_OUT/aarch64-unix/libarm64ecfex.so" "$UNIX/"

echo "== DXMT $DXMT_VERSION"
tarball="$ARM64_WORK/src/dxmt-$DXMT_VERSION.tar.gz"
fetch "https://github.com/3Shain/dxmt/releases/download/$DXMT_VERSION/dxmt-$DXMT_VERSION.tar.gz" "$DXMT_SHA256" "$tarball"
x="$ARM64_WORK/build/dxmt-$DXMT_VERSION"
rm -rf "$x"
mkdir -p "$x"
tar -xzf "$tarball" -C "$x"
x="$x/$DXMT_VERSION"
# winemetal is a builtin with a unix half, so it goes in Wine's own folders, marker and all.
cp "$x/aarch64-windows/winemetal.dll" "$WIN/"
cp "$x/aarch64-unix/winemetal.so" "$UNIX/"
mkdir -p "$OUT/DXMT/x64"
for dll in d3d11 dxgi d3d10core; do
  cp "$x/aarch64-windows/$dll.dll" "$OUT/DXMT/x64/"
  # gs d3d loads these as native DLLs next to the game, and Wine refuses a DLL marked builtin under a
  # native-only override, so put back the DOS stub bytes the marker overwrote.
  printf '\016\037\272\016\000\264\011\315\041\270\001\114\315\041\220\220' |
    dd of="$OUT/DXMT/x64/$dll.dll" bs=1 seek=64 count=16 conv=notrunc 2>/dev/null
  if strings -a "$OUT/DXMT/x64/$dll.dll" | grep -q 'Wine builtin DLL'; then
    echo "$dll.dll still carries the builtin marker" >&2
    exit 1
  fi
done

echo "== DXVK $DXVK_VERSION"
tarball="$ARM64_WORK/src/dxvk-macOS-async-$DXVK_VERSION.tar.gz"
fetch "https://github.com/Gcenx/DXVK-macOS/releases/download/$DXVK_VERSION/dxvk-macOS-async-$DXVK_VERSION.tar.gz" \
  "$DXVK_SHA256" "$tarball"
x="$ARM64_WORK/build/dxvk-$DXVK_VERSION"
rm -rf "$x"
mkdir -p "$x" "$OUT/DXVK/x64"
tar -xzf "$tarball" -C "$x"
cp "$x/dxvk-macOS-async-$DXVK_VERSION"/x64/*.dll "$OUT/DXVK/x64/"
cp "$x/dxvk-macOS-async-$DXVK_VERSION/dxvk.conf" "$OUT/DXVK/"

echo "== Wine Mono $MONO_VERSION"
tarball="$ARM64_WORK/src/wine-mono-$MONO_VERSION-arm64.tar.xz"
fetch "https://github.com/wine-mono/wine-mono/releases/download/wine-mono-$MONO_VERSION/wine-mono-$MONO_VERSION-arm64.tar.xz" \
  "$MONO_SHA256" "$tarball"
mkdir -p "$OUT/Wine/share/wine/mono"
tar -xJf "$tarball" -C "$OUT/Wine/share/wine/mono"

echo "== dylibs"
# Wine dlopens these by leaf name. Copy each with the Homebrew libraries it links, point their links
# at @rpath, and let the unix modules' @loader_path/../../ rpath find them in Wine/lib.
links() { # DYLIB: the Homebrew and relative libraries it links, one per line
  otool -L "$1" | awk 'NR > 1 { print $1 }' | grep -E "^($BREW/|@rpath/|@loader_path/)" || true
}
copy_dylib() { # PATH: copy it and, depth first, the Homebrew libraries it links
  [ ! -e "$LIB/$(basename "$1")" ] || return 0
  cp -L "$1" "$LIB/"
  for dep in $(links "$1"); do
    case $dep in
      @*) copy_dylib "$(dirname "$1")/$(basename "$dep")" ;;
      *) copy_dylib "$dep" ;;
    esac
  done
}
copy_dylib "$BREW/opt/freetype/lib/libfreetype.6.dylib"
copy_dylib "$BREW/opt/gnutls/lib/libgnutls.30.dylib"
copy_dylib "$BREW/opt/molten-vk/lib/libMoltenVK.dylib"
for f in "$LIB"/*.dylib; do
  chmod u+w "$f"
  install_name_tool -id "@rpath/$(basename "$f")" "$f" 2>/dev/null
  for dep in $(links "$f"); do
    install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$f" 2>/dev/null
  done
  install_name_tool -add_rpath @loader_path "$f" 2>/dev/null || true
done
# A leaf-name dlopen searches the calling module's rpaths, and Wine's build gives its unix modules only their
# own folder; Wine/lib is two up, as in winecx-gptk's runtime.
for f in "$UNIX"/*.so; do
  otool -l "$f" | grep -q 'path @loader_path/\.\./\.\./ ' || install_name_tool -add_rpath @loader_path/../../ "$f"
done
# Nothing may still point into Homebrew, which the Mac running this may not have.
for f in "$LIB"/*.dylib "$UNIX"/*.so; do
  if otool -L "$f" | awk 'NR > 1 { print $1 }' | grep -q "^$BREW/"; then
    echo "$(basename "$f") still links Homebrew:" >&2
    otool -L "$f" | grep "$BREW/" >&2
    exit 1
  fi
done

echo "== sign"
# install_name_tool breaks signatures, and arm64 macOS won't load unsigned code.
find "$LIB" -maxdepth 1 -name '*.dylib' -exec codesign -f -s - {} \; 2>/dev/null
find "$UNIX" -maxdepth 1 -name '*.so' -exec codesign -f -s - {} \; 2>/dev/null

cat >"$OUT/VERSION" <<EOF
winecx $WINECX_COMMIT + arm64/patches/wine
FEX $FEX_TAG + arm64/patches/fex
DXMT $DXMT_VERSION
DXVK $DXVK_VERSION
Wine Mono $MONO_VERSION
SDL2 $SDL2_VERSION
EOF
du -sh "$OUT"
