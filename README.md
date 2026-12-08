# Windows Steam games on a Mac, for free

Everything in this guide is free and open source: the Wine engine that runs Windows Steam and your games, the
Direct3D layers that draw them with Metal, Sunshine and Moonlight for streaming, and the controller driver. You need
the games themselves, and nothing else to buy.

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
agent that can run Terminal commands (Claude Code, Codex, etc) can do most of it with you. Paste this in to start:

```
Help me set up Windows Steam games on my Mac by following https://github.com/dave-atx/mac-game-streaming. First ask me which game, whether I want to stream it to an Apple TV or iPad, and whether I'll use a controller; then do the steps that apply, and hand me the commands that start Steam, a game or Sunshine to run myself (Wine and Sunshine pass on your environment, tokens included, to everything they start).
```

The agent can't allow macOS permission prompts or sign in to Steam for you; it'll stop and ask when it gets there.

## What it's made of

| Piece | What it does | License |
|---|---|---|
| [winecx-gptk](https://github.com/dappermint/winecx-gptk) runtime 4.9.0 | Wine 11.23 with CodeWeavers' open-source CrossOver changes (the engine Whisky used), and DXMT and DXVK | LGPL / zlib |
| [DXMT](https://github.com/3Shain/dxmt) | Direct3D 10 / 11 on Metal, for the games | LGPL |
| [DXVK](https://github.com/doitsujin/dxvk) | Direct3D 11 on Vulkan, for Steam's own window | zlib |
| [Sunshine, gamepad fork](https://github.com/dave-atx/sunshine-macos-gamepads) | Streams the game; adds Mac gamepads and the stream's own display to [Sunshine](https://github.com/SunshineStream/Sunshine) | GPL |
| [Moonlight](https://moonlight-stream.org) | Plays the stream on the Apple TV, iPad, etc | GPL |
| [OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver) | Turns a streamed controller into a gamepad on the Mac | Apache |
| This repo | `gs` (start, stop, status), the per-game scripts and the Mac app | MIT |

What won't work: games with anti-cheat generally don't run under Wine, and HDR isn't supported. DirectX 11 games
are the sweet spot; see [DirectX 9 and 12 games](#directx-9-and-12-games).

## Part 1: Steam and your games on the Mac

### What you need

- A Mac with Apple silicon. I've only tested macOS 27.
- Enough disk for your games inside Wine (Mass Effect Legendary Edition takes about 115 GB).

### 1. Rosetta, this repo and `gs`

Open Terminal (Applications > Utilities). Rosetta runs Intel programs, and Wine is one. Then get this repo (if macOS
offers to install the command line developer tools for `git`, accept and run the line again):

```sh
softwareupdate --install-rosetta --agree-to-license
git clone https://github.com/dave-atx/mac-game-streaming.git ~/mac-game-streaming
```

Make the `gs` command available and create its settings file:

```sh
mkdir -p ~/.local/bin ~/.config/mac-game-streaming
ln -sf ~/mac-game-streaming/scripts/gs ~/.local/bin/gs
cp ~/mac-game-streaming/config.env.example ~/.config/mac-game-streaming/config.env
```

If `gs` later says "command not found", run `echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc` and open a new
Terminal window. The settings file says where the engine and the bottle live; the defaults work if you follow this
guide as written.

### 2. The Wine engine

Download the engine in Terminal (a browser download gets flagged, and macOS then blocks Wine's unsigned programs),
and check it arrived intact:

```sh
R="$HOME/Library/Application Support/mac-game-streaming/runtime/winecx-gptk-4.9.0"
mkdir -p "$R" && cd "$R"
curl -LO https://github.com/dappermint/winecx-gptk/releases/download/runtime-v4.9.0/Libraries.tar.gz
shasum -a 256 Libraries.tar.gz
```

The last line has to print `9842da3ec082536a8b872dced01575eeb67fab42a2834bf9b00db82bdeba1717`. If it does, unpack it:

```sh
tar -xzf Libraries.tar.gz && rm Libraries.tar.gz && cd ~
```

### 3. A bottle with Steam in it

> [!NOTE]
> Standard Wine steps, but I haven't run this exact sequence on a fresh Mac (my bottle was converted from CrossOver).

A bottle is a folder that Wine treats as a Windows PC. Each Terminal window you use for Wine needs the engine set up
first, so paste this at the start:

```sh
export GS_HOME=~/mac-game-streaming
. "$GS_HOME/scripts/wine-env.sh"
```

Create the bottle (a minute or two; windows may flash up):

```sh
mkdir -p "$WINEPREFIX" && wine wineboot
```

Download Steam's Windows installer (`SteamSetup.exe`, from [store.steampowered.com/about](https://store.steampowered.com/about/))
and install it:

```sh
wine ~/Downloads/SteamSetup.exe
```

Steam's window only draws with DXVK. Set that up for Steam's web helper alone:

```sh
for dll in d3d11 d3d10core; do
  cp "$GS_RUNTIME/DXVK/x64/$dll.dll" "$WINEPREFIX/drive_c/windows/system32/"
  cp "$GS_RUNTIME/DXVK/x32/$dll.dll" "$WINEPREFIX/drive_c/windows/syswow64/"
  wine reg add 'HKCU\Software\Wine\AppDefaults\steamwebhelper.exe\DllOverrides' /v $dll /t REG_SZ /d native /f
done
```

Then start Steam, sign in and install your game:

```sh
wine "C:\\Program Files (x86)\\Steam\\steam.exe"
```

### 4. Direct3D for each game

Games draw with DXMT, which goes next to each game's `.exe` (Windows loads DLLs from the program's own folder first),
plus a setting that tells Wine to use it for that program. With the game installed, set `EXE` to the full path of the
game's `.exe` (in the Finder, right-click it while holding Option and choose Copy as Pathname) and run:

```sh
EXE="paste the path here"
cp "$GS_RUNTIME"/DXMT/x64/{d3d11,dxgi,d3d10core}.dll "$(dirname "$EXE")/"
for dll in d3d11 dxgi d3d10core; do
  wine reg add "HKCU\\Software\\Wine\\AppDefaults\\$(basename "$EXE")\\DllOverrides" /v $dll /t REG_SZ /d native /f
done
```

Do the same for the game's own launcher if it has one. Don't switch these DLLs for the whole bottle: Steam's window
goes black. For Mass Effect, `examples/mass-effect-le/setup-d3d.sh` does all of this, Steam included.

#### DirectX 9 and 12 games

The steps above are for DirectX 10 and 11, which DXMT handles. I've only run DirectX 11 games, so the rest is what I'd
try first:

- **DirectX 9:** skip step 4. Wine draws these itself.
- **DirectX 12:** if the game also has a DirectX 11 mode, use it (in its settings, or a launch option like `-dx11`;
  check the game's PCGamingWiki page) and follow step 4. Otherwise it goes through Wine's own DirectX 12, which is hit
  or miss. Apple's D3DMetal (part of the Game Porting Toolkit) runs more DirectX 12 games and this engine can load
  it, but it's free to download, not open source, so it's outside this guide.

### 5. Play

Start Steam (the last command in step 3) and press Play. In the game's settings, choose borderless (windowed
fullscreen) over exclusive fullscreen; it behaves better under Wine, and streaming needs it.

When you're done, quit the game and Steam normally. `gs quit` closes anything left running in the bottle.

### 6. A Mac app for the game

`examples/mass-effect-le/mac-app/install.sh` builds a "Mass Effect Legendary Edition" app in Applications, with the
icon taken from your installed game. Opening it starts Steam and the game on your main screen. Quitting it, or
quitting inside the game, closes the game, waits for the EA app to finish uploading your cloud save, then stops the
bottle. Run `install.sh` again if you move this repo.

For another game, copy `examples/mass-effect-le` to a folder of its own and change the names: the Steam app id in
`me-launch.sh` (it's in the game's store page URL), the process names the scripts wait for, and the game's `.exe` in
`mac-app/install.sh` for the icon. Mass Effect needs extras most games won't, like waiting for EA's cloud sync and
pressing through its launcher; drop those.

### Playing with a controller on the Mac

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
   and drag **Sunshine** into Applications.
   It's signed and notarized. Quit any other Sunshine first.
2. Start it with `gs up`, rather than from the Finder (it starts OpenJoystickDriver too, if you set that up in
   part 3).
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

Each tile is an entry in `~/.config/sunshine/apps.json`. The Mass Effect example's are in
`examples/mass-effect-le/apps.json`: one that stops at the game's launcher, and one each for ME1, ME2 and ME3 that go
straight into the game.

1. Stop Sunshine with `gs down` and back up its list:

   ```sh
   cp ~/.config/sunshine/apps.json ~/.config/sunshine/apps.json.backup
   ```

2. Print the example's entries with your path filled in:

   ```sh
   sed "s|/Users/YOU/src/mac-game-streaming|$HOME/mac-game-streaming|g" ~/mac-game-streaming/examples/mass-effect-le/apps.json
   ```

3. Open `~/.config/sunshine/apps.json` in TextEdit. Copy the entries you want (each `{ ... }` block) from Terminal into
   the list between `"apps": [` and its `]`, with a comma between entries, and save. Check the file still reads:

   ```sh
   python3 -m json.tool ~/.config/sunshine/apps.json > /dev/null && echo ok
   ```

4. `gs up`.

The important part of each entry is `"capture-apps": ["wine"]`: Sunshine then streams only the game's windows
(Windows programs all run as "wine" on the Mac) and moves them onto the stream's display. Put it on each game, not
in `sunshine.conf`, where it would apply to Desktop too and turn it black. Sunshine's web page keeps the setting when
you edit an app there, but doesn't show it.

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

- **Direct3D:** `setup-d3d.sh` sets up Steam, all three games and the launcher (part 1, steps 3 and 4).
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
| `gs up` | Starts OJD and Sunshine. Neither starts by itself after a restart. |
| `gs down` | Stops them. |
| `gs quit` | Closes the game safely. |
| `gs logs` | Follows the logs, for when something goes wrong. |

## Troubleshooting

| What you see | What to do |
|---|---|
| Steam's window is black | Steam's web helper isn't using DXVK (part 1, step 3), or the DLLs were switched for the whole bottle. |
| The game won't start or shows nothing | Check its Direct3D setup (part 1, step 4), and that it doesn't use anti-cheat. |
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

`tests/trace/run.sh` checks what the scripts would run, without Wine or a game; `AGENTS.md` has the rules. Each game
gets its own folder under `examples/`.

License: MIT (`LICENSE`).
