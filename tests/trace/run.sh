#!/bin/sh
# Runs the scripts against stand-in wine / wineserver / cp / pgrep / osascript (tests/trace/shim) in a fake HOME, and
# compares the commands they would have run with tests/trace/expected/. No Wine, game or display needed.
#   tests/trace/run.sh            check
#   tests/trace/run.sh --update   rewrite expected/ after an intended change (review the diff)
set -u
# Same sort order (find | sort, ls) on every machine.
export LC_ALL=C
HERE="$(cd "$(dirname "$0")" && pwd)"
# On Linux (CI), stand-ins for the macOS tools the scripts use: BSD sed -i '', ditto, shasum, and uname -m (arm64).
COMPAT=""
[ "$(uname)" = Darwin ] || COMPAT="$HERE/compat:"
PATH="$COMPAT$PATH"
REPO="$(cd "$HERE/../.." && pwd)"
EX="$REPO/examples/mass-effect-le"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/gs-trace.XXXXXX")"
UPDATE=0
[ "${1:-}" = --update ] && UPDATE=1
FAIL=0

STEAM="$WORK/home/prefix/drive_c/Program Files (x86)/Steam"
VDF="$STEAM/userdata/1/config/localconfig.vdf"
mkdir -p "$(dirname "$VDF")" "$WORK/tmp"
CONFIG="$WORK/home/prefix/drive_c/Program Files (x86)/Steam/steamapps/common/Mass Effect Legendary Edition/Game"
# ME1's settings file has CRLF line endings, a MonitorIndex and both ResX / ResY; ME2's has only ResX.
reset_settings() {
  mkdir -p "$CONFIG/ME1/BioGame/Config" "$CONFIG/ME2/BioGame/Config"
  printf '[SystemSettings]\r\nResX=1920\r\nResY=1080\r\nMonitorIndex=2\r\nBorderlessWindow=True\r\n' >"$CONFIG/ME1/BioGame/Config/GamerSettings.ini"
  printf '[SystemSettings]\r\nResX=1920\r\n' >"$CONFIG/ME2/BioGame/Config/GamerSettings.ini"
}
show_settings() { # NAME: append the script's output and both files to the trace, with the CRs visible
  cat "$WORK/$1.txt.stdout" >>"$WORK/$1.txt"
  for n in 1 2; do
    echo "--- ME$n" >>"$WORK/$1.txt"
    sed 's/\r$/<CR>/' "$CONFIG/ME$n/BioGame/Config/GamerSettings.ini" >>"$WORK/$1.txt"
  done
}
# What Sunshine passes for its virtual display: "index width height". The index counts Wine's monitors, main first.
VD_NO_LG='1 1920 1080' # built-in (main), virtual
VD_LG='2 1920 1080'    # LG (main), built-in, virtual
VD_IPAD='1 2420 1668'  # an 11" iPad Pro (M4) client asking for its full-screen size
reset_settings

printf '"UserLocalConfigStore"\n{\n\t"Software"\n\t{\n\t\t"apps"\n\t\t{\n\t\t\t"1328670"\n\t\t\t{\n\t\t\t\t"LastPlayed"\t\t"1"\n\t\t\t}\n\t\t}\n\t}\n}\n' >"$VDF"

