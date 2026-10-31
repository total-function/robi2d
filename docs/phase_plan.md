# Phase Plan

> Roadmap for the Odin engine after the coding-guide cleanup.
> Phases 0, 1, 2, and 3 are done.

## Ground rules

- `make check`, `make test`, and `make fmt` are the local gate. CI is not planned.
- The engine owns its physics. XPBD soft-body physics is the only physics plan. No box2d.
- No prescribed agent workflow. `AGENTS.md` stays for writing style.
- Every change follows `docs/odin-coding-guide.md`.
- A phase is done when `make check`, `make test`, and `make fmt` pass.
- Commit one phase sub-item per commit.

## Phase 0: Roadmap cleanup (done)

- Deleted `docs/llm_workflow_improvements.md`.
- Removed CI items.
- Removed box2d. XPBD is the physics plan.
- Fixed stale API names in docs.
- Commit `62d63af`.

## Phase 1: Release correctness (P0) (done)

**Window:** done 2026-10-31.

**Commits:** `b830b8a` for 1.1 and `f6cc799` for 1.2.

### 1.1 UI command overflow

**Problem:** `_ui_push_command` asserts when the command buffer is full.
Release builds strip asserts, so the write corrupts memory.

**Tasks:**

1. Change `_ui_push_command` to return `nil` when the buffer is full.
2. Skip the draw command and increment a drop counter on `UI_Context`.
3. Expose the drop count in the Stats windows until the debug overlay exists.
4. Add a test that fills the buffer and checks that no write passes the end.

**Files:** `engine/ui_core.odin`, `engine/ui_types.odin`,
`engine/ui_containers.odin`, `engine/ui_widgets.odin`, new
`engine/ui_core_test.odin`, `game/game_test/test_ui.odin`,
`game/game_test/world_ui.odin`.

**Done when:** a build with a full buffer keeps the valid part of the frame
intact, no write passes the buffer end, and the drop count is reported.

### 1.2 Arena-backed map lifetime

**Problem:** A map allocated from a reset-able arena is freed by `arena_reset`.
The old cache-line alignment panic is fixed by Odin issue #4195.

**Tasks:**

1. Add a regression test for a 64-byte allocation and a map after `arena_reset`.
2. Document the allocator rule: map lifetime must match the arena reset
   boundary.
3. Keep the heap for process-lifetime maps such as `Scene_Manager.scene_map`.
4. Keep a later `Flat_Index_Table` option for build-once, read-many lookups.

**Files:** `engine/arena_test.odin`, `engine/scene_manager.odin`, docs.

**Done when:** the pinned toolchain passes the alignment and map-after-reset
tests, and the lifetime rule is documented.

### 1.3 Verification

- Run `make check`.
- Run `make test`.
- Run `make fmt` and confirm no diff.

## Phase 2: Game API readiness (P1) (done)

**Window:** done 2026-10-31.

**Commits:** `d24c31d` (2.1), `555b59c` (2.2), `ec83150` (2.4),
`db80443` (2.3), `e534550` (2.5).

### 2.1 Resource load errors

**Problem:** Audio, shader, texture, and render-texture loaders return zero or
nil on failure with no diagnostic. Callers cannot tell file-not-found from
invalid-format or out-of-memory.

**Tasks:**

1. Add an error result to each loader. Use `(value, error)` or a small status
   type.
2. Keep the zero value on failure.
3. Update call sites in the engine and `game/game_test`.
4. Add tests for a missing file and an invalid file.

**Files:** `engine/audio_clip.odin`, `engine/audio_sound.odin`,
`engine/shader.odin`, `engine/texture.odin`, `engine/render_texture.odin`.

**Done when:** callers can log or display the reason a load failed.

**Done:** every loader returns `(value, err: Asset_Error)`. Whole-file loaders
read the file first, so a missing file, an unreadable file, and out-of-memory at
read time are exact. A decode failure reports `Invalid_Data`, because karl2d
does not expose its cause. Tests live in `engine/asset_test.odin`.

