# Robi2D

A small 2D game engine in Odin, built on [karl2d](https://github.com/karl-zylinski/karl2d).
It gives a game scenes, fixed-step updates, input actions, immediate-mode UI,
assets, audio, tile maps, and XPBD physics.

The engine is the `engine/` package. `engine_runtime/` runs the frame loop and
an optional platform backend. The repository includes an examples app, a demo,
and a starter template.

## Requirements

- Linux or macOS for development
- `make`, `bash`, `curl`, `tar`, and `unzip`
- A C compiler and `ar` (Odin builds its bundled STB libraries)
- OpenGL and a window system (Wayland or X11 on Linux)
- ALSA development files on Linux (`alsa-lib-devel` on Fedora, `libasound2-dev` on Debian)
- Optional: `pkg-config` and `SDL3-devel` for the SDL3 gamepad and clipboard wrapper
- Optional: `wasm-ld` from LLVM lld for the web build (`lld` on Arch and Debian)
- Optional: `python3` and `ffmpeg` for the asset pack and scripted play
- Optional: ImageMagick and `ffprobe` for asset validation
- Optional: `xvfb` for screenshots on a machine without a display

Run `make doctor` to list what this machine has.

The Makefile downloads the pinned Odin compiler and `odinfmt` into `.tools/` on
first use. You do not need Odin on your `PATH`.

## Quick start

```sh
git clone git@github.com:total-function/robi2d.git
cd robi2d
make run
```

`make run` builds and runs the examples app in `game/examples/`.

## Save files

Games write settings under `.saves/<app>/` by default:

- Examples: `.saves/examples/settings.json`
- Demo: `.saves/game_test/settings.json`
- Template game: `.saves/<game>/settings.json`

The folder is gitignored. On desktop, override the root with
`ROBI2D_SAVE_ROOT` or `--save-dir`. The flag wins when both are set:

```sh
ROBI2D_SAVE_ROOT=/tmp/robi2d-saves make run
make run ARGS="--save-dir /tmp/robi2d-saves"
```

Each app appends its own folder under the chosen root. On web, the app name and
file name become a localStorage key scoped to the page origin.

## Create a game

```sh
make new GAME=my_game
make run GAME=my_game
make run GAME=my_game SDL3=1
```

`make new` copies `game/_template/` to `game/my_game/`. It refuses to replace
an existing directory. The template has a menu scene, a play scene, a settings
panel, input bindings, audio buses, and saved settings. Its `desktop/`
subpackage is the SDL3 wrapper.

`make run GAME=my_game` builds `game/my_game` into `bin/my_game`.
`make run GAME=my_game SDL3=1` builds the wrapper in `game/my_game/desktop`
into `bin/my_game_desktop`.

Run `make new` again for each new game. Build and run with `GAME=my_game`.

## Gate

Run this before you commit:

```sh
make gate
make fmt
```

`make gate` runs `make check`, `make check-fmt`, `make test`, and
`make test-game`. `make fmt` rewrites the source in place and must leave no
diff. `make check-fmt` reports a file that needs formatting without writing it.

| Target | What it does |
|---|---|
| `make gate` | Runs check, formatting check, tests, and game tests |
| `make doctor` | Lists the tools this machine has and the ones it lacks |
| `make check` | Vets the game, integration tests, generated API index, and template |
| `make check-fmt` | Reports `.odin` files that `make fmt` would change |
| `make test` | Runs unit and integration tests |
| `make test-game GAME=my_game` | Runs the game package's `@(test)` procs |
| `make headless GAME=my_game` | Runs the frame loop with no window, GPU, or audio |
| `make play SCENARIO=trials_finish` | Runs a scripted scenario and checks its trace |
| `make check-play` | Runs every example scenario |
| `make screenshot GAME=my_game` | Captures a visible window to `shots/my_game.png` |
| `make shots` | Captures every example and a contact sheet |
| `make shots-ui` | Captures the debug, settings, and paused panels |
| `make fmt` | Formats the source in place |
| `make SDL3=1 check` | Adds the SDL3 desktop wrapper to the check |
| `make SDL3=1 test` | Adds the SDL3 wrapper tests |
| `make check-leaks` | Runs the examples for five seconds and reports leaks after SIGINT |

CI is not used. `make gate` is the local gate.

## Other targets

| Target | What it does |
|---|---|
| `make build` | Builds the game to `bin/$(GAME)`, or `bin/$(GAME)_desktop` with `SDL3=1` |
| `make debug` | Builds with debug checks and no optimization |
| `make release` | Builds with aggressive optimization |
| `make run GAME=my_game SDL3=1` | Builds `game/my_game/desktop` and runs the SDL3 wrapper |
| `make run TARGET=web` | Builds the web target and serves `bin/web` |
| `make scene ARGS=MainMenu` | Prints a scene skeleton |
| `make entity ARGS="Bullet speed:f32"` | Prints an object-pool entity |
| `make api-index` | Regenerates `docs/reference/api_index.md` |
| `make clean` | Removes `bin/` |

The web build needs `wasm-ld`. Install LLVM lld first:

```sh
sudo pacman -S lld      # Arch
sudo apt install lld    # Debian and Ubuntu
brew install llvm       # macOS
```

Then build and serve the examples:

```sh
make run TARGET=web
```

The command serves `bin/web` at `http://localhost:8000`. Open that address in a
browser. The web build embeds the examples asset pack, and game arguments are
desktop-only.

On web, saves use browser localStorage under a `robi2d:` key, so settings
persist for the same origin. The game must reach its normal shutdown path to
save; closing the tab can skip that path. Screenshots return false. Browser
storage limits and private mode can block saves.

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
| `tests/integration/` | Engine integration tests against a karl2d fake |
| `tools/` | Toolchain setup, generators, doctor, API index, trace checker, vendor sync, patches |
| `docs/` | Guides, recipes, generated API index, and plans |
| `vendor/karl2d/` | The pinned karl2d source. Do not edit it directly |

## Learn the engine

Start with `docs/start_here.md`. It covers the scene lifecycle, state split, and
the first example.

- `docs/guides/architecture.md`: frame order, module graph, arenas
- `docs/guides/coding.md`: naming, pointers, allocation, errors, tests
- `docs/reference/api_index.md`: every public proc with a one-line intent
- `docs/recipes/`: task snippets for scene, sprite, UI, input, assets, physics, save, settings, pause, autosave, and audio
- `docs/guides/assets.md`: asset loading, cache, and ownership
- `docs/guides/physics.md`: XPBD bodies, units, and contacts
- `docs/guides/testing.md`: unit, game, and headless tests
- `docs/plans/roadmap.md`: open work and the decision log

## License

See `license/` for the third-party licenses.
