# Phase Plan

> Roadmap for the Odin engine after the coding-guide cleanup.
> Phase 0 and Phase 1 are done. Phase 2 starts next.

## Ground rules

- `make check`, `make test`, and `make fmt` are the local gate. CI is not planned.
- The engine owns its physics. XPBD soft-body physics is the only physics plan. No box2d.
- No prescribed agent workflow. `AGENTS.md` stays for writing style.
- Every change follows `docs/odin-coding-guide.md`.
- A phase is done when `make check`, `make test`, and `make fmt` pass.
- Commit one phase item per commit.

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

## Phase 2: Game API readiness (P1)

**Window:** weeks 1-2.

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

### 2.3 Clipboard and text input

**Problem:** Text fields have copy and paste paths, but `ui_init` never passes
the clipboard callbacks. There is also no text input event.

**Tasks:**

1. Add clipboard callbacks to `ui_init`.
2. Wire a platform clipboard implementation for the demo.
3. Add `Event_Text_Input` if karl2d exposes it. If not, defer the text event to
   the SDL3 backend in Phase 4.
4. Add tests for copy, paste, cut, and rejected input.

**Files:** `engine/ui_engine.odin`, `engine/ui_widgets.odin`,
`engine/event.odin`.

**Done when:** a text field can copy and paste through a real clipboard.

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

## Phase 3: Gameplay systems (P2)

**Window:** month 2. Pick the order after the next game is chosen.

### 3.1 XPBD soft-body physics

**Problem:** The engine has no physics. Soft bodies such as cloth, jelly, and
rope need a fixed-timestep solver.

**Tasks:**

1. Add a fixed-step accumulator, for example 1/60s.
2. Add a `fixed_update` hook to `Scene`.
3. Add an XPBD solver with distance, bending, and volume constraints.
4. Add cloth, blob, and rope body types.
5. Own solver state on the scene arena.
6. Resolve contacts against world geometry and other soft bodies.
7. Sync soft-body vertices to game objects through `Object_Pool`.
8. Add debug rendering for points and springs.
9. Choose pixels or meters for the simulation and document the scale.

**Files:** new `engine/physics.odin` or `engine/xpbd.odin`,
`engine/scene.odin`, `engine/scene_manager.odin`.

**Done when:** a cloth and a rope run in the demo and settle without
exploding.

### 3.2 Sprite animation state machine

**Problem:** `texture_atlas_draw_animation` can draw a frame, but there is no
state machine, playback control, or animation event.

**Tasks:**

1. Add play, pause, stop, and loop control.
2. Add named states and transitions.
3. Add events on frame and state changes.
4. Add a test for transition order and timing.

**Files:** `engine/animation.odin` or new `engine/sprite_animation.odin`.

**Done when:** a demo character switches between idle, walk, and attack.

### 3.3 Particle system

**Problem:** There is no particle pool, emitter, or sprite particle rendering.

**Tasks:**

1. Add a particle pool with a fixed capacity.
2. Add spawn rate, lifetime, velocity, acceleration, color over life, and size
   over life.
3. Add a sprite renderer.
4. Add a demo effect.

**Files:** new `engine/particles.odin`.

**Done when:** a burst effect runs at a stable frame time.

### 3.4 Input rebinding and serialization

**Problem:** Bindings cannot be changed at runtime or saved to disk.

**Tasks:**

1. Add `input_bindings_conflict`.
2. Add `input_capture_binding` for a "press any key" flow.
3. Add string encode and decode for bindings.
4. Add a rebinding demo in the settings window.

**Files:** `engine/input.odin`, `game/game_test/test_ui.odin`.

**Done when:** a player can rebind an action and the binding survives a
restart.

### 3.5 Collision, raycast, spatial partition, pathfinding

**Problem:** Only AABB overlap exists. There is no raycast, broad phase, or
pathfinding.

**Tasks:**

1. Add circle-rect, point-in-circle, line-rect, and polygon collision.
2. Add ray-vs-rect, ray-vs-circle, and ray-vs-grid queries.
3. Add a spatial hash or quadtree for broad-phase queries.
4. Add A* over the world map.
5. Add tests for edge cases and negative coordinates.

**Files:** new `engine/collision.odin`, `engine/spatial_hash.odin`,
`engine/pathfinding.odin`.

**Done when:** the chosen game can query collisions and find a path on the
world map.

## Phase 4: Optional systems (P3)

**Window:** later, only when a game needs them.

- SDL3 input backend, if karl2d blocks text input, hotplug, or deadzone work.
- ECS, prefab, and scene graph, if `Object_Pool` is not enough.
- Doc comments on all engine exports. Start with engine, scene, input, camera,
  texture, and UI.
- Math, color, shape, and audio expansions.
- Post-processing, audio buses, and other rendering or audio features.

## Order and dependencies

| Order | Work | Depends on |
|---|---|---|
| 1 | UI command overflow | none |
| 2 | Arena-backed map lifetime | none |
| 3 | Resource load errors | none |
| 4 | Asset cache | Resource load errors |
| 5 | Small UI widgets | none |
| 6 | Clipboard and text input | Small UI widgets |
| 7 | Debug overlay and UI inspector | Small UI widgets |
| 8 | XPBD physics | Fixed timestep, scene lifecycle |
| 9 | Sprite animation | none |
| 10 | Particles | none |
| 11 | Input rebinding and serialization | Input action map |
| 12 | Collision, raycast, spatial partition, pathfinding | World map |

## Out of scope

- CI.
- box2d or another third-party rigid-body engine.
- OpenCode workflow files.
- ECS until `Object_Pool` is not enough.
- Physics until a game needs soft bodies.
- Platform backends beyond SDL3 input.

## Decision log

- 2026-10-30: Removed CI. The local gate is `make check` and `make test`.
- 2026-10-30: Removed box2d. XPBD soft-body physics is the only physics plan.
- 2026-10-30: Deleted the OpenCode workflow doc. Teams choose their own
  workflow.
- 2026-10-31: Phase 1 done. UI overflow drops commands, and arena map
  alignment is covered by tests. Odin #4195 fixed the alignment panic.
