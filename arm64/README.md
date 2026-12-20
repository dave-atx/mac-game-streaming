# Experimental: an arm64 runtime

A Wine engine that runs natively on Apple silicon instead of under Rosetta: Wine's own code is arm64,
x86_64 Windows programs run through [FEX](https://github.com/FEX-Emu/FEX) as ARM64EC, and
[DXMT](https://github.com/3Shain/dxmt)'s ARM64X build draws Direct3D 11 natively. It exists to find out
whether it beats the Rosetta runtime for Mass Effect Legendary Edition. Until then it isn't part of the
guide.

| Piece | Source |
| --- | --- |
| Wine 11.23 | [dappermint/winecx](https://github.com/dappermint/winecx) `wine1123` (CodeWeavers' CrossOver tree, which has native arm64 macOS support), plus `patches/wine`: arm64 fixes from dappermint's `arm64-1117` branch and FEX as the default emulator |
| FEX | FEX-2612.1, plus `patches/fex`: the macOS unix helpers from [MetalSharp-Wine](https://github.com/metalsharp/MetalSharp-Wine) |
| DXMT | the v0.81 release's ARM64EC build |

Pins are in `versions.env`.

## Status: Mass Effect 1 runs, with Apple's CrossArchitecture (December 2026)

Game Porting Toolkit 4.0 beta 4 brought CrossArchitecture, Apple's x86_64 emulator for arm64 Wine, with the interface
Wine loads FEX through. With it in place of FEX (`arm64/crossarch.sh`), on an M3 Pro with macOS 27.3, Steam, the EA app
and the launcher run, and Mass Effect 1 loads a save on DXMT. Not tried yet: ME2 and ME3, a stream, longer play.

Standing in one indoor scene at 1512x982, 10 s each, with the display's 120 Hz as the limit:

| | VSync on | VSync off | Slowest 1% of frames, VSync off |
| --- | --- | --- | --- |
| This engine, CrossArchitecture, DXMT 0.81 | 119, 109 fps | 119, 120 fps | 12 - 13 ms |
| Rosetta runtime 4.9.0, DXMT 0.80 | 119, 119 fps | 116, 90 fps | 19 - 20 ms |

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
   `crossarch.sh --remove` goes back to FEX.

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
