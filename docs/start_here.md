# Start here

This page is the first stop for a new game or a new contributor. It names the
gate commands, the frame loop, the scene lifecycle, where state lives, and the
example to copy.

## Gate

Run this before you commit:

```sh
make gate
make fmt
```

`make gate` runs `make check`, `make check-fmt`, `make test`, `make test-game`,
`make check-assets`, and `make check-tracks`.
`make fmt` rewrites the source and must leave no diff. On a machine with SDL3, also run
`make SDL3=1 check` and `make SDL3=1 test`. Run `make doctor` when a tool is
missing.

## First example

The starter game is `game/_template/`. Create a game from it with:

```sh
make new GAME=my_game
make run GAME=my_game
```

`make new` runs `tools/generate_game.odin`. The tool refuses to replace an
existing directory and copies every file under `game/_template`. The copy has a
menu scene, a play scene, a settings panel, input bindings, audio buses, saved
settings, and a fullscreen toggle. Settings is a panel, and pause is an overlay.
The `desktop/` subpackage is the optional SDL3 wrapper.

`init` calls `engine.engine_start` with an `Engine_Start_Config`. It initializes
the arenas, window, camera, and UI in one call.

## Game repositories

A game can live outside this repository. The engine is a source archive pinned
by commit in `robi2d.lock`. Create a game repository with:

```sh
make new GAME=my_game OUT=~/Work/my_game
```

The game imports `robi2d:engine`, and `vendor/robi2d/tools/game.mk` supplies
the build rules. `make update COMMIT=<hash>` moves the pin. Without `OUT`,
`make new` copies the template into `game/` for engine development. See
`docs/guides/distribution.md`.

## Generators

The tools write source to stdout, or copy a directory for a new game. They are
plain Odin programs, so an editor or an agent can run the same commands.

| Tool | Command | Output |
|---|---|---|
| Game | `make new GAME=my_game` | Copies `game/_template` to `game/my_game` |
| Scene | `make scene ARGS=MainMenu` | Scene callbacks and a data struct |
| Entity | `make entity ARGS="Bullet speed:f32"` | Object-pool entity with add, remove, and update |

Put printed output in your game package beside `main.odin`. A scene also needs
its ID and data type registered; see `docs/recipes/scene.md`. An entity pool is
`engine.Object_Pool`; see `engine/object_pool.odin`.

## Scripted play

`game/examples` can play a scene from a JSON scenario and write a JSONL trace.
This runs without a window.

```sh
make play SCENARIO=trials_finish
make check-play
```

Scenarios live in `game/examples/scenarios/`. The format and the flags are in
`docs/examples/README.md` and `docs/guides/testing.md`.

## Frame loop

`engine_runtime.run` installs the SIGINT handler and, in a debug build, the
tracking allocator. It then calls the game's `init`, `step`, and `shutdown`.
The template's `main` passes its procs to `run`. A desktop wrapper passes the
SDL3 `Platform`.

Each `step` runs in this order:

1. `engine_update` polls events and returns false on a close request.
2. Check `debug_sigint_received` and return false on Ctrl+C.
3. `engine_state_update` refreshes `engine_state.time.delta` and
   `engine_state.time.elapsed`.
4. `platform_update` runs the optional backend hook.
5. `input_begin` snapshots input.
6. `ui_begin` starts the UI frame and grabs input for focused widgets.
7. `camera_update` applies camera input and animation.
8. `scene_manager_update_scene` runs the fixed-step hook and `scene_update`.
   Game actions that depend on UI grabs are read here.
9. Draw the scene, then call `ui_end` and `ui_render`.
10. `screen_present`, then `free_all(context.temp_allocator)`.

The loop does not store a mouse position. Call
`engine.mouse_get_world_position(&engine_state.camera)` after `camera_update`
when you need world space. It reads the mouse when called, so the camera is
already final.

## Scene lifecycle

A scene is `engine.Scene(Scene_Data, Game_Data)`. The scene manager owns the value.

| Callback | Runs when | Use it for |
|---|---|---|
| `scene_init` | Each switch into the scene | Allocate scene data from the passed allocator |
| `scene_update` | Once per frame | Read input and update scene state |
| `scene_fixed_update` | At the fixed step, skipped when nil | Physics and other stable steps |
| `scene_draw` | Once per frame after update | Draw the scene |
| `scene_destroy` | Before the next scene starts, or at shutdown | Release non-memory resources |

`scene_manager_add_scene` registers a scene. `scene_manager_switch_scene_instant`
switches now, and `scene_manager_switch_scene_delayed` queues a switch for the
next update. A switch destroys the current scene and resets the scene arena.
Every callback receives the scene data and the game's shared data.

Call `scene_manager_init(&game_data.scene_manager, &game_data)` once before the
first switch.

## Where state lives

- `Engine_State` holds engine services: `engine_state.time`, window, UI, input
  manager, camera, camera action map, and the two arenas. The engine owns it.
  `Time_State` holds `delta`, `fixed_delta`, `fixed_alpha`, and `elapsed`.
- `Scene_Data` holds the data for one scene. It is passed to every scene
  callback and usually allocated from `scene_arena`.
- Shared game data lives in one game-owned struct. `Scene_Manager` holds a
  pointer to it and passes it to every scene callback as `game_data`. The engine
  never reads it.

Do not put game types in `engine/`, and do not put engine services in the game
struct.

## Next

- `docs/reference/api_index.md` lists every public engine proc with its signature and a
  one-line intent. Run `make api-index` after a public API change.
- `docs/recipes/` has short recipes for scene, sprite, UI panel, UI navigation,
  input action, asset load, image, shader, physics body, save file, settings
  menu, pause menu, autosave, audio playback, skeleton, vector asset, rig, and
  music track. Each recipe points at a compiled source or a text asset source.
- `docs/guides/architecture.md` covers the frame order, runtime and platform
  hooks, the module graph, and the arena rules.
- `docs/guides/distribution.md` covers game repositories, the engine archive,
  the lock file, and updates.
- `docs/guides/platforms/windows.md` covers the native MSYS2 setup and the WSL2
  fallback.
- `docs/guides/platforms/macos.md` covers Xcode tools, Homebrew packages, Apple
  Silicon and Intel, screenshots, the Command-key patch, and CoreAudio.
- `docs/guides/asset_workflow.md` covers the asset build, check, preview, and
  repair loop. `docs/guides/vector_assets.md` and `docs/guides/music.md` cover
  the source formats. `docs/schemas/` holds the JSON schemas for editors.
- `docs/guides/coding.md` covers naming, visibility, pointers, allocation,
  errors, units, style, formatting, and tests.
- `docs/guides/testing.md` covers engine, game, and headless tests.
- `docs/plans/roadmap.md` and `docs/plans/backlog.md` hold the open roadmap and
  the backlog. Read them before you start new work.
