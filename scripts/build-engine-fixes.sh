#!/bin/sh
# Rebuild the free engine's winecoreaudio.so from its exact source, plus
# patches/winecoreaudio-render-buffer.patch (audio crackling), and install it. The original is kept as
# winecoreaudio.so.orig; the install swaps files atomically so a running Wine is unharmed.
#
# The exact source is dappermint/winecx at the release's winecx commit with winecx-gptk's own patches/ series
# applied in order, as the runtime's CI does. Building from bare winecx would drop that series' winecoreaudio
# changes (0005 moves streams to a new default output device).
#
# Until runtime-v4.8.1 this also rebuilt winebus.so with SDL, since the runtime's had none ("SDL support not
# compiled in!"). From runtime-v4.9.0 the runtime ships winebus.so with SDL and libSDL2 itself.
#
# Needs: Xcode CLT, Homebrew bison and mingw-w64 (`brew install bison mingw-w64`) (Wine's configure requires a PE
# compiler even though only unix objects are built).
set -eu
GS_HOME="$(cd "$(dirname "$(realpath "$0")")/.." && pwd)"
. "$GS_HOME/scripts/wine-env.sh"

# The engine release this fix is built for; its own modules must match, since winecoreaudio.so links against the
# runtime's ntdll.so. CI downloads this release and checks the hash.
# Read with sed by the engine-fixes workflow and package-engine-fixes.sh.
# shellcheck disable=SC2034
RUNTIME_TAG=runtime-v4.9.0
# shellcheck disable=SC2034
RUNTIME_SHA256=9842da3ec082536a8b872dced01575eeb67fab42a2834bf9b00db82bdeba1717
WINECX_COMMIT=aa8cf4ad623fcd7ae7b822bbba7a147bd96b4f27   # runtime-v4.9.0 release notes ("winecx")
GPTK_COMMIT=a3346710023b42fd169409b8c43e202cb9fafcbc     # runtime-v4.9.0 release notes ("built from")
BUILD="${BUILD:-$HOME/Library/Caches/mac-game-streaming/engine-build}"
WINE_ROOT="$GS_RUNTIME/Wine"
UNIX="$WINE_ROOT/lib/wine/x86_64-unix"
export MACOSX_DEPLOYMENT_TARGET=26.0
mkdir -p "$BUILD" && cd "$BUILD"

fetch() {  # dir url commit
  [ -d "$1/.git" ] || { git init -q "$1" && git -C "$1" remote add origin "$2"; }
  git -C "$1" fetch -q --depth 1 origin "$3"
  git -C "$1" checkout -q -f FETCH_HEAD
  git -C "$1" clean -qfdx
}
fetch winecx https://github.com/dappermint/winecx.git "$WINECX_COMMIT"
fetch winecx-gptk https://github.com/dappermint/winecx-gptk.git "$GPTK_COMMIT"
for p in winecx-gptk/patches/*.patch; do
  [ -e "$p" ] || break
  git -C winecx apply "$BUILD/$p"
done
# Render buffer = half Wine's period, so CoreAudio pulls never outrun what the game queued
# (from raymondchins/Bridgeplay winecoreaudio-patch, verified there against crackling).
git -C winecx apply "$GS_HOME/patches/winecoreaudio-render-buffer.patch"

# A configure tree from other sources would build stale objects: start over when the pins change.
SOURCE="$WINECX_COMMIT $GPTK_COMMIT"
[ "$(cat wine-build/.source 2>/dev/null)" = "$SOURCE" ] || rm -rf wine-build
mkdir -p wine-build && cd wine-build
if [ ! -f Makefile ]; then
  PATH="$(brew --prefix bison)/bin:$PATH" ac_cv_func_pipe2=no arch -x86_64 ../winecx/configure \
    --host=x86_64-apple-darwin24 --enable-win64 --enable-archs=x86_64 --disable-tests \
    --without-x --without-wayland --without-oss --without-alsa --without-pulse --without-sane \
    --without-usb --without-v4l2 --without-pcap --without-capi --without-opencl --without-cups \
    --without-freetype --without-gstreamer --without-ffmpeg --without-gnutls --without-krb5 \
    --without-netapi --without-gphoto --without-vulkan --without-inotify --without-sdl \
    CC="/usr/bin/clang -arch x86_64" CXX="/usr/bin/clang++ -arch x86_64" \
    CFLAGS="-O3 -Wno-error=implicit-function-declaration" >../configure.log
  echo "$SOURCE" >.source
fi
PATH="$(brew --prefix bison)/bin:$PATH" arch -x86_64 make -j8 \
  dlls/winecoreaudio.drv/authorization.o dlls/winecoreaudio.drv/coreaudio.o dlls/winecoreaudio.drv/coremidi.o

/usr/bin/clang -arch x86_64 -o winecoreaudio.so -dynamiclib -install_name @rpath/winecoreaudio.so -Wl,-rpath,@loader_path/ \
  dlls/winecoreaudio.drv/authorization.o dlls/winecoreaudio.drv/coreaudio.o dlls/winecoreaudio.drv/coremidi.o \
  "$UNIX/ntdll.so" -framework CoreFoundation -framework CoreAudio -framework AudioUnit -framework AudioToolbox \
  -framework CoreMIDI -framework AppKit -framework AVFoundation
install_name_tool -add_rpath @loader_path/../../ winecoreaudio.so
codesign -fs - winecoreaudio.so

install_atomically() {  # src dst
  [ -f "$2.orig" ] || [ ! -f "$2" ] || cp -p "$2" "$2.orig"
  cp "$1" "$2.new" && mv -f "$2.new" "$2"
}
install_atomically winecoreaudio.so "$UNIX/winecoreaudio.so"
echo "installed winecoreaudio.so (render buffer) into $WINE_ROOT"
