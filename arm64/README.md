# Experimental: an arm64 runtime

A Wine engine that runs natively on Apple silicon instead of under Rosetta: Wine's own code is arm64, x86_64 Windows
programs run as ARM64EC through Apple's CrossArchitecture (or [FEX](https://github.com/FEX-Emu/FEX), which the engine
is built with), and [DXMT](https://github.com/3Shain/dxmt)'s ARM64X build draws Direct3D 11 natively. I've played on it
since 2026-12-19. The main guide stays on the Rosetta engine: this one needs an Apple Developer account, a clone of a
bottle that the Rosetta engine set up, and macOS 27 for CrossArchitecture.

| Piece | Source |
| --- | --- |
| Wine 11.23 | [dappermint/winecx](https://github.com/dappermint/winecx) `wine1123` (CodeWeavers' CrossOver tree, which has native arm64 macOS support), plus `patches/wine`: arm64 fixes from dappermint's `arm64-1117` branch and FEX as the default emulator |
| FEX | FEX-2612.1, plus `patches/fex`: the macOS unix helpers from [MetalSharp-Wine](https://github.com/metalsharp/MetalSharp-Wine) |
| DXMT | the v0.81 release's ARM64EC build |

Pins are in `versions.env`.

## Status: Mass Effect 1 runs, with Apple's CrossArchitecture (December 2026)

Game Porting Toolkit 4.0 beta 4 brought CrossArchitecture, Apple's x86_64 emulator for arm64 Wine, with the interface
Wine loads FEX through. With it in place of FEX (`arm64/crossarch.sh`), on an M3 Pro with macOS 27.3, Steam, the EA app
and the launcher run, and Mass Effect 1 plays on DXMT, streamed to Moonlight at 1080p60 for 2 hours 17 minutes in one
go. Not tried yet: ME2 and ME3, D3DMetal on this engine.

Standing in one indoor scene at 1512x982, 10 s each, with the display's 120 Hz as the limit:

| | VSync on | VSync off | Slowest 1% of frames, VSync off |
| --- | --- | --- | --- |
| This engine, CrossArchitecture, DXMT 0.81 | 119, 109 fps | 119, 120 fps | 12 - 13 ms |
| Rosetta runtime 4.9.0, DXMT 0.80 | 119, 119 fps | 116, 90 fps | 19 - 20 ms |

At 3024x1964 (the built-in display's own pixels, with Wine's RetinaMode on) both engines ran the same scene at 53 fps
with the GPU 99% busy, two launches each. The GPU is the limit there, so don't expect this engine to raise the frame
rate at 1440p or 4K.

What it took, and what to know:

- EA's `Activation64.dll` in the launcher reads `kernel32.dll` from disk, adds `LoadLibraryW`'s export address to
  kernel32's base, and starts a thread there in the game. A hybrid (ARM64X) DLL's file holds the native ARM64 export
  table; the x64 one exists only once Wine maps it into an x64 process. So the thread started on arm64 code and the
  game crashed. `crossarch.sh` gives the bottle a `kernel32.dll` whose file lists the x64 addresses. Wine itself runs
  the engine's copy.
- The bottle must be a clone of the Rosetta one: this engine runs no 32-bit programs, and Steam's setup,
  `SteamService.exe`, `vc_redist` and the EA app's installer are 32-bit. Steam reports a service error; cancel it.
- With FEX-2612.1 instead, Multiblock (on by default) breaks the launcher's Bink 2 splash movie (a NULL buffer in
  `bink2w64.dll`); `FEX_MULTIBLOCK=0` fixes it, at a cost in speed. Turning several of FEX's safer options on at once
  broke the EA app's OpenGL. The game hasn't been tried on FEX since the `kernel32.dll` fix.
- Fixed on the way, in `patches/`: wine.inf naming FEX, macOS ID registers and `CTR_EL0` for FEX (macOS traps reads of
  them), and the wineserver's msync crash (`mach_vm_map` with an uninitialised address).
- macOS knows this engine's windows as "CrossOver-Hosted Application" (`CFBundleName` in `wine.app`), not "wine". A
  Sunshine tile whose `capture-apps` lists only `wine` streams black and leaves the game off the virtual display.
- Wine saves crash reports to the bottle's `drive_c/users/crossover/Desktop`.

## Why it needs a provisioning profile

arm64 macOS reserves the low 4 GB of every process, where Windows programs expect to live. Apple's
`com.apple.developer.cross-architecture-support` entitlement (macOS 26.4 and later) lets Wine take it
back, and macOS grants it only to an app bundle that embeds a provisioning profile allowing it.
Without it, Wine's loader starts and then can't run any Windows program.

1. In your Apple Developer account, make an App ID (say `com.example.wine.arm64`) with the
   Cross-architecture Compatibility capability, and a provisioning profile for it and this Mac.
2. Keep the profile somewhere stable and name it in `config.env`:

   ```sh
   GS_ARM64_PROFILE="$HOME/.config/mac-game-streaming/wine-arm64.provisionprofile"
   ```

3. After unpacking a runtime, sign its loader: `arm64/sign.sh /path/to/Libraries`.

## A second bottle

The arm64 engine gets its own config, engine folder and bottle, next to the Rosetta ones, so the two can be
compared on the same game. Every script takes the config from `GS_CONFIG`.

1. Copy `config.env` to `arm64.env` in the same folder, and change `GS_RUNTIME` and `WINEPREFIX` to a new
   engine folder (ending in `/Libraries`) and a new bottle. Add `GS_ARM64_PROFILE`.
2. Install the newest build of the engine and sign it:
   `GS_CONFIG=~/.config/mac-game-streaming/arm64.env arm64/install-runtime.sh`
3. Clone the Rosetta bottle (`arm64/clone-bottle.sh` says why a fresh one won't do yet). An APFS clone takes
   no space until a file changes, and brings Steam, the game and the EA app, signed in:
   `GS_CONFIG=... arm64/clone-bottle.sh "/path/to/the/Rosetta/bottle"`
4. With the same `GS_CONFIG` in front: `gs run wineboot -u` to refresh Wine's own files for this engine,
   then `scripts/install.sh` and the game's setup (`examples/mass-effect-le/setup-d3d.sh` and the rest), which
   put this engine's DXVK and DXMT in place of the Rosetta engine's.
5. To use CrossArchitecture, open the Game Porting Toolkit's "Evaluation environment for Windows games" disk image,
   quit the bottle, and run `GS_CONFIG=... arm64/crossarch.sh "/Volumes/Evaluation environment for Windows games 4.0 beta 4"`.
   `crossarch.sh --remove` goes back to FEX (not tried). Run it again after another `wineboot -u` or a new engine.
6. To stream from it, the tiles' `capture-apps` need `"CrossOver-Hosted Application"` as well as `"wine"`. The example's
   have both; change tiles you added earlier on Sunshine's web page.
7. To make it the default for `gs`, the tiles and the Mac app, quit the bottle, keep the Rosetta config under another
   name and link this one in its place. Point the link at the other file to go back; Mass Effect's saves are in
   `~/Documents`, so both bottles use the same ones.

   ```sh
   cd ~/.config/mac-game-streaming
   mv config.env rosetta.env
   ln -s arm64.env config.env
   ```

## Building

GitHub's `arm64 runtime` workflow builds `Libraries.tar.gz` on a macOS runner. To build here (about
10 GB in `~/Library/Caches/mac-game-streaming/arm64`, or `ARM64_WORK`):

```sh
brew install bison pkgconf ninja freetype gnutls molten-vk
arm64/build-wine.sh out/wine
arm64/build-fex.sh out/fex
arm64/package.sh out/wine out/fex out/Libraries
arm64/sign.sh out/Libraries
```

The Windows side is built with llvm-mingw, the only toolchain for ARM64EC. winecx-gptk builds its
x86_64 runtime with gcc because Steam never finished logging in with an llvm-mingw `kernelbase.dll`;
watch for that here.
