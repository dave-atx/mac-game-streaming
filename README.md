# Stream Windows games from your Mac to an Apple TV

Play a Windows game that runs on your Mac, on the TV, with a controller in your hand. This guide puts together:

- **Sunshine** on the Mac and **Moonlight** on the Apple TV (or an iPad) to stream the game, up to 4K at 60 fps.
- A **free Wine engine** to run Windows Steam and the game, with no CrossOver license.
- A **virtual display** for the stream, so your own screens, desktop and windows stay as they are.
- An **Xbox controller** paired to the Apple TV that the game sees as a real gamepad, rumble included.

It's been used daily on a MacBook Pro (M3 Pro, 18 GB, macOS 27) streaming Mass Effect Legendary Edition to an Apple
TV 4K over Wi-Fi. The Mass Effect setup is included as a worked example; other games need their own launch scripts,
modeled on it.

> [!NOTE]
> This is a work in progress, put together for one Mac and one game. It needs the Terminal for setup (you'll paste
> commands, no programming required), and some steps haven't been tried on a fresh Mac yet; they're marked. Issues
> and corrections are welcome.

## What you get

- **The game on the TV at the TV's resolution.** Sunshine makes a display just for the stream, at whatever size
  Moonlight asks for: 1920x1080 for an Apple TV set to 1080p, 3840x2160 for 4K, the iPad's own size on an iPad. The
  game renders at exactly that size, with no scaling or black bars.
- **Up to 4K at 60 fps.** The stream itself keeps up with 4K60 (measured on an M3 Pro), so the limit is how fast your
  Mac runs the game. Mass Effect 1 holds 60 fps at 1080p on an M3 Pro and drops to about 35 at 1440p, so that one
  plays at 1080p. A lighter or older game can go higher.
- **Your Mac is left alone.** The stream's display is added next to your screens, so nothing on them changes size or
  moves, and only the game's windows go into the stream. Notifications, your browser and the Dock never show up on
  the TV.
- **A controller with rumble.** Pair an Xbox controller (or any controller Moonlight supports) with the Apple TV. The
  game sees an Xbox controller, and rumble comes back to the one in your hand.
- **Sound on the TV only.**
- **A tile per game in Moonlight**, which starts the game and goes straight past its launcher. Quitting from
  Moonlight closes the game cleanly, after the game's cloud saves have uploaded.

What it isn't: games with anti-cheat generally don't run under Wine, HDR isn't supported, and only one game has been
set up so far.

## How it fits together

```
Apple TV: Moonlight + controller
      │  video and sound ▲          ▼ controller
      │                  │          │
Mac:  Sunshine ──────────┘          └──▶ OpenJoystickDriver ──▶ a virtual Xbox controller ──▶ the game
        │                                                                                       ▲
        └── streams a virtual display ◀── the game's window       Wine (free engine) runs ──────┘
```

