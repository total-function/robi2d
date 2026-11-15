# Robi2D

A small 2D game engine in Odin, built on [karl2d](https://github.com/karl-zylinski/karl2d).
It gives a game a fixed-step loop, scenes, input actions, immediate-mode UI,
assets, audio, tile maps, XPBD physics, and versioned saves.

The repository has an examples app, a demo game, and a starter template.

## Quick start

You need Linux or macOS, `make`, `bash`, `curl`, `tar`, `unzip`, a C compiler,
and `ar`. Linux also needs OpenGL, a window system, and ALSA headers. The first
build downloads the pinned Odin compiler into `.tools/`, so Odin does not need
to be on your `PATH`.

```sh
git clone git@github.com:total-function/robi2d.git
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
- `patch` for the vendor sync script

The examples music renders from the FluidR3_GM SoundFont. Install it as a
system package: `soundfont-fluid` on Arch, or `fluid-soundfont-gm` on Debian.
Set `SOUNDFONT=<path>` or `ROBI2D_SOUNDFONT=<path>` to use another file. The font
is MIT licensed and is not committed. `make assets` and
`make check-assets-repro` need it. `make gate` uses the oscillator fallback when
it is absent.

## Features

| Feature | What you get | Docs |
|---|---|---|
| Scenes | init, update, fixed update, draw, and destroy callbacks; instant or delayed switches | `docs/start_here.md` |
| Frame loop | fixed step, interpolation, runtime and platform hooks | `docs/guides/architecture.md` |
| Input | actions, bindings, chords, keyboard, mouse, gamepad, and layers | `docs/recipes/input_action.md` |
| UI | immediate-mode windows, widgets, themes, and toasts | `docs/recipes/ui_panel.md` |
| Assets | textures, atlases, audio, a cache, and typed errors | `docs/guides/assets.md` |
| Audio | buses, clips, streams, volume, pan, and pitch | `docs/recipes/audio_playback.md` |
| Tile maps | chunked maps with layer load and unload | `docs/guides/architecture.md` |
| Physics | XPBD rigid and soft bodies, contacts, joints, and sleeping | `docs/guides/physics.md` |
| Saves | a versioned JSON envelope, one folder per app, and web localStorage | `docs/recipes/save_file.md` |
| Web | a wasm build with localStorage saves | [Web build](#web-build) |

## Create a game

```sh
make new GAME=my_game
make run GAME=my_game
```

`make new` copies `game/_template/` to `game/my_game/`. It refuses to replace an
existing directory. The template has a menu scene, a play scene, a settings
panel, input bindings, audio buses, and saved settings.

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
behavior.

Known gap: the examples web build stops with `core:os is unsupported on
js/wasm` in `game/examples/main.odin` and `example_play.odin`. Those imports
predate the asset migration. See `docs/plans/asset_pipeline.md`.

## Documentation

Start with `docs/start_here.md`. It covers the scene lifecycle, the state split,
and the first example.

- `docs/guides/architecture.md`: frame order, module graph, and arenas
- `docs/guides/coding.md`: naming, pointers, allocation, errors, and tests
- `docs/guides/assets.md`: asset loading, cache, and ownership
- `docs/guides/asset_workflow.md`: build, check, preview, and repair loop
- `docs/guides/vector_assets.md`: vector art, rigs, atlas, and pack format
- `docs/guides/music.md`: tracker sources and SF2 instruments
- `docs/guides/physics.md`: XPBD bodies, units, and contacts
- `docs/guides/testing.md`: unit, game, headless, and scripted tests
- `docs/schemas/`: JSON schemas for the asset sources
- `docs/reference/api_index.md`: every public proc with a one-line intent
- `docs/recipes/`: scene, sprite, UI, input, assets, physics, save, settings, pause, autosave, audio, vector asset, rig, and music track
- `docs/README.md`: the full docs index

## Development

Run the local gate before you commit:

```sh
make gate
make fmt
```

`make gate` runs `make check`, `make check-fmt`, `make test`, `make test-game`,
`make check-assets`, and `make check-tracks`. `make fmt` rewrites the source and
must leave no diff.
`make check-fmt` reports a file that needs formatting without writing it. CI is
not used; the gate runs locally.

| Command | What it does |
|---|---|
| `make doctor` | Lists the tools this machine has and the ones it lacks |
| `make check` | Vets the game, integration tests, API index, and template |
| `make test` | Runs unit and integration tests |
| `make test-game GAME=my_game` | Runs the game package's tests |
| `make headless GAME=my_game` | Runs the frame loop with no window, GPU, or audio |
| `make play SCENARIO=trials_finish` | Runs a scripted scenario and checks its trace |
| `make shots` | Captures every example and a contact sheet |
| `make scene ARGS=MainMenu` | Prints a scene skeleton |
| `make entity ARGS="Bullet speed:f32"` | Prints an object-pool entity |
| `make api-index` | Regenerates `docs/reference/api_index.md` |
| `make assets` | Builds and checks a temp pack, then replaces `assets/examples/pack` |
| `make check-assets` | Checks the generated pack in `assets/examples/pack` |
| `make check-assets-repro` | Rebuilds into a temp dir and diffs the pack |
| `make check-tracks` | Checks every `.song.json` music source |
| `make preview` | Writes sprite, rig pose, animation strip, audio, and track preview images |
| `make build` | Builds the game to `bin/$(GAME)` |
| `make clean` | Removes `bin/` |

For the examples asset pack, run `make check-assets` and `make preview`. See
`assets/examples/pack/README.md`.

## Repository layout

| Path | What lives there |
|---|---|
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
| `tests/integration/` | Engine integration tests against a karl2d fake |
| `tools/` | Toolchain setup, generators, doctor, API index, trace checker, vendor sync, patches |
| `docs/` | Guides, recipes, generated API index, and plans |
| `vendor/karl2d/` | The pinned karl2d source. Do not edit it directly |

## For agents

Read `AGENTS.md` first. It holds the done checklist and the karl2d patch rule.
The engine concepts are in `docs/start_here.md`.

- `make doctor` lists missing tools.
- `make gate` runs the local gate.
- `make play SCENARIO=trials_finish` runs a scene with no window and checks a trace.
- `make shots` captures every example for visual review.

## License

The project license will be added later.

Bundled third-party work keeps its own terms:

- karl2d: `vendor/karl2d/LICENSE`
- microui port: `license/microui-license`
- Kenney 1-Bit Pack, used by the demo: `license/kenney-license`