# run NAME FAKE_PROCS PGREP_RC SCRIPT [ARGS...]: trace one script run into $WORK/NAME.txt.
run() {
  name=$1 procs=$2 rc=$3 script=$4; shift 4
  out="$WORK/$name.txt"
  : >"$out"
  rm -f "$WORK/home/.trace"
  # shellcheck disable=SC2086 # VD is "index width height" on purpose
  set -- ${VD:+SUNSHINE_VIRTUAL_DISPLAY_INDEX=${VD%% *}} ${VD:+SUNSHINE_CLIENT_WIDTH=$(echo "$VD" | cut -d' ' -f2)} \
    ${VD:+SUNSHINE_CLIENT_HEIGHT=${VD##* }} /bin/sh "$script" "$@"
  env -i HOME="$WORK/home" PATH="$HERE/shim:$COMPAT/usr/bin:/bin" TMPDIR="$WORK/tmp/" TRACE="$WORK/home/.trace" \
    GS_CONFIG="${GS_CONFIG_OVERRIDE:-$HERE/config.env}" FAKE_PROCS="$procs" PGREP_RC="$rc" \
    SKIP_LAUNCHER_TIMEOUT=0 OPENAL_SOFT_ZIP="${OPENAL_SOFT_ZIP:-}" FAKE_ENGINE="${FAKE_ENGINE:-}" \
    GS_ENGINE_SHA256="${GS_ENGINE_SHA256:-}" ROSETTA_RC="${ROSETTA_RC:-0}" GS_TEST_SECRET="${GS_TEST_SECRET:-}" \
    "$@" >>"$out.stdout" 2>&1
  status=$?
  # me-quit finishes in the background (--finish); wait for it so the trace is complete.
  case "$name" in me-quit-running | me-quit-launcher)
    i=0
    while [ $i -lt 20 ] && ! grep -q '^wineserver -k' "$WORK/home/.trace" 2>/dev/null; do
      sleep 1
      i=$((i + 1))
    done
    ;;
  esac
  # The stand-ins write to $HOME/.trace: TRACE is lost under gs's cleared environment, and they fall back to it.
  # gs run starts its program in the background, so wait for it.
  case "$name" in gs-run | gs-steam | gs-steam-install)
    i=0
    while [ $i -lt 10 ] && ! grep -q '^wine .*steam\.exe\|^wine C:' "$WORK/home/.trace" 2>/dev/null; do
      sleep 1
      i=$((i + 1))
    done
    ;;
  esac
  if [ -f "$WORK/home/.trace" ]; then
    cat "$WORK/home/.trace" >>"$out"
    rm "$WORK/home/.trace"
  fi
  echo "exit $status" >>"$out"
  # POSIX sh keeps a VAR=value given before a function call after it returns; don't let it reach the next run.
  unset VD ROSETTA_RC FAKE_ENGINE GS_ENGINE_SHA256 GS_CONFIG_OVERRIDE OPENAL_SOFT_ZIP GS_TEST_SECRET
}

check() { # NAME
  got="$WORK/$1.txt"
  sed -i '' -e "s#$WORK/home#HOME#g" -e "s#$WORK/tmp/#TMP/#g" -e "s#$REPO#REPO#g" "$got"
  if [ $UPDATE = 1 ]; then
    cp "$got" "$HERE/expected/$1.txt"
    echo "updated $1"; return
  fi
  if diff -u "$HERE/expected/$1.txt" "$got"; then echo "ok   $1"; else
    echo "FAIL $1"
    FAIL=1
  fi
}

# The Rosetta engine's layout, with a 32-bit side; then the experimental arm64 engine's (arm64/), without one.
mkdir -p "$WORK/home/runtime/Libraries/Wine/lib/wine/x86_64-windows" "$WORK/home/runtime/Libraries/Wine/lib/wine/i386-windows" \
  "$WORK/home/runtime/Libraries/DXVK/x64" "$WORK/home/runtime/Libraries/DXVK/x32"
