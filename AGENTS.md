# Notes for agents

Scripts for running Windows Steam games on a Mac with the free dappermint/winecx-gptk Wine engine, and optionally
streaming them to an Apple TV or iPad with Sunshine + Moonlight. Read this before changing anything: most of the rules
below come from incidents, not style.

## Helping someone set this up

When a person asks you to set them up from the README, work through it with them; you do the Terminal work, they do
what only they can do.

- **Ask first:** which games; whether they want to stream to an Apple TV or iPad (part 2); whether they'll use a
  controller on the Mac, for streaming (part 3), or both.
- **Order:** `scripts/install.sh`, then `gs steam` (it installs Steam the first time), then the person installs the
  game in Steam, then `gs d3d` per game (and `install.sh --d3dmetal` if it says DirectX 12), then the Mac app, then
  parts 2 and 3 if wanted. Check with `gs` as you go.
- **Never start Wine programs, Steam, launchers, games or Sunshine from your own shell**: no `wine ...`, no
  `open -a Sunshine`. They inherit your environment, and with it your tokens, and pass it to every game. Use
  `gs run`, `gs steam` and `gs up`, which clear it; for anything else, hand the person the command to run.
- **Only the person can:** allow macOS permission prompts and OJD's driver extension, sign in to Steam, EA or their
  Apple Account (Apple's D3DMetal download), enter Moonlight's PIN, and unlock the Mac before a stream. Stop and say
  what to do; don't look for workarounds.
- **Sunshine's app list:** add tiles with `gs add-app`, not by editing `apps.json` by hand. A new game gets its own
  folder under `examples/` (copy `mass-effect-le`, drop what it doesn't need), with its own `apps.json`.
- **Use the Rosetta engine**, the guide's, unless they ask for the arm64 one; that one starts from a clone of its bottle.
- **Don't** switch Direct3D DLLs bottle-wide, or create, remove or wake displays (see the rules below).

## Layout and config

- `scripts/`: `install.sh` (part 1 of the guide, and Apple's D3DMetal), `gs` (status / control, and `run` / `steam`
  / `d3d` / `add-app`) and `wine-env.sh` (loads config, sets up Wine, and `gs_clean_env`).
- `arm64/`: the experimental arm64 engine: its build (`.github/workflows/arm64.yml`), signing, and Apple's
  CrossArchitecture (`crossarch.sh`). `arm64/README.md` has its status and setup. Scripts have to work with both
  engines; the arm64 one has `aarch64-windows` in place of `x86_64-windows`, and no 32-bit side.
- `examples/mass-effect-le/`: the worked example (Steam + EA app), including `mac-app/`, an applet for playing on the
  Mac itself without a stream. Game-specific code goes in an example folder, never in `scripts/`.
- The virtual display lives in the Sunshine fork (an app's `"display": "virtual-move"`,
  dave-atx/sunshine-macos-gamepads 2026.12.7+), not here. Scripts find it through Sunshine's
  `SUNSHINE_VIRTUAL_DISPLAY_INDEX` / `SUNSHINE_CLIENT_WIDTH` / `HEIGHT`.
- `site/`: the GitHub Pages site, one page with no theme (Hugo, `layouts/home.html`, `.github/workflows/site.yml`).
  `site/readme-to-content.py` generates it from `README.md`, folding the optional and reference sections, so edit the
  README, not `site/content/`.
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
  tokens. Launch through Sunshine, `gs run` / `gs steam` (they clear the environment) or a plain login shell.
- **Never hard-code a game's monitor index.** Wine numbers monitors main display first, then the rest in macOS's
  order, so the index of the streaming display changes when an external display is unplugged; the game then falls
  back to the main display and the stream goes black. Compute it at launch (`examples/mass-effect-le/set-display.sh`).
- **Sunshine finds the game's windows by app name** (`capture-apps`): "wine" for the Rosetta engine, "CrossOver-Hosted
  Application" for the arm64 one. With the wrong name the stream is black and the game stays off the virtual display
  (2026-12-19). A launch on the Mac's own screen doesn't show this, so check engine changes with a stream.
- **On the arm64 engine, `wineboot -u` undoes `crossarch.sh`'s `kernel32.dll`**, and Mass Effect then crashes at launch.
  Run `crossarch.sh` again.
- On this engine Windows programs show up as `wine` in `ps`, and `pgrep MassEffect1` finds nothing. Use
  `wine winedbg --command "info proc"` for the Windows process tree.

## Testing

Run before committing:

```sh
shellcheck -x -S warning scripts/gs scripts/*.sh arm64/*.sh examples/*/*.sh examples/*/*/*.sh tests/trace/run.sh tests/trace/shim/* tests/trace/compat/*
shfmt -d scripts/gs scripts/*.sh arm64/*.sh examples/*/*.sh examples/*/*/*.sh tests/trace/run.sh tests/trace/shim/* tests/trace/compat/*
tests/trace/run.sh
```

`tests/trace/run.sh` runs the scripts against stand-in `wine` / `wineserver` / `cp` / `pgrep` in a fake HOME and
compares the commands they would run with `tests/trace/expected/`. After an intended behavior change, run it with
`--update` and review the diff of `expected/` like code. Anything that needs a real game, display or Wine (a
stream, Sunshine's virtual display) isn't covered; say so when reporting a change as tested.

CI (`.github/workflows/ci.yml`) runs the same checks on Linux (`ubuntu-slim`), with shellcheck and shfmt pinned to the
versions used locally. On Linux, `run.sh` puts `tests/trace/compat/` on PATH: stand-ins for BSD `sed -i ''`, `ditto`,
`shasum` and `uname -m`. A script that starts using another macOS-only tool needs a stand-in there too.

The guide's engine is the stock winecx-gptk runtime; the release and its hash are pinned in `scripts/install.sh`, and
`README.md` and `config.env.example` name it. Nothing here rebuilds its modules any more; only `arm64/` builds Wine. Until runtime-v4.9.0 a pipeline rebuilt
`winebus.so` with SDL, and briefly `winecoreaudio.so` with Bridgeplay's render-buffer patch, which made no
measurable difference on an M3 Pro (see git history before its removal if a future runtime needs a module rebuilt).

## Style

- Format with `shfmt -w` (settings in `.editorconfig`: 2 spaces, indented `case` arms).
- POSIX `sh` with macOS's BSD tools (`sed -i ''`, no GNU options). Python only as `python3 -I`, standard library.
- Comments say why, especially when a line exists because of an incident.
- Commit messages: plain imperative subject, no prefix; a body when the why isn't obvious. No AI attribution.
