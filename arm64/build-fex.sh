#!/bin/sh
# Builds FEX's ARM64EC emulator (libarm64ecfex.dll, for x86_64 programs) and its unix half, from FEX
# plus arm64/patches/fex, into OUT/aarch64-windows and OUT/aarch64-unix.
#
# 32-bit programs would need libwow64fex.dll as well; nothing in the Mass Effect chain is 32-bit yet.
#
# Usage: arm64/build-fex.sh OUT
set -eu
OUT=${1:?usage: build-fex.sh OUT}
. "$(dirname "$(realpath "$0")")/toolchain.sh"
mkdir -p "$OUT"
OUT=$(realpath "$OUT")

echo "== FEX sources"
SRC="$ARM64_WORK/src/fex"
rm -rf "$SRC"
git clone -q --depth 1 --branch "$FEX_TAG" --recurse-submodules --shallow-submodules "$FEX_REPO" "$SRC"
git -C "$SRC" -c user.name=build -c user.email=build@localhost am -q "$ARM64_DIR"/patches/fex/*.patch

echo "== libarm64ecfex.dll"
B="$ARM64_WORK/build/fex-arm64ec"
rm -rf "$B"
# The toolchain file builds every target with llvm-mingw; keep the host's flags out of it.
env -u CFLAGS -u CXXFLAGS -u LDFLAGS -u SDKROOT -u MACOSX_DEPLOYMENT_TARGET \
  cmake -S "$SRC" -B "$B" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$SRC/Data/CMake/toolchain_mingw.cmake" -DMINGW_TRIPLE=arm64ec-w64-mingw32 \
  -DCMAKE_BUILD_TYPE=Release -DENABLE_LTO=FALSE -DENABLE_CCACHE=FALSE \
  -DBUILD_TESTING=FALSE -DBUILD_FEXCONFIG=FALSE -DENABLE_JEMALLOC_GLIBC_ALLOC=FALSE \
  -DTUNE_ARCH=generic -DTUNE_CPU=none -DCMAKE_INSTALL_PREFIX="$B/install" >"$B.cmake.out" 2>&1 || {
    tail -30 "$B.cmake.out"
    exit 1
  }
ninja -C "$B" >"$B.ninja.out" 2>&1 || {
  grep -E 'error' "$B.ninja.out" | tail -30
  exit 1
}
ninja -C "$B" install >/dev/null
mkdir -p "$OUT/aarch64-windows" "$OUT/aarch64-unix"
cp "$B/install/lib/libarm64ecfex.dll" "$OUT/aarch64-windows/"

echo "== libarm64ecfex.so"
# FEX's own CMake for this links Linux's librt; the one source file is all it needs. xcrun, because
# llvm-mingw's clang++ is first on PATH and has no macOS headers.
xcrun clang++ -std=c++20 -O2 -shared -fPIC -arch arm64 -mmacosx-version-min="$ARM64_MACOS_MIN" \
  -I"$SRC/Source/Windows/UnixLib" "$SRC/Source/Windows/UnixLib/FEXUnixLib.cpp" \
  -o "$OUT/aarch64-unix/libarm64ecfex.so"
ls -l "$OUT"/aarch64-*/*
