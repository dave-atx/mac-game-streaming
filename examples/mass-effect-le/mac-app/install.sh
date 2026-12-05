#!/bin/sh
# Build the ME LE Mac app (launcher.applescript) and put it in /Applications, or in $1.
# Re-run after moving this repo: the app holds the repo's path.
# The icon is taken from your installed game (MassEffectLauncher.exe), so the repo carries no game art.
set -eu
HERE="$(cd "$(dirname "$(realpath "$0")")" && pwd)"
GS_HOME="$(cd "$HERE/../../.." && pwd)"
. "$GS_HOME/scripts/wine-env.sh"
DEST="${1:-/Applications}/Mass Effect Legendary Edition.app"
LAUNCHER_EXE="$WINEPREFIX/drive_c/Program Files (x86)/Steam/steamapps/common/Mass Effect Legendary Edition/Game/Launcher/MassEffectLauncher.exe"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

sed "s|@GS_HOME@|$GS_HOME|" "$HERE/launcher.applescript" >"$TMP/launcher.applescript"
# -s: stay open, so the app can watch the game and handle Quit.
osacompile -s -o "$TMP/app.app" "$TMP/launcher.applescript"
plutil -replace CFBundleIdentifier -string "local.mac-game-streaming.mass-effect-le" "$TMP/app.app/Contents/Info.plist"
plutil -replace CFBundleName -string "Mass Effect Legendary Edition" "$TMP/app.app/Contents/Info.plist"

# Icon: the exe's largest image (256 px), scaled into an iconset. The applet's icon file is applet.icns.
if fmt=$(python3 -I "$HERE/exeicon.py" "$LAUNCHER_EXE" "$TMP/icon.img" 2>/dev/null) &&
  sips -s format png "$TMP/icon.img" --out "$TMP/icon.png" >/dev/null 2>&1; then
  mkdir "$TMP/icon.iconset"
  for size in 16 32 128 256; do
    sips -z $size $size "$TMP/icon.png" --out "$TMP/icon.iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    [ $double -le 256 ] && sips -z $double $double "$TMP/icon.png" --out "$TMP/icon.iconset/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns -o "$TMP/app.app/Contents/Resources/applet.icns" "$TMP/icon.iconset"
  # osacompile also ships the generic icon in Assets.car, named by CFBundleIconName, which macOS prefers over
  # CFBundleIconFile. Drop both so applet.icns is used.
  rm -f "$TMP/app.app/Contents/Resources/Assets.car"
  plutil -remove CFBundleIconName "$TMP/app.app/Contents/Info.plist"
  echo "icon from MassEffectLauncher.exe ($fmt)"
else
  echo "couldn't read the icon from $LAUNCHER_EXE, keeping the default"
fi

codesign --force --sign - "$TMP/app.app"
rm -rf "$DEST"
mv "$TMP/app.app" "$DEST"
echo "installed $DEST"
