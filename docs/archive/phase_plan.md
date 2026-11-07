# Phase Plan

> Roadmap for the Odin engine after the coding-guide cleanup.
> Phases 0, 1, 2, and 3 are done. Phase 4 tracks 4.1 to 4.7 are done.
> ECS (4.8) is not scheduled.
> Repair work after Phase 4 is archived in
> `docs/archive/roadmap_phase_5_8.md` (phases 5 to 8).
> Active work is in `docs/plans/roadmap.md`.
> Phase 8 is complete. The archived readiness table lists the sub-items that
> stayed open when the repair pass ended.

## Ground rules

- `make check`, `make test`, and `make fmt` are the local gate. CI is not planned.
- The engine owns its physics. XPBD soft-body physics is the only physics plan. No box2d.
- No prescribed agent workflow. `AGENTS.md` stays for writing style.
- Every change follows `docs/guides/coding.md`.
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
`Physics_Body_Pool`. See `docs/guides/physics.md`.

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

## Phase 4: Engine surface (P3) (done)

**Window:** done 2026-10-31. All tracks except ECS are done. ECS waits for a
game need.

Phase 4 is a set of tracks. Each track states an entry criterion. Tracks 4.1 to
4.7 are committed. ECS starts only when its criterion is met.

### 4.1 Doc comments on core exports (done)

**Commit:** `a75303c`.

**Entry criterion:** none. Start now.

**Problem:** The engine has no doc comments. `odin doc` shows bare signatures.
Every game and every LLM must read source to learn intent.

**Tasks:**

1. Core loop and scene: add `//` doc comments to every exported name in
   `engine.odin`, `window.odin`, `screen.odin`, `scene.odin`,
   `scene_manager.odin`, `game_state.odin`, `logger.odin`, and
   `object_pool.odin`.
2. Input: add comments to `input.odin`, `keyboard.odin`, `mouse.odin`,
   `gamepad.odin`, `event.odin`, and `cursor.odin`.
3. Render core: add comments to `camera.odin`, `texture.odin`,
   `texture_atlas.odin`, `render_texture.odin`, `shader.odin`, and `text.odin`.
4. UI: add comments to `ui_types.odin`, `ui_core.odin`, `ui_engine.odin`,
   `ui_layout.odin`, `ui_containers.odin`, and `ui_widgets.odin`.
5. Add `docs/guides/architecture.md` with the frame order, module graph, arena
   rules, input layers, and fixed step.

**Files:** the files listed above, plus `docs/guides/architecture.md`.

**Done when:** every exported name in those files has a `//` doc comment, and
`odin doc engine` shows the comments. `make check`, `make test`, and `make fmt`
pass.

**Done:** every exported top-level name in the listed files has a `//` doc
comment, and non-obvious struct fields are documented. `docs/guides/architecture.md`
covers the frame order, module graph, arena rules, input layers, and fixed step.

### 4.2 Math, rect, color, and easing (done)

**Commit:** `948c904`.

**Entry criterion:** none. Start now.

**Problem:** The engine exposes only `vec_rotate` and a partial `Rect` wrapper.
Games reach into karl2d or write their own helpers.

**Tasks:**

1. `engine/vec.odin`: add `vec_length`, `vec_length_squared`, `vec_distance`,
   `vec_dot`, `vec_normalize`, `vec_lerp`, `vec_reflect`, `vec_angle`,
   `vec_from_angle`, `Vec2i`, and `Vec2u`.
2. `engine/rect.odin`: add `rect_from_min_max`, `rect_from_center_size`,
   `rect_union`, `rect_contains_rect`, `rect_expanded_to_contain_point`, and
   `rect_split`.
3. `engine/color.odin`: add `color_lerp`, `color_darken`, `color_lighten`,
   `color_from_hex`, `color_to_hex`, `color_from_hsla`, `color_to_hsla`,
   `COLOR_CYAN`, `COLOR_PINK`, and `COLOR_TRANSPARENT`.
4. `engine/animation.odin`: add `animation_inverse_lerp`, `animation_remap`,
   `animation_smoothstep`, `ease_in_cubic`, `ease_out_cubic`,
   `ease_in_out_cubic`, and `ease_out_back`.

**Files:** `engine/vec.odin`, `engine/rect.odin`, `engine/color.odin`,
`engine/animation.odin`, and one new test file beside each source file.

