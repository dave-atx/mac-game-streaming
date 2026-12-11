# Sourced by the arm64 build scripts: pins, work folder and the llvm-mingw toolchain.
# shellcheck shell=sh

ARM64_DIR=$(dirname "$(realpath "$0")")
# shellcheck source=arm64/versions.env
. "$ARM64_DIR/versions.env"

# Sources, toolchains and build trees: about 10 GB for Wine. Not inside the repo.
ARM64_WORK="${ARM64_WORK:-$HOME/Library/Caches/mac-game-streaming/arm64}"
mkdir -p "$ARM64_WORK/src" "$ARM64_WORK/toolchains" "$ARM64_WORK/build"

if [ "$(uname -m)" != arm64 ]; then
  echo "the arm64 runtime builds natively on Apple silicon" >&2
  exit 1
fi

# Fetch a file once and check it against its pinned hash.
fetch() { # URL SHA256 DEST
  if [ ! -f "$3" ]; then
    curl -fsSL "$1" -o "$3.part"
    mv "$3.part" "$3"
  fi
  [ -z "$2" ] || echo "$2  $3" | shasum -a 256 -c - >/dev/null
}

LLVM_MINGW="$ARM64_WORK/toolchains/llvm-mingw-$LLVM_MINGW_VERSION-ucrt-macos-universal"
if [ ! -x "$LLVM_MINGW/bin/arm64ec-w64-mingw32-clang" ]; then
  echo "== llvm-mingw $LLVM_MINGW_VERSION"
  fetch "https://github.com/mstorsjo/llvm-mingw/releases/download/$LLVM_MINGW_VERSION/$(basename "$LLVM_MINGW").tar.xz" "" \
    "$LLVM_MINGW.tar.xz"
  tar -xJf "$LLVM_MINGW.tar.xz" -C "$ARM64_WORK/toolchains"
  rm "$LLVM_MINGW.tar.xz"
fi
export PATH="$LLVM_MINGW/bin:$PATH"