### 2.2 Asset cache

**Problem:** Every `load_from_file` creates a new resource. Loading the same
texture twice creates two GPU allocations. There is no lifetime tracking.

**Tasks:**

1. Add a cache keyed by path and resource kind.
2. Count references. Free the resource when the count reaches zero.
3. Keep the cache optional so small games can skip it.
4. Add tests for deduplication and release.

**Files:** new `engine/asset_cache.odin`, plus the resource loaders.

**Done when:** a repeated load returns the same handle and frees once.

**Done:** `engine/asset_cache.odin` keeps one entry per path and kind with a
reference count. Release takes the path and kind. Shaders use
`asset_cache_release_shader`, because two files form the key. Tests inject a
loader and a destroy callback, so they need no GPU.

### 2.3 Clipboard and text input

**Problem:** Text fields have copy and paste paths, but `ui_init` never passes
the clipboard callbacks. There is also no text input event.

**Tasks:**

1. Add a clipboard hook next to `ui_init`. A setter keeps existing call sites
   unchanged.
2. Defer the platform clipboard to the SDL3 backend in Phase 4. karl2d has no
   clipboard, and SDL3 needs its own video subsystem.
3. Add `Event_Text_Input` from karl2d's typed rune event.
4. Add tests for copy, paste, cut, and rejected input.

**Files:** `engine/ui_engine.odin`, `engine/ui_widgets.odin`,
`engine/event.odin`.

**Done when:** a text field can copy and paste through a clipboard the game
supplies. A native backend is not part of this phase.

**Done:** `Event_Text_Input` wraps karl2d's typed rune event, and the UI prefers
typed runes over key codes with a fallback. `ui_set_clipboard` connects copy and
paste. The native clipboard backend moved to Phase 4, because karl2d has no
clipboard and SDL3 needs its own video subsystem.

### 2.4 Small UI widgets

**Problem:** Common panels need small widgets that do not exist yet.

**Tasks:**

1. Add `ui_separator` and optional `ui_separator_text`.
2. Add `ui_begin_disabled` and `ui_end_disabled`.
3. Add `ui_begin_groupbox` and `ui_end_groupbox`.
4. Add `ui_same_line`.
5. Add `ui_dummy`.
6. Add demo usage in `game/game_test/test_ui.odin`.

**Files:** `engine/ui_widgets.odin`, `engine/ui_containers.odin`,
`engine/ui_layout.odin`, `game/game_test/test_ui.odin`.

**Done when:** the settings window uses the new widgets and the UI tests pass.

**Done:** `ui_separator`, `ui_separator_text`, `ui_begin_disabled` and
`ui_end_disabled`, `ui_begin_groupbox` and `ui_end_groupbox`, `ui_same_line`,
and `ui_dummy` exist. The Settings window uses all of them. Tests live in
`engine/ui_widgets_test.odin`.

### 2.5 Debug overlay and UI inspector

**Problem:** Debug data lives in the demo. There is no reusable overlay, and
there is no way to inspect a rendered widget.

**Tasks:**

1. Add an F12 toggle.
2. Show FPS, frame time, camera, mouse world and screen position, and screen
   size.
3. Show the last frame's events and input-layer blocking.
4. Add click-to-inspect for widget id, type, rect, and interaction state.
5. Keep the overlay in `game/game_test` until the API is stable, then promote
   it to the engine.

**Files:** `game/game_test/test_ui.odin`, later
`engine/debug_overlay.odin`.

**Done when:** the overlay can be toggled in the demo and the UI inspector
reports a hovered widget.

**Done:** F12 toggles `game/game_test/debug_overlay.odin`. It shows frame data,
a rolling event log with a two second minimum visible time, the five input
layers, and a hover inspector, one tab at a time. The panel is draggable, and it says UI only. The
engine records the hovered widget in `UI_Context.inspect_*`. The overlay moves to
the engine when a second game needs it.

## Phase 3: Gameplay systems (P2) (done)

