# Robi2D

A small 2D game engine in Odin, built on [karl2d](https://github.com/karl-zylinski/karl2d).
It gives a game scenes, fixed-step updates, input actions, immediate-mode UI,
assets, audio, tile maps, and XPBD physics.

The engine is one package, `engine/`. A game imports it and owns the frame loop.
The repository includes a demo and a minimal game template.

## Requirements

- Linux or macOS for development
- `make`, `bash`, `curl`, `tar`, and `unzip`
- A C compiler and `ar` (Odin builds its bundled STB libraries)
- OpenGL and a window system (Wayland or X11 on Linux)
- ALSA development files on Linux (`alsa-lib-devel` on Fedora, `libasound2-dev` on Debian)
- Optional: `pkg-config` and `SDL3-devel` for the SDL3 gamepad and clipboard wrapper

The Makefile downloads the pinned Odin compiler and `odinfmt` into `.tools/` on
first use. You do not need Odin on your `PATH`.

## Quick start

```sh
git clone git@github.com:total-function/robi2d.git
cd robi2d
make run
```

`make run` builds and runs the demo game in `game/game_test/`.

## Create a game

```sh
make new GAME=my_game
make run GAME=my_game
```

`make new` copies `game/_template/` to `game/my_game/`. It refuses to replace
an existing directory. The template has the full frame loop, one scene, a
camera, and an empty UI window.

Run `make new` again for each new game. Build and run with `GAME=my_game`.

## Gate

Run these before you commit:

```sh
make check
make test
make fmt
```

| Target | What it does |
|---|---|
| `make check` | Vets the game, integration tests, generated API index, and template |
| `make test` | Runs unit and integration tests |
| `make test-game GAME=my_game` | Runs the game package's `@(test)` procs |
| `make headless GAME=my_game` | Runs the frame loop with no window, GPU, or audio |
| `make screenshot GAME=my_game` | Captures a visible window to `shots/my_game.png` |
| `make fmt` | Formats the source in place |
| `make SDL3=1 check` | Adds the SDL3 desktop wrapper to the check |
| `make SDL3=1 test` | Adds the SDL3 wrapper tests |
| `make check-leaks` | Runs the demo for five seconds and reports leaks after SIGINT |

`make fmt` must leave no diff. CI is not used; the gate runs locally.

## Other targets

| Target | What it does |
|---|---|
| `make build` | Builds the game to `bin/$(GAME)` |
| `make debug` | Builds with debug checks and no optimization |
| `make release` | Builds with aggressive optimization |
| `make run TARGET=web` | Builds the web target and serves `bin/web` |
| `make api-index` | Regenerates `docs/reference/api_index.md` |
| `make clean` | Removes `bin/` |

## Repository layout

| Path | What lives there |
|---|---|
| `engine/` | The engine package, its tests, and shaders |
| `engine_sdl3/` | Optional SDL3 wrapper for gamepad and clipboard |
| `game/game_test/` | The demo game and the engine's dogfood surface |
| `game/game_test_desktop/` | The demo with the SDL3 wrapper |
| `game/_template/` | The minimal game copied by `make new` |
| `tests/integration/` | Engine integration tests against a karl2d fake |
| `tools/` | Toolchain setup, API index generator, vendor sync, patches |
| `docs/` | Guides, recipes, generated API index, and plans |
| `vendor/karl2d/` | The pinned karl2d source. Do not edit it directly |

## Learn the engine

Start with `docs/start_here.md`. It covers the scene lifecycle, state split, and
the first example.

- `docs/guides/architecture.md`: frame order, module graph, arenas
- `docs/guides/coding.md`: naming, pointers, allocation, errors, tests
- `docs/reference/api_index.md`: every public proc with a one-line intent
- `docs/recipes/`: task snippets for scene, sprite, UI, input, assets, physics, save
- `docs/guides/assets.md`: asset loading, cache, and ownership
- `docs/guides/physics.md`: XPBD bodies, units, and contacts
- `docs/guides/testing.md`: unit, game, and headless tests
- `docs/plans/roadmap.md`: open work and the decision log

## Dev container

If the host lacks the system packages, use the dev container:

```sh
./tools/enter.sh
```

It builds `Containerfile.dev` with Podman and mounts the repository. The
container includes Odin, `odinfmt`, OpenGL, ALSA, Wayland, and SDL3.

## License

See `license/` for the project license and the third-party licenses.
