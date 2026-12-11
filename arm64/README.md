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