**Done when:** each helper has a test for a normal case and an edge case. The
edge cases include a zero vector, a negative rect, and alpha.

**Done:** the vector, rect, and color helpers and their tests live beside their
source files. The easing procs live in `engine/ease.odin` so the `ease_` names
keep the file-prefix rule. Tests cover zero vectors, reversed and negative
rects, alpha, hex parsing, and HSL round trips.

### 4.3 Shape drawing (done)

**Commit:** `284946e`.

**Entry criterion:** 4.2 is done.

**Problem:** `shapes.odin` has rectangles, circles, triangles, and lines. Games
need rounded panels, ellipses, arcs, and polygons.

**Tasks:**

1. Add `shapes_draw_rounded_rect`, `shapes_draw_rounded_rect_outline`,
   `shapes_draw_ellipse`, `shapes_draw_ellipse_outline`, `shapes_draw_arc`,
   `shapes_draw_polygon`, `shapes_draw_polygon_outline`, and
   `shapes_draw_polyline`.
2. Split geometry from drawing. A helper returns points from a caller
   allocator. The draw proc consumes the points.
3. Add tests for point counts, start and end points, and a zero-radius case.

**Files:** `engine/shapes.odin`, new `engine/shapes_test.odin`.

**Done when:** the tests pass and the demo uses one new shape.

**Done:** the geometry helpers return points from a caller allocator, and the
draw procs consume them. Tests cover point counts, arc endpoints, and a zero
radius. The Physics demo draws its floor tiles with rounded corners.

### 4.4 Audio coverage (done)

**Commit:** `e2a1cce`.

**Entry criterion:** none. Start now. karl2d beta-4 already has the API.

**Problem:** The engine wraps a subset of karl2d's audio API. Sound and stream
settings cannot be read, sounds cannot be paused or seeked, and there are no
buses. `audio_sound_load_from_file` also leaks the clip behind the sound.

**Tasks:**

1. Add an `Audio_Bus` struct with `handle`, `volume`, and `pan`. Add
   `audio_bus_create`, `audio_bus_destroy`, `audio_bus_set_volume`,
   `audio_bus_get_volume`, `audio_bus_set_pan`, `audio_bus_get_pan`,
   `audio_bus_set_effect`, `Audio_Effect_Proc`, and `AUDIO_BUS_MASTER`.
2. Change `Audio_Sound` from a karl2d alias to a struct with `handle`, `clip`,
   `owns_clip`, `volume`, `pan`, `pitch`, `loop`, and `bus`. Setters take
   `^Audio_Sound`. Add getters for the tracked fields. Destroy the clip in
   `audio_sound_destroy` when `owns_clip` is true.
3. Change `Audio_Stream` from a karl2d alias to a struct with `handle`,
   `volume`, `pan`, `pitch`, `loop`, and `bus`. Setters take `^Audio_Stream`.
   Add getters for the tracked fields.
4. Add the missing karl2d wrappers: `audio_clip_play`,
   `audio_clip_get_duration`, `audio_clip_count_instances`,
   `audio_sound_pause`, `audio_sound_is_paused`, `audio_sound_set_time`,
   `audio_sound_get_time`, `audio_sound_get_duration`,
   `audio_sound_set_bus`, `audio_sound_count_from_clip`,
   `audio_stream_is_paused`, `audio_stream_set_bus`,
   `audio_stream_set_time`, `audio_stream_get_time`, and
   `audio_stream_get_duration`.
5. Add `Audio_Fade` with `audio_fade_to`, `audio_fade_out`, and
   `audio_fade_update`. The caller owns the state.
6. Add a Music bus and an SFX bus to the demo, with volume sliders.

**Files:** `engine/audio_clip.odin`, `engine/audio_sound.odin`,
`engine/audio_stream.odin`, new `engine/audio_bus.odin`, new
`engine/audio_fade.odin`, `engine/asset_cache.odin`, `engine/asset_test.odin`,
new `engine/audio_test.odin`, `game/game_test/test_ui.odin`,
`docs/guides/assets.md`.

**Done when:** a settings page reads the current volume of a bus and a sound.
A sound fades out. A loaded sound destroys its clip. The demo changes bus
volume.

