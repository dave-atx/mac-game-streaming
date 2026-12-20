# shellcheck shell=sh
# Sourced by every script: loads your config, then sets up the environment for the free WineCX engine
# (dappermint/winecx-gptk: CrossOver's open-source changes on Wine 11, as shipped by frankea/Whisky).
# The caller sets GS_HOME (this repo's root) first.
GS_CONFIG="${GS_CONFIG:-$HOME/.config/mac-game-streaming/config.env}"
if [ ! -f "$GS_CONFIG" ]; then
  echo "mac-game-streaming: no config at $GS_CONFIG (start from config.env.example)" >&2
  exit 78
fi
# shellcheck source=/dev/null
. "$GS_CONFIG"
: "${GS_RUNTIME:?set GS_RUNTIME in $GS_CONFIG}" "${WINEPREFIX:?set WINEPREFIX in $GS_CONFIG}"
export WINEPREFIX
export PATH="$GS_RUNTIME/Wine/bin:$PATH"
export WINEDEBUG="${WINEDEBUG:--all}"
export WINEMSYNC=1
# Direct3D: DXMT for the games, DXVK for Steam's Chromium helper, both per executable via AppDefaults
# (see examples/mass-effect-le/setup-d3d.sh). Never override d3d11/dxgi globally.
# Steam's CEF sandbox fails under Wine (frankea/Whisky sets this for every program).
export STEAM_DISABLE_CEF_SANDBOX=1
# No SDL_GAMECONTROLLERCONFIG: since OpenJoystickDriver 0.6.0-alpha.4, its default SDLCompatible pad
# (045E:0B13) is read by SDL 2's own Xbox driver. With the Generic persona, export the output of
# 'ojd virtual export-mapping generic' here instead.

# Optional D3DMetal settings (Apple's Read Me). Set them in the config or the environment. Not MTL_HUD_ENABLED: with
# Metal's HUD on, Steam signed in but never opened its main window (2026-12-19).
GS_GAME_ENV="D3DM_ENABLE_METALFX D3DM_SUPPORT_DXR D3DM_MTL4 D3DM_MAX_FPS ROSETTA_ADVERTISE_AVX"
for gs_var in $GS_GAME_ENV; do
  eval "[ -z \"\${$gs_var:-}\" ] || export $gs_var"
done

# Run a command with only what Wine needs. A shell can hold credentials (an AI agent's tokens, for one), and Wine
# hands its environment to Steam, launchers and games, so they get none of it.
gs_clean_env() {
  for gs_var in $GS_GAME_ENV; do
    eval "[ -z \"\${$gs_var:-}\" ] || set -- \"$gs_var=\$$gs_var\" \"\$@\""
  done
  # The arm64 engine's x86_64 emulator, FEX, takes its options from FEX_* variables (FEX_HOSTFEATURES=disableavx,
  # FEX_TSOENABLED=0, ...), so those pass through. Only names and values without spaces.
  fex_vars=$(env | grep -E '^FEX_[A-Z0-9_]+=[^[:space:]]*$' | tr '\n' ' ')
  # shellcheck disable=SC2086 # one word per variable
  env -i HOME="$HOME" USER="${USER:-}" LOGNAME="${LOGNAME:-${USER:-}}" SHELL="${SHELL:-/bin/zsh}" \
    TMPDIR="${TMPDIR:-/tmp}" LANG="${LANG:-en_US.UTF-8}" PATH="$PATH" WINEPREFIX="$WINEPREFIX" \
    WINEDEBUG="$WINEDEBUG" WINEMSYNC="$WINEMSYNC" STEAM_DISABLE_CEF_SANDBOX="$STEAM_DISABLE_CEF_SANDBOX" $fex_vars "$@"
}
