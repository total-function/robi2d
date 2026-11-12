# Game examples plan

## Start here

Read in this order:

1. `AGENTS.md`
2. `docs/start_here.md`
3. `docs/guides/architecture.md`
4. `docs/plans/examples.md` (this file)
5. `docs/plans/roadmap.md` and `docs/plans/backlog.md`

Start with milestone 1, the shared shell. Do not start an example before the
shell passes the gate.

One owner per file set:

- Shell agent: `game/examples/main.odin`, `example_game.odin`,
  `example_shell_*.odin`
- Example agent: one `*_scene.odin` and its rules files
- Asset agent: `assets/src/examples/` and `assets/examples/`
- Reviewer: runs the gate and screenshots, does not edit

Rules:

- One commit per sub-item. Put the test in the same commit.
- Update `docs/plans/backlog.md` when a checkbox changes.
- Do not change the engine until an example fails. Record the wall first.
- Use public engine API only.
- Run `make check`, `make test`, `make fmt`, and `make SDL3=1 check`.

Report back with:

- milestone and files changed
- tests run and gate result
- engine wall, if any
- next step

Example prompt for the next agent:

```text
Read docs/plans/examples.md. Implement milestone 1 only. Do not start an
example. Run the gate and report the result.
```

## Goal

Build a set of small, playable game examples that also stress the engine and
test the agentic asset workflow. Each example is a vertical slice, not a full
game. A slice proves one game loop, one set of engine features, and one test.

The examples are:

1. Bullet heaven
2. Auto chess
3. Trials-like 2D physics
4. Factory
5. Real-time strategy
6. Colony simulation like RimWorld
7. 4X strategy

Plus one benchmark:

- Bunnymark

Bunnymark is not a game example. It is a sprite throughput benchmark.

Wave 4 adds five more examples:

8. Platformer
9. Physics puzzle
10. Tower defense
11. Roguelike
12. Stealth

Wave 4a is the platformer, physics puzzle, and tower defense. Wave 4b is the
roguelike and stealth.

## Decisions

- Use one app: `game/examples`.
- Use one Odin package, many files. `Scene_Manager` needs one `Scene_Data`
  union that every scene can see. Child packages would cause an import cycle.
- Keep the shared shell small. Examples own their rules.
- Use assets, but keep the pack small and shared where possible.
- Do not use image generation. Every asset is procedural and reproducible.
- Use assets to test the full agentic workflow: generate, post-process,
  validate, integrate, screenshot, review, record tool gaps.
- Do not add CI. The gate stays local.

## Scope guard

Do not build these unless a slice proves it needs them:

- Networking, matchmaking, accounts, or meta progression.
- Map editors, mod loaders, or a full asset pipeline UI.
- More than one map, one opponent, or one win/lose state per slice.
- Finished art, full soundtracks, or voice acting.
- ECS, scene graph, or a rigid body layer before an example fails without it.

Each slice must run with public engine API only. The examples double as API
validation.

## Package layout

```text
game/examples/
  main.odin
  example_game.odin              # Example_Id, Example_Data, Scene_Data union
  example_shell_settings.odin
  example_shell_pause.odin
  example_shell_debug.odin
  example_shell_save.odin
  example_launcher_scene.odin
  bullet_heaven_scene.odin
  bullet_heaven_world.odin
  auto_chess_scene.odin
  auto_chess_rules.odin
  trials_scene.odin
  trials_level.odin
  factory_scene.odin
  factory_grid.odin
  rts_scene.odin
  rts_units.odin
  colony_scene.odin
  colony_jobs.odin
  four_x_scene.odin
  four_x_turns.odin
  bunnymark_scene.odin
  platformer_scene.odin
  platformer_world.odin
  platformer_chunks.odin
  physics_puzzle_scene.odin
  physics_puzzle_world.odin
  tower_defense_scene.odin
  tower_defense_world.odin
  roguelike_scene.odin
  roguelike_world.odin
  stealth_scene.odin
  stealth_world.odin
```

## Shared shell

The shell must stay under about 800 lines.

- `Example_Id` enum: launcher, seven examples, bunnymark.
- `Example_Data`: settings, action map, audio buses, save path, quit flag.
- Launcher scene with a short label and a button per example.
- Pause and settings panel.
- Debug overlay: frame time, draw calls, pool counts, current example.
- Versioned save file for settings only.
- One helper to switch examples.

Do not put example rules in the shell.

## Example roster