**Window:** done 2026-10-31.

**Commits:** `607e4bf` (3.0), `b4a874c` (3.5a), `972bc5a` (3.1a),
`41bf011` (3.1b), `3042cd5` (3.2 player), `88d9e74` (3.2 state machine),
`d2f96fc` (3.3), `4206d09` (3.4 capture), `4e2e8e0` (3.4 persistence),
`1125322` (3.5b raycast), `4784c17` (3.5b pathfinding).

**Decisions:**

- XPBD goes first. It is the largest item and the only one that changes the
  main loop.
- Simulate in world pixels. Document gravity and compliance at pixel scale.
- Sprite animation is a player plus an explicit state machine. Conditions stay
  in game code.
- Split 3.1 and 3.5 into sub-items. Commit one sub-item per commit.
- One `Object_Pool` entry holds one soft-body handle. The solver owns the
  vertices. Do not create one pool entry per vertex.

### 3.0 Fixed timestep (prerequisite)

**Problem:** The loop is variable step. XPBD needs a fixed `dt`.

**Tasks:**

1. Add `scene_fixed_update` to `Scene` with a `fixed_delta_time` parameter.
2. Add `fixed_delta_time`, `max_fixed_steps`, and an accumulator to
   `Scene_Manager`.
3. Expose `Game_State.fixed_delta_time` and `Game_State.fixed_alpha`.
4. Clamp the frame time to 0.25 s and run at most 5 fixed steps per frame.
   Drop the remaining time when the cap is hit.
5. Skip the accumulator when `scene_fixed_update` is nil.
6. Reset the accumulator on a scene switch.
7. Keep edge-triggered input in `scene_update`. Fixed update uses held and
   axis queries.

**Files:** `engine/scene.odin`, `engine/scene_manager.odin`,
`engine/game_state.odin`, `engine/scene_manager_test.odin`.

**Done when:** a scene with a fixed hook gets the right step count for a frame
time, the cap holds, and the old behavior is unchanged when the hook is nil.

**Done:** `Scene.scene_fixed_update` receives the step. `Scene_Manager` owns the
1/60 s clock, the 5-step cap, and the 0.25 s clamp. `Game_State` exposes
`fixed_delta_time` and `fixed_alpha`. Edge-triggered input stays in
`scene_update`. Tests are in `engine/scene_manager_test.odin`.

### 3.1 XPBD soft-body physics

Split into 3.1a and 3.1b.

#### 3.1a Solver core

**Problem:** The engine has no physics. Cloth and rope need a stable solver.

**Tasks:**

1. Add struct-of-arrays particle state: position, previous position, velocity,
   and inverse mass.
2. Add distance and bending constraints with per-constraint compliance.
3. Run 8 substeps with 1 iteration per substep. Reset constraint multipliers
   each substep.
4. Add cloth and rope body builders. Pinned particles use `inv_mass = 0`.
5. Add gravity, damping, and solver config.
6. Add debug rendering for points and constraint lines.

**Files:** new `engine/xpbd.odin`, `engine/xpbd_test.odin`.

**Done when:** a cloth and a rope settle without exploding in a headless test
and in the demo.

**Done:** `engine/xpbd.odin` has struct-of-arrays particles, distance and
bending constraints, cloth and rope builders, and debug drawing. The solver
defaults to 8 substeps and 1 iteration. The Physics demo raises iterations to 3
for stability. Tests are in `engine/xpbd_test.odin`.

#### 3.1b Area constraint, contacts, and demo

**Tasks:**

1. Add an area constraint for closed 2D blobs.
2. Add a blob body builder.
3. Resolve particle contacts against solid `World_Map` tiles through a
   game-supplied `is_solid` proc.
4. Resolve particle contacts between bodies through the spatial hash. Keep
   self-collision off by default.
5. Add a Physics demo scene with cloth, rope, and blob. Wire it into the start
   menu.
6. Draw from the body handle. Add `xpbd_body_vertex_count` and
   `xpbd_body_particle_position`.