**Done:** `Audio_Bus` tracks volume and pan. `Audio_Sound` and `Audio_Stream`
are structs with tracked settings and getters. The loaders set `owns_clip`, and
`audio_sound_destroy` frees the clip. `Audio_Fade` and the missing karl2d
wrappers exist. The Settings window has Music and SFX bus sliders. Headless
tests cover fades and the tracked getters; a real device is still needed for
playback.

**Breaking change:** `Audio_Sound` and `Audio_Stream` stop being karl2d
aliases. Update every call site. The engine is pre-1.0, so this is allowed.

**Bus copy:** the `bus` field in a sound or stream is a routing target. Read
bus volume from the bus the game owns, not from the copy inside the sound.

### 4.5 Shader helpers (done)

**Commit:** `b9e1a78`.

**Entry criterion:** none. Start now. 4.6 uses this track.

**Problem:** The engine can load a shader, but it cannot bind a texture or set
a typed constant. Post-processing needs both.

**Tasks:**

1. Add `shader_set_texture`, `shader_get_constant_location`, and
   `shader_get_texture_bindpoint`.
2. Add typed setters: `shader_set_float`, `shader_set_vec2`, `shader_set_vec3`,
   `shader_set_vec4`, `shader_set_int`, and `shader_set_color`.
3. Document that karl2d does not expose shader compile logs. A failed load
   still reports `Invalid_Data`.

**Files:** `engine/shader.odin`, new `engine/shader_test.odin`.

**Done when:** a shader can bind an input texture and set a uniform with a
typed helper.

**Done:** constants and texture inputs have lookup and bind helpers. Typed
setters cover float, vec2, vec3, vec4, int, and color. Unit tests cover the
lookups and color conversion. Integration tests use the fake karl2d state for
the setters that need the renderer global.

### 4.6 Post-processing (done)

**Commit:** `a7a2477`.

**Entry criterion:** none. Start now.

**Problem:** karl2d supports render textures and shaders on GL, D3D11, and
WebGL. The engine has no pass chain.

**Tasks:**

1. Add `Post_Process` with two render textures, a pass list,
   `post_process_init`, `post_process_destroy`, `post_process_resize`,
   `post_process_begin`, `post_process_end`, and `post_process_draw`.
2. Add `Post_Process_Pass` with a shader, an enabled flag, and a uniform
   callback.
3. Add built-in vignette and color grade passes. Ship GLSL, WebGL GLSL, and
   HLSL sources. Select the source with `k2.RENDER_BACKEND_NAME`.
4. Draw the scene into the first texture, run each pass through the ping-pong
   pair, and draw the final texture to the screen. Draw the UI after the final
   pass.
5. Add a Post FX toggle to the debug overlay.
6. Test the pass list, resize, and the disabled path. The integration fake
   cannot create render textures, so `post_process_init` must return `false`
   and drawing must stay unchanged.

**Files:** new `engine/post_process.odin`, new `engine/post_process_test.odin`,
new shader sources under `engine/shaders/`, `game/game_test/game.odin`,
`game/game_test/debug_overlay.odin`.

**Done when:** the demo toggles a vignette, a window resize keeps it correct,
and the off path renders unchanged. This needs a manual GPU check.

**Done:** `Post_Process` owns two render textures and a pass list. The built-in
vignette and color grade shaders ship for GLSL, WebGL, and HLSL. The debug
overlay has a Post FX toggle, and the demo resizes the targets when the window
changes. Tests cover the pass list, the off path, and a failed init on the
integration fake. The demo ran on the GL backend with no shader errors.

**Limit:** karl2d logs shader compile errors but does not return them. The
engine reports `Invalid_Data` and cannot show the log text.

### 4.7 SDL3 input backend (done)

**Commit:** `00caeb4`.

**Entry criterion:** none. Start now. This track is desktop-only. The web build
stays on karl2d.

**Problem:** karl2d has no clipboard and no gamepad hotplug. SDL3 fills both.
Godot 4.5 uses SDL3 for gamepad input only and keeps its own keyboard, mouse,
windowing, and sound code. This plan uses the same split.

**Tasks:**

1. Add `input_gamepad_connected` and `input_gamepad_count` to the engine. Add
   a `Gamepad_Backend` hook so the SDL3 backend can replace the karl2d gamepad
   calls without changing game code.