| Example | Wave | Smallest slice | Engine pressure | Status |
|---|---|---|---|---|
| Bullet heaven | 1 | One player, auto-fire, 1000 enemies, XP drops, one upgrade | Object pool, spatial hash, particles, batch counts | Done |
| Auto chess | 1 | 8x8 board, 3 units, buy phase, auto battle, one opponent | Deterministic RNG, turn state, grid queries | Done |
| Trials physics | 1 | One bike, smooth course, 3 obstacles, timer, reset | Rigid bodies, slider springs, camera | Done |
| Bunnymark | 1 | 1000 to 20000 sprites, live controls, printed metrics | Sprite batching, object pool, draw state | Done |
| Factory | 2 | 16x16 grid, miner, belt, assembler, chest | Fixed tick, grid logic, save format, UI | Done |
| RTS | 2 | 20 units, box select, move and attack, one wave, minimap | Selection, pathfinding, spatial queries, minimap | Done |
| Colony sim | 3 | 8 colonists, 3 needs, 4 jobs, day cycle, one raid | Agents, job queues, time, save, UI panels | Done |
| 4X | 3 | 20x20 map, 3 cities, 2 units, turn loop, fog, one AI | World map, turns, fog, large UI, save | Done |
| Platformer | 4a | One chunked world, run and jump, two enemies, coins, one exit | World streaming, `world_map_render`, animation state machine, raycast, touch, particles | Done |
| Physics puzzle | 4a | One rope, one crate, one goal, reset | Soft bodies, soft-to-rigid coupling, shape matching, sleeping | Done |
| Tower defense | 4a | One maze, three towers, ten waves, minimap | Group pathing, pools, spatial hash, `ui_minimap`, draw totals | Done |
| Roguelike | 4b | One floor, three monsters, FOV, stairs, inventory | Noise, ray FOV, pathfinding, turn loop, save migration | Done |
| Stealth | 4b | One room, two guards, vision, one exit | Render texture, shader, post-process, spatial audio | Done |

## Wave 1

### Shell

Build this first.

Done when:

- `make run GAME=examples` opens the launcher.
- Every example scene is registered.
- Settings save and load on exit and start.
- Pause and debug overlay work from every scene.
- A headless test checks that every example id is registered.

### Bullet heaven

Scope:

- One player with auto-fire.
- 1000 enemies from a pool.
- XP gems that move to the player.
- One upgrade choice.
- One win or lose state.

Done when:

- 1000 enemies run at 60 fps on the dev machine.
- A headless test spawns, hits, and culls enemies.
- The debug overlay shows enemy count, projectile count, and draw calls.
- The docs page records frame time and the main cost.

Pressure report: object pool size, spatial hash query cost, particle count,
draw calls, vertex count.

### Auto chess

Scope:

- 8x8 board.
- Three unit types.
- Buy phase and auto battle.
- One opponent.
- One win or lose state.

Done when:

- The same seed and inputs give the same battle result.
- A headless test resolves a battle twice and compares the result.
- A test checks unit placement and bench limits.

Pressure report: turn state, grid queries, RNG use, UI needs.

### Trials physics

Scope:

- One bike: a rigid triangle chassis, two circle wheels, two slider spring
  joints for suspension, a frame, and a rider.
- Three smooth obstacles: a rise, a hill, and a roller.
- Timer and reset.
- One finish line.

Done when:

- The bike settles on the course without exploding.
- The bike rolls over the whole course and reaches the finish without snagging.
- Lean and brake change the pitch and speed.
- Reset restores the bike and the timer.
- Tests check rest contact, a full drive to the finish, lean pitch, and braking.
- The docs page records that the engine's particle-only XPBD was not enough
  and the rigid body layer was needed.

Pressure report: contact stability, shape error, fixed step cost, camera feel.

### Bunnymark

Bunnymark is a benchmark scene in the examples app. It is not one of the seven
games.

Scope:

- One bunny sprite.
- Spawn 1000, 5000, 10000, and 20000 sprites.
- Live controls to add and remove sprites.
- Printed metrics: sprites, frame time, draw calls, vertex count.

Done when:

- A visible run prints the metrics once per second.
- A headless smoke test spawns 1000 sprites and culls them.
- The docs page records results per sprite count.

Do not put exact hardware numbers in the gate. Hardware varies.

### Wave 1 results

The shell and all four wave 1 slices are in `game/examples`. The gate passes:
`make check`, `make test`, `make fmt`, `make SDL3=1 check GAME=examples`,
`make test-game GAME=examples`, and `make headless GAME=examples`.

- The launcher registers all nine example ids. Wave 2 and 3 ids open a
  placeholder scene with a wave label.
- The settings file is `.saves/examples/settings.json`. It saves on exit and
  loads on start. `ROBI2D_SAVE_ROOT` and `--save-dir` move the save root.
- Bullet heaven holds 1000 enemies at the 60 fps cap, with three bounded batches and about 6.5k vertices after the atlas pass.
- Bunnymark reaches 20,000 sprites at about 24.5 ms per frame on the dev
  machine.