run setup-d3d "" 1 "$EX/setup-d3d.sh"
check setup-d3d
mkdir -p "$WORK/home/runtime-arm64/Libraries/Wine/lib/wine/aarch64-windows" "$WORK/home/runtime-arm64/Libraries/DXVK/x64"
sed 's#/runtime/#/runtime-arm64/#' "$HERE/config.env" >"$WORK/arm64.env"
GS_CONFIG_OVERRIDE="$WORK/arm64.env" run setup-d3d-arm64 "" 1 "$EX/setup-d3d.sh"
check setup-d3d-arm64
# A zip that doesn't match the pinned hash: setup-openal.sh refuses and copies nothing.
mkdir -p "$CONFIG/ME1/Binaries/Win64"
echo creative >"$CONFIG/ME1/Binaries/Win64/OpenAL32.dll"
echo junk >"$WORK/bad.zip"
OPENAL_SOFT_ZIP="$WORK/bad.zip" run setup-openal-bad-zip "" 1 "$EX/setup-openal.sh"
sed "s#$WORK/#WORK/#g" "$WORK/setup-openal-bad-zip.txt.stdout" >>"$WORK/setup-openal-bad-zip.txt"
cat "$CONFIG/ME1/Binaries/Win64/OpenAL32.dll" >>"$WORK/setup-openal-bad-zip.txt"
check setup-openal-bad-zip
VD="$VD_NO_LG" run me-launch "EASteamLauncher.exe" 1 "$EX/me-launch.sh"
check me-launch
reset_settings
VD="$VD_NO_LG" run set-display-no-lg "" 1 "$EX/set-display.sh"
show_settings set-display-no-lg
check set-display-no-lg
reset_settings
VD="$VD_LG" run set-display-lg "" 1 "$EX/set-display.sh"
show_settings set-display-lg
check set-display-lg
reset_settings
VD="$VD_IPAD" run set-display-ipad "" 1 "$EX/set-display.sh"
show_settings set-display-ipad
check set-display-ipad
# Launched by hand: the main display (from the osascript stand-in) at its size.
reset_settings
run set-display-no-display "" 1 "$EX/set-display.sh"
show_settings set-display-no-display
check set-display-no-display
run me-quit-idle "" 1 "$EX/me-quit.sh"
check me-quit-idle
run me-quit-running "MassEffect1.exe" 0 "$EX/me-quit.sh"
check me-quit-running
# On the launcher's screen: no WM_CLOSE (the launcher answers one by starting ME3), only the forced kill.
run me-quit-launcher "MassEffectLauncher.exe" 0 "$EX/me-quit.sh"
check me-quit-launcher
run set-launch-options "" 1 "$EX/set-launch-options.sh" 2
cat "$VDF" >>"$WORK/set-launch-options.txt"
check set-launch-options
# A per-game entry: preselect ME3 (Steam closed), then hand over to skip-launcher.sh, which finds no launcher here.
reset_settings
VD="$VD_NO_LG" run me-launch-me3 "EASteamLauncher.exe" 1 "$EX/me-launch.sh" 3
cat "$WORK/tmp/me-launch.log" "$VDF" >>"$WORK/me-launch-me3.txt"
check me-launch-me3
# ME1 played last: the launcher will focus ME1's card, so the ME2 entry sets the options but doesn't press through.
SAVE="$WORK/home/prefix/drive_c/users/YOU/Documents/BioWare/Mass Effect Legendary Edition/Save"
mkdir -p "$SAVE/ME1/Dave00" "$SAVE/ME2"
touch -t 202612010000 "$SAVE/ME2/Launcher_Profile"
touch -t 202612020000 "$SAVE/ME1/Dave00/Save_0001.pcsav"
reset_settings
VD="$VD_NO_LG" run me-launch-not-last "EASteamLauncher.exe" 1 "$EX/me-launch.sh" 2
cat "$WORK/tmp/me-launch.log" >>"$WORK/me-launch-not-last.txt"
rm -r "$WORK/home/prefix/drive_c/users"
check me-launch-not-last
# A relaunch while the last quit's detached half is still waiting on EA's sync: me-launch waits for it to end.
mkdir -p "$WORK/quit"
printf '#!/bin/sh\nsleep 2\n' >"$WORK/quit/me-quit.sh"
/bin/sh "$WORK/quit/me-quit.sh" --finish &
echo $! >"$WORK/tmp/me-quit.pid"
VD="$VD_NO_LG" run me-launch-after-quit "EASteamLauncher.exe" 1 "$EX/me-launch.sh"
cat "$WORK/tmp/me-launch.log" >>"$WORK/me-launch-after-quit.txt"
kill -0 "$(cat "$WORK/tmp/me-quit.pid")" 2>/dev/null && echo "me-launch didn't wait for the quit" >>"$WORK/me-launch-after-quit.txt"
rm -f "$WORK/tmp/me-quit.pid"
check me-launch-after-quit
run gs-help "" 1 "$REPO/scripts/gs" help
cat "$WORK/gs-help.txt.stdout" >>"$WORK/gs-help.txt"
check gs-help
GS_CONFIG_OVERRIDE=/nonexistent run no-config "" 1 "$REPO/scripts/gs" status
cat "$WORK/no-config.txt.stdout" >>"$WORK/no-config.txt"
check no-config

# install.sh, against a fake engine download and a fake copy of Apple's D3DMetal payload.
tree() { # DIR: every file and link under DIR, with its contents or target
  (cd "$1" && find . \( -type f -o -type l \) | sort | while read -r f; do
    if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; else echo "$f: $(cat "$f")"; fi
  done)
}
ENG="$WORK/engine/Libraries"
mkdir -p "$ENG/Wine/bin" "$ENG/Wine/lib/wine/x86_64-windows" "$ENG/Wine/lib/wine/x86_64-unix" "$ENG/DXVK/x64" \
  "$ENG/DXVK/x32" "$ENG/DXMT/x64"