2. Add a separate `engine_sdl3/` package. It imports `vendor:sdl3` and
   initializes with `SDL_INIT_EVENTS | SDL_INIT_GAMEPAD`. It supplies
   clipboard, gamepad buttons, axes, hotplug, and vibration.
3. Add a `Game_Platform` hook to the common game with init, update, and
   shutdown callbacks.
4. Add a `game/game_test_desktop/` wrapper package. It imports the common game
   and `engine_sdl3`, then installs the backend through the hook. The common
   game stays SDL3-free.
5. Add `SDL3=1` to the Makefile. `make check` and `make test` stay SDL3-free.
   `make SDL3=1 check` and `make SDL3=1 test` build the desktop wrapper.
6. Keep keyboard, mouse, and text on karl2d. Do not change the common `Event`
   type. A full SDL3 event path is a later change, only if karl2d blocks text
   input or IME.

**Files:** `engine/gamepad.odin`, `engine/input.odin`,
`engine/gamepad_test.odin`, new `engine_sdl3/` package, new
`game/game_test_desktop/` package, `Makefile`, `docs/vendor/karl2d_changes.md`.

**Done when:** `make SDL3=1 check` and `make SDL3=1 test` pass on a machine
with SDL3. A text field pastes from the OS clipboard. A hotplugged gamepad
appears. `make check` and `make test` still pass without SDL3.

**Done:** `Gamepad_Backend` and `Game_Platform` connect the optional
`engine_sdl3` package without importing it from the common game.
`input_gamepad_connected` and `input_gamepad_count` exist, and the SDL3
backend supplies buttons, axes, hotplug, vibration, and clipboard callbacks.
`make SDL3=1 check`, `make SDL3=1 test`, and `make SDL3=1 build` pass with SDL3
3.4.18 from pkg-config. The default build and tests stay SDL3-free. Clipboard
and hotplug need a real device check.

**Dependency:** SDL3 must be installed for the SDL3 build. The default build
does not need it.

### 4.8 ECS, prefab, and scene graph

**Entry criterion:** `Object_Pool` cannot express a real game's queries, or a
game needs parent-child transforms or data-driven prefabs.

**Status:** not scheduled. Start with prefab data and serialization on top of
`Object_Pool`. A full ECS is a later spike.

### 4.9 Verification (done)

- Run `make check`.
- Run `make test`.
- Run `make fmt` and confirm no diff.
- Run the demo: one new shape, a faded sound, a bus volume change, a
  post-process toggle, and a window resize.
- On a machine with SDL3, run `make SDL3=1 check` and `make SDL3=1 test`.
- Check the post-process effect on a real GPU.

**Done:** `make check`, `make test`, and `make fmt` pass on 2026-10-31.
`make SDL3=1 check`, `make SDL3=1 test`, and `make SDL3=1 build` pass with SDL3
3.4.18. The default and desktop demos ran for several seconds without errors.
The automatic checks cover shapes, audio fades and bus settings, shader
helpers, post-process pass handling, and the gamepad backend. Clipboard
pasting, gamepad hotplug, and the post-process image still need a human check
on real hardware.

**Known issue (2026-11-01):** `make check` failed on Linux on two trailing commas
in `vendor/karl2d/platform_linux_window_wayland.odin`. Track 5.1 in
`docs/plans/roadmap.md` patched it, and the gate is green again.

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

### Phase 4

| Order | Work | Depends on | Status |
|---|---|---|---|
| 1 | Doc comments, core files | none | done |
| 2 | Math, rect, color, and easing | none | done |
| 3 | Shape drawing | Math and rect | done |
| 4 | Audio coverage | none | done |
| 5 | Shader helpers | none | done |
| 6 | Post-processing | Shader helpers | done |
| 7 | SDL3 input backend | Gamepad backend hook | done |
| 8 | ECS, prefab, and scene graph | `Object_Pool` is not enough | on demand |
| 9 | Phase 4 verification | all started tracks | done |

## Out of scope

- CI.
- box2d or another third-party physics engine.
- OpenCode workflow files.
- ECS until `Object_Pool` is not enough.
- Rigid-body physics.
- Declarative animation condition graphs until a game needs them.
- Platform backends beyond the SDL3 input backend. The native clipboard comes
  from SDL3.
- Full SDL3 event translation until karl2d blocks text input or IME.
- Async asset loading and asset hot-reload until a game needs them.