- Auto chess resolves the same seeded battle to the same ticks and winner.
- Trials settles the rigid bike on a smooth course, leans and brakes, resets it, and drives the full course to the finish in the regression test.

The one wall is draw accounting. `draw_get_state` reports the unflushed batch,
so a frame with more than one batch cannot report total draw calls or vertices.
The examples label the values "batch" and count submitted sprite vertices
themselves. Do not change the engine until a later slice needs the total.

## Wave 2

### Factory

Scope:

- 16x16 grid.
- Miner, belt, assembler, chest.
- One recipe.
- Fixed tick and pause.

Done when:

- Items move on belts and reach the chest.
- A fixed-tick test produces the same result twice.
- Save and load restore the grid.
- The docs page records tick cost.

Not yet: multiple recipes, fluids, power, blueprints.

### RTS

Scope:

- 20 units per side.
- Box select.
- Move and attack commands.
- One enemy wave.
- Minimap.

Done when:

- Units path around a simple obstacle.
- Selection and commands work with the group.
- Minimap shows units and camera rect.
- A headless test checks command assignment and path result.

Not yet: build queues, tech trees, fog, multiple factions.

### Wave 2 results

Factory and RTS are in `game/examples`. The gate passes: `make check`,
`make test`, `make fmt`, `make SDL3=1 check GAME=examples`,
`make test-game GAME=examples`, `make headless GAME=examples`, and
`make check-play`.

- The factory runs a 16x16 grid with a miner, belts, an assembler, a chest, and
  one recipe: 2 ore into 1 plate. The demo line delivers a plate in about 3 s.
- One factory tick took about 0.01 ms in the debug test runner and about 0.002 ms
  in a release test. The budget is 2 ms.
- The factory grid saves to `.saves/examples/factory.json` at version 1. A test
  encodes and decodes the whole grid.
- The RTS has 20 units per side, a 40x30 tile map, a wall with two gaps, box
  select, move and attack orders, one enemy wave, and a minimap with unit
  markers and a camera rectangle.
- A 40-unit RTS command (player order plus enemy wave) took about 1.2 ms in the
  debug test runner and about 0.2 ms in a release test. One fixed update with
  unit separation took about 0.3 ms debug and about 0.01 ms release. The budget
  is 4 ms.
- The group order uses one game-side breadth-first flow field, not one A* search
  per unit. Each unit also follows a lane offset, so the group spreads out. The
  engine search stayed single-start: 40 A* calls took 8.8 ms in a release test.
  The gap is in `docs/plans/backlog.md`.

Both scenes have a docs page, a music loop, a headless scenario, and tests.

## Wave 3

### Colony sim

Scope:

- 8 colonists.
- Three needs: food, rest, mood.
- Four jobs: haul, build, farm, rest.
- Day cycle.
- One raid.

Done when:

- Colonists choose and finish jobs.
- Needs rise and fall with the day.
- Save and load restore colonists, jobs, and needs.
- A headless test runs one day without starvation or deadlock.

Not yet: relationships, injuries, large maps, mods.

### 4X

Scope:

- 20x20 map.
- Three cities.
- Two unit types.
- Turn loop.
- Fog of war.
- One simple AI.

Done when:

- A turn resolves movement, combat, and city growth.
- Fog updates from unit and city vision.
- Save and load restore the turn number, map, and fog.
- A headless test plays ten turns without errors.

Not yet: diplomacy, research tree, multiple victory types, large worlds.

### Wave 3 results

Colony sim and 4X are in `game/examples`. The gate passes: `make check`,
`make test`, `make fmt`, `make SDL3=1 check GAME=examples`,
`make test-game GAME=examples`, `make headless GAME=examples`, and
`make check-play`.

- The colony runs eight colonists, three needs, four jobs, a 60 s day, and one
  raid that steals food near nightfall. The colony saves to
  `.saves/examples/colony.json` at version 1.
- One colony fixed step took about 0.01 ms in the debug test runner. The scene
  log reported about 0.004 to 0.011 ms in a headless run. The budget is 2 ms.
- `colony_runs_one_day_without_starvation` runs one day, checks that all eight
  colonists live, and checks that every job type finished.
- Every colonist has a name, a separate standing spot, and a job log line. A
  separation pass keeps a working group from stacking.
- The 4X slice has a 20x20 map, three cities, warriors and scouts, a turn loop, a
  simple greedy AI, and fog from unit and city vision.
- One 4X turn took about 0.01 ms in the debug test runner over 200 turns. The
  budget is 16 ms.
- A player attack walks into range first when the unit has moves left. Visible
  targets within reach get a yellow ring.
- The 4X world saves to `.saves/examples/four_x.json` at version 1. A test
  encodes and decodes the turn, terrain, fog, cities, and units.
- `four_x_ten_turns_run_without_errors` plays ten turns twice and compares the
  results.