/bin/cp "$HERE/shim/wine" "$HERE/shim/wineserver" "$ENG/Wine/bin/"
for f in d3d11.dll dxgi.dll d3d12.dll; do echo wine >"$ENG/Wine/lib/wine/x86_64-windows/$f"; done
echo wine >"$ENG/Wine/lib/wine/x86_64-unix/wined3d.so"
tar -czf "$WORK/engine.tar.gz" -C "$WORK/engine" Libraries
ENGINE_SUM=$(shasum -a 256 "$WORK/engine.tar.gz" | cut -d' ' -f1)
EVAL="$WORK/Evaluation environment for Windows games"
mkdir -p "$EVAL/redist/lib/external/D3DMetal.framework" "$EVAL/redist/lib/wine/x86_64-windows" \
  "$EVAL/redist/lib/wine/x86_64-unix"
echo apple >"$EVAL/redist/lib/external/D3DMetal.framework/D3DMetal"
echo apple >"$EVAL/redist/lib/external/libd3dshared.dylib"
for f in d3d11.dll d3d12.dll dxgi.dll nvapi64.dll; do printf '%064dWine builtin DLL\0 apple\n' 0 >"$EVAL/redist/lib/wine/x86_64-windows/$f"; done
printf '%064dWine builtin DLL\0 apple\n' 0 >"$EVAL/redist/lib/wine/x86_64-windows/nvngx-on-metalfx.dll"
mkdir -p "$EVAL/redist/lib/wine/aarch64-windows" "$EVAL/redist/lib/external/CrossArchitecture.framework"
echo apple >"$EVAL/redist/lib/wine/aarch64-windows/d3d12.dll"
for f in d3d11.so d3d12.so dxgi.so nvngx-on-metalfx.so; do ln -s ../../external/libd3dshared.dylib "$EVAL/redist/lib/wine/x86_64-unix/$f"; done
INSTALLED="$WORK/home/.config/mac-game-streaming/config.env"
RT="$WORK/home/Library/Application Support/mac-game-streaming/runtime/winecx-gptk-4.9.0"
BOTTLE="$WORK/home/Library/Application Support/mac-game-streaming/bottles/Mass Effect Legendary Edition"
installed() { # NAME: append the script's output and the engine's Wine/lib (and Wine's kept originals) to the trace
  cat "$WORK/$1.txt.stdout" >>"$WORK/$1.txt"
  echo "--- Wine/lib" >>"$WORK/$1.txt"
  [ -d "$RT/Libraries/Wine/lib" ] && tree "$RT/Libraries/Wine/lib" >>"$WORK/$1.txt"
  echo "--- wine-originals" >>"$WORK/$1.txt"
  [ -d "$RT/wine-originals" ] && tree "$RT/wine-originals" >>"$WORK/$1.txt"
  echo "--- system32" >>"$WORK/$1.txt"
  [ -d "${STEAMCEF:-}" ] && ls "$STEAMCEF" | sed 's/^/steam cef: /' >>"$WORK/$1.txt"
  [ -d "$BOTTLE/drive_c/windows/system32" ] && tree "$BOTTLE/drive_c/windows/system32" | tr '\0' '.' >>"$WORK/$1.txt"
  true
}
# A download that doesn't match the pinned hash is refused and nothing is unpacked.
FAKE_ENGINE="$WORK/engine.tar.gz" GS_ENGINE_SHA256=0000 GS_CONFIG_OVERRIDE="$INSTALLED" \
  run install-bad-hash "" 1 "$REPO/scripts/install.sh"
installed install-bad-hash
ls -A "$RT" >>"$WORK/install-bad-hash.txt"
# The fake engine's hash changes with every run (tar records file times).
sed -i '' -E 's/got [0-9a-f]{64}/got HASH/' "$WORK/install-bad-hash.txt"
check install-bad-hash
# A fresh Mac: Rosetta missing, no config, no engine, no bottle. Wine mustn't see the caller's environment.
rm -f "$INSTALLED"
GS_TEST_SECRET=leak ROSETTA_RC=1 FAKE_ENGINE="$WORK/engine.tar.gz" GS_ENGINE_SHA256=$ENGINE_SUM GS_CONFIG_OVERRIDE="$INSTALLED" \
  run install-fresh "" 1 "$REPO/scripts/install.sh"