## Decision log

- 2026-10-30: Removed CI. The local gate is `make check` and `make test`.
- 2026-10-30: Removed box2d. XPBD soft-body physics is the only physics plan.
- 2026-10-30: Deleted the OpenCode workflow doc. Teams choose their own
  workflow.
- 2026-10-31: Phase 1 done. UI overflow drops commands, and arena map
  alignment is covered by tests. Odin #4195 fixed the alignment panic.
- 2026-10-31: Phase 2 done. See `docs/guides/assets.md` for the load error and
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
  sub-item each. See `docs/guides/physics.md`.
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
- 2026-10-31: Phase 4 planned. Docs first, then math and shapes, then audio,
  shaders, post-processing, and SDL3. ECS stays on demand.
- 2026-10-31: Audio wraps `Audio_Sound`, `Audio_Stream`, and `Audio_Bus` as
  structs that own their settings, so a settings page can read current values.
  A loaded sound owns its clip and destroys it. This is a breaking change to the
  sound and stream types.
- 2026-10-31: Post-processing uses karl2d render textures and shaders. Built-in
  effects ship GLSL, WebGL GLSL, and HLSL sources. karl2d logs shader compile
  errors but does not return them.
- 2026-10-31: SDL3 is desktop-only and separate from the common game. It covers
  gamepad and clipboard. Keyboard, mouse, and text stay on karl2d. The web build
  stays on karl2d. This follows Godot 4.5's gamepad-only SDL3 split.
- 2026-10-31: `make check` and `make test` stay SDL3-free. The SDL3 build uses
  `make SDL3=1 check` and `make SDL3=1 test`.
- 2026-10-31: Phase 4 done. Tracks 4.1 to 4.7 landed as separate commits. ECS
  stays on demand.
- 2026-10-31: Core exports carry doc comments, and
  `docs/guides/architecture.md` records the frame order and module graph.
- 2026-10-31: Easing procs live in `engine/ease.odin`. This keeps the
  file-prefix rule and the planned `ease_` names.
- 2026-10-31: `Audio_Sound` owns the clip loaded by an audio loader.
  `audio_sound_create_from_audio_clip` takes a clip the caller owns. The bus
  field is a routing copy, so read volume from the bus the game owns.
- 2026-10-31: Shader setters are thin wrappers over karl2d. Tests that touch
  the renderer global run in `tests/integration` with the fake state.
- 2026-10-31: Post-processing uses two render textures and a pass list. The
  engine binds the source to the shader's `tex` input and calls the pass
  uniform callback. Built-in effects ship GLSL, WebGL, and HLSL sources.
- 2026-10-31: SDL3 is desktop-only. `Gamepad_Backend` and `Game_Platform` keep
  the common game free of the SDL3 import. The Makefile gets SDL3 link flags
  from `pkg-config`.
- 2026-10-31: UI text input ignores typed runes while Ctrl or Super is held, so
  Ctrl+C and Ctrl+V are shortcuts, not text. macOS uses Command for the text
  shortcuts, and other platforms use Control. SDL3 initializes video because
  its clipboard needs it. The UI keeps an in-process clipboard fallback, so
  copy and paste work when the platform clipboard is missing or rejects a
  write.
- 2026-10-31: On Linux, `engine_sdl3` prefers SDL's X11 video driver when
  `DISPLAY` is set. SDL's Wayland clipboard needs a focused SDL window, which
  this integration does not have. An explicit `SDL_VIDEODRIVER` wins, and a
  failed X11 init falls back to the default driver.
- 2026-11-01: Added the phase 5 to 8 plan, now archived at
  `docs/archive/roadmap_phase_5_8.md`. Phase 5 fixes the
  defects from the code review. Phase 6 keeps the tracking docs true. Phase 7
  raises test coverage. Phase 8 is the backlog, scheduled by game need.
- 2026-11-01: Phase 5 done. All eight repair tracks landed with one commit each.
  The gate is green on Linux, including the SDL3 check. The Start menu and the
  merged tools panel were checked on a tiled Wayland window.
- 2026-11-01: UI panels use `ui_anchor_rect` and `.RESPONSIVE`. The demo tools
  and world panels are single tabbed windows, so they fit a tiled Omarchy
  window. A responsive window is not dragged or resized by the user.