Both scenes have a docs page, a music loop, a headless scenario, and tests. The
wave added no engine work. The walls stay in the RTS group path query and the
open draw-total item.

## Wave 4

Wave 4 covers the features that have no example yet: tile-map rendering, sprite
animation, soft physics, procedural generation, field of view, shaders,
post-process, and spatial audio. It also drives open engine items.

Wave 4a is the core loop, physics, and strategy wave. Wave 4b is the generation,
persistence, and rendering wave.

### Wave 4a

#### Platformer

Scope:

- One chunked world with 16x16-tile chunks and three layers.
- Run, jump, coyote time (a short grace period after leaving a ledge), and
  one-way platforms.
- Two enemy types and one checkpoint.
- Coins, doors, and breakable blocks.
- Persistent edits: a collected coin, an opened door, a broken block, and a
  checkpoint stay changed after the chunk unloads and returns.
- Sprite animation states: idle, run, jump, and fall.
- Plain or dual-grid tile rendering, plus animated water or torch tiles.
- Touch and gamepad input.
- Dust and landing particles.

Done when:

- The player walks two chunks away, returns, and every edit is still there.
- A test drops and reloads a chunk, then checks the edit set.
- The animation state machine enters and leaves each state.
- A scenario reaches the exit.
- The gate passes.

Pressure report: chunk load cost, draw calls, live entity count, edit-set size.

Expected wall: `World_Map` has `on_chunk_load` but no `on_chunk_unload`. Add
`on_chunk_unload` and `chunk_unload_data`, call the hook before a chunk is
recycled, and keep this example as the regression test. The scene keeps a
per-chunk edit store, saves it on unload, and reapplies it on load.

Not yet: combat depth, a boss, multiple worlds.

#### Physics puzzle

Scope:

- One crane: a soft rope pinned at the top, a rigid crate on the end, and one
  goal pad.
- The player moves the crane and releases the crate.
- Reset clears the world.
- Soft-to-rigid coupling and shape stiffness.
- One win state.

Done when:

- The rope is stable at rest.
- The crate reaches the goal in a fixed-step test.
- Reset restores the rope, crate, and goal state.
- A scenario wins.
- The gate passes.

Pressure report: soft step cost, coupling stability, sleep and wake behavior.

Expected wall: the engine has no soft-to-rigid joint. The scene pins the rope
end to the crate each fixed step. If that is unstable, add a soft-rigid joint.
If the slice breaks the crate, add `physics_rigid_remove`.

Not yet: multiple puzzles, cutting, construction.

#### Tower defense

Scope:

- One 20x20 build grid with one entrance and one exit.
- The player builds walls and three tower types.
- Enemies path through the maze the player builds.
- Ten waves, two enemy types, 50 enemies at peak.
- A minimap with the camera rectangle and enemy markers.
- Speed control and pause.

Done when:

- 50 enemies path through a maze under the 4 ms budget.
- Towers acquire and damage targets.
- Save and load restore the maze, towers, and wave.
- A scenario clears wave three.
- The gate passes.

Pressure report: group path build cost, pool counts, draw calls, spatial hash
queries.

Expected engine items: group path query, shared `ui_minimap` widget, and
per-frame draw totals. This is the second game that needs a minimap, so it
justifies the shared widget.

Not yet: tower upgrades, heroes, multiple maps.

### Wave 4b

#### Roguelike

Scope:

- One 40x30 floor with rooms and corridors.
- Player, three monster types, field of view, stairs, one item, and a small
  inventory.
- A turn loop. Monsters path with `pathfinding_find_path`.
- Save at version 2. Load a version 1 fixture and migrate it.

Done when:

- The generated floor is connected.
- A wall hides tiles and monsters from view.
- Monsters path around walls.
- The version 1 fixture loads and migrates.
- A scenario clears the floor.
- The gate passes.

Pressure report: turn cost, FOV ray count, path cost, save size.

Expected engine items: shared state serialize and replay, and UI submenus or
animation if the inventory needs them.

Not yet: multiple floors, classes, meta progression.

#### Stealth

Scope:

- One room with a player, two guards, vision cones, light and shadow, and one
  exit.
- A custom shader draws the light and shadow mask.
- A post-process pass adds a color grade or vignette.
- Walls block vision with `ray_world_map`.
- Guard footsteps use `audio_spatial_placement`.

Done when:

- A wall blocks a guard's vision.
- The shader compiles and the post-process pass runs.
- The player reaches the exit without being seen.
- A scenario finishes.
- The gate passes.

Pressure report: render target cost, shader constants, post-process cost,
vision rays.

Expected engine items: audio occlusion for sounds behind walls, and a Web shader
check.

Not yet: multiple rooms, patrol routes, distraction tools.