installed install-fresh
readlink "$WORK/home/.local/bin/gs" >>"$WORK/install-fresh.txt"
grep -c . "$INSTALLED" >>"$WORK/install-fresh.txt"
check install-fresh
# Again, with the bottle there (the wine stand-in doesn't make one) and Steam installed: nothing to download or create.
touch "$BOTTLE/system.reg"
mkdir -p "$BOTTLE/drive_c/Program Files (x86)/Steam" && touch "$BOTTLE/drive_c/Program Files (x86)/Steam/steam.exe"
GS_CONFIG_OVERRIDE="$INSTALLED" run install-again "" 1 "$REPO/scripts/install.sh"
installed install-again
check install-again
# The bottle's own copies: Wine's d3d12 is replaced, DXVK's d3d11 (no Wine marker) stays.
mkdir -p "$BOTTLE/drive_c/windows/system32"
printf '%064dWine builtin DLL\0 wine\n' 0 >"$BOTTLE/drive_c/windows/system32/d3d12.dll"
echo dxvk >"$BOTTLE/drive_c/windows/system32/d3d11.dll"
STEAMCEF="$BOTTLE/drive_c/Program Files (x86)/Steam/bin/cef/cef.win64"
mkdir -p "$STEAMCEF"
GS_CONFIG_OVERRIDE="$INSTALLED" run install-d3dmetal "" 1 "$REPO/scripts/install.sh" --d3dmetal "$EVAL"
installed install-d3dmetal
check install-d3dmetal
# Twice in a row: Wine's originals stay Wine's, not the first copy of Apple's.
GS_CONFIG_OVERRIDE="$INSTALLED" run install-d3dmetal-twice "" 1 "$REPO/scripts/install.sh" --d3dmetal "$EVAL"
installed install-d3dmetal-twice
check install-d3dmetal-twice
GS_CONFIG_OVERRIDE="$INSTALLED" run install-remove-d3dmetal "" 1 "$REPO/scripts/install.sh" --remove-d3dmetal
installed install-remove-d3dmetal
check install-remove-d3dmetal
GS_CONFIG_OVERRIDE="$INSTALLED" run install-d3dmetal-wrong-path "" 1 "$REPO/scripts/install.sh" --d3dmetal "$WORK"
sed "s#$WORK#WORK#g" "$WORK/install-d3dmetal-wrong-path.txt.stdout" >>"$WORK/install-d3dmetal-wrong-path.txt"
check install-d3dmetal-wrong-path
# The arm64 engine has no x86_64 side for D3DMetal's files: refused, and nothing copied into it.
mkdir -p "$WORK/home/runtime-arm64/Libraries/Wine/bin" && touch "$WORK/home/runtime-arm64/Libraries/Wine/bin/wine"
chmod +x "$WORK/home/runtime-arm64/Libraries/Wine/bin/wine"
GS_CONFIG_OVERRIDE="$WORK/arm64.env" run install-d3dmetal-arm64 "" 1 "$REPO/scripts/install.sh" --d3dmetal "$EVAL"
sed "s#$WORK#WORK#g" "$WORK/install-d3dmetal-arm64.txt.stdout" >>"$WORK/install-d3dmetal-arm64.txt"
find "$WORK/home/runtime-arm64/Libraries/Wine/lib" -path '*external*' >>"$WORK/install-d3dmetal-arm64.txt"
check install-d3dmetal-arm64