- 2026-11-01: Phase 6 done. The tracking docs match the code. The remaining open
  boxes are the Phase 7 test work and the Phase 8 backlog.
- 2026-11-01: Replaced `docs/guides/coding.md`. It had Gladiator VM sections,
  `.gla` rules, and `runtime/` examples from another project. The new guide covers
  this repo and records the real allocation, error, and pixel-unit rules.
- 2026-11-01: Phase 7 done. Every UI widget and container has a behavior test,
  `dual_grid` has a direct mask test, and the UI tests share one frame helper.
  `engine/ui_api_test.odin` pins the public UI API, so a signature change fails
  `make test`.
- 2026-11-02: Phase 8 reworked. Added XPBD body lifetime and contact stability
  (8.10) and an engine state / game state split (8.11). Replaced the LLM skill
  file with a generated API index and test-backed recipes (8.8). A skill file
  duplicates the API and the copy drifts from the code.
- 2026-11-02: 8.11 renamed `Game_State` to `Engine_State` with no alias. Engine
  services stay in `Engine_State`; per-scene game data stays in `Scene_Data`;
  shared game data lives in one game-owned struct. The game sets
  `Engine_State.user_data` once, and the engine never reads it.
- 2026-11-02: 8.10 body lifetime uses a slot table with a generation. A handle
  is a slot index plus a generation, so a stale handle fails a lookup. Bodies
  stay dense, and removal shifts the particle, constraint, and edge ranges down
  and remaps every stored index. Remove only between steps. The demo despawns a
  bullet when it leaves the camera view.
- 2026-11-02: 8.7 ergonomics is done for the roadmap contract. `engine_shutdown`
  returns before karl2d when `engine_init` did not run. `Window` owns a copied
  title, and `window_destroy` frees it. Error-returning procs require their
  result, and runtime asserts name their invariant. `Draw_Options` structs and
  value-returning constructors stay open because the done condition leaves them
  out.
- 2026-11-02: 8.5 UI features added a spinner, a font size stack, context menu
  items, inspector outline and color role, widget and text shadows, dropdown
  scrolling, and text-sized tabs. Each item has a behavior test and a demo use.
  A minimap stays a game widget until a second game needs it, and theme hot
  reload keeps file IO in the game.
- 2026-11-02: 8.8 agent docs generates `docs/reference/api_index.md` from the engine AST.
  The index is grouped by task, and `make check` fails when it is stale. Recipes
  point at compiled tests or the demo, and the minimal game template plus
  `make new` is the first runnable example. No `.opencode/skills` file exists;
  the repo is the source.
- 2026-11-02: 8.3 persistence writes a versioned JSON envelope from
  `engine/save.odin`. The engine encodes and decodes, and the game owns the path
  and data. The demo keeps bindings in `input_bindings.txt` and all other
  settings in `settings.json` at the repo root.
- 2026-11-02: 8.6 rendering adds camera shake, a full-screen fade, `draw_flush`,
  a `Sprite` type, and typed `shader_set_constant`. Shake is a decaying sine and
  cosine offset in the camera transform. Fade draws in screen pixels after
  `camera_end`. The runtime atlas packer stays open: it needs a packing
  algorithm and atlas metadata changes, and no game needs it yet. Uniform
  introspection stays blocked by karl2d.
- 2026-11-02: 8.9 audio and platform adds spatial pan and distance,
  a built-in gain effect on the bus effect hook, a game-owned timed vibration,
  karl2d touch wrappers, and four custom input layer slots. Spatial audio is
  pan plus attenuation because karl2d has no 3D listener. Microphone capture
  stays blocked: karl2d has no recording API.
- 2026-11-02: Vendor patch 0003 fixes a karl2d shutdown leak. The public
  `destroy_font` refused the default font, and `delete(s.fonts)` freed only the
  array, so the default font data and kerning map leaked on every run. Shutdown
  now destroys every font through a private helper. `make check-leaks` runs the
  debug demo and fails on the tracking allocator leak report.
- 2026-11-02: 8.2 input adds a four-key chord binding, keeps action maps
  game-owned with an `input_map_swap` helper, and turns Ctrl+C into an atomic
  flag that the game loop handles. The signal handler only sets the flag, so the
  normal shutdown runs the leak report once.
