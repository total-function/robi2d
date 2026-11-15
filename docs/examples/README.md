# Examples app

`game/examples` is one app with a launcher, one scene per example, and a small
shared shell. The examples double as API tests: each slice uses public engine
API only.

## Run

```sh
make run
make build TARGET=web
make test-game
make screenshot
make shots
make check-play
```

These targets default to `GAME=examples`. `make build TARGET=web` writes
`bin/web` and embeds the asset pack. The examples web build currently fails on
pre-existing `core:os` imports in `game/examples/main.odin` and
`example_play.odin`; see the open web build item in `docs/plans/backlog.md`.
The game arguments
below apply to desktop builds.

`game/examples` is not the starter template. Use `make new GAME=my_game` when
you want a new game.

The build accepts these process arguments:

| Argument | Effect |
|---|---|
| `--example <Enum_Name>` | Opens one scene, for example `Bullet_Heaven` |
| `--list-examples` | Prints every scene name and exits |
| `--debug` | Starts with the debug overlay open |
| `--paused` | Starts a game scene paused |
| `--settings` | Starts with the settings panel open |
| `--sprites <n>` | Starts bunnymark with `n` sprites |
| `--scenario <path>` | Plays a JSON scenario, and sets the scene, seed, and frame limit |
| `--script <path>` | Supplies key steps without a scene |
| `--trace <path>` | Writes one JSON line per frame |
| `--frames <n>` | Stops after `n` frames |
| `--seed <n>` | Overrides the scene seed |
| `--fixed-delta <s>` | Uses a fixed frame time, default `1/60` in a scripted run |
| `--shot <path> --shot-frame <n>` | Saves one screenshot, from the engine |
| `--save-dir <path>` | Overrides the save root for this run |

Screenshots and save-root overrides are desktop-only. Web saves use
localStorage, and web screenshots return false.

```sh
./bin/examples --example Bullet_Heaven --debug \
  --shot shots/examples_bullet_heaven.png --shot-frame 700
```

## Scripted play

A scenario is one JSON file. It drives a scene with no window and writes a
JSONL trace.

```json
{
  "scene": "Trials",
  "seed": 1,
  "frames": 600,
  "steps": [{ "frame": 0, "held": ["W"] }],
  "expect": { "final": { "finished": true } }
}
```

Run it with `make play SCENARIO=trials_finish`, or run every scenario with
`make check-play`. The scenarios are in `game/examples/scenarios/`. Traces go to
`shots/traces/`.

- `held` stays down until the next step changes it.
- `pressed` and `released` apply to one frame. Use `pressed` for an action that
  reacts to a key-down event, such as pause.
- `expect` supports `final`, `min`, `max`, and `reached`.
- A scripted run uses a fixed frame time, so it is deterministic on one machine.

## Shell

- **Launcher**: genre tabs with one button per example. Every example id opens
  its own scene. The groups are Action, Strategy, Sim, Physics, and Roguelikes.
  Each group lays its buttons out in pairs, so the list stays short.
- **Pause**: `P` or `Escape` on a game scene. The pause panel has Resume,
  Settings, Launcher, and Quit. A paused frame skips scene update and fixed
  update.
- **Debug overlay**: `F3`. It shows the scene, frame time, fps, batch draw calls,
  batch vertices, and the counts the scene reports.
- **Settings**: audio volumes, mute, fullscreen, debug overlay, and the Pause and
  Debug bindings. The panel saves on exit and loads on start.
- **Save file**: `.saves/examples/settings.json` by default. The format is the
  engine's versioned JSON envelope at version 1. Set `ROBI2D_SAVE_ROOT` or pass
  `--save-dir` to move the save root.

### Launcher groups

| Group | Examples |
|---|---|
| Action | Bullet heaven, Platformer, Stealth, Bunnymark, Skeleton demo |
| Strategy | Auto chess, RTS, Tower defense, 4X |
| Sim | Factory, Colony sim |
| Physics | Trials physics, Physics puzzle |
| Roguelikes | Roguelike |

The shell owns pause, settings, debug, and switching scenes. It owns no example
rules. The shell files stay under about 800 lines.

## Gate

The examples gate is:

```sh
make gate
make test-game GAME=examples
make headless GAME=examples
make check-play
make SDL3=1 check GAME=examples
```

`make gate` covers check, formatting, engine tests, game tests, and
`make check-assets`. Add the asset checks when the pack or generator changes:

```sh
make check-assets
make check-assets-repro
```

The test checks that every `Example_Id` has a registered scene with `scene_init`,
`scene_update`, `scene_draw`, and `scene_destroy` callbacks.

## Assets

The pack is in `assets/examples/pack/`. `bin/assetc` builds it from the text sources
in `assets/examples/source/`. It has one shared palette at the pack root, a shared
atlas, a 1280x720 arena background, six sound effects, nine music loops for the
launcher and the Wave 1 to Wave 3 examples, a standalone bunnymark sprite, and a
compiled hero rig.

`assets/examples/pack/sprites/atlas.png` holds the UI icons, the badge, the hero
parts, the bullet heaven sprites, and the trials tire.
`assets/examples/pack/sprites/bunny.png` is a standalone output image.
`assets/examples/pack/sprites/hero.rig.json` is the compiled rig for the skeleton demo.
The skeleton demo loads `assets/examples/pack/sprites/atlas.png` and
`assets/examples/pack/sprites/hero.rig.json` through `#load`, so it uses the same pack
as every other example.

The Wave 4 examples reuse the launcher loop until their own tracks land. The
skeleton demo reuses it too. The shell stops the previous track when the scene
changes.

```sh
make assets             # build the pack from assets/examples/source, then check it
make check-assets       # check the checked-in pack
make check-assets-repro # build into a temp dir and diff the pack
make preview            # write shots/assets previews
```

Every scene falls back to shapes or no audio when the pack is missing. The
current asset loop is in `docs/guides/asset_workflow.md`. The archived M5 pilot
result and metrics are in `docs/archive/asset_lessons.md`; M3 replaced the old
Python tools with the Odin pipeline.

## Pages

- [Launcher and shell](README.md#shell)
- [Bullet heaven](bullet_heaven.md)
- [Auto chess](auto_chess.md)
- [Trials physics](trials.md)
- [Factory](factory.md)
- [RTS](rts.md)
- [Colony sim](colony_sim.md)
- [4X](four_x.md)
- [Bunnymark](bunnymark.md)
- [Platformer](platformer.md)
- [Physics puzzle](physics_puzzle.md)
- [Tower defense](tower_defense.md)
- [Roguelike](roguelike.md)
- [Stealth](stealth.md)
- [Skeleton demo](../recipes/skeleton.md)
