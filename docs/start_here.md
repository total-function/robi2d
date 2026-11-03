# Start here

This page is the first stop for a new game or a new contributor. It names the
gate commands, the scene lifecycle, where state lives, and the example to copy.

## Gate

Run these before you commit:

```sh
make check
make test
make fmt
```

`make check` checks the game, the integration tests, the generated API index,
and the minimal template. `make test` runs the unit and integration tests.
`make fmt` rewrites the source and must leave no diff. On a machine with SDL3,
also run `make SDL3=1 check` and `make SDL3=1 test`.

## First example

The smallest runnable game is `game/_template/main.odin`. Copy it with:

```sh
make new GAME=my_game
make run GAME=my_game
```

`make new` refuses to replace an existing directory. The copy has init, step,
and shutdown, one scene with update and draw, a camera, and an empty UI window.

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

- `Engine_State` holds engine services: timing, window, UI, input manager,
  camera, camera action map, and the two arenas. The engine owns it.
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
- `docs/recipes/` has a short recipe for scene, sprite, UI panel, input action,
  asset load, physics body, and save file. Each recipe points at a compiled
  source.
- `docs/guides/architecture.md` covers the frame order, the module graph, and
  the arena rules.
- `docs/guides/coding.md` covers naming, visibility, pointers, allocation,
  errors, units, style, formatting, and tests.
- `docs/guides/testing.md` covers engine, game, and headless tests.
