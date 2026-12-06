# mac-game-streaming

Stream Windows games from a Mac to an Apple TV with Sunshine and Moonlight: a free Wine engine instead of
CrossOver, a virtual display that keeps the stream off your desktop, and a controller with rumble.

## Why a virtual display

Sunshine normally streams one of your Mac's screens. For a game on the TV that means changing that screen's
resolution to match the TV, and everything on it ends up in the stream: the desktop, the Dock, notifications, whatever
else is open. The usual ways around it are a dummy HDMI plug or a paid display utility.

The [Sunshine fork](https://github.com/dave-atx/sunshine-macos-gamepads) this guide uses creates a display of its own
for each stream instead (`virtual_display = enabled`), and removes it when the stream ends:

- **Made to the client's size.** 1920x1080 for an Apple TV set to 1080p, the iPad's own resolution and shape for an
  iPad. The game renders at exactly what the client shows, with no scaling or black bars.
- **Your screens stay as they are.** The display is added next to them, so their resolution, your desktop and your
  windows don't change. Only the game is streamed (`capture_apps`), so nothing else on the Mac shows up on the TV.
- **The game lands on it.** Launchers and other windows that open on the main display are moved onto it, small ones
  centered. Games that pick a monitor by number get it from Sunshine (`set-display.sh` in the example does this).
- **Safe with a locked Mac.** Adding or removing a display while the Mac is locked once wedged macOS's window server
  until a forced restart, so Sunshine won't start a stream while the Mac is locked, and Moonlight says why.

## What's here

The guide is still being written. What's here so far:

- Sunshine with a virtual display and macOS gamepads: the signed, notarized DMG from
  [dave-atx/sunshine-macos-gamepads releases](https://github.com/dave-atx/sunshine-macos-gamepads/releases)
  (2026.12.1 or later), installed in /Applications, where `gs` looks for it by default (`SUNSHINE_APP` in
  `config.env` points elsewhere, such as a build from source). `examples/sunshine.conf.example` has the settings.
- [OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver) (OJD) 0.6.1 or later: Sunshine
  publishes each Moonlight controller through it as a virtual gamepad, rumble included, and `gs up` starts it.
- `scripts/gs`: status and control for the whole setup (`gs status`, `gs up`, `gs down`, `gs quit`, `gs logs`).
- The Wine engine is dappermint/winecx-gptk **runtime-v4.9.0**, used as released: download `Libraries.tar.gz` from
  its release (SHA-256 `9842da3ec082536a8b872dced01575eeb67fab42a2834bf9b00db82bdeba1717`), unpack it and point
  `GS_RUNTIME` at its `Libraries` folder. From 4.9.0 its `winebus.so` has SDL, so controllers work without a rebuild.
- `examples/mass-effect-le/`: launch, quit and setup scripts for Mass Effect Legendary Edition through Steam and the
  EA app, plus the matching Sunshine `apps.json` entries: one that stops at the game's launcher, and one each for
  ME1, ME2 and ME3 that presses through it (`skip-launcher.sh`; needs Sunshine's Accessibility permission and an
  unlocked Mac). The entries have no cover art (it belongs to the publisher): give each an `image-path` to a PNG of
  your own, 2:3 portrait such as Steam's 600 x 900 library cover, or use Find Cover when editing an app in Sunshine's
  web UI. Sunshine derives an app's id from its name and image, so after changing one, restart Sunshine and reopen
  Moonlight.
  Run `examples/mass-effect-le/setup-openal.sh` once, with ME1 not running: it swaps ME1's Creative OpenAL
  for OpenAL Soft 1.25.2 (download pinned by SHA-256, original kept as `OpenAL32.dll.creative`), which stops ME1's
  crackling audio under Wine. Steam's "verify files" undoes it, so run it again after one; `--revert` puts the
  original back.

Configuration lives in `~/.config/mac-game-streaming/config.env`; start from `config.env.example`.

Tests: `tests/trace/run.sh` checks what the scripts would run, without Wine or a game. See `AGENTS.md` for the
full check list.

License: MIT (`LICENSE`).
