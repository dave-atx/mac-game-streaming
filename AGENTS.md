# Notes for agents

Scripts for streaming Windows games from a Mac to an Apple TV with Sunshine + Moonlight, on the
free dappermint/winecx-gptk Wine engine. Read this before changing anything: most of the rules below come from
incidents, not style.

## Layout and config

- `scripts/`: `gs` (status / control) and `wine-env.sh` (loads config, sets up Wine).
- `examples/mass-effect-le/`: the worked example (Steam + EA app), including `mac-app/`, an applet for playing on the
  Mac itself without a stream. Game-specific code goes in an example folder, never in `scripts/`.
- The virtual display lives in the Sunshine fork (`virtual_display`, dave-atx/sunshine-macos-gamepads 2026.12.5+),
  not here. Scripts find it through Sunshine's `SUNSHINE_VIRTUAL_DISPLAY_INDEX` / `SUNSHINE_CLIENT_WIDTH` / `HEIGHT`.
- **No hard-coded paths.** Every script sets `GS_HOME` (the repo root, via `realpath "$0"`) and sources
  `scripts/wine-env.sh`, which reads `~/.config/mac-game-streaming/config.env` (or `$GS_CONFIG`). A new setting is
  optional with a default, or goes in `config.env.example` with a comment.
- **Nothing personal in the repo:** no usernames, tokens, signing identities or hostnames. Examples use `/Users/YOU`.

## Rules from incidents

- **Never create or destroy a display while the Mac is locked or its displays are asleep**, and never force-wake
  displays (`caffeinate -u`, `IOPMAssertionDeclareUserActivity`) while a display hotplug may be pending. Doing both
  wedged WindowServer until a forced restart. Sunshine's virtual display refuses to start while locked and defers
  removal until unlock; scripts here mustn't add, remove or wake displays either.
- **Never stop a bottle with a bare `wineserver -k` while a launcher may be syncing.** Killing Wine during the EA
  app's post-game cloud upload leaves a server-side lock, and the next launch fails with EC:10608. Use the
  example's quit script (`GS_QUIT`).
- **Sunshine undo commands must return quickly**, or Moonlight reports "quitting the app failed". Slow cleanup goes
  in a detached second half (see `me-quit.sh --finish`).
- **Never inline `sh -c '…'` in Sunshine's `apps.json`.** Its command splitting mangles nested quotes; call script
  files.
- **Never override `d3d11` / `dxgi` globally.** DXMT goes next to each game's exe, DXVK only for Steam's
  `steamwebhelper.exe`, both via `AppDefaults` (see `setup-d3d.sh`).
- **Don't set a `map` value under the winebus registry key** on this engine (heap overflow in unpatched
  `winebus.sys`).
- **Don't start Steam, launchers or games from an agent's shell.** Wine inherits the environment, including agent
  tokens. Launch through Sunshine or a plain login shell.
- **Never hard-code a game's monitor index.** Wine numbers monitors main display first, then the rest in macOS's
  order, so the index of the streaming display changes when an external display is unplugged; the game then falls
  back to the main display and the stream goes black. Compute it at launch (`examples/mass-effect-le/set-display.sh`).
- On this engine Windows programs show up as `wine` in `ps`, and `pgrep MassEffect1` finds nothing. Use
  `wine winedbg --command "info proc"` for the Windows process tree.

## Testing

Run before committing:

```sh
shellcheck -x -S warning scripts/gs scripts/*.sh examples/*/*.sh examples/*/*/*.sh tests/trace/run.sh tests/trace/shim/*
shfmt -d scripts/gs scripts/*.sh examples/*/*.sh examples/*/*/*.sh tests/trace/run.sh tests/trace/shim/*
tests/trace/run.sh
```

`tests/trace/run.sh` runs the scripts against stand-in `wine` / `wineserver` / `cp` / `pgrep` in a fake HOME and
compares the commands they would run with `tests/trace/expected/`. After an intended behavior change, run it with
`--update` and review the diff of `expected/` like code. Anything that needs a real game, display or Wine (a
stream, Sunshine's virtual display) isn't covered; say so when reporting a change as tested.

CI (`.github/workflows/ci.yml`) runs the same two steps on a macOS runner.

The engine is the stock winecx-gptk runtime; the release and its hash are pinned in `README.md` and
`config.env.example`. Nothing here rebuilds engine modules any more. Until runtime-v4.9.0 a pipeline rebuilt
`winebus.so` with SDL, and briefly `winecoreaudio.so` with Bridgeplay's render-buffer patch, which made no
measurable difference on an M3 Pro (see git history before its removal if a future runtime needs a module rebuilt).

## Style

- Format with `shfmt -w` (settings in `.editorconfig`: 2 spaces, indented `case` arms).
- POSIX `sh` with macOS's BSD tools (`sed -i ''`, no GNU options). Python only as `python3 -I`, standard library.
- Comments say why, especially when a line exists because of an incident.
- Commit messages: plain imperative subject, no prefix; a body when the why isn't obvious. No AI attribution.
