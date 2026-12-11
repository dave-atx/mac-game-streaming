#!/bin/sh
# Builds Wine for arm64 (ARM64EC and aarch64 Windows code, an arm64 unix half) from winecx 11.23 plus
# arm64/patches/wine, and installs it to OUT/Wine with SDL2 in OUT/Wine/lib.
#
# The loader it builds is signed ad hoc and can't run Windows programs: arm64/sign.sh gives it the
# cross-architecture entitlement on the Mac that runs it.
#
# Needs Homebrew's bison, pkgconf, freetype, gnutls and molten-vk.
#
# Usage: arm64/build-wine.sh OUT   (ARM64_CONFIGURE_ONLY=1 stops after configure)
set -eu
OUT=${1:?usage: build-wine.sh OUT}
. "$(dirname "$(realpath "$0")")/toolchain.sh"
mkdir -p "$OUT"
OUT=$(realpath "$OUT")
BREW=$(brew --prefix)

echo "== SDL2 $SDL2_VERSION"
SDL2="$ARM64_WORK/build/sdl2"
if [ ! -f "$SDL2/lib/libSDL2-2.0.0.dylib" ]; then
  fetch "https://www.libsdl.org/release/SDL2-$SDL2_VERSION.tar.gz" "$SDL2_SHA256" \
    "$ARM64_WORK/src/SDL2-$SDL2_VERSION.tar.gz"
  rm -rf "$ARM64_WORK/src/SDL2-$SDL2_VERSION" "$ARM64_WORK/build/sdl2-build"
  tar -xzf "$ARM64_WORK/src/SDL2-$SDL2_VERSION.tar.gz" -C "$ARM64_WORK/src"
  cmake -S "$ARM64_WORK/src/SDL2-$SDL2_VERSION" -B "$ARM64_WORK/build/sdl2-build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$SDL2" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$ARM64_MACOS_MIN" -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF >/dev/null
  cmake --build "$ARM64_WORK/build/sdl2-build"
  cmake --install "$ARM64_WORK/build/sdl2-build" >/dev/null
fi

# Set after SDL2, whose CMake reads CC and can't take a launcher in it.
# Xcode's compilers for the unix side: llvm-mingw's clang is first on PATH and targets Windows. Called by
# path, they need SDKROOT to find the SDK, which /usr/bin's shims would otherwise supply.
SDKROOT=$(xcrun --show-sdk-path)
CC=$(xcrun -f clang)
CXX=$(xcrun -f clang++)
aarch64_CC=aarch64-w64-mingw32-clang
arm64ec_CC=arm64ec-w64-mingw32-clang
# With ccache (the workflow keeps its cache between runs), a rebuild after a patch recompiles only what
# the patch touches.
if command -v ccache >/dev/null; then
  CC="ccache $CC"
  CXX="ccache $CXX"
  aarch64_CC="ccache $aarch64_CC"
  arm64ec_CC="ccache $arm64ec_CC"
  export CCACHE_DIR="${CCACHE_DIR:-$ARM64_WORK/ccache}" CCACHE_BASEDIR="$ARM64_WORK"
  export CCACHE_MAXSIZE="${CCACHE_MAXSIZE:-4G}"
  ccache -z >/dev/null
fi
export SDKROOT CC CXX aarch64_CC arm64ec_CC

echo "== Wine sources"
SRC="$ARM64_WORK/src/winecx"
if [ ! -d "$SRC/.git" ]; then
  git init -q "$SRC"
  git -C "$SRC" remote add origin "$WINECX_REPO"
fi
git -C "$SRC" fetch -q --depth 1 origin "$WINECX_COMMIT"
git -C "$SRC" checkout -q -f --detach FETCH_HEAD
git -C "$SRC" clean -q -fdx
git -C "$SRC" -c user.name=build -c user.email=build@localhost am -q "$ARM64_DIR"/patches/wine/*.patch

echo "== configure"
B="$ARM64_WORK/build/wine"
rm -rf "$B"
mkdir -p "$B"
cd "$B"
# macOS's bison is 2.3 and Wine needs 3.
export PATH="$BREW/opt/bison/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET="$ARM64_MACOS_MIN"
export PKG_CONFIG_PATH="$BREW/opt/freetype/lib/pkgconfig:$BREW/opt/gnutls/lib/pkgconfig"
export LDFLAGS="-L$BREW/opt/molten-vk/lib"
# Wine dlopens these by leaf name, and finds the copies package.sh puts in Wine/lib through the unix
# modules' rpath, as the x86_64 runtime does.
export ac_cv_lib_soname_freetype=libfreetype.6.dylib
export ac_cv_lib_soname_gnutls=libgnutls.30.dylib
export ac_cv_lib_soname_MoltenVK=libMoltenVK.dylib
export ac_cv_lib_soname_SDL2=libSDL2-2.0.0.dylib
export SDL2_CFLAGS="-I$SDL2/include/SDL2"
# No gstreamer or ffmpeg yet: Mass Effect's videos are Bink. Add them if a game needs Media Foundation.
"$SRC/configure" --enable-archs=arm64ec,aarch64 --disable-tests \
  --without-x --without-wayland --without-gstreamer --without-ffmpeg \
  --without-oss --without-alsa --without-pulse --without-sane --without-usb --without-v4l2 \
  --without-pcap --without-capi --without-opencl --without-cups \
  --prefix=/opt/wine >configure.out 2>&1 || {
    tail -40 configure.out
    exit 1
  }
# configure only warns when an optional library is missing, and the runtime then ships without it.
for want in SONAME_LIBFREETYPE SONAME_LIBGNUTLS SONAME_LIBMOLTENVK SONAME_LIBSDL2; do
  grep -q "^#define $want " include/config.h || {
    echo "configure found no ${want#SONAME_LIB}" >&2
    exit 1
  }
done

# A quick check of a configure change, without the hour of make.
[ -z "${ARM64_CONFIGURE_ONLY:-}" ] || exit 0

echo "== make"
ncpu=$(sysctl -n hw.logicalcpu)
make -j"$((ncpu + ncpu / 2))" >make.out 2>&1 || {
  grep -E 'error|Error' make.out | tail -40
  exit 1
}
if command -v ccache >/dev/null; then ccache -s | grep -E -i 'hits|misses|cache size'; fi

echo "== install"
rm -rf "$B/stage" "$OUT/Wine"
make install DESTDIR="$B/stage" >/dev/null
mv "$B/stage/opt/wine" "$OUT/Wine"
rm -rf "$OUT/Wine/include" "$OUT/Wine/share/man"
find "$OUT/Wine/lib/wine" -name '*.a' -delete
cp "$SDL2/lib/libSDL2-2.0.0.dylib" "$OUT/Wine/lib/"
# The build signs wine.app ad hoc with the entitlement, and macOS kills a program that claims it without
# a profile. Leave it plainly ad hoc until sign.sh signs it properly; --version runs either way.
find "$OUT/Wine/lib/wine/aarch64-unix" -maxdepth 1 -name '*.app' -exec codesign -f -s - {} \; 2>/dev/null
"$OUT/Wine/bin/wine" --version