# gs run / steam / d3d / add-app, with the test config (HOME/prefix).
run gs-run-no-bottle "" 1 "$REPO/scripts/gs" run 'C:\Games\game.exe'
cat "$WORK/gs-run-no-bottle.txt.stdout" >>"$WORK/gs-run-no-bottle.txt"
check gs-run-no-bottle
touch "$WORK/home/prefix/system.reg"
GS_TEST_SECRET=leak run gs-run "" 1 "$REPO/scripts/gs" run 'C:\Games\game.exe' -windowed
cat "$WORK/gs-run.txt.stdout" >>"$WORK/gs-run.txt"
check gs-run
# No Steam yet: gs steam downloads Valve's installer, runs it silently, then starts Steam.
GS_TEST_SECRET=leak run gs-steam-install "" 1 "$REPO/scripts/gs" steam
cat "$WORK/gs-steam-install.txt.stdout" >>"$WORK/gs-steam-install.txt"
check gs-steam-install
GS_TEST_SECRET=leak run gs-steam "" 1 "$REPO/scripts/gs" steam
cat "$WORK/gs-steam.txt.stdout" >>"$WORK/gs-steam.txt"
check gs-steam
GAMEDIR="$WORK/home/prefix/drive_c/Games/Some Game"
# Stand-in .exes holding the DLL names a game would: DirectX 11, none (a launcher), 11 and 12, 12 alone, and 9.
mkdir -p "$GAMEDIR"
printf 'MZ\0d3d11.dll\0dxgi.dll\0' >"$GAMEDIR/Game.exe"
printf 'MZ\0kernel32.dll\0' >"$GAMEDIR/Launcher.exe"
printf 'MZ\0d3d11.dll\0D3D12.dll\0' >"$GAMEDIR/Both.exe"
printf 'MZ\0D3D12.DLL\0dxgi.dll\0' >"$GAMEDIR/New.exe"
printf 'MZ\0d3d9.dll\0' >"$GAMEDIR/Old.exe"
GS_TEST_SECRET=leak run gs-d3d "" 1 "$REPO/scripts/gs" d3d "$GAMEDIR/Game.exe" "$GAMEDIR/Launcher.exe" \
  "$GAMEDIR/Both.exe" "$GAMEDIR/New.exe" "$GAMEDIR/Old.exe"
cat "$WORK/gs-d3d.txt.stdout" >>"$WORK/gs-d3d.txt"
check gs-d3d
# D3DMetal: refused while it isn't in the engine, then "builtin" per .exe.
run gs-d3d-d3dmetal "" 1 "$REPO/scripts/gs" d3d --d3dmetal "$GAMEDIR/Game.exe"
cat "$WORK/gs-d3d-d3dmetal.txt.stdout" >>"$WORK/gs-d3d-d3dmetal.txt"
mkdir -p "$RT/Libraries/Wine/lib/external/D3DMetal.framework"
GS_TEST_SECRET=leak GS_CONFIG_OVERRIDE="$INSTALLED" run gs-d3d-d3dmetal-installed "" 1 "$REPO/scripts/gs" d3d --d3dmetal "$GAMEDIR/Game.exe"
cat "$WORK/gs-d3d-d3dmetal.txt.stdout" "$WORK/gs-d3d-d3dmetal-installed.txt" "$WORK/gs-d3d-d3dmetal-installed.txt.stdout" >"$WORK/both"
cat "$WORK/both" >"$WORK/gs-d3d-d3dmetal.txt"
check gs-d3d-d3dmetal
run gs-d3d-not-exe "" 1 "$REPO/scripts/gs" d3d "$GAMEDIR"
sed "s#$WORK#WORK#g" "$WORK/gs-d3d-not-exe.txt.stdout" >>"$WORK/gs-d3d-not-exe.txt"
check gs-d3d-not-exe
run gs-add-app-no-sunshine "" 1 "$REPO/scripts/gs" add-app mass-effect-le
cat "$WORK/gs-add-app-no-sunshine.txt.stdout" >>"$WORK/gs-add-app-no-sunshine.txt"
check gs-add-app-no-sunshine
# Sunshine's list already has Desktop and one of the example's entries.
mkdir -p "$WORK/home/.config/sunshine"
printf '{"env": {}, "apps": [{"name": "Desktop"}, {"name": "Mass Effect 1"}]}\n' >"$WORK/home/.config/sunshine/apps.json"
run gs-add-app "" 1 "$REPO/scripts/gs" add-app mass-effect-le
cat "$WORK/gs-add-app.txt.stdout" "$WORK/home/.config/sunshine/apps.json" >>"$WORK/gs-add-app.txt"
python3 -I -m json.tool "$WORK/home/.config/sunshine/apps.json.backup" >>"$WORK/gs-add-app.txt"
check gs-add-app
run gs-add-app-again "" 1 "$REPO/scripts/gs" add-app mass-effect-le
cat "$WORK/gs-add-app-again.txt.stdout" >>"$WORK/gs-add-app-again.txt"
check gs-add-app-again

echo "work files: $WORK"
exit $FAIL
