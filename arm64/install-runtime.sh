#!/bin/sh
# Installs the arm64 runtime the "arm64 runtime" workflow built, where GS_RUNTIME points, and signs its
# loader (arm64/sign.sh). The runtime already there is kept as Libraries.previous until the next install.
#
# Run it with the arm64 config: GS_CONFIG=~/.config/mac-game-streaming/arm64.env arm64/install-runtime.sh
#
# Usage: arm64/install-runtime.sh [RUN_ID]   (default: the newest successful run on the arm64 branch)
set -eu
GS_HOME=$(cd "$(dirname "$(realpath "$0")")/.." && pwd)
# shellcheck source=scripts/wine-env.sh
. "$GS_HOME/scripts/wine-env.sh"
die() {
  echo "install-runtime: $*" >&2
  exit 1
}
[ "$(basename "$GS_RUNTIME")" = Libraries ] || die "GS_RUNTIME in $GS_CONFIG should end in /Libraries"
# Replacing a runtime under a running bottle would pull Wine's files out from under it.
if pgrep -qf "$GS_RUNTIME/Wine/bin/wineserver"; then die "this runtime's bottle is running; quit it first"; fi
command -v gh >/dev/null || die "needs the GitHub CLI (brew install gh), signed in"

cd "$GS_HOME"
run=${1:-$(gh run list --workflow arm64.yml --branch arm64 --status success --limit 1 \
  --json databaseId --jq '.[0].databaseId')}
[ -n "$run" ] || die "no successful run of the arm64 runtime workflow yet"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
echo "...  downloading the runtime from run $run"
gh run download "$run" --name runtime-arm64 --dir "$tmp"
dir=$(dirname "$GS_RUNTIME")
mkdir -p "$dir"
tar -xzf "$tmp/Libraries.tar.gz" -C "$tmp"
[ -x "$tmp/Libraries/Wine/bin/wine" ] || die "the download has no Libraries/Wine/bin/wine"

rm -rf "$dir/Libraries.previous"
[ ! -d "$GS_RUNTIME" ] || mv "$GS_RUNTIME" "$dir/Libraries.previous"
mv "$tmp/Libraries" "$GS_RUNTIME"
echo "ok   runtime: $GS_RUNTIME"
sed 's/^/     /' "$GS_RUNTIME/VERSION"
"$GS_HOME/arm64/sign.sh" "$GS_RUNTIME"
