# Windows Steam games on a Mac, for free

Everything in this guide is free and open source, or free from Apple: the Wine engine that runs Windows Steam and
your games, the Direct3D layers that draw them with Metal (Apple's D3DMetal for DirectX 12), Sunshine and Moonlight
for streaming, and the controller driver. You need the games themselves, and nothing else to buy.

It covers:

- **Running Windows Steam and its games on your Mac** with a current free Wine engine, plus a Mac app per game, so
  you can start one from the Dock or Spotlight like any other app.
- **Optional: streaming them to an Apple TV (or iPad)** with Sunshine and Moonlight, up to 4K at 60 fps, on a display
  made for the stream so your own screens and windows stay as they are.
- **Optional: an Xbox controller**, paired to the Mac for playing there, or to the Apple TV for streaming, rumble
  included.

I've been playing Mass Effect Legendary Edition this way daily on a MacBook Pro (M3 Pro, 18 GB, macOS 27),
streaming to an Apple TV 4K over Wi-Fi. Mass Effect is the worked example in `examples/`, and the same steps apply to
other Steam games. Setup needs Terminal (you paste commands, no programming involved). It's a work in progress, and
the steps I haven't run on a fresh Mac are marked; issues and corrections are welcome.

**Do it yourself, or have your AI agent help.** Everything below is written for a person to follow, but a coding
agent that can run Terminal commands (Claude Code, Codex, etc) can do the Terminal parts with you. Paste this in:

```
Clone https://github.com/dave-atx/mac-game-streaming and help me set it up, following "Helping someone set this up" in its AGENTS.md.
```

It'll ask which games you want and whether you want to stream or use a controller, and stop for the parts only you
can do, like allowing permissions and signing in to Steam.

## What it's made of

| Piece | What it does | License |
|---|---|---|
| [winecx-gptk](https://github.com/dappermint/winecx-gptk) runtime 4.9.0 | Wine 11.23 with CodeWeavers' open-source CrossOver changes (the engine of frankea's Whisky fork), with DXMT and DXVK | LGPL / zlib |
| [DXMT](https://github.com/3Shain/dxmt) | Direct3D 10 / 11 on Metal, for games | LGPL |
| [DXVK](https://github.com/doitsujin/dxvk) | Direct3D 11 on Vulkan, for Steam's own window | zlib |
| [D3DMetal](https://developer.apple.com/games/game-porting-toolkit/) (optional) | Apple's Direct3D 11 / 12 on Metal, from the Game Porting Toolkit, for DirectX 12 games | Free from Apple with an Apple Account; not open source |
| [Sunshine, gamepad fork](https://github.com/dave-atx/sunshine-macos-gamepads) | Streams the game; adds Mac gamepads and the stream's own display to [Sunshine](https://github.com/SunshineStream/Sunshine) | GPL |
| [Moonlight](https://moonlight-stream.org) | Plays the stream on the Apple TV, iPad, etc | GPL |
| [OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver) | Turns a streamed controller into a gamepad on the Mac | Apache |
| This repo | `install.sh`, `gs` (start, stop, status and the setup commands), the per-game scripts and the Mac app | MIT |

What won't work: games with anti-cheat generally don't run under Wine, and HDR isn't supported.

## Part 1: Steam and your games on the Mac

You need a Mac with Apple silicon (I've only tested macOS 27), and room for your games: Mass Effect Legendary
Edition takes about 115 GB.

### 1. Install

Open Terminal (Applications > Utilities), get this repo and run its installer. If macOS offers to install the command
line developer tools for `git`, accept, then run the lines again.

```sh
git clone https://github.com/dave-atx/mac-game-streaming.git ~/mac-game-streaming
~/mac-game-streaming/scripts/install.sh
```

It sets up everything that doesn't need you, and is safe to run again:

- Rosetta, which runs Intel programs; Wine is one.
- The `gs` command, which this guide uses from here on. If the installer says `~/.local/bin` isn't on your PATH,
  run the line it prints and open a new Terminal window.
- The Wine engine, downloaded in Terminal (a browser download gets flagged, and macOS then blocks Wine's unsigned
  programs) and checked against the hash it should have.
- A bottle: a folder Wine treats as a Windows PC, where Steam and your games go.
- DXVK for Steam's window, which is black without it.

Where these go is in `~/.config/mac-game-streaming/config.env`. The defaults are fine.

### 2. Steam

> [!NOTE]
> I haven't run steps 2 and 3 on a fresh Mac yet (my bottle was converted from CrossOver).

Download Steam's Windows installer (`SteamSetup.exe`, from [store.steampowered.com/about](https://store.steampowered.com/about/)),
install it in the bottle, then start Steam, sign in and install your game:

```sh
gs run ~/Downloads/SteamSetup.exe
gs steam
```

`gs run` starts any Windows program in the bottle, like an installer.

### 3. Direct3D for each game

How a game draws depends on its DirectX version. PCGamingWiki lists it for most games.

- **DirectX 10 or 11:** DXMT. Point `gs d3d` at the game's `.exe` (and its launcher's, if it has one); it puts
  DXMT next to it and tells Wine to use it for that program only. Type `gs d3d ` (with the space), drag the `.exe`
  from the Finder onto the Terminal window to fill in its path, and press Return. The bottle is in
  `~/Library/Application Support/mac-game-streaming/bottles` (in the Finder, Go > Go to Folder); Steam games are
  under `drive_c/Program Files (x86)/Steam/steamapps/common`.

- **DirectX 12:** Apple's D3DMetal. Download "Evaluation environment for Windows games" from Apple's
  [Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/) page (sign in with your Apple
  Account), and open the disk image. Then type this (with the trailing space), drag the mounted disk from the
  Finder's sidebar onto the Terminal window, and press Return:

  ```sh
  ~/mac-game-streaming/scripts/install.sh --d3dmetal 
  ```

  It copies D3DMetal into the engine, keeping Wine's own files. After that, every game you haven't pointed `gs d3d`
  at draws with D3DMetal, DirectX 11 ones included. To undo it, run
  `~/mac-game-streaming/scripts/install.sh --remove-d3dmetal`. I haven't run a DirectX 12 game myself, so this one is untested here.
- **DirectX 9:** nothing to do. Wine draws these itself.

Many DirectX 12 games also have a DirectX 11 mode (in their settings, or a launch option like `-dx11`); that's worth
trying with DXMT if D3DMetal gives you trouble. Don't change Direct3D for the whole bottle: Steam's window goes
black.

### 4. Play

Start Steam with `gs steam` and press Play. In the game's settings, choose borderless (windowed fullscreen) over
exclusive fullscreen; it behaves better under Wine, and streaming needs it. When you're done, quit the game and Steam
as usual; `gs quit` closes anything left running in the bottle.

### 5. A Mac app for the game

`examples/mass-effect-le/mac-app/install.sh` builds a "Mass Effect Legendary Edition" app in Applications, with the
icon taken from your installed game. Opening it starts Steam and the game on your main screen. Quitting it, or
quitting inside the game, closes the game, waits for the EA app to finish uploading your cloud save, then stops the
bottle. Run `mac-app/install.sh` again if you move this repo.

For another game, copy `examples/mass-effect-le` to a folder of its own and change the names: the Steam app id in
`me-launch.sh` (it's in the game's store page URL), the process names the scripts wait for, and the game's `.exe` in
`mac-app/install.sh` for the icon. Mass Effect needs extras most games won't, like waiting for EA's cloud sync and
pressing through its launcher; drop those.

### A controller on the Mac

Pair an Xbox controller with the Mac in System Settings > Bluetooth. The engine reads controllers through SDL, so
games see it as an Xbox controller. Nothing else to install.

## Part 2 (optional): stream to an Apple TV

Sunshine on the Mac streams the game to Moonlight on an Apple TV or iPad. This fork of Sunshine makes a display just
for the stream at the size Moonlight asks for (1920x1080 for an Apple TV at 1080p, 3840x2160 at 4K, the iPad's own
size on an iPad), and removes it when the stream ends. The game renders at exactly that size, and nothing on your
own screens moves or changes size. Only the game's windows go into the stream, so notifications, your browser and the
Dock stay off the TV.

The stream keeps up with 4K60 (measured on an M3 Pro), so the limit is how fast your Mac runs the game. Mass Effect 1
holds 60 fps at 1080p on an M3 Pro and drops to about 35 at 1440p, so I play it at 1080p.

### 1. Install Sunshine

1. Download the latest version of Sunshine with gamepads,
   [`Sunshine-gamepads-<version>-arm64.dmg`](https://github.com/dave-atx/sunshine-macos-gamepads/releases/latest),
   and drag **Sunshine** into Applications. It's signed and notarized. Quit any other Sunshine first.
2. Start it with `gs up`. It also starts OpenJoystickDriver if you set that up in part 3, and starts Sunshine with a
   clean environment, which matters if an AI agent's Terminal is the one starting it.
3. Open Sunshine's settings page at <https://localhost:47990> (the browser warns about the certificate; that's
   expected for a page on your own Mac) and create a username and password.
4. Allow Sunshine's permissions in System Settings > Privacy & Security. macOS asks for most of them at the first
   stream, on the Mac's screen, so do that one sitting at the Mac.

   | Permission | Why |
   |---|---|
   | Screen & System Audio Recording | The picture and sound. Run `gs down` and `gs up` after allowing it. |
   | Device Control and Data Access (Accessibility before macOS 27) | Moonlight's mouse and keyboard, and moving the game onto the stream's display. If Sunshine isn't listed, add it with +. |
   | Local Network | Talking to the Apple TV. Asked again after each Sunshine update. |

5. Open `~/.config/sunshine/sunshine.conf` (in the Finder, Go > Go to Folder, paste `~/.config/sunshine`, and open it
   with TextEdit), add this line, save, and restart Sunshine with `gs down` and `gs up`:

   ```ini
   virtual_display = enabled
   ```

### 2. Pair the Apple TV

1. Install [Moonlight](https://apps.apple.com/app/moonlight-game-streaming/id1000551566) on the Apple TV and open it.
   Select your Mac; Moonlight shows a PIN.
2. On the Mac, open <https://localhost:47990>, go to **PIN** and enter it.
3. Try the **Desktop** tile. The TV should show an empty desktop (the stream's own display). Quit it from Moonlight.

In Moonlight's settings, pick the resolution you want the game to run at and 60 FPS, and keep the codec on HEVC
(H.265): at 4K, H.264 manages only about 30 fps. If the picture breaks up over Wi-Fi, lower the bitrate. A lower
bitrate only costs sharpness; no setting dropped frames when I measured it.

### 3. Add your game as a tile

Each tile is an entry in Sunshine's app list. For the Mass Effect example (a tile that stops at the game's launcher,
and one each for ME1, ME2 and ME3 that go straight into the game):

```sh
gs add-app mass-effect-le
```

It adds the example's entries with this repo's path filled in, skips any already there, and keeps the old list as
`apps.json.backup`. Restart Sunshine afterwards (`gs down`, `gs up`). For another game, put an `apps.json` like the
example's in its own folder under `examples/` and add that.

The important part of each entry is `"capture-apps": ["wine"]`: Sunshine then streams only the game's windows
(Windows programs all run as "wine" on the Mac) and moves them onto the stream's display. It belongs on each game,
not in `sunshine.conf`, where it would apply to Desktop too and turn it black. Sunshine's web page keeps the setting
when you edit an app there, but doesn't show it.

For a picture on the tile, add `"image-path"` with a PNG in portrait (2:3, like Steam's 600 x 900 library covers;
`sips -s format png cover.jpg --out cover.png` converts a JPEG), or use **Find Cover** when editing the app on the web
page. Restart Sunshine and reopen Moonlight after changing one.

### 4. Play

1. **Unlock the Mac at the Mac.** Sunshine won't start a stream while it's locked (adding a display to a locked Mac
   once froze macOS's window server until a forced restart), and Moonlight says so. An unlock over Screen Sharing
   only lasts while that session stays connected.
2. **Turn on a Focus.** Notifications make the stream's sound stutter.
3. Pick the tile in Moonlight. The first start after a reboot takes a minute while Steam comes up.
4. To finish, quit the app from Moonlight (back on its list of apps, open the game's tile menu and choose Quit App).
   That closes the game properly. Leaving the stream without quitting keeps the game running for next time.

**On an iPad:** pair Moonlight the same way, and with the iPad in landscape choose the full-screen resolution in
Moonlight's settings. The game then runs at the iPad's own size and shape (2420 x 1668 on an 11" iPad Pro), and the
example scripts point the game at that size. It's about twice the pixels of 1080p, so expect fewer frames: Mass
Effect 1 ran at 50 - 60 fps on the M3 Pro.

## Part 3 (optional): a controller for streaming

Pair the controller with the Apple TV (or iPad), and Sunshine hands it to the game as an Xbox controller through
OpenJoystickDriver (OJD), with rumble coming back to the controller in your hand.

1. Download OJD 0.6.1 or later from its [releases](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver/-/releases),
   drag it into Applications and open it. Allow what it asks for: Input Monitoring, Device Control and Data Access,
   and its driver extension in System Settings > General > Login Items & Extensions > Driver Extensions.
2. Check it with `ojd diagnose`. If `ojd` isn't found, let OJD install its command, or run
   `sudo ln -sf /Applications/OpenJoystickDriver.app/Contents/MacOS/OpenJoystickDriver /usr/local/bin/ojd`.
3. Add these lines to `~/.config/sunshine/sunshine.conf`, then `gs down` and `gs up`:

   ```ini
   controller = enabled
   ojd_gamepads = enabled
   ojd_rumble = enabled
   ```

## The Mass Effect example

`examples/mass-effect-le/` runs Mass Effect Legendary Edition through Windows Steam and the EA app. On top of the
parts above, it needs:

- **Direct3D:** `setup-d3d.sh` points all three games and the launcher at DXMT in one go (the same as `gs d3d` on
  each).
- **The EA app:** start the game from Steam once on the Mac; it installs the EA app and asks you to sign in.
- **Borderless:** start ME1, ME2 and ME3 once each and set the display mode to borderless in the graphics settings.
  The scripts then point the game at the right display and size at every start.
- **ME1's sound:** ME1 crackles under Wine with its own audio library. With ME1 closed, `setup-openal.sh` swaps in
  OpenAL Soft (a pinned download, with the original kept). Steam's "Verify integrity of game files" puts the original
  back, so run it again after one.
- **Quitting:** `me-quit.sh` waits for the EA app's cloud save upload before stopping the bottle. Stopping Wine in the
  middle of it leaves your save locked for about five minutes ("Your latest sync was interrupted").

## `gs`

| Command | What it does |
|---|---|
| `gs` | Whether the Mac can stream (unlocked, awake), Sunshine, OJD, the stream's display, memory, the game and the last cloud save sync. |
| `gs run PROGRAM.exe` | Starts a Windows program in the bottle, such as an installer. |
| `gs steam` | Starts Steam. |
| `gs d3d GAME.exe` | Sets a DirectX 10 / 11 game up to draw with DXMT. |
| `gs add-app EXAMPLE` | Adds an example's tiles to Sunshine. |
| `gs up` | Starts OJD and Sunshine. Neither starts by itself after a restart. |
| `gs down` | Stops them. |
| `gs quit` | Closes the game safely. |
| `gs logs` | Follows the logs, for when something goes wrong. |

`gs run` and `gs steam` start Wine with a clean environment, and `gs up` does the same for Sunshine: whatever
starts a Windows program passes its settings on to it, and in an AI agent's Terminal those include its access
tokens.

## Troubleshooting

| What you see | What to do |
|---|---|
| Steam's window is black | Run `~/mac-game-streaming/scripts/install.sh` again; it puts Steam's DXVK setup back. |
| A game won't start or shows nothing | Check its Direct3D setup (part 1, step 3), and that it doesn't use anti-cheat. With D3DMetal installed, try DXMT on it with `gs d3d`. |
| Moonlight says the Mac is locked | Unlock it at the Mac and start again. |
| "Another client is starting a stream" | Another device is starting one. Try again in a moment. |
| "The virtual display took too long to come up" | Try again. If it keeps happening, `gs down`, `gs up`. |
| Desktop streams black | `capture_apps` is set in `sunshine.conf`. Remove it there and keep `"capture-apps"` on the games. |
| Black stream once the game starts | The game is in exclusive fullscreen. Switch it to borderless. |
| An empty desktop instead of the game | The game opened on another screen. Quit from Moonlight and start it again. |
| No controller in a streamed game | Run `ojd diagnose`. If OJD restarted during the game, restart the game; a running game doesn't notice a new controller. |
| Under 60 fps at 4K | Check Moonlight uses HEVC. Otherwise your Mac can't run the game that fast; choose a lower resolution. |
| Crackling sound | Turn on a Focus and quit browsers (`gs` warns when memory runs short). Mass Effect 1: `setup-openal.sh`. |
| A permission never got asked for | Allow Sunshine in System Settings > Privacy & Security, then `gs down`, `gs up`. |

## What I tried and didn't use

- **CrossOver:** works, but it's paid, and this engine carries the same open-source changes.
- **One Direct3D setting for the whole bottle:** it breaks either Steam or the game.
- **Making the stream's display the main display:** windows keep their positions, so whatever sat on your main screen
  lands in the stream, notifications follow it, and macOS undoes it whenever displays change.
- **A dummy HDMI plug or a display utility:** the stream's own display does the job and goes away afterwards.

## Credits

- dappermint and frankea for the [winecx-gptk](https://github.com/dappermint/winecx-gptk) engine, CodeWeavers for
  the open-source changes it carries, and the DXMT and DXVK authors.
- [srikanthamsa/sunshine-macos-gamepads](https://github.com/srikanthamsa/sunshine-macos-gamepads), where Sunshine's
  OpenJoystickDriver support started, and xsyetopz for
  [OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver).
- LizardByte and the SunshineStream maintainers for [Sunshine](https://github.com/SunshineStream/Sunshine) and
  [libvirtualdisplay](https://github.com/LizardByte/libvirtualdisplay), and the [Moonlight](https://moonlight-stream.org)
  developers.

## For contributors

`tests/trace/run.sh` checks what the scripts would run, without Wine or a game; `AGENTS.md` has the rules and the
checks to run. Each game gets its own folder under `examples/`.

License: MIT (`LICENSE`).
