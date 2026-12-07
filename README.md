# #bravofoxtrot: Don't Quote Me On That

A comedy reflex game set in a work-chat channel full of gaming hot takes. People post
rumours and end them with "don't quote me on that". Your job is to screenshot them
before they edit or delete it, then post the receipt back into the channel.

It also has:
- a "Simulated Bloom" setting that goes far too far
- achievements and slash commands, some of them secret
- a hidden 3D level

It runs on desktop (Windows and Linux) and in the browser (WebAssembly).

Built with [Odin](https://odin-lang.org) on the [Slate](https://github.com/lxmcf/slate)
engine by lxmcf. It uses a fork of Slate with a WebAssembly port; see [Engine](#engine).

## Repository layout

| Path | What it is |
|---|---|
| `game/` | The game's code (Odin) |
| `game/content/` | Game content: fonts, emoji, shaders, sounds, asset definitions |
| `slate/` | The Slate engine, a **git submodule** pointing at the `web-port` branch of the fork |
| `web/` | The browser page shell, JS glue and the content packer |
| `tools/gen_sounds.py` | Generates the game's sound effects (original, synthesized) |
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
binary along with its `content/` folder.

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

## Deploying to a website

Upload the five files from `build/web/` to one folder on any static web host.
FTP is fine; use binary mode.

- `index.html`
- `index.js`
- `odin.js`
- `index.wasm`
- `index.data`

No server code is needed. Player saves live in each browser's IndexedDB, per domain.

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
- **Sound effects**: synthesized by `tools/gen_sounds.py`, original to this project

All studios, games, consoles and people in the channel are fictional.