### Existing example updates

These updates close feature gaps and remove duplicate game-side code. Do them
only after the new example proves the API.

| Example | Update | When |
|---|---|---|
| Shell | Scene fade, music crossfade, save/load toast | Done |
| Launcher | Group ids by genre with tabs or boxes | Done |
| Bullet heaven | Use `Particle_Pool` for hits and deaths | Done |
| 4X | Save version 2 and a version 1 migration test | Done |
| Auto chess | Unit and shop tooltips | Optional |
| Trials | Dust particles and landing vibration | Optional |
| RTS | Use the new group path query and `ui_minimap` | Done |
| Bunnymark | Report total draw calls and vertices | Done |
| Colony sim | Use the group path query if it gains walls | Optional |
| Factory | No change | Never |

### Wave 4a results

The platformer, physics puzzle, and tower defense are in `game/examples`. The
gate passes: `make check`, `make test`, `make fmt`,
`make SDL3=1 check GAME=examples`, `make test-game GAME=examples`,
`make headless GAME=examples`, and `make check-play`.

- **Platformer**: one chunk paint took 0.21 to 0.34 ms against a 1 ms budget.
  One fixed step took 0.008 to 0.012 ms against 2 ms. At most 8 enemies were
  live, and the edit store holds 18 chunks.
- **Physics puzzle**: one fixed step took 0.22 to 0.34 ms against 2 ms. The
  rope has 17 particles and 30 constraints, and the joint drift at rest stays
  under 1 px.
- **Tower defense**: one flow field rebuild over 400 tiles took 0.13 to 0.27 ms
  in the debug runner and 0.0237 ms in release. One fixed step with 50 enemies
  took 0.19 to 0.25 ms against 4 ms. The demo clears three waves in 59.5 s
  with all 20 lives.

The wave added five engine APIs:

- `Path_Flow_Field` builds one group path search from the goal tiles.
- `ui_minimap` draws the shared framed minimap with a camera rectangle and
  click mapping.
- `draw_get_frame_state` and `draw_frame_reset` report a total across flushes.
- `World_Map.on_chunk_unload` and `chunk_unload_data` let a game save edits and
  despawn entities before a chunk is recycled.
- `physics_joint_add_soft_rigid` and `physics_joint_remove_soft_rigid` hang a
  rigid body from a soft particle.

Vendor patch 0008 adds the frame batch counters. Per-body rigid body removal
stays open in `docs/plans/backlog.md`.

### Wave 4b results

The roguelike and stealth are in `game/examples`. The gate passes: `make check`,
`make test`, `make fmt`, `make SDL3=1 check GAME=examples`,
`make test-game GAME=examples`, `make headless GAME=examples`, and
`make check-play`.

- **Roguelike**: one turn with six monsters took 2.1 to 2.5 ms against the 8 ms
  budget. The field of view casts 196 rays per update. One floor saves to
  `.saves/examples/roguelike.json` in 17,709 bytes at version 2. The scenario
  reaches the stairs in 22 turns with 5 hit points left.
- **Stealth**: one fixed step with two guards took 0.007 to 0.011 ms against the
  4 ms budget. Each step casts up to two vision rays. The safe route wins in 519
  steps, or 8.65 s. The room draws 510 tile rectangles in 10 to 16 draw calls,
  with 1,614 to 2,178 sprite vertices per frame. The custom light pass ran in the
  visible GL smoke run.

The wave added no engine APIs. The scenes use the existing `World_Map`,
`ray_world_map`, `pathfinding_find_path`, `Post_Process`, shader, and spatial
audio APIs. Two walls stay open:

- **Audio occlusion**: `audio_spatial_placement` has pan and distance only. A
  guard behind the wall is quieter because it is farther away, not because the
  wall blocks the sound. The item is in `docs/plans/backlog.md`.
- **Web shader check**: the WebGL light fragment shader ships with the scene,
  but this machine did not run a web build. A browser run should confirm it.

## Asset plan

> Historical plan. This section records the M5 intent and the pilot tools. M3
> replaced Python and ImageMagick with the Odin `assetc` pipeline. See
> `docs/guides/vector_assets.md` for the current commands.

### Should we make assets?

Yes. Use a small pack to test the asset pipeline, atlas, audio, screenshots, and
the agentic workflow. Keep the pack small. Do not block a slice on art.

### What we can make

- 2D images: yes. The pilot used Python scripts and ImageMagick for every image:
  pixel art, sprite sheets, tiles, backgrounds, UI frames, and icons. Do not use
  an image generation model.
- Music: yes, simple loops. Use procedural synthesis. This is not orchestral
  music.
- Sound effects: yes. Use procedural synthesis for clicks, hits, pickups,
  explosions, builds, and errors.
- Audio formats: WAV and OGG. karl2d decodes both.

