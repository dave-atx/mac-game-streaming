#!/bin/sh
# Runs the scripts against stand-in wine / wineserver / cp / pgrep / osascript (tests/trace/shim) in a fake HOME, and
# compares the commands they would have run with tests/trace/expected/. No Wine, game or display needed.
#   tests/trace/run.sh            check
#   tests/trace/run.sh --update   rewrite expected/ after an intended change (review the diff)
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
EX="$REPO/examples/mass-effect-le"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/gs-trace.XXXXXX")"
UPDATE=0; [ "${1:-}" = --update ] && UPDATE=1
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
show_settings() {  # NAME: append the script's output and both files to the trace, with the CRs visible
  cat "$WORK/$1.txt.stdout" >>"$WORK/$1.txt"
  for n in 1 2; do
    echo "--- ME$n" >>"$WORK/$1.txt"
    sed 's/\r$/<CR>/' "$CONFIG/ME$n/BioGame/Config/GamerSettings.ini" >>"$WORK/$1.txt"
  done
}
# What Sunshine passes for its virtual display: "index width height". The index counts Wine's monitors, main first.
VD_NO_LG='1 1920 1080'        # built-in (main), virtual
VD_LG='2 1920 1080'           # LG (main), built-in, virtual
VD_IPAD='1 2420 1668'         # an 11" iPad Pro (M4) client asking for its full-screen size
reset_settings

printf '"UserLocalConfigStore"\n{\n\t"Software"\n\t{\n\t\t"apps"\n\t\t{\n\t\t\t"1328670"\n\t\t\t{\n\t\t\t\t"LastPlayed"\t\t"1"\n\t\t\t}\n\t\t}\n\t}\n}\n' >"$VDF"