**Files:** `engine/xpbd.odin`, `engine/xpbd_test.odin`,
`engine/spatial_hash.odin`, `game/game_test/physics_scene.odin`,
`game/game_test/game.odin`, `game/game_test/start_scene.odin`.

**Done when:** the demo shows a cloth, a rope, and a blob that settle on world
tiles.

**Done:** `xpbd_body_add_blob` adds triangle-area constraints. Tile contacts use
a game `is_solid` callback. Particle, edge, and blob-circle contacts use the
spatial hash and body ranges. The `Physics` demo scene shows cloth, rope, and
three blobs. Each body owns one `Object_Pool` entry through
`Physics_Body_Pool`. See `docs/physics.md`.

**Scale:** simulate in world pixels. The demo defines
`PHYSICS_PIXELS_PER_METER = 32` and derives gravity from it. Compliance values
are tuned at that scale. Document this.

**Vertex sync:** one `Object_Pool` entry holds one soft-body handle. The entry
does not own the vertices. This keeps a 400-particle cloth at one pool entry.
A game that needs one object per vertex can build that mapping on top.

### 3.2 Sprite animation state machine

**Problem:** `texture_atlas_draw_animation` computes a frame from total elapsed
time. It has no playback control, named states, or events.

**Tasks:**

1. Add `Sprite_Animation_Player` with animation, elapsed, frame, speed,
   playing, looping, and finished.
2. Add play, pause, stop, and restart.
3. Add `Sprite_Animation_State_Machine($State_Id)` with named states and an
   explicit allowed transition list.
4. Emit frame changed, finished, and state changed events through a small
   fixed buffer with a drop count.
5. Add a draw helper that uses the player's current frame.
6. Add idle, walk, and attack to the demo character.

**Files:** new `engine/sprite_animation.odin`,
`engine/sprite_animation_test.odin`,
`game/game_test/assets/colored-transparent_packed.json`,
`game/game_test/world_scene.odin`.

**Done when:** the demo character switches between idle, walk, and attack, and
an illegal transition is rejected.

**Done:** `engine/sprite_animation.odin` adds playback control.
`engine/sprite_animation_state_machine.odin` adds named states, an allowed
transition list, and a fixed event buffer with a drop count. The World demo
character uses idle, walk, and attack states. The atlas has
`imp_blue_idle` and `imp_blue_attack` entries.

### 3.3 Particle system

**Problem:** There is no particle pool, emitter, or sprite particle rendering.

**Tasks:**

1. Add a fixed-capacity particle pool with swap-remove on death.
2. Add an emitter with rate, burst, lifetime range, velocity angle and spread,
   acceleration, color over life, and size over life.
3. Use a per-emitter seeded `rand.Generator`.
4. Add a sprite renderer.
5. Add a demo burst effect and a particle count in the Stats window.

**Files:** new `engine/particles.odin`, `engine/particles_test.odin`, demo
scene.

**Done when:** a burst effect runs without per-frame allocation and the count
stays under the pool cap.

**Done:** `engine/particles.odin` has a fixed-capacity pool, swap-remove on
death, a seeded emitter, color and size over life, and a sprite renderer. The
Test scene fires a 24-particle burst and the Stats window shows the count.

### 3.4 Input rebinding and serialization

**Problem:** Bindings cannot be changed at runtime or saved to disk.

**Tasks:**

1. Add `input_bindings_conflict`. Same physical control, compatible modifiers,
   different action. Ignore a duplicate on the same action. Opposite axis
   directions do not conflict.
2. Add `input_capture_binding`. Scan events for key, mouse button, and gamepad
   button. Poll gamepad axes because karl2d has no axis event. Capture
   modifiers. Consume the peripheral.
3. Add encode and decode for every binding kind. Use
   `reflect.enum_name_from_value` and `reflect.enum_from_name`.
4. Add a Controls group to the Settings window with capture, conflict warning,
   reset, save, and load.