### Available tools

The pilot tools (historical; M3 uses Odin `assetc` and `ffmpeg` only):

- `python3` for scripts, WAV synthesis, and manifest checks.
- `ffmpeg` for OGG and audio inspection.
- `ImageMagick` (`magick`, `convert`) for PNG work, resizing, palette limits,
  and composition.
- Pillow and numpy are not installed. Add them only if the scripts need them.
  Prefer Python stdlib plus ImageMagick.

### Style

- Pixel art at 16x16 or 32x32.
- One shared palette.
- Transparent PNG for sprites.
- Nearest-neighbor filtering.
- UI frames usable as 9-slices.
- Short SFX under 1 second.
- Music loops 10 to 16 seconds, one per scene.
- 44.1 kHz or 22.05 kHz audio.

### Asset layout

```text
assets/examples/
  README.md
  shared/
    palette.json
    atlas.png
    atlas.json
    ui.png
    sfx/
      click.wav
      pickup.wav
      hit.wav
      explosion.wav
      build.wav
      error.wav
    music/
      menu_loop.ogg
  bullet_heaven/
    ...
  auto_chess/
    ...
  trials/
    ...
  factory/
    ...
  rts/
    ...
  colony/
    ...
  four_x/
    ...
  bunnymark/
    bunny.png
  platformer/
    tiles.png
    atlas.png
    atlas.json
  physics_puzzle/
    atlas.png
    atlas.json
  tower_defense/
    tiles.png
    atlas.png
    atlas.json
  roguelike/
    atlas.png
    atlas.json
  stealth/
    atlas.png
    atlas.json
```

### Image workflow (pilot, historical)

1. Write a short asset brief: size, palette, silhouette, animation frames.
2. Use a Python script for exact sprites, tiles, backgrounds, and UI frames.
3. Rasterize and compose with ImageMagick.
4. Limit the palette and check alpha.
5. Pack the atlas and write JSON metadata.
6. Validate dimensions and names.
7. Load the asset in the example and take a screenshot.
8. Inspect the screenshot and iterate.
9. Commit the final asset and the script that made it.

Every asset is procedural. An image generation model is not part of the
workflow.

### Audio workflow (pilot, historical)

1. Write a short sound brief: length, pitch, feel, loop or one-shot.
2. Synthesize a WAV with a Python stdlib script. Give every scene its own loop. Use sine, square, triangle,
   noise, envelopes, and a seeded random source.
3. Convert music loops to OGG with ffmpeg.
4. Check duration, sample rate, channels, and peak level with ffprobe.
5. Load the clip in the example and play it through an audio bus.
6. Take a screenshot of the sound test panel if one exists.
7. Commit the final audio and the script.

### Manifest and validation (pilot, historical)

- One manifest lists every asset, its type, size, and load options.
- The pilot `tools/assets/validate_assets.py` checked:
  - File exists.
  - PNG dimensions and alpha.
  - Palette size.
  - Audio format and duration.
  - Manifest has no missing or unused entry.
- M3 replaced it with `bin/assetc check`, which covers the same facts plus
  hashes, atlas bounds, and OGG peaks.
- Add `make assets` to regenerate procedural assets.
- Add `make check-assets` to check checked-in assets.
- Add `check-assets` to `make check` only if it is fast and deterministic.
  Image generation is never part of the gate.

### Provenance

- Record the tool, prompt, script, and date for each generated asset in
  `assets/examples/README.md` or a sidecar JSON.
- Use the project license for assets unless a tool requires otherwise.
- Do not add assets with unclear rights.
- Keep prompts and scripts in the repo, so an asset can be reviewed or redone.

### Agentic workflow test

Use one example as the pilot: bullet heaven.

Stages:

1. Planner writes the asset brief and file list.
2. Asset agent generates the shared palette, sprites, and SFX.
3. Integration agent adds the manifest and loads the assets.
4. Reviewer agent runs the scene and inspects a screenshot.
5. Fix pass updates sizes, palette, or alignment.
6. Record time, retries, manual fixes, and missing tools.

Metrics:

- Time to first usable asset.
- Number of generation retries.
- Number of manual fixes.
- Files that failed validation.
- Gate failures caused by assets.
- Conflicts between parallel agents.
- Reproducibility: can the script rebuild the same asset?

Record the result in `docs/guides/assets.md` and a short lessons file. The
lesson file should say which tools are missing, for example sprite slicing,
palette checking, or audio preview.

### Milestone 5 results

The pilot pack is in `assets/examples/` and passes `make check-assets`.

- One shared 16-color palette, UI icons, a 9-slice badge, a 1280x720 arena
  background, six SFX, nine music loops, a bullet heaven atlas, a trials tire,
  and a bunnymark sprite.