# run NAME FAKE_PROCS PGREP_RC SCRIPT [ARGS...]: trace one script run into $WORK/NAME.txt.
run() {
  name=$1 procs=$2 rc=$3 script=$4; shift 4
  out="$WORK/$name.txt"
  : >"$out"
  # shellcheck disable=SC2086 # VD is "index width height" on purpose
  set -- ${VD:+SUNSHINE_VIRTUAL_DISPLAY_INDEX=${VD%% *}} ${VD:+SUNSHINE_CLIENT_WIDTH=$(echo "$VD" | cut -d' ' -f2)} \
    ${VD:+SUNSHINE_CLIENT_HEIGHT=${VD##* }} /bin/sh "$script" "$@"
  env -i HOME="$WORK/home" PATH="$HERE/shim:/usr/bin:/bin" TMPDIR="$WORK/tmp/" TRACE="$out" \
    GS_CONFIG="${GS_CONFIG_OVERRIDE:-$HERE/config.env}" FAKE_PROCS="$procs" PGREP_RC="$rc" \
    SKIP_LAUNCHER_TIMEOUT=0 OPENAL_SOFT_ZIP="${OPENAL_SOFT_ZIP:-}" \
    "$@" >>"$out.stdout" 2>&1
  status=$?
  # me-quit finishes in the background (--finish); wait for it so the trace is complete.
  case "$name" in me-quit-running|me-quit-launcher)
    i=0; while [ $i -lt 20 ] && ! grep -q '^wineserver -k' "$out"; do sleep 1; i=$((i + 1)); done ;;
  esac
  echo "exit $status" >>"$out"
  # POSIX sh keeps a VAR=value given before a function call after it returns; don't let it reach the next run.
  unset VD
}

check() {  # NAME
  got="$WORK/$1.txt"
  sed -i '' -e "s#$WORK/home#HOME#g" -e "s#$WORK/tmp/#TMP/#g" -e "s#$REPO#REPO#g" "$got"
  if [ $UPDATE = 1 ]; then cp "$got" "$HERE/expected/$1.txt"; echo "updated $1"; return; fi
  if diff -u "$HERE/expected/$1.txt" "$got"; then echo "ok   $1"; else echo "FAIL $1"; FAIL=1; fi
}

run setup-d3d "" 1 "$EX/setup-d3d.sh"; check setup-d3d
# A zip that doesn't match the pinned hash: setup-openal.sh refuses and copies nothing.
mkdir -p "$CONFIG/ME1/Binaries/Win64"; echo creative >"$CONFIG/ME1/Binaries/Win64/OpenAL32.dll"; echo junk >"$WORK/bad.zip"
OPENAL_SOFT_ZIP="$WORK/bad.zip" run setup-openal-bad-zip "" 1 "$EX/setup-openal.sh"
sed "s#$WORK/#WORK/#g" "$WORK/setup-openal-bad-zip.txt.stdout" >>"$WORK/setup-openal-bad-zip.txt"
cat "$CONFIG/ME1/Binaries/Win64/OpenAL32.dll" >>"$WORK/setup-openal-bad-zip.txt"; check setup-openal-bad-zip
VD="$VD_NO_LG" run me-launch "EASteamLauncher.exe" 1 "$EX/me-launch.sh"; check me-launch
reset_settings; VD="$VD_NO_LG" run set-display-no-lg "" 1 "$EX/set-display.sh"
show_settings set-display-no-lg; check set-display-no-lg
reset_settings; VD="$VD_LG" run set-display-lg "" 1 "$EX/set-display.sh"
show_settings set-display-lg; check set-display-lg
reset_settings; VD="$VD_IPAD" run set-display-ipad "" 1 "$EX/set-display.sh"
show_settings set-display-ipad; check set-display-ipad
# Launched by hand: the main display (from the osascript stand-in) at its size.
reset_settings; run set-display-no-display "" 1 "$EX/set-display.sh"
show_settings set-display-no-display; check set-display-no-display
run me-quit-idle "" 1 "$EX/me-quit.sh"; check me-quit-idle
run me-quit-running "MassEffect1.exe" 0 "$EX/me-quit.sh"; check me-quit-running
# On the launcher's screen: no WM_CLOSE (the launcher answers one by starting ME3), only the forced kill.
run me-quit-launcher "MassEffectLauncher.exe" 0 "$EX/me-quit.sh"; check me-quit-launcher
run set-launch-options "" 1 "$EX/set-launch-options.sh" 2; cat "$VDF" >>"$WORK/set-launch-options.txt"; check set-launch-options
# A per-game entry: preselect ME3 (Steam closed), then hand over to skip-launcher.sh, which finds no launcher here.
reset_settings; VD="$VD_NO_LG" run me-launch-me3 "EASteamLauncher.exe" 1 "$EX/me-launch.sh" 3
cat "$WORK/tmp/me-launch.log" "$VDF" >>"$WORK/me-launch-me3.txt"; check me-launch-me3
# A relaunch while the last quit's detached half is still waiting on EA's sync: me-launch waits for it to end.
mkdir -p "$WORK/quit"
printf '#!/bin/sh\nsleep 2\n' >"$WORK/quit/me-quit.sh"
/bin/sh "$WORK/quit/me-quit.sh" --finish &
echo $! >"$WORK/tmp/me-quit.pid"
VD="$VD_NO_LG" run me-launch-after-quit "EASteamLauncher.exe" 1 "$EX/me-launch.sh"
cat "$WORK/tmp/me-launch.log" >>"$WORK/me-launch-after-quit.txt"
kill -0 "$(cat "$WORK/tmp/me-quit.pid")" 2>/dev/null && echo "me-launch didn't wait for the quit" >>"$WORK/me-launch-after-quit.txt"
rm -f "$WORK/tmp/me-quit.pid"; check me-launch-after-quit
run gs-help "" 1 "$REPO/scripts/gs" help; cat "$WORK/gs-help.txt.stdout" >>"$WORK/gs-help.txt"; check gs-help
GS_CONFIG_OVERRIDE=/nonexistent run no-config "" 1 "$REPO/scripts/gs" status
cat "$WORK/no-config.txt.stdout" >>"$WORK/no-config.txt"; check no-config

echo "work files: $WORK"
exit $FAIL