5. Save to `input_bindings.txt` from the demo. Keep file IO out of the engine.

**Files:** `engine/input.odin` or new `engine/input_binding.odin`,
`engine/input_test.odin`, `game/game_test/test_ui.odin`,
`game/game_test/game.odin`.

**Done when:** a rebound action survives a restart.

**Done:** `input_bindings_conflict`, `input_action_has_conflict`,
`input_capture_binding`, `input_binding_to_string`, and
`input_binding_from_string` exist. The Settings window has a Controls group with
capture, Save, Load, and Reset. The demo writes `input_bindings.txt` and loads
it at startup. The binding format is `kind:value`, for example
`keyboard:Space+Control` and `gamepad_axis:0:Left_Stick_X:-1`.

**Scope:** the demo rebinds only `Game_Action` (`Fire` and `Quit`).
`World_Action` and camera bindings are not in the Settings panel. The engine
supports all three maps.

### 3.5 Collision, raycast, spatial partition, pathfinding

Split into 3.5a and 3.5b. 3.5a lands before 3.1 because XPBD uses it.

#### 3.5a Collision and spatial hash

**Problem:** Only AABB overlap exists. There is no contact result or broad
phase.

**Tasks:**

1. Add circle, line, and polygon collision.
2. Return a contact with normal, depth, and point.
3. Add a spatial hash with bucket arrays and one allocation for the bucket
   table.
4. Add tests for negative coordinates and tangent cases.

**Files:** new `engine/collision.odin`, `engine/spatial_hash.odin`, tests.

**Done when:** XPBD can query contacts and nearby particles.

**Done:** `engine/collision.odin` adds circle, line, polygon, and contact
queries. `engine/spatial_hash.odin` uses a bucket table and a fixed capacity.
Tests are in `engine/collision_test.odin` and `engine/spatial_hash_test.odin`.

#### 3.5b Raycast and pathfinding

**Tasks:**

1. Add ray vs rect, ray vs circle, ray vs segment, and ray vs `World_Map` grid.
2. Add A* over a bounded tile region with flat score arrays, octile heuristic,
   optional 8-way movement, no corner cutting, and a node cap.
3. Allocate the path from a caller allocator.
4. Add tests for straight paths, detours, no path, start equals goal, and
   negative coordinates.

**Files:** `engine/collision.odin` or new `engine/raycast.odin`,
`engine/pathfinding.odin`, tests.

**Done when:** the demo can raycast against tiles and find a path on the world
map.

**Done:** `engine/raycast.odin` adds ray vs rect, circle, segment, and
`World_Map`. `engine/pathfinding.odin` adds bounded A* with flat score arrays,
an octile heuristic, optional 8-way movement, no corner cutting, and a node
cap. The World demo shows a path preview and a solid-tile ray while right mouse
is held. The callbacks take the map and tile position, so they can inspect every
layer. Tests are in `engine/raycast_test.odin` and
`engine/pathfinding_test.odin`.

### 3.6 Verification

- Run `make check`.
- Run `make test`.
- Run `make fmt` and confirm no diff.
- Run the demo: cloth, rope, blob, idle/walk/attack, burst effect, rebind and
  restart, path query.

**Done:** `make check`, `make test`, and `make fmt` pass on 2026-10-31. The
manual demo check covered the cloth, rope, blobs, idle/walk/attack, burst
effect, input rebinding, and restart persistence.

## Phase 4: Optional systems (P3)

**Window:** later, only when a game needs them.

- SDL3 input backend, if karl2d blocks text input, hotplug, or deadzone work.
- ECS, prefab, and scene graph, if `Object_Pool` is not enough.
- Doc comments on all engine exports. Start with engine, scene, input, camera,
  texture, and UI.
- Math, color, shape, and audio expansions.
- Post-processing, audio buses, and other rendering or audio features.

## Order and dependencies

### Done

