# #bravofoxtrot: Don't Quote Me On That

A comedy reflex game set in a work-chat channel full of gaming hot takes. People post
rumours and end them with "don't quote me on that". Your job is to screenshot them
before they edit or delete it, then post the receipt back into the channel.

It also has:
- a "Simulated Bloom" setting that goes far too far
- achievements and slash commands, some of them secret
- a hidden 3D level

It runs on desktop (Windows and Linux) and in the browser (WebAssembly).

The repo also has a second game, [Bloom Survivors](#bloom-survivors), a survivors-style
arena game in which every level-up turns the bloom up.

Built with [Odin](https://odin-lang.org) on the [Slate](https://github.com/lxmcf/slate)
engine by lxmcf. It uses a fork of Slate with a WebAssembly port; see [Engine](#engine).

## Repository layout

| Path | What it is |
|---|---|
| `game/` | The game's code (Odin) |
| `game/content/` | Game content: fonts, emoji, shaders, sounds, asset definitions |
| `survivors/` | Bloom Survivors, the second game (its own Odin package and `content/`) |
| `site/` | The games hub page (a Slack-style workspace with one channel per game) |
| `slate/` | The Slate engine, a **git submodule** pointing at the `web-port` branch of the fork |
| `web/` | The browser page shell, JS glue and the content packer |
| `tools/gen_sounds.py`, `tools/gen_sounds_survivors.py` | Generate each game's sound effects (original, synthesized) |
| `build_desktop.ps1`, `build_web.ps1` | Build scripts for Windows (PowerShell) |
| `build_desktop.sh` | Desktop build script for Linux (bash) |

## Getting the code

```powershell
git clone --recursive https://github.com/NathanPoultney/bravofoxtrot.git
```

If you already cloned without `--recursive`:

```powershell
git submodule update --init
```

## Setting up the toolchain

The build scripts expect these toolchains inside `tools/`. That folder is not committed
because it is about 2.5 GB.

1. **Odin** (a nightly build; developed with `dev-2026-12-nightly`).
   Download it from <https://github.com/odin-lang/Odin/releases> and extract it so that
   `tools/odin/odin.exe` (Windows) or `tools/odin/odin` (Linux) exists.
2. **Emscripten** (web build only; developed with 7.0.3):
   ```powershell
   git clone https://github.com/emscripten-core/emsdk.git tools/emsdk
   tools/emsdk/emsdk.bat install latest
   tools/emsdk/emsdk.bat activate latest
   ```
3. **Lua 5.5 source** (web build only; the engine's scripting runtime gets compiled to WASM).
   Download `lua-5.5.1.tar.gz` from <https://www.lua.org/ftp/> and extract it so that
   `tools/lua_dl/lua-5.5.1/src/` exists.
4. **Python 3**, used to pack content and (optionally) regenerate sounds.

On Linux, the desktop build only needs Odin (step 1), clang, and the X11/OpenGL libraries
that raylib links against. On Debian or Ubuntu:

```bash
sudo apt install clang libx11-dev libgl-dev
mkdir -p tools/odin
tar -xzf odin-linux-amd64-*.tar.gz -C tools/odin --strip-components=1
```

Odin bundles raylib and Lua, and the game links them statically. At runtime the game
only needs X11, OpenGL and, for sound, PulseAudio or ALSA.

## Building

Desktop (Windows). The game builds into `build/desktop/` and launches:

```powershell
.\build_desktop.ps1            # debug build, runs it
.\build_desktop.ps1 -NoRun     # build only
.\build_desktop.ps1 -Release   # optimised, no console window
```

Desktop (Linux). Same output folder and options:

```bash
./build_desktop.sh              # debug build, runs it
./build_desktop.sh --no-run     # build only
./build_desktop.sh --release    # optimised
```

Tested on Ubuntu under WSL2 (WSLg). To ship the Linux version, copy the `bravofoxtrot`
binary along with its `content/` folder. (Bloom Survivors builds the same way: see
[Bloom Survivors](#bloom-survivors) below.)

Saves go to `%APPDATA%\slate` on Windows and `~/.local/share/slate` on Linux
(`$XDG_DATA_HOME/slate` if set).

The web build script is Windows-only for now (it calls the Windows emsdk binaries).
Build the web version on Windows; the output runs in any browser, including on Linux.

Web. The game builds into `build/web/`:

```powershell
.\build_web.ps1
python -m http.server 8080 --directory build/web
```

Then open <http://localhost:8080>. The page has to be served over HTTP; opening
`index.html` straight from disk won't work.

Regenerate the sound effects (only needed if you change `tools/gen_sounds.py`):

```powershell
python tools/gen_sounds.py
```

### Dev build flags

These are passed with `-Define` (PowerShell) or `--define` (bash), e.g.
`.\build_web.ps1 -Define BF_AUTOTEST=true` or `./build_desktop.sh --define BF_AUTOTEST=true`:

- `BF_AUTOTEST=true`: the game plays itself (auto-snips quotable messages and types keywords).
- `BF_CANYON=true`: drops straight into the hidden 3D level.

## Bloom Survivors

A survivors-style arena game set in the same channel. Bloom Bro fights off waves of
people who hate bloom: Shadows, Potato PCs, 30fps Frans, patch notes and Legal. The
weapons are graphics settings and fire on their own. Every level-up turns the bloom up,
and the score multiplier with it. Survive 15 minutes, and three bosses, until Showcase
Friday.

- Controls: WASD, the arrow keys or a gamepad. The mouse works in menus.
- Touch screens (web): drag anywhere to move with a floating joystick, tap the II button to pause, and tap through menus. Join codes get an on-screen keypad. The first tap asks for full screen (and landscape, where the browser allows it).
- Drop-in co-op: extra gamepads join at any time by pressing Start, up to four players.
- Online co-op (web version only): **Play online > Host a game** shows a 4-character code.
  Friends choose **Join with a code** and type it in, before or during a run. The host's
  browser runs the game and friends connect straight to it over WebRTC. The only server
  part is `survivors/web/signal.php`, a small PHP script that swaps connection details
  until the browsers have found each other. Level-ups don't pause online: everyone gets
  their own menu, and a few seconds' grace while picking. Some strict networks block
  direct browser connections; there's no relay server.
- Comfort: nothing strobes and brightness always eases in and out. On first launch the
  game offers **Reduced effects**, which keeps a gentle glow and turns off the
  white-outs, glare, hit glows and screen shake. You can change it later in Settings,
  where there's also a cosmetic bloom cap. Neither setting changes the score multiplier.

Build it with the same scripts, adding the game name:

```powershell
.\build_desktop.ps1 -Game survivors     # -> build/desktop-survivors/bloomsurvivors.exe
.\build_web.ps1 -Game survivors         # -> build/web-survivors/
```

```bash
./build_desktop.sh --game survivors              # debug build, runs it
./build_desktop.sh --game survivors --no-run     # build only
./build_desktop.sh --game survivors --release    # optimised
# -> build/desktop-survivors/bloomsurvivors
```

Leaving the game name out builds Don't Quote Me On That, as before.

On Linux, Bloom Survivors needs nothing beyond the Don't Quote Me On That setup above:
Odin in `tools/odin`, clang, and `libx11-dev libgl-dev` to build; X11 (or XWayland),
OpenGL and PulseAudio or ALSA to run. Lua and raylib are linked statically, so to ship it
copy `bloomsurvivors` together with its `content/` folder. The desktop builds (Windows
and Linux) are solo and local co-op only: online play is in the web version. Saves are
`bloomsurvivors_save.json` in `~/.local/share/slate` (`$XDG_DATA_HOME/slate` if set).
Tested on Ubuntu 26.04 under WSL2 (WSLg), release and debug builds, holding 60fps through
the autotest.

Level-ups offer graphics settings as cards: 18 weapons (9 of them evolve when maxed
alongside their partner setting and a GPU drop) and 15 passive settings. Now and then a
**cursed** card (red, a trade-off such as Performance Mode or Early Access) or, in co-op,
a **co-op** card (Screen Share, Revive Token, ...) takes a slot.

Dev build flags: `BS_AUTOTEST=true` plays a full run by itself and logs frame rate,
enemy counts, progress and every card it picks (it prefers cursed cards and new
weapons). `BS_AUTOTEST_SPEED=6` runs the simulation faster, `BS_AUTOTEST_MORTAL=true`
lets the bot die, and `BS_SHOWCASE=true` starts every run with every weapon maxed and
evolved, to see them all at once.

Sound effects: `python tools/gen_sounds_survivors.py`.

## Deploying to a website

Upload the five files from `build/web/` to one folder on any static web host.
FTP is fine; use binary mode.

- `index.html`
- `index.js`
- `odin.js`
- `index.wasm`
- `index.data`

No server code is needed. Player saves live in each browser's IndexedDB, per domain.

Bloom Survivors has one extra file, `signal.php`, for online play. It needs PHP 7.4 or
newer and a folder it can write to: it creates `rooms/` next to itself (with an
`.htaccess` that blocks it from the web) and deletes rooms after 30 minutes. Without PHP
the game still works; only Play online fails.

The hub in `site/` expects each game in its own subfolder: Don't Quote Me On That in
`dont-quote-me/` and Bloom Survivors in `bloom-survivors/`. Upload `site/index.html` and
`site/assets/` to the hub's folder, and each game's files to its subfolder.

If your host serves `.wasm` with the wrong MIME type, the page falls back automatically.
On Apache you can also add a `.htaccess` file next to the game:

```
AddType application/wasm .wasm
AddType application/octet-stream .data
```

## Engine

`slate/` is a submodule of a fork of [lxmcf/slate](https://github.com/lxmcf/slate). The
`web-port` branch adds the following to upstream:

- **Main loop:** split into `engine_start` / `engine_frame` / `engine_stop`, so the browser
  can drive frames through `requestAnimationFrame`.
- **WASM backends:** for files (Emscripten's preloaded file system), directory listing,
  persistent storage (IndexedDB) and memory arenas (js_wasm32 has no virtual memory).
- **WebGL shaders:** GLSL ES 1.00 variants of the built-in shaders.
- **Canvas helpers:** `canvas_resize` and `draw_canvas_to_rectangle`, for high-DPI
  rendering and post-processing.

Desktop behaviour is unchanged. See `git -C slate log origin/main..web-port` for the full
list of commits.

### Working with the submodule

To change the engine, commit inside `slate/`, push it, then commit the new engine
version in this repo:

```powershell
cd slate
git add -A
git commit -m "Describe the engine change"
git push
cd ..
git add slate
git commit -m "Update engine"
git push
```

Always push `slate` **before** the game repo. Otherwise other people's clones point at
an engine commit that doesn't exist on GitHub yet.

To pull in changes from the original Slate repo:

```powershell
cd slate
git remote add upstream https://github.com/lxmcf/slate.git   # once
git fetch upstream
git merge upstream/main
```

## Credits and licences

- **Slate engine**: lxmcf, <https://github.com/lxmcf/slate>
- **raylib**: Ramon Santamaria and contributors (zlib licence), bundled with Odin
- **Emoji**: [Twemoji](https://github.com/jdecked/twemoji), CC-BY 4.0
  (`game/content/files/bravofoxtrot/Twemoji-LICENSE-GRAPHICS.txt`)
- **Font**: [Lato](https://www.latofonts.com), SIL Open Font License
  (`game/content/files/bravofoxtrot/Lato-OFL.txt`)
- **Sound effects**: synthesized by `tools/gen_sounds.py` and `tools/gen_sounds_survivors.py`, original to this project

All studios, games, consoles and people in the channel are fictional.
