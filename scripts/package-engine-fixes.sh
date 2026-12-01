#!/bin/sh
# Check the modules build-engine-fixes.sh installed into an engine, then pack them for release:
#   scripts/package-engine-fixes.sh WINE_ROOT OUTDIR [SOURCE_REF]
# WINE_ROOT is the engine's Wine folder (…/Libraries/Wine). SOURCE_REF names the commit of this repo that built
# them (CI passes $GITHUB_SHA). Writes OUTDIR/engine-fixes-<runtime tag>.tar.gz and its .sha256.
# Checks: winecoreaudio.so is x86_64 and exports exactly what the engine's original (.orig) does, and the engine's own
# winebus.so has SDL (built into the runtime since runtime-v4.9.0; this used to ship a rebuilt one).
set -eu
GS_HOME="$(cd "$(dirname "$(realpath "$0")")/.." && pwd)"
WINE_ROOT=$1 OUT=$2 REF=${3:-$(git -C "$GS_HOME" rev-parse HEAD 2>/dev/null || echo unknown)}
UNIX="$WINE_ROOT/lib/wine/x86_64-unix"
pin() { sed -n "s/^$1=\([^ ]*\).*/\1/p" "$GS_HOME/scripts/build-engine-fixes.sh"; }
RUNTIME_TAG=$(pin RUNTIME_TAG) RUNTIME_SHA256=$(pin RUNTIME_SHA256)
WINECX_COMMIT=$(pin WINECX_COMMIT) GPTK_COMMIT=$(pin GPTK_COMMIT)
REPO_URL="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-OWNER/mac-game-streaming}"

fail() { echo "package-engine-fixes: $*" >&2; exit 1; }
exports() { nm -gU "$1" | awk '{print $NF}' | sort; }
m=winecoreaudio.so
[ -f "$UNIX/$m.orig" ] || fail "$UNIX/$m.orig missing: was build-engine-fixes.sh run on this engine?"
[ "$(lipo -archs "$UNIX/$m")" = x86_64 ] || fail "$m is not x86_64"
mkdir -p "$OUT"
exports "$UNIX/$m" >"$OUT/.exports.new"; exports "$UNIX/$m.orig" >"$OUT/.exports.orig"
cmp -s "$OUT/.exports.new" "$OUT/.exports.orig" || { diff "$OUT/.exports.orig" "$OUT/.exports.new" >&2; fail "$m exports differ from the original"; }
echo "ok $m: x86_64, $(wc -l <"$OUT/.exports.new" | tr -d ' ') exports match the original"
# The engine's own controller support, which nothing here replaces any more: a runtime without it needs the
# winebus rebuild back (see build-engine-fixes.sh's history).
strings "$UNIX/winebus.so" | grep -q 'libSDL2-2.0.0.dylib' || fail "the engine's winebus.so has no SDL: controllers won't work"
[ -f "$WINE_ROOT/lib/libSDL2-2.0.0.dylib" ] || fail "the engine ships no libSDL2-2.0.0.dylib"
echo "ok the engine's winebus.so has SDL and ships libSDL2"

NAME="engine-fixes-$RUNTIME_TAG"
STAGE="$OUT/$NAME"
mkdir -p "$STAGE/Wine/lib/wine/x86_64-unix"
cp "$UNIX/winecoreaudio.so" "$STAGE/Wine/lib/wine/x86_64-unix/"
cat >"$STAGE/README.md" <<TXT
# Engine fixes for dappermint/winecx-gptk $RUNTIME_TAG

For that runtime release only (Libraries.tar.gz, sha256 \`$RUNTIME_SHA256\`): the modules link against its ntdll.so.

- \`Wine/lib/wine/x86_64-unix/winecoreaudio.so\`: render buffer of half Wine's period, which fixes crackling audio.

The runtime's own winebus.so already has SDL controller support, so it isn't replaced.

Install: keep the original once, then copy the \`Wine\` folder over the runtime's \`Libraries/Wine\`:
\`cp -p "\$LIB/Wine/lib/wine/x86_64-unix/winecoreaudio.so" "\$LIB/Wine/lib/wine/x86_64-unix/winecoreaudio.so.orig"\`
with \`LIB\` set to the runtime's \`Libraries\` folder. Quit every Wine program first.

License: \`winecoreaudio.so\` is GPL-3.0: Wine's LGPL-2.1-or-later code with Bridgeplay's GPL-3.0 render-buffer patch.

Sources:
- Wine: https://github.com/dappermint/winecx at \`$WINECX_COMMIT\`, plus https://github.com/dappermint/winecx-gptk
  \`patches/\` at \`$GPTK_COMMIT\` (the runtime's own series), plus \`patches/winecoreaudio-render-buffer.patch\`
- Build script and patch: $REPO_URL at \`$REF\` (\`scripts/build-engine-fixes.sh\`)
TXT
tar -C "$OUT" -czf "$OUT/$NAME.tar.gz" "$NAME"
(cd "$OUT" && shasum -a 256 "$NAME.tar.gz" >"$NAME.tar.gz.sha256")
echo "packed $OUT/$NAME.tar.gz"