| Order | Work | Depends on | Status |
|---|---|---|---|
| 1 | UI command overflow | none | done |
| 2 | Arena-backed map lifetime | none | done |
| 3 | Resource load errors | none | done |
| 4 | Asset cache | Resource load errors | done |
| 5 | Small UI widgets | none | done |
| 6 | Clipboard and text input | Small UI widgets | done, native clipboard in Phase 4 |
| 7 | Debug overlay and UI inspector | Small UI widgets | done |

### Phase 3

| Order | Work | Depends on | Status |
|---|---|---|---|
| 1 | Fixed timestep | none | done |
| 2 | Collision and spatial hash | none | done |
| 3 | XPBD core | Fixed timestep, collision | done |
| 4 | XPBD area, contacts, and demo | XPBD core | done |
| 5 | Sprite animation player | none | done |
| 6 | Sprite state machine and demo | Sprite animation player | done |
| 7 | Particles | none | done |
| 8 | Input conflict and capture | none | done |
| 9 | Input encoding and persistence | Input conflict and capture | done |
| 10 | Raycast and grid ray | Collision | done |
| 11 | A* pathfinding | Collision, raycast | done |
| 12 | Phase 3 docs | all | done |

## Out of scope

- CI.
- box2d or another third-party physics engine.
- OpenCode workflow files.
- ECS until `Object_Pool` is not enough.
- Rigid-body physics.
- Declarative animation condition graphs until a game needs them.
- Platform backends beyond SDL3 input, including a native clipboard.

## Decision log

- 2026-10-30: Removed CI. The local gate is `make check` and `make test`.
- 2026-10-30: Removed box2d. XPBD soft-body physics is the only physics plan.
- 2026-10-30: Deleted the OpenCode workflow doc. Teams choose their own
  workflow.
- 2026-10-31: Phase 1 done. UI overflow drops commands, and arena map
  alignment is covered by tests. Odin #4195 fixed the alignment panic.
- 2026-10-31: Phase 2 done. See `docs/asset_system.md` for the load error and
  cache rules.
- 2026-10-31: Asset errors are an `Asset_Error` struct. Out-of-memory during a
  decode reports `Invalid_Data`, because karl2d does not report the cause.
- 2026-10-31: The clipboard backend waits for the SDL3 backend. karl2d has no
  clipboard, and SDL3 needs its own video subsystem, so a native backend now
  would not be one implementation for all platforms.
- 2026-10-31: Text input prefers karl2d's typed runes and keeps the key-code
  fallback for any backend that sends none.
- 2026-10-31: Phase 3 done. Physics goes first. Simulation uses world pixels.
  Sprite animation uses a player and explicit transitions. Commits are one
  sub-item each. See `docs/physics.md`.
- 2026-10-31: One `Object_Pool` entry holds one soft-body handle. The solver
  owns the vertices. Per-vertex pool entries are a game-level mapping, not an
  engine rule.
- 2026-10-31: Fixed update runs at 1/60 s, at most 5 steps per frame, with a
  0.25 s frame clamp. Edge-triggered input stays in `scene_update`.
- 2026-10-31: XPBD defaults to 8 substeps and 1 iteration. The Physics demo
  uses 3 iterations for stability. Compliance is tuned at pixel scale, so
  particle spacing and compliance stay together.
- 2026-10-31: Physics bodies live in `Physics_Body_Pool`. One pool entry holds
  one solver body handle.
- 2026-10-31: Blobs collide as circles. Cloth and rope use particle-edge and
  edge-edge contacts. Point bodies collide with the blob circle.
- 2026-10-31: The World demo previews A* and a tile ray while right mouse is
  held. Raycast and pathfinding callbacks take the map and tile position so
  they can inspect every layer.
- 2026-10-31: The sprite state machine has an allowed transition list and a
  fixed event buffer. Finished events do not auto-transition. Game code decides
  the next state.
- 2026-10-31: Input bindings encode as `kind:value`. The demo owns
  `input_bindings.txt`; the engine only encodes and decodes.
- 2026-10-31: A* takes explicit bounds and an optional node cap. Diagonal moves
  do not cut corners.