- The launcher, bullet heaven, auto chess, trials, bunnymark, and settings panel
  load the pack. Shape and silence fallbacks keep headless runs and pack-free
  copies working.
- `tools/assets/generate_assets.py` rebuilt every procedural file in the pilot.
  `tools/assets/validate_assets.py` checked the manifest and file facts. M3
  replaced both with `bin/assetc`.
- `make assets` is byte-identical on a second run, including the OGG.
- Every image is procedural; no image generation model is used.
- Nine music loops cover the launcher and every example id. The shell switches
  the track on a scene change.
- The Trials tire is a 32x32 atlas tile. The bike frame and rider are drawn in
  code.
- The agent cannot listen to audio, so validation covers duration, rate,
  channels, and peak only. A human still has to hear the pack.
- Metrics and gaps are in `docs/examples/asset_lessons.md`.

### Parallel agents

- Build the shell first. Only one agent touches it.
- After the shell, one agent per example file set.
- One agent owns assets and the manifest.
- One reviewer runs the gate and screenshots.
- Never let two agents edit the same shared file.

## Testing and gate

- `make check`
- `make test`
- `make fmt`
- `make SDL3=1 check`
- `make test-game GAME=examples`
- `make screenshot GAME=examples` for visual review
- `make check-assets` for asset validation
- A visible or headless bunnymark run for performance

Unit tests should cover rules, not rendering. Integration tests should cover
the karl2d fake path only where it matters.

## Performance budgets

| Example | Budget |
|---|---|
| Bullet heaven | 1000 enemies at 60 fps on the dev machine |
| Bunnymark | Print metrics, do not gate on hardware numbers |
| Auto chess | One battle resolves in under 16 ms |
| Trials | 60 fixed steps without NaN or explosion |
| Factory | One fixed tick under 2 ms for a 16x16 grid |
| RTS | 40 units path and update under 4 ms |
| Colony sim | 8 colonists and jobs under 2 ms |
| 4X | One turn under 16 ms on a 20x20 map |
| Platformer | Chunk load under 1 ms, fixed step under 2 ms |
| Physics puzzle | Fixed step under 2 ms |
| Tower defense | 50 enemies path and update under 4 ms |
| Roguelike | One turn under 8 ms on a 40x30 floor |
| Stealth | Two guards and vision under 4 ms |

## Docs

- One page per example: controls, loop, engine features, pressure report.
- One page for the examples launcher.
- One asset page: style, tools, manifest, validation, provenance, lessons.
- One bunnymark page: how to run it and what it measures.
- Update `docs/plans/backlog.md` when an example exposes a real engine gap.
- Update `docs/plans/roadmap.md` only when an example meets a phase entry
  criterion.

## Roadmap connection

Examples provide evidence, not speculation.

- Trials justified 9.4. The rigid layer is now complete: chassis, wheels,
  joints, contacts, lean, braking, two-point box stacking, cloth on a box, and
  a physics demo toggle.
- Bullet heaven can justify batch and pool work.
- RTS can justify 12.1 and 12.2.
- Factory can justify 11.x.
- Colony sim and 4X can justify 15.x and 16.x.
- Platformer can justify a `World_Map` unload callback and async loading (11.1).
- Physics puzzle can justify a soft-rigid joint and rigid body removal.
- Tower defense can justify the group path query, `ui_minimap` (12.1), and
  per-frame draw totals.
- Roguelike can justify save migration and state replay (13.6).
- Stealth can justify audio occlusion and a Web shader test.

Until a slice hits a wall, keep the engine unchanged.

## Milestones

| Milestone | Work | Done when | Status |
|---|---|---|
| 0 | This plan and asset style guide | Plan is agreed | Done |
| 1 | Shared shell and launcher | Launcher runs and settings save | Done |
| 2 | Bullet heaven and bunnymark | 1000 enemies and benchmark metrics | Done |
| 3 | Auto chess | Deterministic battle test passes | Done |
| 4 | Trials | Physics slice settles and resets | Done |
| 5 | Shared asset pack and workflow report | Assets load, validate, and screenshot | Done |
| 6 | Factory | Fixed tick and save pass | Done |
| 7 | RTS | Selection, pathfinding, and minimap pass | Done |
| 8 | Colony sim | One day runs without deadlock | Done |
| 9 | 4X | Ten turns run and save | Done |
| 10 | Review | Keep, promote, or park each example |
| 11 | Wave 4a: shell and launcher updates | Fade, crossfade, toast, and launcher tabs pass the gate | Done |
| 12 | Wave 4a: platformer | Chunk edits persist and the scenario passes | Done |
| 13 | Wave 4a: physics puzzle | Crate reaches the goal and reset works | Done |
| 14 | Wave 4a: tower defense | 50 enemies path through a maze | Done |
| 15 | Wave 4a review | RTS and bunnymark adopt the new APIs | Done |
| 16 | Wave 4b: roguelike | FOV and version 1 migration pass | Done |
| 17 | Wave 4b: stealth | Shader and vision pass | Done |
| 18 | Wave 4b review | Coverage table is complete | Done |

