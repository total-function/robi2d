# Robi2D

![Robi2D](docs/brand/logo_bot_wordmark.svg)

[![Gate](https://github.com/total-function/robi2d/actions/workflows/gate.yml/badge.svg?branch=main)](https://github.com/total-function/robi2d/actions/workflows/gate.yml)

A small 2D game engine in Odin, built on [karl2d](https://github.com/karl-zylinski/karl2d).
It gives a small game these pieces:

| Feature | What you get | Docs |
|---|---|---|
| Scenes | init, update, fixed update, draw, and destroy callbacks; instant or delayed switches | `docs/start_here.md` |
| Frame loop | fixed step, interpolation, runtime and platform hooks | `docs/guides/architecture.md` |
| Rendering and camera | sprites, batching, camera follow/shake/zoom, custom shaders, post-processing passes, screen fades, and screenshots | `docs/recipes/sprite.md` |
| Animation and skeletons | sprite state machines, value and color tweening, 2D bone rigs, keyframed clips, events, and two-bone IK | `docs/recipes/skeleton.md` |
| Input | action maps, text rebinding, key chords, input layers, keyboard, mouse, touch, and SDL3 gamepad and clipboard | `docs/recipes/input_action.md` |
| UI | immediate-mode windows, responsive anchoring, widgets, themes, toasts, tooltips, and a framed minimap | `docs/recipes/ui_panel.md` |
| Assets | textures, runtime and prebuilt atlases, fonts, audio, a reference-counted cache, and typed errors | `docs/guides/assets.md` |
| Assets as code | JSON vector art (`.vec.json`), 2D rigs (`.rig.json`), tracker music (`.song.json`) with SF2 and oscillator synth, deterministic pack builds, schemas, and image/audio previews | `docs/guides/asset_workflow.md` |
| Audio | buses, clips, streams, volume, pan, pitch, fades, gain effects, and 2D spatial attenuation | `docs/recipes/audio_playback.md` |
| Tile maps and navigation | chunked world maps with streaming callbacks, dual-grid rendering, minimap composer, A* pathfinding, and BFS flow fields | `docs/guides/architecture.md` |
| Physics and collision | XPBD rigid and soft bodies (cloth, blobs, ropes), joints, sleeping, sweeps, SAT collision, raycasts, spatial hash, and particles | `docs/guides/physics.md` |
| Memory and objects | scene and gameplay arenas, handle-based `Object_Pool`, rolling frame stats, scoped timers, SIGINT handler, and leak reports | `docs/guides/architecture.md` |
| Saves | a versioned JSON envelope, atomic desktop writes, version migration, saved bindings, and web localStorage | `docs/recipes/save_file.md` |
| Headless and scripted play | zero-window/GPU/audio execution (`make headless`), deterministic JSON scenarios, scripted input, and JSONL trace checks | `docs/guides/testing.md` |
| Codegen and tooling | Odin generators for new games, scenes, and pooled entities (`make new`, `make scene`, `make entity`), plus `make doctor` and a generated API index | `docs/start_here.md` |
| Web | a `js_wasm32` WebGL and Web Audio build with embedded assets and localStorage saves | [Web build](#web-build) |
| Android | an APK build with GL ES, AAudio, APK assets, touch, and a configurable back button | `docs/guides/platforms/android.md` |

The repository has a 14-scene examples app, a demo game, and a starter template.

## Status

Robi2D is in beta. The API may change.

## Quick start

You need Linux, macOS, or Windows with MSYS2 UCRT64, `make`, `bash`, `curl`,
`tar`, `unzip`, a C compiler, and `ar`. Linux also needs OpenGL, a window
system, and ALSA headers. Windows setup is in
`docs/guides/platforms/windows.md`. macOS setup is in
`docs/guides/platforms/macos.md`. Android APKs build from Linux or macOS; setup
is in `docs/guides/platforms/android.md`. The first build downloads the pinned
Odin compiler into `.tools/`, so Odin does not need to be on your `PATH`.

```sh
git clone https://github.com/total-function/robi2d.git
cd robi2d
make run
```

`make run` builds and runs the examples app in `game/examples/`. Run
`make doctor` to list the tools this machine has and the ones it lacks. It
downloads nothing.

Optional tools:

- `pkg-config` and SDL3 for the desktop wrapper
- `wasm-ld` from LLVM lld for the web build
- `ffmpeg` for music encoding and OGG peak checks
- the FluidR3_GM SoundFont for the examples music: `soundfont-fluid` on Arch, or `fluid-soundfont-gm` on Debian
- `patch` for the vendor sync script

## Create a game

Create a game repository outside this one:

```sh
make new GAME=my_game OUT=~/Work/my_game
cd ~/Work/my_game
make run
```

The new repository pins one engine archive in `robi2d.lock` and vendors it under
`vendor/robi2d`. It imports the engine as `robi2d:engine`, so it does not depend
on this checkout at build time. `make update COMMIT=<hash>` moves the pin, and
`make doctor` reports a missing tool. See `docs/guides/distribution.md`.

To add a game inside this repository while working on the engine:

```sh
make new GAME=my_game
make run GAME=my_game
```

`make new` copies `game/_template/`. It refuses to replace an existing
directory. The template has a menu scene, a play scene, a settings panel, input
bindings, audio buses, saved settings, and a starter asset pack.

With SDL3 installed, the desktop wrapper adds gamepad and clipboard support:

```sh
make run GAME=my_game SDL3=1
```

This builds `game/my_game/desktop` into `bin/my_game_desktop`.

### Web build

The web build needs `wasm-ld` from LLVM lld:

```sh
sudo pacman -S lld      # Arch
sudo apt install lld    # Debian and Ubuntu
brew install llvm       # macOS
```

Then build the examples:

```sh
make build TARGET=web
```

The build writes `bin/web`. Serve that directory with any static file server.
The web build embeds the examples asset pack. Web saves use localStorage, and
screenshots are desktop-only. See `docs/recipes/save_file.md` for the save
behavior. `make check-web` renders the shared smoke probe in headless Chromium,
so the WebGL path works in a browser.

## Assets as code

You write sprites, 2D skeletal rigs, sound effects, and music tracks as JSON
under `assets/<pack>/source/`. `bin/assetc` and `bin/trackc` compile them into
`assets/<pack>/pack/`.

- **Vector sheets (`.vec.json`)**: paths, rects, circles, ellipses, polygons,
  groups, transforms, gradients, and strokes. Each sheet rasterizes in `pixel`
  (palette-snapped) or `smooth` (anti-aliased) mode. Output goes into the shared
  atlas or a standalone PNG.
- **2D rigs (`.rig.json`)**: bone trees, part slots with draw order, keyframed
  animation tracks, and frame events. They compile to JSON skeletons. At
  runtime, `engine.skeleton_load_from_bytes` loads the skeleton and
  `engine.skeleton_ik_two_bone` aims two-bone chains.
- **Music tracks (`.song.json`) and SFX (`audio.json`)**: pattern-and-row
  tracker files render at 44.1 kHz stereo. They use SoundFont (`.sf2`) presets
  with oscillator fallbacks. Sound effects render at 22.05 kHz mono from the
  built-in synthesizer.
- **Checks and previews**: `make assets` builds into a staging folder and
  checks every SHA-256 hash, audio peak, duration, and size budget in
  `manifest.json`. It replaces the pack only when the check passes.
  `make preview` writes contact sheets, rig pose and animation strips,
  waveforms, spectrograms, and piano rolls to `shots/assets/`. Editor schemas
  live in `docs/schemas/`.

```sh
make assets             # build and check both asset packs
make check-assets       # check checked-in packs against their manifests
make check-assets-repro # rebuild into temp dirs and diff against checked-in packs
make check-tracks       # check every .song.json tracker source
make preview            # render sprite, rig, audio, and piano-roll previews
```

See `docs/guides/asset_workflow.md`, `docs/guides/vector_assets.md`, and
`docs/guides/music.md`.

## Headless mode, scripted play, and screenshots

The engine runs and checks scenes without a display server, GPU, or audio
device. When a window is available, it captures rendered frames to PNG.

- **Headless smoke run**: `make headless GAME=my_game` compiles with karl2d's
  null platform and nil render and audio backends. It runs the frame loop for
  `HEADLESS_FRAMES` frames to check that startup, update, and shutdown finish
  without crashes or memory leaks.
- **Runtime smoke**: `make check-native`, `make check-web`, and
  `make check-android` run the shared `game/smoke_probe` app through the real
  window, browser, or Android device. `bin/smoke` drives the probe and checks
  markers, rendered colors, input, cleanup, and failure screenshots.
- **Scripted play and traces**: `make play SCENARIO=trials_finish` runs a scene
  with no window from `game/examples/scenarios/<name>.json`. It uses a fixed
  frame step and seeded RNG, and injects `held`, `pressed`, and `released` keys
  per frame. It writes a JSONL trace to `shots/traces/` and checks the `expect`
  rules (`final`, `min`, `max`, `reached`) with `bin/check_trace`.
  `make check-play` runs every scenario.
- **Screenshots and contact sheets**: any game built from the template reads
  `--shot <path>` and `--shot-frame <n>`. `make screenshot GAME=my_game`
  captures one PNG. `make shots` captures every example scene and builds
  `shots/examples/contact.png`. `make shots-ui` captures the debug, settings,
  and pause panels.

See `docs/guides/testing.md` and `docs/examples/README.md`.

## Examples app

`game/examples/` ships 14 playable scenes behind a genre launcher, a pause
overlay, a settings panel, and an `F3` debug overlay:

| Group | Scenes |
|---|---|
| Action | Bullet heaven, Platformer, Stealth, Bunnymark, Skeleton demo |
| Strategy | Auto chess, RTS, Tower defense, 4X |
| Sim | Factory, Colony sim |
| Physics | Trials physics, Physics puzzle |
| Roguelikes | Roguelike |

Run one scene directly with `./bin/examples --example Bullet_Heaven`, or list
every scene with `./bin/examples --list-examples`. Each scene has a guide in
`docs/examples/`.

## Documentation

Start with `docs/start_here.md`. It covers the scene lifecycle, the state split,
and the first example.

- `docs/guides/architecture.md`: frame order, module graph, import map, arenas, and allocator audit
- `docs/guides/coding.md`: naming, pointers, allocation, errors, and tests
- `docs/guides/assets.md`: asset loading, cache, and ownership
- `docs/guides/asset_workflow.md`: build, check, preview, and repair loop
- `docs/guides/vector_assets.md`: vector art, rigs, atlas, and pack format
- `docs/guides/music.md`: tracker sources and SF2 instruments
- `docs/guides/physics.md`: XPBD bodies, units, and contacts
- `docs/guides/testing.md`: unit, game, headless, and scripted tests
- `docs/schemas/`: JSON schemas for the asset sources
- `docs/examples/`: one page per example
- `docs/reference/api_index.md`: every public proc with a one-line intent
- `docs/recipes/`: scene, sprite, UI, input, assets, physics, save, settings, pause, autosave, audio, skeleton, vector asset, rig, and music track
- `docs/README.md`: the full docs index

## Development

Run the local gate before you commit:

```sh
make gate
make fmt
```

`make gate` runs `make check`, `make check-fmt`, `make test`, `make test-game`,
`make check-assets`, `make check-tracks`, `make check-dist`, and
`make check-game`. `make fmt` rewrites the source and must leave no diff.
`make check-fmt` reports a file that needs formatting without writing it. CI is
not used; the gate runs locally.

| Command | What it does |
|---|---|
| `make doctor` | Lists the tools this machine has and the ones it lacks |
| `make check` | Vets the game, integration tests, tools, API index, and template |
| `make test` | Runs unit, integration, and tool package tests |
| `make test-game GAME=my_game` | Runs the game package's tests |
| `make headless GAME=my_game` | Runs the frame loop with no window, GPU, or audio |
| `make check-native` | Runs the shared smoke probe in a native window |
| `make check-web` | Renders the shared smoke probe in headless Chromium |
| `make check-android` | Runs the shared smoke probe on a connected Android device or emulator |
| `make play SCENARIO=trials_finish` | Runs a scripted scenario and checks its trace |
| `make check-play` | Runs every scenario under `game/examples/scenarios/` |
| `make screenshot GAME=my_game` | Captures one window screenshot after `SCREENSHOT_FRAME` frames |
| `make shots` | Captures every example and a contact sheet |
| `make shots-ui` | Captures the debug, settings, and paused panels |
| `make check-leaks` | Runs a debug build, sends SIGINT, and reports unfreed memory |
| `make new GAME=my_game` | Copies `game/_template/` to `game/my_game/` |
| `make new GAME=my_game OUT=<dir>` | Creates a game repository from an engine archive |
| `make dist` | Packages one commit as `dist/robi2d-<label>.tar.gz`; set `LABEL=<tag>` for a release |
| `make check-dist` | Checks the archive layout and the template imports |
| `make check-game` | Creates a game outside the repo and builds it headless |
| `make scene ARGS=MainMenu` | Prints a scene skeleton |
| `make entity ARGS="Bullet speed:f32"` | Prints an object-pool entity |
| `make api-index` | Regenerates `docs/reference/api_index.md` |
| `make assets` | Builds and checks a temp pack per source, then replaces each pack |
| `make check-assets` | Checks both generated packs |
| `make check-assets-repro` | Rebuilds both packs into temp dirs and diffs them |
| `make check-tracks` | Checks every `.song.json` music source |
| `make preview` | Writes sprite, rig pose, animation strip, audio, and track preview images |
| `make build` | Builds the game to `bin/$(GAME)` |
| `make release` | Builds and runs the game with `-o:speed` |
| `make debug` | Builds and runs the game with `-debug -o:none` |
| `make clean` | Removes `bin/` |

For the asset packs, run `make check-assets` and `make preview`. See
`assets/examples/pack/README.md` and `assets/game_test/pack/README.md`.

## Repository layout

| Path | What lives there |
|---|---|
| `dist/` | Generated engine archives. Ignored by git |
| `engine/` | The engine package, its tests, and shaders |
| `engine_runtime/` | The game loop, platform hooks, SIGINT handler, and debug allocator |
| `engine_sdl3/` | Optional SDL3 wrapper for gamepad and clipboard |
| `game/examples/` | The examples app, its launcher, and one scene per example |
| `game/examples/scenarios/` | JSON scenarios for scripted play |
| `game/game_test/` | The demo game and the engine's dogfood surface |
| `game/_template/` | The starter game copied by `make new` |
| `game/<game>/desktop/` | The SDL3 desktop wrapper built with `SDL3=1` |
| `assets/examples/source/` | Hand-edited asset sources: sheets, rigs, songs, and `pack.json` |
| `assets/examples/pack/` | Generated, checked-in asset pack that the examples load |
| `assets/game_test/source/` | Hand-edited asset sources for the game_test demo |
| `assets/game_test/pack/` | Generated, checked-in asset pack that the game_test demo loads |
| `tests/integration/` | Engine integration tests against a karl2d fake |
| `tools/` | Toolchain setup, `assetc`, `trackc`, `assetlib`, `check_trace`, generators, doctor, API index, vendor sync, patches, and the archive and game fetch scripts |
| `docs/` | Guides, recipes, schemas, generated API index, and plans |
| `vendor/karl2d/` | The pinned karl2d source. Do not edit it directly |

## For agents

Read `AGENTS.md` first. It holds the done checklist and the karl2d patch rule.
The engine concepts are in `docs/start_here.md`.

- `make doctor` lists missing tools.
- `make gate` runs the local gate.
- `make play SCENARIO=trials_finish` runs a scene with no window and checks a trace.
- `make shots` captures every example for visual review.

## License

Robi2D is licensed under the zlib license. See `LICENSE`. You can ship
closed-source games with it. Keep the notice, and mark altered engine source.

Bundled third-party work keeps its own terms:

- karl2d: `vendor/karl2d/LICENSE` (zlib), covering the vendored tree and its examples
- Roboto, the default karl2d font: `licenses/roboto-license` (Apache-2.0)
- microui port: `licenses/microui-license` (MIT)
- FluidR3_GM music renders: `licenses/fluidr3_gm-license` (MIT)