- **Sunshine** captures the game and sends it to Moonlight. This guide uses a version of Sunshine with gamepad
  support for the Mac and the virtual display built in
  ([dave-atx/sunshine-macos-gamepads](https://github.com/dave-atx/sunshine-macos-gamepads)).
- **[OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver)** (OJD) is a free, signed app
  that can create virtual controllers on macOS. Sunshine uses it for each controller connected to Moonlight.
- **The Wine engine** is [dappermint/winecx-gptk](https://github.com/dappermint/winecx-gptk): CrossOver's open-source
  changes on a recent Wine, the same engine Whisky used. It runs Windows Steam, the EA app and the game in a "bottle"
  (a folder that acts as a Windows PC).
- **`gs`**, a command in this repo, starts and stops everything and tells you whether the Mac is ready to stream.

## What you need

- A Mac with Apple silicon. Everything here was tested on macOS 27; Sunshine needs at least macOS 14.2.
- An Apple TV 4K (or an iPad) with [Moonlight](https://apps.apple.com/app/moonlight-game-streaming/id1000551566), and
  a controller paired to it.
- A good network. Wi-Fi works (that's how this was tested), but the Mac and the Apple TV should both have a strong
  signal.
- The Windows version of your game, on Steam. Mass Effect Legendary Edition takes about 115 GB in the bottle.
- About an hour, most of it downloads.

## Setup

### 1. Get this repo and the Terminal ready

Open Terminal (Applications > Utilities). Each step below gives commands to paste into it. Commands in one block can
be pasted together.

Rosetta lets the Mac run Intel programs, and the Wine engine is one. Install it, and get this repo (if macOS offers
to install the command line developer tools for `git`, accept and run the command again afterwards):

```sh
softwareupdate --install-rosetta --agree-to-license
git clone https://github.com/dave-atx/mac-game-streaming.git ~/mac-game-streaming
```

Make the `gs` command available, and create its settings file:

```sh
mkdir -p ~/.local/bin ~/.config/mac-game-streaming
ln -sf ~/mac-game-streaming/scripts/gs ~/.local/bin/gs
cp ~/mac-game-streaming/config.env.example ~/.config/mac-game-streaming/config.env
```

If typing `gs` later says "command not found", add `~/.local/bin` to your PATH: for the default shell, run
`echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc` and open a new Terminal window.

The settings file, `~/.config/mac-game-streaming/config.env`, says where the engine and the bottle live. The defaults
work if you follow this guide as written.

### 2. Install OpenJoystickDriver

1. Download the DMG from OJD's [releases](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver/-/releases)
   (0.6.1 or later), drag **OpenJoystickDriver** into Applications and open it.
2. Allow what it asks for: Input Monitoring, Device Control and Data Access (called Accessibility before macOS 27), and
   its driver extension in System Settings > General > Login Items & Extensions > Driver Extensions.
3. Check that everything passes:

   ```sh
   ojd diagnose
   ```

   If `ojd` isn't found, let OJD install its command, or run
   `sudo ln -sf /Applications/OpenJoystickDriver.app/Contents/MacOS/OpenJoystickDriver /usr/local/bin/ojd`.

### 3. Install Sunshine

1. Download `Sunshine-gamepads-<version>-arm64.dmg` (2026.12.6 or later) from the
   [releases](https://github.com/dave-atx/sunshine-macos-gamepads/releases) and drag **Sunshine** into Applications.
   It's signed and notarized, so it opens like any other app. If you had another Sunshine installed, quit it first.
2. Start it, and OJD's background service, with:

   ```sh
   gs up
   ```

   Use `gs up` rather than opening Sunshine from the Finder: it's how this guide expects to find it, and it starts
   OJD too.
3. Open Sunshine's settings page at <https://localhost:47990> (your browser will warn about the certificate; that's
   expected for a page on your own Mac) and create a username and password.
4. Grant Sunshine's permissions in System Settings > Privacy & Security. macOS asks for most of them the first time;
   do the first stream sitting at the Mac, because the prompts appear on its screen, not on the TV.

   | Permission | Why Sunshine needs it |
   |---|---|
   | Screen & System Audio Recording | The picture and the sound. Run `gs down` and `gs up` after allowing it. |
   | Device Control and Data Access (Accessibility before macOS 27) | Moonlight's mouse and keyboard, moving the game onto the stream's display, and pressing through the game's launcher. If Sunshine isn't in the list, add it with +. |
   | Local Network | Talking to the Apple TV. Asked at the first stream, and again after each Sunshine update. |

5. Turn on the settings this guide relies on. Open `~/.config/sunshine/sunshine.conf` (in the Finder: Go > Go to
   Folder, paste `~/.config/sunshine`, and open `sunshine.conf` with TextEdit), add these lines, and save:

   ```ini
   virtual_display = enabled
   controller = enabled
   ojd_gamepads = enabled
   ojd_rumble = enabled
   ```

   Then restart Sunshine with `gs down` and `gs up`. The same settings are in the web page under Configuration, if
   you prefer.

### 4. Pair the Apple TV

1. Open Moonlight on the Apple TV. Your Mac should show up; select it, and Moonlight shows a PIN.
2. On the Mac, open <https://localhost:47990>, go to **PIN**, enter it and give the Apple TV a name.
3. Try the **Desktop** tile. You should see an empty desktop (the stream's own display) on the TV. Quit it from
   Moonlight's menu.

In Moonlight's settings, choose the resolution you want the game to run at and 60 FPS. Keep the video codec on HEVC
(H.265), the default: at 4K, H.264 only manages about 30 fps. If the picture breaks up over Wi-Fi, lower the bitrate;
a lower bitrate costs some sharpness but never frames.

### 5. Install the Wine engine

Download runtime 4.9.0 of the engine, check that it arrived intact, and unpack it where the settings file expects it.
Downloading in Terminal (rather than the browser) keeps macOS from blocking the engine's unsigned programs.

```sh
R="$HOME/Library/Application Support/mac-game-streaming/runtime/winecx-gptk-4.9.0"
mkdir -p "$R" && cd "$R"
curl -LO https://github.com/dappermint/winecx-gptk/releases/download/runtime-v4.9.0/Libraries.tar.gz
shasum -a 256 Libraries.tar.gz
```

The last line must print `9842da3ec082536a8b872dced01575eeb67fab42a2834bf9b00db82bdeba1717`. If it does, unpack:

```sh
tar -xzf Libraries.tar.gz && rm Libraries.tar.gz && cd ~
```

### 6. Make the bottle and install Steam

> [!NOTE]
> These steps are standard Wine, but this exact sequence hasn't been run on a fresh Mac yet (the tested bottle was
> converted from CrossOver). If something differs, please open an issue.

Every Terminal window you use for Wine needs the engine set up first. Paste this at the start of each session:

```sh
export GS_HOME=~/mac-game-streaming
. "$GS_HOME/scripts/wine-env.sh"
```

Create the bottle (a minute or two; a few windows may flash up):

```sh
mkdir -p "$WINEPREFIX" && wine wineboot
```

Download the Windows installer for Steam (`SteamSetup.exe`, from
[store.steampowered.com/about](https://store.steampowered.com/about/)), then install it into the bottle and lay out
Direct3D for it (until the game is installed, `setup-d3d.sh` prints "No such file or directory" for the game's
folders; that's expected):

```sh
wine ~/Downloads/SteamSetup.exe
"$GS_HOME/examples/mass-effect-le/setup-d3d.sh"
```

Start Steam, sign in, and install the game:

```sh
wine "C:\\Program Files (x86)\\Steam\\steam.exe"
```

Steam needs Direct3D set up a particular way to draw its window: through DXVK for Steam itself and DXMT (Direct3D
on Metal) for the game. `setup-d3d.sh` does that per program, so they don't interfere. Don't change the bottle's
Direct3D settings globally; Steam's window goes black.

### 7. Set up the game (Mass Effect Legendary Edition)

With the game installed and Steam still open:

1. Run `setup-d3d.sh` again, now that the game's folders exist:

   ```sh
   "$GS_HOME/examples/mass-effect-le/setup-d3d.sh"
   ```

2. Start Mass Effect Legendary Edition from Steam once, on the Mac. It installs the EA app and asks you to sign in
   to your EA account. Then start each of ME1, ME2 and ME3 from the launcher, set the display mode to borderless
   (not fullscreen) in its graphics settings, and quit. (Fullscreen turns the stream black; borderless is what lets the game land on
   the stream's display.)
3. Mass Effect 1's sound crackles under Wine with the game's own audio library. With ME1 closed, swap in a fixed one:

   ```sh
   "$GS_HOME/examples/mass-effect-le/setup-openal.sh"
   ```

   Steam's "Verify integrity of game files" puts the original back; run this again after using it.
4. Quit Steam, and quit the game with `gs quit` if anything is still running.

### 8. Add the game to Sunshine

The example's tiles are in `examples/mass-effect-le/apps.json`: one that stops at the Mass Effect launcher, and one
each for ME1, ME2 and ME3 that go straight into the game.

1. Stop Sunshine with `gs down`, and make a copy of its app list, just in case:

   ```sh
   cp ~/.config/sunshine/apps.json ~/.config/sunshine/apps.json.backup
   ```

2. Print the example's entries with your own path filled in:

   ```sh
   sed "s|/Users/YOU/src/mac-game-streaming|$HOME/mac-game-streaming|g" "$GS_HOME/examples/mass-effect-le/apps.json"
   ```

3. Open `~/.config/sunshine/apps.json` in TextEdit. It has a list of apps between `"apps": [` and the matching `]`.
   Copy the four entries (each `{ ... }` block) from the Terminal output into that list after the existing ones, with
   a comma between entries, and save. Then check that the file is still valid:

   ```sh
   python3 -m json.tool ~/.config/sunshine/apps.json > /dev/null && echo ok
   ```

4. Start everything again with `gs up`.

Each entry has `"capture-apps": ["wine"]`, which tells Sunshine to stream only the game's windows (Windows programs
all run as "wine" on the Mac). Keep it on the games and not in `sunshine.conf`: set there, it applies to Desktop too,
which then streams black. Sunshine's web page keeps this setting when you edit an app, but doesn't show it.

**Tile artwork.** Without a picture you get a generic tile. Give an entry an `"image-path"` pointing to a PNG in
portrait (2:3, such as Steam's 600 x 900 library cover; convert a JPEG with
`sips -s format png cover.jpg --out cover.png`), or use **Find Cover** when editing the app in the web page. After
changing one, restart Sunshine (`gs down`, `gs up`) and reopen Moonlight.

## Playing

1. **Unlock the Mac, at the Mac.** Sunshine won't start a stream while the Mac is locked (adding a display to a
   locked Mac once froze macOS's window server until a forced restart), and Moonlight tells you so. An unlock done over
   Screen Sharing only lasts while that session stays connected.
2. **Turn on a Focus (Do Not Disturb).** Notifications make the stream's sound stutter.
3. Pick the game's tile in Moonlight. The ME1 / ME2 / ME3 tiles start Steam, go past the launcher and into the game;
   the first start after a reboot takes a minute while Steam starts.
4. To stop, leave the stream and quit the game from Moonlight: back on its list of apps, open the game's tile menu
   and choose **Quit App**. That closes the game and waits for its cloud save to upload. Leaving the stream without
   quitting keeps the game running, and you can pick it up again.

The `gs` command, in Terminal:

| Command | What it does |
|---|---|
| `gs` | Shows whether the Mac can stream (unlocked, awake), Sunshine, OJD, the stream's display, memory, the game, and the last cloud save sync. |
| `gs up` | Starts OJD and Sunshine. Neither starts by itself after a restart. |
| `gs down` | Stops them. |
| `gs quit` | Closes the game safely, from the Mac. |
| `gs logs` | Follows the logs, for when something goes wrong. |

**Playing on the Mac itself.** `examples/mass-effect-le/mac-app/install.sh` makes a "Mass Effect Legendary
Edition" app in Applications, with the game's own icon. It starts the game on your main screen, and quitting it (or
quitting inside the game) closes everything properly. Run it again if you move this repo.

**Playing on an iPad.** Pair the iPad's Moonlight the same way. In Moonlight's settings, with the iPad in landscape,
choose the full-screen resolution: the game then runs at the iPad's own size and shape (2420 x 1668 on an 11" iPad
Pro), and the example scripts point the game at that size by themselves. It's more pixels than 1080p, so expect
fewer frames: Mass Effect 1 ran at 50 - 60 fps there on an M3 Pro.

## Troubleshooting

| What you see | What to do |
|---|---|
| Moonlight says the Mac is locked | Unlock it at the Mac, then start the game again. |
| "Another client is starting a stream" | Another device is starting one; try again in a moment. |
| "The virtual display took too long to come up" | Try again. If it keeps happening, `gs down`, `gs up`. |
| Desktop streams black | `capture_apps` is set in `sunshine.conf`. Remove it there; keep `"capture-apps"` on the games only. |
| The stream is black once the game starts | The game is in fullscreen mode. Set it to borderless (step 7). |
| The stream shows an empty desktop instead of the game | The game opened on another screen. Quit it from Moonlight and start it again; the example scripts point it at the stream's display at each start. |
| No controller in the game | Run `ojd diagnose`. If OJD was restarted during a game, quit the game and start it again; a running game doesn't notice a new controller. |
| Below 60 fps at 4K | Check Moonlight uses HEVC, not H.264. Otherwise the game can't render that fast on your Mac: choose a lower resolution in Moonlight. |
| Crackling sound | ME1: run `setup-openal.sh` (step 7). Otherwise: turn on a Focus, quit browsers (`gs` warns when memory is short). |
| EA says "Your latest sync was interrupted" | The game's bottle was stopped during a cloud save upload. Wait five minutes and start again, and quit from Moonlight or with `gs quit`, not by force. |
| Moonlight says quitting the app failed | Usually harmless: the game is still closing in the background. `gs` shows when it's done. |
| A permission prompt never showed up | Check System Settings > Privacy & Security for Sunshine and allow it there, then `gs down`, `gs up`. |

## Not used, and why

- **CrossOver**: works, but it's paid. The free engine here does the same for this game.
- **Making the stream's display the main display**: windows keep their positions, so whatever was on your main
  screen lands in the stream, notifications follow it, and macOS undoes the arrangement whenever displays change.
- **A dummy HDMI plug or a paid display utility**: the virtual display does the same job with nothing to buy, and goes
  away when the stream ends.
- **High Performance Screen Sharing** alongside a stream: it adds its own display and turns off the physical ones,
  which dropped streams.

## Credits

- [srikanthamsa/sunshine-macos-gamepads](https://github.com/srikanthamsa/sunshine-macos-gamepads), where Sunshine's
  OpenJoystickDriver support started.
- xsyetopz for [OpenJoystickDriver](https://gitlab.com/xte/openjoystickdriver/OpenJoystickDriver).
- dappermint and frankea for the [winecx-gptk](https://github.com/dappermint/winecx-gptk) engine, and CodeWeavers for
  the open-source changes it carries.
- LizardByte and the SunshineStream maintainers for [Sunshine](https://github.com/SunshineStream/Sunshine),
  [libvirtualdisplay](https://github.com/LizardByte/libvirtualdisplay) and [Moonlight](https://moonlight-stream.org).

## For contributors

`tests/trace/run.sh` checks what the scripts would run, without Wine or a game; `AGENTS.md` has the rules and the
full check list. Game-specific scripts go in their own folder under `examples/`.

License: MIT (`LICENSE`).