Each sub-item is one commit with its test and its backlog update.

## Feature coverage

This table maps each major engine area to the example that exercises it. Every
area names at least one example, so a reviewer can open one scene and see the
API work.

| Area | Example | What it shows |
|---|---|---|
| Scenes and fixed step | Shell; Factory; Stealth | Scene callbacks, the shell loop, a fixed tick, and a fixed step |
| Input | Shell; Platformer | Action map, rebinding, input layers, touch, and gamepad |
| UI | Launcher; Colony sim; 4X; Tower defense; Roguelike | Tabs, panels, listboxes, modals, and `ui_minimap` |
| Assets and atlases | Launcher; Bullet heaven; Platformer; Bunnymark; Trials | Texture load, atlas pack, animation entries, and fallbacks |
| Audio | Shell; Bullet heaven; Stealth | Buses, music switching, sound effects, and spatial pan |
| Tile maps and renderers | Platformer; Tower defense; Roguelike; Stealth | Chunked `World_Map`, dual-grid, plain, and animated renderers |
| Rigid physics | Trials; Physics puzzle | Contacts, joints, springs, and rigid bodies |
| Soft physics | Physics puzzle | Rope, shape matching, sleep, and soft-rigid coupling |
| Collision and raycast | Roguelike; Stealth | `ray_world_map` for field of view and guard vision |
| Spatial hash and object pools | Bullet heaven; Tower defense | Pooled enemies and nearby-target queries |
| Pathfinding and flow fields | Roguelike; RTS; Tower defense | A* per agent and one shared group flow field |
| Animation and easing | Platformer | Sprite animation state machine. Easing has no example yet. |
| Particles | Bullet heaven; Platformer | `Particle_Pool` hits and deaths, dust and landing puffs |
| Shaders and post-process | Stealth | Render texture, custom fragment shader, and a post-process pass |
| Saves and migration | Factory; Colony sim; 4X; Roguelike | Versioned saves and version 1 to 2 migrations |
| Web | Examples app | Embedded asset pack and desktop parity. The web build fails on a pre-existing `core:os` import, so this row is not confirmed. |
| Debug overlay | Shell (every scene) | Stats, events, input, and inspector tabs |

Easing is the only area with no example. Nothing calls `animation_ease` or a
tween helper yet. Add a small eased motion to a later slice before claiming
coverage. The Web row stays unconfirmed until the pre-existing web build failure
is fixed and the Stealth WebGL shader runs in a browser.

## Risks

| Risk | Mitigation |
|---|---|
| Seven games become seven unfinished games | Vertical slices only. Stop at one loop. |
| Shared shell grows too large | Keep it under 800 lines. Examples own their rules. |
| Assets slow down code work | Build the shell and slices first. Add assets per slice. |
| Procedural art looks crude | Keep sprites small and consistent. Improve the palette, not the tool count. |
| Audio work expands | Only short SFX and one loop per example. |
| Examples force engine work too early | Log the wall. Do not start a roadmap phase on a guess. |
| Parallel agents conflict | One owner per file set. Shell first. |
| Benchmarks are misread | Print hardware and settings. Do not gate on exact numbers. |
| Feature coverage becomes a checklist that forces weak examples | Each example keeps one loop and one test. Coverage is a result, not the goal. |
| Existing examples drift from new APIs | Update only the examples that duplicate the new API, in the same wave. |
| Five new examples dilute the asset pack | Share the palette, UI, SFX, and music style. Keep tiles per example. |
| Chunk persistence adds engine work before the example is playable | Add `on_chunk_unload` in the platformer milestone. Keep the test in the same commit. |

## Open decisions

- Should the examples app be named `examples` or `sandbox`? Recommendation:
  `examples`.
- Should bunnymark stay in the examples app or become its own app? Recommendation:
  keep it as a scene with a dedicated target.
- Should assets be shared across examples or per example? Recommendation:
  share palette, UI, SFX, and music; keep game art per example.
- Should we add Pillow and numpy to the toolchain? Recommendation: add only if
  ImageMagick and Python stdlib become too slow or awkward.
- Should existing examples adopt new APIs in the same wave? Recommendation: yes,
  but only where they duplicate the new API. The RTS minimap and flow field and
  the bunnymark draw totals are the first candidates.
- Should the platformer store chunk edits in the game or in the engine?
  Recommendation: keep the edit store in the game. Add `on_chunk_unload` so the
  game can save edits and despawn entities before a chunk is recycled.
