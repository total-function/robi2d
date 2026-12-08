# Engine roadmap 2

> Phases 5 to 8 are complete. They live in
> `docs/archive/roadmap_phase_5_8.md`.
> This file plans the next work. A phase starts only when its entry criterion
> is met. Open checkboxes stay in `docs/plans/backlog.md`.

## Status

- The gate is green: `make gate` runs the check, formatting, tests, game tests,
  assets, and tracks. `make SDL3=1 check` also passes.
- The karl2d `beta-2026-12` vendor sync is merged at `cab9883`.
- Done: 9.1, 9.3 to 9.20, 10.1, 10.2, 12.1, 13.1 to 13.8,
  14.1, 17.1 to 17.6, and 18.1. The examples and `game_test` link for js/wasm,
  and a browser run confirmed the examples launcher and the Stealth shader.
- Open: 9.2 (only if blob edge contacts are not enough), 11.1 to 11.3,
  12.2 to 12.4, 14.2, 14.3, 15.1, 15.2, 16.1, 18.2 to 18.4,
  19.1 to 19.6, 20.1 to 20.5, 21.1 to 21.4, and 22.1 to 22.3.
- Phase 13 is complete.
- The repair work added XPBD contact stability, a runtime atlas packer, window
  callbacks, an init options builder, timing helpers, and demo tools.
- The asset authoring plan is separate from phase 11. It is archived in
  `docs/archive/asset_pipeline.md`. M0 through M6 are complete.

## Rules

- The gate is `make gate`. It runs the check, formatting, tests, game tests,
  assets, and tracks.
- One commit per sub-item, with its regression test in the same commit.
- Update `docs/plans/backlog.md` in the same commit when a checkbox changes.
- A public API change updates `docs/reference/api_index.md` and the doc comment.
- A vendor change goes in `tools/patches/` and `docs/vendor/karl2d_changes.md`.
- CI is planned in phase 18. Until then, do not add CI. The gate stays local.
- A phase without a met entry criterion stays on paper.

## Summary

| Phase | Focus | Priority | Entry criterion |
|---|---|---|---|
| 9 | Physics contacts and hard bodies | P1 | Blobs visibly interpenetrate, or a game needs hard bodies |
| 10 | Rendering diagnostics | P2 | A shader error cannot be debugged from the log |
| 11 | Asset pipeline | P2 | A game shows a visible load stall |
| 12 | UI polish | P2 | A game needs submenus, theme reload, or UI animation |
| 13 | Ergonomics, tooling, and demo | P3 | None, start any item |
| 14 | Web platform | P2 | A game ships on the web and needs screenshots |
| 15 | Scene graph and prefabs | P3 | `Object_Pool` cannot express a game's queries |
| 16 | ECS | P3 | A scene graph and prefabs are not enough |
| 17 | Karl2D full adoption | P1 | The `beta-2026-12` sync is merged |
| 18 | Platform support, CI, and getting started | P1 | Phase 17 is complete |
| 19 | Isometric tile support | P2 | A game needs diamond tiles, or the examples need an isometric scene |
| 20 | Elevation and cliffs | P2 | A game needs height differences, or a level design shows a raised area |
| 21 | Isometric terrain physics | P2 | A game needs physics bodies on an iso map |
| 22 | Isometric view variants | P3 | A game needs rectangular bounds, four view sides, or dual-grid blending |

Sizes: S is 1 to 2 days, M is 3 to 5 days, L is 1 to 2 weeks, XL is weeks.

---

## Phase 9: Physics contacts and hard bodies (P1)

**Problem:** Blobs collide as circles, so a squashed blob can overlap another
blob by a visible amount. The solver has no hard bodies. Boxes and planks need a
separate model.

**Entry criterion:** a game shows blobs passing through each other, or a game
needs bodies that do not deform.

### 9.1 Blob edge contacts (S)

Use the contact code that already exists. Blob edges are skipped today because
the circle pass owns them. Enable blob particle-edge and edge-edge contacts and
keep the circle as a broad-phase test. This fits soft blobs and needs no new
narrow phase.

**Design decision:** Try edge contacts before SAT. A blob is soft, so its
outline can fold. SAT assumes a convex polygon. Edge contacts keep working when
the ring folds.

**Files:** `engine/physics_soft.odin`, `engine/physics_soft_test.odin`,
`game/game_test/physics_scene.odin`, `docs/guides/physics.md`.

**Depends on:** none.

**Done when:** two overlapping blobs separate without a double resolve, a
deformed blob no longer shows a circle-shaped gap, and a test checks the contact
count and separation.

**Done:** Blob contacts use particle-edge and edge-edge passes plus an inside
test. The circle stays a broad-phase test, so a squashed blob no longer collides
as a circle.

### 9.2 2D SAT narrow phase (M, only if 9.1 is not enough)

Add a convex ring test for blob to blob. Use the edge normals of both rings and
keep the axis with the smallest overlap. In 2D, SAT returns the minimum
translation vector, so EPA is not needed.

**Design decision:** Do not implement EPA. It is a 3D or curved-shape tool.

**Files:** `engine/physics_soft.odin`, `engine/physics_soft_test.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.1.

**Done when:** a convex blob stack keeps its shape, the narrow phase runs only
on pairs that pass the circle test, and a test covers the minimum axis choice.

### 9.3 Shape matching for stiff blobs (M)

Fit a rigid rotation to a blob's particle group and pull the particles toward
that shape. This makes jelly feel stiff without a new solver.

**Design decision:** Shape matching is the cheapest hard-body step. It keeps the
soft solver and the existing contacts.

**Files:** `engine/physics_soft.odin`, `engine/physics_soft_test.odin`,
`docs/guides/physics.md`.

**Depends on:** none.

**Done when:** a blob keeps its shape under gravity, a pinned particle still
holds, and a test measures the shape error before and after the constraint.

**Done:** `physics_soft_set_shape_stiffness` fits a rest shape to a rigid
rotation and pulls free particles toward it each substep. A pinned particle
stays put, and the body center still moves.

### 9.4 Rigid body layer (L, entry criterion required)

Add circle and convex polygon rigid bodies with position, rotation, mass,
inertia, contacts, and joints. Keep the XPBD soft solver separate for the first
cut.

**Design decision:** A separate layer was safer for the first cut. Roadmap 9.5
replaces its solver with XPBD after a spike.

**Files:** new `engine/rigid_body.odin`, new `engine/rigid_body_test.odin`,
`engine/spatial_hash.odin`, `game/game_test/physics_scene.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.1 for a shared contact pattern.

**Done:** circles, convex polygons, a static one-sided chain, two-point
reference-face contact manifolds, contacts with friction and restitution,
revolute joints, slider spring joints for suspension, impulses and torques, and
a one-way XPBD particle pushout. Roadmap 9.5 replaced the impulse solver with
XPBD.

Tests cover a circle and a polygon on a chain, a wheel roll, joint drift, joint
rotation, inertia, a three-box stack, a box on a slope with friction, and cloth
falling on a box. The physics demo has a `Rigid bodies` toggle.

### 9.5 Unified XPBD rigid layer (M)

**Problem:** Two solvers made soft and rigid coupling one way and kept a
Box2D-style impulse solver beside XPBD. The method can model rigid bodies.

**Entry criterion:** a game needs soft and rigid interaction, or the engine
should have one solver. The Trials example and the physics demo both use the
rigid layer.

**Files:** `engine/rigid_body.odin`, new `engine/physics_rigid.odin`,
`engine/rigid_body_test.odin`, `docs/guides/physics.md`.

**Depends on:** 9.4.

**Done:** rigid bodies run on XPBD position constraints with 8 substeps and
`world.rigid_iterations` passes per substep. Contacts use predicted anchors for
normal pushout and start anchors for friction, with two-point polygon
manifolds. Restitution is a velocity pass. Revolute joints and slider springs
are position constraints. Coupling is two-way and shares the correction and the
impulse.

Tests add a six-box stack, a dynamic box pushed by cloth, and a restitution
bounce. The Trials bike and the physics demo still pass.

**Wall:** soft body and terrain contacts run once per fixed step. Deep stacks
depend on the substep and iteration budget.

### 9.6 One Physics_World entry point (M)

**Problem:** Soft and rigid state lived in two public types with two step
loops. XPBD leaked into public names that users should not need to know.

**Files:** `engine/physics.odin`, `engine/physics_soft.odin`,
`engine/physics_rigid.odin`, `engine/rigid_body.odin`, game examples, physics
demo, docs.

**Depends on:** 9.5.

**Done:** `Physics_World` is the only public physics entry point.
`physics_world_step` runs one substep loop for soft and rigid bodies, solves
soft-to-rigid coupling inside each substep, and runs the enabled soft body and
terrain contacts after the loop. `Rigid_World` and `XPBD_Solver` are gone.
Public names use `physics_*`, `physics_soft_*`, and `physics_rigid_*`.

Tests keep the engine suite passing. Trials and the physics demo use one
world step and no manual contact calls.

### 9.7 Rigid broad phase (M)

**Problem:** The rigid contact pass checked every body pair. The step cost was
24 ms at 100 bodies and 341 ms at 400.

**Entry criterion:** a scene needs more than about 50 rigid bodies, or the
measured step cost passes the frame budget.

**Files:** `engine/rigid_body.odin`, `engine/physics.odin`,
`engine/spatial_hash.odin`, `docs/guides/physics.md`.

**Depends on:** 9.6.

**Done:** Dynamic bodies are inserted into a spatial hash by center and tested
by bounding circle. Static bodies test each dynamic body, which is cheap for a
few large shapes. The step cost is now 8.6 ms at 100 bodies and 20 ms at 400.
The benchmark row is in the physics guide.

**Wall:** Static against dynamic is still linear in the number of static bodies.

### 9.8 Rigid sleeping (M)

**Problem:** Resting bodies ran every substep. A settled 400-body scene cost
20 ms per step.

**Entry criterion:** a scene has many resting bodies, or the measured settled
cost passes the frame budget.

**Files:** `engine/rigid_body.odin`, `engine/physics_rigid.odin`,
`engine/physics.odin`, `engine/rigid_body_test.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.7.

**Done:** Dynamic bodies sleep after `rigid_sleep_time` below both speed
limits. Sleeping bodies skip gravity, integration, joints, and contacts. They
wake on an impulse, a moving contact, a moving joint partner, or a soft
particle. `physics_rigid_wake` handles direct field changes. A settled
400-body scene now costs 2.4 ms per step.

**Wall:** Very fast bodies could still tunnel. Roadmap 9.9 adds adaptive
substepping.

### 9.9 Continuous rigid collision (M)

**Problem:** A fast body could cross a thin shape inside one substep. The
fixed substep count did not scale with speed or shape size.

**Entry criterion:** a game needs fast projectiles or thin platforms, or a
tunneling bug appears.

**Files:** `engine/physics_rigid.odin`, `engine/physics.odin`,
`engine/rigid_body_test.odin`, `docs/guides/physics.md`.

**Depends on:** 9.7.

**Done:** The step raises the substep count when a fast rigid body would move
more than half the smallest shape feature in one substep. The feature is the
smallest local extent, so a thin wall counts by its thickness. The count is
capped at 64. A fast circle at 6000 px/s hits a thin wall without crossing it.

**Wall:** Extreme-speed circles are covered by 9.16. Other shapes still rely on
the cap. The count uses the velocity at the start of the fixed step.

### 9.10 Soft body sleeping (M)

**Problem:** Settled soft bodies ran every constraint and contact pass. A
20x20 pinned cloth cost 16.1 ms per step.

**Entry criterion:** a scene has settled cloth, rope, or blobs, or the
measured soft step cost passes the frame budget.

**Files:** `engine/physics_soft.odin`, `engine/physics.odin`,
`engine/rigid_body.odin`, `engine/physics_soft_test.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.8 for the sleep pattern.

**Done:** A soft body sleeps after `soft_sleep_time` when every free particle
stays below `soft_sleep_speed`. Sleeping bodies skip gravity, constraints,
shape matching, terrain, and contact passes. They wake on a particle move, a
moving contact, coupling, or `physics_soft_wake`. Settled cloth costs 0.135 ms
at 10x10 and 0.56 ms at 20x20.

**Wall:** Sleep is per body, so one moving particle keeps the whole body
awake. Awake edge contacts still need a broad phase.

### 9.11 Soft contact broad phase (M)

**Problem:** Awake soft contacts checked every edge against every particle. A
20x20 cloth cost 16.1 ms per step.

**Entry criterion:** an awake cloth, rope, or self-colliding body makes the
soft step pass the frame budget.

**Files:** `engine/physics_soft.odin`, `docs/guides/physics.md`.

**Depends on:** 9.10.

**Done:** Edge-particle contacts query the particle spatial hash by edge AABB.
Edge-edge pairs skip same-body checks when self-collision is off, so a single
cloth does not run the edge-edge loop. Awake cloth dropped from 1.16 ms to
0.65 ms at 10x10 and from 16.1 ms to 2.7 ms at 20x20.

**Wall:** Self-collision edge-edge pairs still use an all-pairs loop. Cross-body
edge pairs use body ranges.

### 9.12 Edge-edge broad phase (M)

**Problem:** Self-collision checked every edge pair. A compressed 20x20 cloth
cost 110 ms per step.

**Entry criterion:** a folded self-colliding body makes the soft step pass the
frame budget.

**Files:** `engine/physics_soft.odin`, `engine/physics.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.11.

**Done:** Build edge AABBs, sort them on the x axis, and sweep the overlapping
range. A compressed 20x20 cloth fell from 110 ms to 33.6 ms per step. An edge
spatial hash was also tried and measured 126 ms, so the sweep replaced it.

**Wall:** A very dense fold still tests many candidate pairs. The sweep is
single-threaded.

### 9.13 Static rigid broad phase (M)

**Problem:** Static rigid bodies tested every dynamic body. A level with 100
small platforms and 100 dynamic boxes cost 6.7 ms per step.

**Entry criterion:** a scene has many small static platforms, or the measured
static pair loop passes the frame budget.

**Files:** `engine/rigid_body.odin`, `engine/physics.odin`,
`engine/rigid_body_test.odin`, `docs/guides/physics.md`.

**Depends on:** 9.7.

**Done:** Static bodies above a 256 px bounding radius stay linear. Smaller
statics go into a spatial hash, and each dynamic body queries the local area.
The measured level fell from 6.7 ms to 3.4 ms per step. A large-static test
covers the linear path.

**Wall:** Many huge static shapes were still linear in static times dynamic
bodies.

### 9.14 Large static AABB broad phase (M)

**Problem:** Static bodies above 256 px stayed linear. A level with 100 large
platforms and 100 dynamic boxes cost 7.5 ms per step.

**Entry criterion:** a scene has many large static platforms, or the measured
large-static loop passes the frame budget.

**Files:** `engine/rigid_body.odin`, `engine/physics.odin`,
`engine/rigid_body_test.odin`, `docs/guides/physics.md`.

**Depends on:** 9.13.

**Done:** Large static AABBs and awake dynamic AABBs are sorted on x and swept
with an active set. The measured level fell from 7.5 ms to 3.8 ms per step. A
many-large-static test checks eight platforms and boxes.

**Wall:** The sweep is single-threaded. Huge statics that all overlap still
cost per dynamic body.

### 9.15 Soft body island sleeping (M)

**Problem:** Soft sleep was per body. A resting group could keep one body awake
or wake only one member.

**Entry criterion:** a scene has soft bodies resting in contact, or a wake
leaves part of a group asleep.

**Files:** `engine/physics_soft.odin`, `engine/physics.odin`,
`engine/physics_soft_test.odin`, `docs/guides/physics.md`.

**Depends on:** 9.10.

**Done:** Contact pairs build union-find islands once per fixed step. Each
island has one sleep timer, and waking any member wakes the island. A squeezed
blob pair slept after 150 steps, and `physics_soft_wake` woke both in one call.

**Wall:** Islands come from broad-phase contact pairs, so a resting pair with
no active broad-phase contact becomes two islands.

### 9.16 Extreme-speed rigid sweep (M)

**Problem:** Adaptive substepping caps at 64, so a very fast circle could cross a
thin static shape in one step.

**Entry criterion:** a game needs very fast projectiles against thin static
geometry, or a tunneling bug appears above the substep cap.

**Files:** `engine/physics_rigid.odin`, `engine/physics.odin`,
`engine/rigid_body_test.odin`, `docs/guides/physics.md`.

**Depends on:** 9.9.

**Done:** A fast dynamic circle sweeps against static circles, polygons, and
chains before the substep loop. It stops at the first hit and removes the
normal velocity. A 60000 px/s bullet stops at a thin wall. Without the sweep it
tunneled to x=997.

**Wall:** Only dynamic circles against static shapes were swept. Dynamic pairs
and non-circle shapes still relied on the cap.

### 9.17 Extreme-speed dynamic pair sweep (M)

**Problem:** The extreme-speed sweep skipped dynamic targets, so a fast circle
could tunnel through a thin moving body.

**Entry criterion:** a game needs fast projectiles against moving bodies, or a
dynamic-pair tunneling bug appears.

**Files:** `engine/physics_rigid.odin`, `engine/rigid_body_test.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.16.

**Done:** The sweep uses relative motion for moving targets and applies an
inelastic impulse to both bodies. A 60000 px/s bullet stops at a thin moving
box. Without the sweep it tunneled to x=1198.

**Wall:** Only dynamic circles were swept. Fast polygons still relied on the
cap. The dynamic impulse ignores target rotation.

### 9.18 Closed chain shape (M)

**Problem:** The chain was one-sided and open. A cave or container needs a
closed two-sided loop.

**Entry criterion:** a game needs enclosed terrain, or a body falls through the
open ends of a chain.

**Files:** `engine/rigid_body.odin`, `engine/physics_rigid.odin`,
`engine/rigid_body_test.odin`, `docs/guides/physics.md`.

**Depends on:** 9.4.

**Done:** `physics_rigid_add_chain(..., closed = true)` adds the closing segment
and uses two-sided closest-point contacts for circles and polygon vertices. A
box rests on the floor of a closed loop without falling through.

**Wall:** Closed chain polygon contacts use vertex-segment checks, so a very
large polygon against a thin loop could miss an edge crossing. The chain stays
static.

### 9.19 Extreme-speed polygon sweep (M)

**Problem:** The extreme-speed sweep handled only circles, so a fast box could
tunnel through a thin wall.

**Entry criterion:** a game needs fast boxes or other polygons against thin
static geometry, or a polygon tunneling bug appears above the substep cap.

**Files:** `engine/physics_rigid.odin`, `engine/rigid_body_test.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.17.

**Done:** Fast dynamic polygons use their bounding circle in the same sweep.
A 60000 px/s box stops at a thin wall. Without the sweep it tunneled to x=998.

**Wall:** The bounding circle was conservative and could stop a polygon up to
its corner radius early. An exact swept SAT pass is 9.20.

### 9.20 Exact polygon sweep (M)

**Problem:** Fast polygons used a bounding circle, which could stop a grazing
polygon early.

**Entry criterion:** a game needs precise fast polygon collision, or a grazing
fast polygon stops on empty space.

**Files:** `engine/physics_rigid.odin`, `engine/rigid_body_test.odin`,
`docs/guides/physics.md`.

**Depends on:** 9.19.

**Done:** Fast polygon against polygon uses a swept SAT with linear relative
motion. A grazing box passes and a head-on box stops at the wall. A direct SAT
test checks both cases. Polygon against circle or chain keeps the bounding
circle.

**Wall:** The sweep ignores rotation during the step. Polygon against circle or
chain is still conservative.

### Deferred

- Affine body dynamics. It is a large stiffness model with hard contacts.

---

## Phase 10: Rendering diagnostics (P2)

**Problem:** karl2d logs shader compile errors and returns only
`Invalid_Data`. Batch state is hidden. A game cannot show either value.

**Entry criterion:** a game hits a shader error that the log does not explain,
or a renderer needs draw call counts.

### 10.1 Shader error diagnostics (S)

Patch karl2d to keep the last shader compile error and expose a getter. The GL
backend already has the error text in `err_msg`. Add the same path to D3D11 and
WebGL. Wrap the getter in `engine/shader.odin`.

**Files:** `tools/patches/`, `tools/sync_vendor.sh`,
`docs/vendor/karl2d_changes.md`, `engine/shader.odin`,
`engine/shader_test.odin`.

**Depends on:** none.

**Done when:** a broken shader returns the compiler log text, a good shader
clears the last error, and the integration fake proves the value reaches the
engine.

**Done:** Patch 0006 keeps the last compile or link log per backend.
`shader_get_last_error` returns it, and a successful load clears it.

### 10.2 Batch state query (S)

Expose the current draw call count and vertex count through a read-only getter.
Do not add batch size control. `VERTEX_BUFFER_MAX` allocates the CPU buffer and
every backend GPU buffer, so a runtime size is a memory and backend risk.

**Files:** `tools/patches/`, `docs/vendor/karl2d_changes.md`,
`engine/draw.odin`, `tests/integration/`.

**Depends on:** none.

**Done when:** the getter reports the draws in the current batch, and a flush
resets the count. The integration fake proves the call.

**Done:** Patch 0007 adds `get_batch_state`. `draw_get_state` reports the queued
draw call and vertex counts, and `draw_flush` resets them. Patch 0008 adds frame
totals through `draw_get_frame_state`.

---

## Phase 11: Asset pipeline (P2)

This phase covers load stalls, hot reload, and packing at runtime. The authoring
side is archived in `docs/archive/asset_pipeline.md`.

**Problem:** Every load blocks the frame. There is no runtime reload and no
runtime manifest. The build-time pack has a manifest, but `asset_cache` does not
read it.

**Entry criterion:** a game shows a visible load stall.

### 11.1 Async loading (L)

Decode files, images, and audio on a worker. Upload GPU resources on the main
thread, because karl2d GPU calls are not thread-safe.

**Files:** `engine/asset_cache.odin`, `engine/texture.odin`,
`engine/shader.odin`, `engine/audio_clip.odin`, new `engine/async_loader.odin`,
tests.

**Done when:** a fake loader runs on the worker, a texture upload runs on the
main thread, and the queue, completion, cancel, and failure paths have tests.

### 11.2 Hot reload (M)

Watch asset files or poll modification times. Reload on the main thread, swap
the handle, and free the old resource once.

**Files:** new `engine/asset_watch.odin`, `engine/asset_cache.odin`, tests.

**Done when:** a changed texture reloads, the old texture is freed once, and a
missing file keeps the old resource.

### 11.3 Manifest or pack (M)

Add a manifest that lists asset paths and options. Add a pack format only if a
game needs one.

**Files:** new `engine/asset_manifest.odin`, tests, `docs/guides/assets.md`.

**Done when:** a manifest load resolves every entry, a missing entry reports a
clear error, and the cache key stays stable.

---

## Phase 12: UI polish (P2)

**Problem:** UI has no animation, no nested submenus, and themes are set at init
only.

**Entry criterion:** a game needs one of these features.

### 12.1 Framed `ui_minimap` (S)

The composer exists. Add a framed HUD window with a camera viewport overlay and
click-to-world mapping.

**Design decision:** The engine widget takes the texture and camera world rect,
and returns the clicked world position. The game sets the placement through
`UI_Minimap_Options` and decides what a click does.

**Files:** `engine/ui_widgets.odin`, `engine/ui_widgets_test.odin`,
`game/game_test/world_ui.odin`.

**Done when:** a test covers the frame, the viewport rect, and a click inside
and outside the map.

**Done:** `ui_minimap` draws a framed HUD window with a camera viewport overlay
and maps a click to a world position. `UI_Minimap_Options` sets the id, pixel
scale, tile size, anchor, and margin. The tower defense scene pans the camera to
a click.

### 12.2 Nested submenus (M)

Open a child popup on hover. Keep focus and layering correct.

**Files:** `engine/ui_widgets.odin`, `engine/ui_containers.odin`, tests.

**Done when:** a submenu opens, closes on leave, and does not steal focus from
the parent menu.

### 12.3 Theme hot reload (M)

Add a theme file schema and loader in the game. The engine keeps file IO out of
`ui_set_theme`.

**Files:** `engine/ui_types.odin`, `engine/ui_engine.odin`,
`game/game_test/game_settings.odin`, `docs/recipes/settings_menu.md`.

**Done when:** a theme file reloads, an invalid theme keeps the old one, and the
demo has a Reload Theme control.

### 12.4 UI animation (M)

Add hover and color transitions and animated show or hide. Keep the animation
state on the widget pool.

**Files:** `engine/ui_types.odin`, `engine/ui_core.odin`,
`engine/ui_widgets.odin`, tests.

**Done when:** a hover color and a panel fade have tests, and a disabled block
still fades the whole subtree.

---

## Phase 13: Ergonomics, tooling, and demo (P3)

These items need no game. Pick any. Each is one commit.

### 13.1 `Draw_Options` (M)

Add an options struct for shapes and texture draws. Keep the old procs as thin
wrappers so existing games keep working.

**Files:** `engine/shapes.odin`, `engine/texture.odin`,
`engine/sprite.odin`, `docs/reference/api_index.md`.

**Done when:** a draw has one options struct, the old signatures still compile,
and a test compares the wrapper output with the old path.

**Done:** `Draw_Options` holds origin, rotation, tint, and segments.
`*_with_options` procs cover shapes, textures, and sprites, and the old
signatures are thin wrappers.

### 13.2 Panic-free defaults (M)

Audit procs that panic on invalid input. Return a zero value and false where the
caller can recover. Keep asserts for programmer errors.

**Files:** `engine/*.odin`, `docs/guides/coding.md`.

**Done when:** no engine proc panics on a recoverable failure, and the guide
states the rule.

**Done:** No engine proc calls `panic` on bad input. A recoverable failure
returns an error, a `found` flag, or `false`; an `assert` covers an invariant.
`logger_panic` exists but no engine proc calls it. The rule is in
`docs/guides/coding.md` section 7.

### 13.3 Conventions (M)

Define parameter order and boolean parameter rules. Replace bare booleans where
a named option is clearer. The allocator audit is complete in
`docs/guides/architecture.md`; parameter order and the boolean rule are still
open.

**Files:** `docs/guides/coding.md`, `docs/guides/architecture.md`,
`engine/*.odin`.

**Done when:** the guide states both rules and the API index shows the new
enums.

**Done:** `docs/guides/coding.md` section 4 defines the
`(subject, inputs..., outputs..., options, allocator, loc)` order and the boolean
parameter rule. Two-state choices now use `Rect_Split_Direction`,
`Color_Hex_Format`, `Cursor_Visibility`, `Skeleton_Flip`,
`Sprite_Animation_Loop`, `Sprite_Animation_Switch`, `Soft_Pin_Mode`, and
`Rigid_Chain_Topology`.

### 13.4 Code generation (S)

Add `tools/generate_game.odin` behind `make new`, and an entity generator.

**Files:** `tools/generate_game.odin`, `tools/generate_entity.odin`,
`Makefile`, `docs/start_here.md`.

**Done when:** `make new GAME=x` uses the generator, `make check-tools` covers
both tools, and a generated game builds.

**Done:** `tools/generate_game.odin`, `tools/generate_scene.odin`, and
`tools/generate_entity.odin` back `make new`, `make scene`, and `make entity`.
`make check-tools` checks each tool.

### 13.5 Debug overlay (M)

Add the hitbox visualizer, a scene list with force switch, frame time
histograms, and a watch-list.

**Files:** `game/game_test/debug_overlay.odin`, `game/game_test/game.odin`,
`engine/debug.odin`.

**Done when:** each tab has a demo use and the overlay still fits a small window.

**Done:** `arena_usage` reports arena bytes, and `Debug_Watch_List` records named
game values in fixed buffers. `game/game_test/debug_overlay.odin` draws world
hitboxes (camera rect, solid grid cells, object-pool AABBs, and collision pairs),
exposes draw call and batch counts, and adds `Scenes` (arena usage and instant
force-switch) and `Perf` (frame-time histogram and watch-list) tabs inside the
responsive 380x440 window.

### 13.6 Capture and replay (M)

Add GIF or frame-sequence capture, and a shared game state serializer for repro.

**Files:** `engine/screenshot.odin`, `game/game_test/game.odin`,
`engine/save.odin`.

**Done when:** a short capture writes a file and a saved state reloads into the
same scene.

**Done:** `Gif_Recorder` (`engine/gif.odin`, `engine/screenshot_capture.odin`)
encodes multi-frame GIF89a animations in pure Odin. `screenshot_parse_args`
reads `--shot-frames <count>`, `--shot <path.gif>` writes an animated GIF, and
F3 in `game_test` records a 150-frame (5-second at 30 FPS) full-resolution
animated GIF to `shots/capture_<n>.gif` (PNG paths still use
`screenshot_sequence_path` and `screenshot_capture_pixels`).
`Game_Repro_State`, `game_repro_save`, and `game_repro_load` serialize the
shared game settings, camera, and active scene state to
`.saves/game_test/repro.json` and reload into the same scene.

### 13.7 Docs polish (S)

Add `// Use:` examples to generic types and a per-file import map. The return
value docs, the `UI_Real` alias, and the vet gate are done.

**Files:** `docs/guides/architecture.md`, `engine/object_pool.odin`,
`engine/scene.odin`.

**Done when:** each generic type has a `// Use:` example, and the architecture
guide lists each engine file's imports.

**Done:** `Object_Pool`, `Scene`, and `Scene_Manager` carry `// Use:` examples
with a concrete instantiation and a typical call. The architecture guide lists
the imports for all 95 non-test files in `engine/`, `engine_runtime/`, and
`engine_sdl3/`.

### 13.8 Allocator audit fixes (S)

**Problem:** The allocator audit found two latent defects.
`debug_tracker_create` allocates the tracker with `context.allocator`, but
`debug_tracker_destroy` frees it with `tracker.backing`, so a custom backing is a
bad free. `save_path` does not free the `ROBI2D_SAVE_ROOT` clone when the caller
passes a heap allocator.

**Files:** `engine/debug.odin`, `engine/save_path.odin`, tests,
`docs/guides/architecture.md`.

**Depends on:** none.

**Done when:** a custom backing allocator creates and destroys a tracker without
a bad free, and a heap-allocated save root is freed once.

**Done:** `debug_tracker_create` allocates the tracker and its bookkeeping from
`backing`, so `debug_tracker_destroy` frees both with that allocator.
`save_path` frees the `ROBI2D_SAVE_ROOT` clone with the caller allocator and
reports ownership from `_save_root_from_config`. Both fixes have regression
tests. The allocator audit in `docs/guides/architecture.md` is refreshed.

---

## Phase 14: Web platform (P2)

**Problem:** The web build has no screenshot readback. Browser storage is done
in 14.1.

**Entry criterion:** a game ships on the web and needs saves or screenshots.

### 14.1 Browser storage (S)

Add localStorage or IndexedDB for the settings and save files.

**Files:** `engine/save_file_web.odin`, `docs/guides/architecture.md`.

**Done when:** a save round-trips on the web, and the desktop path is unchanged.

**Done:** `save_write_file` and `save_read_file` store base64 JSON in
localStorage under `robi2d:` plus the save path. A browser round trip passes with
the examples and game_test, and the desktop file path is unchanged.

### 14.2 Browser screenshots (M)

Read the canvas back and encode a PNG.

**Files:** `engine/screenshot_capture_web.odin`, `engine/screenshot_platform_web.odin`.

**Done when:** `--shot` writes a PNG in a browser, and the headless path still
returns false on a missing canvas.

### 14.3 Offscreen capture (M, optional)

Run a visible or offscreen context under Xvfb or EGL at a fixed size. Keep exact
pixel tests out of the gate, because llvmpipe and GPU output can differ.

**Files:** `tools/`, `engine/screenshot_capture.odin`, docs.

**Done when:** an agent can capture a frame with no display, and the gate does
not depend on GPU pixels.

---

## Phase 15: Scene graph and prefabs (P3)

**Problem:** `Object_Pool` is a handle map, not a hierarchy and not a template.

**Entry criterion:** `Object_Pool` cannot express a real game's queries.

### 15.1 Scene graph (L)

Add parent-child transforms, world matrix caching, hierarchy updates, and draw
order.

**Files:** new `engine/scene_graph.odin`, new `engine/scene_graph_test.odin`,
`engine/scene_manager.odin`.

**Done when:** a parent moves its children, a child keeps its local transform,
and a cycle is rejected.

### 15.2 Prefabs (L)

Add a serializable object template. It needs the save format and the scene graph.

**Files:** new `engine/prefab.odin`, `engine/save.odin`, tests.

**Done when:** a prefab spawns a tree, a save round-trips it, and an unknown
component reports a clear error.

---

## Phase 16: ECS (P3)

**Problem:** There is no entity, component, or system abstraction.

**Entry criterion:** a scene graph and prefabs are not enough for a game's
queries.

### 16.1 ECS core (XL)

Add entities, component storage, and queries. Decide the storage model before
writing code: archetype, sparse set, or bitset.

**Files:** new `engine/ecs.odin`, new `engine/ecs_test.odin`,
`engine/object_pool.odin`.

**Done when:** a system iterates a query, add and remove are safe during
iteration, and the demo has one ECS scene.

---

## Phase 17: Karl2D beta-2026-12 full adoption (P1)

**Problem:** The `beta-2026-12` sync handles compatibility, but the new public
API is not wrapped. The release adds outline placement, a full image API,
compiled shaders, and a new Vorbis decoder. Some paths have no runtime test.

**Entry criterion:** met. `cab9883` merges the sync and `make gate` is green.

**Decisions:**

- Runtime shader compilation stays the default. Precompiled `.k2shader` loading
  is optional.
- The built-in default and post-process shaders stay as source. karl2d compiles
  its default shader at init, so precompiling app shaders does not remove the
  compiler from the binary.
- Wrapping the full image API is deliberate. Every wrapper needs a test and an
  ownership note.

### 17.1 Shapes and rect outline API (S)

Expose the new outline options and the two new rectangle helpers.

- Add `Outline_Placement :: k2.Outline_Placement`.
- Add `placement: Maybe(Outline_Placement)` to `Draw_Options`. A nil value keeps
  the old default: `.Inside` for rectangles and `.Center` for circles.
- Add `shapes_draw_rectangle_outline_vec`.
- Extend `shapes_draw_rectangle_outline` with defaulted `placement`, `origin`,
  and `rotation`.
- Extend `shapes_draw_circle_outline` with a defaulted `placement`.
- Add `rect_left_middle_point` and `rect_right_middle_point`.

**Files:** `engine/draw.odin`, `engine/shapes.odin`, `engine/rect.odin`,
`engine/shapes_test.odin`, `engine/rect_test.odin`.

**Done when:** existing callers compile unchanged, rect points have unit tests,
a fake-backend test shows the three placements queue different vertices, and
the API index is regenerated.

**Done:** `Outline_Placement` and `Draw_Options.placement` carry the new
placement. Rectangle outline calls take placement, origin, and rotation, and a
vector form draws from position and size. A with-options wrapper reads the
field and defaults to `.Inside`. Circle outlines keep `.Center` as the nil
default. A fake-backend test shows the three placements queue different
vertices for both shapes.

### 17.2 Image module (M)

Wrap every new image procedure in a new `engine/image.odin`.

- Types: `Image`, `Image_File_Format`.
- Load: `image_load_from_file`, `image_load_from_bytes`,
  `image_load_from_screen`, `image_load_from_render_texture`.
- Create and destroy: `image_create`, `image_destroy`.
- Pixels: `image_get_pixel`, `image_set_pixel`, `image_fill`,
  `image_fill_rect`, `image_get_rect`.
- Blit: `image_blit`, `image_blit_rect`, `image_blit_fit`.
- Save: `image_save_to_file`, `image_save_to_bytes`.

Rebuild `screen_read_backbuffer` on `image_load_from_screen`. Replace the direct
`stbi.write_png` call in `screenshot_capture.odin` with
`image_save_to_file(.PNG)`. Keep the GIF recorder on raw pixels.

**Files:** `engine/image.odin`, `engine/image_test.odin`, `engine/screen.odin`,
`engine/screenshot_capture.odin`, `docs/recipes/image.md`,
`docs/guides/architecture.md`.

**Done when:** pixel, fill, blit, clip, save, and load round trips have tests,
screenshots still write a correct PNG, the screenshot path no longer imports
`vendor:stb/image`, and the API index and import table are current.

**Done:** `engine/image.odin` wraps the karl2d RAM image API with an ownership
note on each proc. Screenshots and screen readback use `image_load_from_screen`
and `image_save_to_file(.PNG)`. The GIF recorder still works on raw pixels. The
screenshot path no longer imports `vendor:stb/image`.

### 17.3 Shader module (M)

Expose compiled shaders and the new constant metadata. Keep runtime compilation
as the default path.

- Aliases: `Compiled_Shader`, `Shader_Input_Format`.
- Compile and load: `shader_compile_from_file`, `shader_compile_from_bytes`,
  `shader_load_compiled`, `shader_load_precompiled_from_file`.
- Includes: `Shader_Include_Resolver` for compile-from-bytes.
- Constants: `Mat4`, `shader_set_mat4`, `shader_set_float_array`,
  `shader_set_mat4_array`.
- Keep `shader_load_from_file` and `shader_load_from_bytes` as compile plus
  load conveniences.

Add an optional `make shaders` target that runs
`odin run vendor/karl2d/shader_compiler` and writes `.k2shader` assets. Document
that a karl2d tag change requires a shader rebuild.

**Files:** `engine/shader.odin`, `engine/shader_test.odin`, `tests/integration`,
`Makefile`, `docs/recipes/shader.md`, `docs/guides/architecture.md`.

**Done when:** compile-only, load-compiled, include, and precompiled-file paths
have tests, a matrix and a float-array constant land in the expected bytes, the
shader recipe shows the optional precompile path, and existing shader wrappers
keep their signatures.

**Done:** `Compiled_Shader`, `Shader_Input_Format`, `Mat4`, and
`Shader_Include_Resolver` are exported. Compile, load, include, and precompiled
file paths have tests. Matrix and array constants write the expected bytes. A
`make shaders` target compiles `assets/shaders/*.vert` with its `.frag` pair.
The recipe shows the optional precompile path and notes that a karl2d tag change
needs a shader rebuild.

### 17.4 Audio decode test (S)

Exercise the new Vorbis decoder. The current tests only check that OGG asset
bytes exist.

- Add a small generated OGG fixture under `tests/data/`.
- Add `tests/audio_stream/audio_stream_test.odin`. It initializes karl2d with
  the nil platform and nil audio, loads the fixture with
  `audio_stream_load_from_bytes`, and checks a non-zero duration and stream
  time.
- Add `make test-audio` and include it in `make test`.
- Record a manual playback check with a real Linux audio backend in the PR.

**Files:** `tests/data/`, `tests/audio_stream/`, `Makefile`,
`docs/guides/testing.md`.

**Done when:** the decode test runs headless, a real audio device plays the
stream without errors, and the backlog tracks the manual device check.

**Done:** `tests/data/audio_stream_fixture.ogg` is a short generated sine. The
`tests/audio_stream/` package initializes karl2d with the nil platform and nil
audio, then checks a non-zero duration and seek time. `make test-audio` runs it
and `make test` includes it. The real-device playback check stays open in
`docs/plans/backlog.md`.

### 17.5 Docs and API index (S)

- Regenerate `docs/reference/api_index.md`.
- Update `docs/guides/architecture.md` import tables.
- Update `docs/README.md` with the new recipes.
- Update `docs/releases/beta-2026-12.md` known limits when adoption is complete.
- Keep `docs/vendor/karl2d_changes.md` current.

**Done when:** every new public proc appears in the API index and every changed
guide matches the code.

**Done:** `make api-index` lists the image, shader, and outline additions.
Architecture import tables name `image.odin` and the new shader import. The
recipe list, release notes, testing guide, and vendor notes match the code.

### 17.6 Upstream patch cleanup (S)

Send the two general fixes to karl2d as draft pull requests.

- Open a draft pull request for the Wayland trailing-comma fix (`0002`).
- Open a draft pull request for the shader error getter against upstream
  `master` (`0006`).

**Files:** `tools/patches/`, `docs/vendor/karl2d_changes.md`.

**Done when:** both draft pull requests exist.

**Done:** Draft pull requests are open upstream: #344 for the Wayland trailing
commas and #345 for the shader error getter. `0002` and `0006` stay in
`tools/patches/` until a karl2d tag includes the fixes. A later tag update drops
them, so no further plan item is needed.

---

## Phase 18: Platform support, CI, and getting started (P1)

**Problem:** CI runs Linux, macOS, and Windows. Android is still missing. macOS
has no guide and its asset tool tests are not restored.

**Entry criterion:** phase 17 is complete.

**Decisions:**

- Windows uses MSYS2 UCRT64. WSL2 stays a documented fallback.
- Android uses an emulator in CI, not only a device build.
- The gate stays headless and needs no Xvfb. Linux screenshot checks are a
  separate optional job if wanted.
- CI starts here. This replaces the old "Do not add CI" rule.

### 18.1 CI foundation (M)

Add `.github/workflows/gate.yml` and a platform-aware `make ci`.

- Linux: install lld, ALSA/GL headers, ffmpeg, and the SoundFont. Run the gate,
  headless run, web build, and a headless Chromium smoke test.
- macOS: install lld and ffmpeg with Homebrew. Run the headless-safe gate and
  web check.
- Windows: MSYS2 UCRT64 with make, gcc, curl, tar, unzip, pkgconf, and SDL3. Run
  the Windows-safe checks against D3D11.
- Cache `.tools/` and the Odin build cache. Asset packs are checked in, so they
  need no cache.
- Add status badges to `README.md`.
- Security: `pull_request` only, `permissions: contents: read`, no secrets,
  `persist-credentials: false`, actions pinned to commit SHAs, CODEOWNERS on
  `.github/`, and Dependabot for action updates.

**Files:** `.github/workflows/gate.yml`, `Makefile`, `README.md`,
`docs/guides/testing.md`, `.github/CODEOWNERS`, `.github/dependabot.yml`,
`tools/setup-odin.sh`, `tools/check-web-smoke.sh`.

**Done when:** the three jobs pass on a push to `main` or a pull request, and
the gate stays headless.

**Done:** The workflow runs on Linux, macOS, and Windows. The first green run is
https://github.com/total-function/robi2d/actions/runs/47416240595. Linux runs the
full gate plus the headless run and web smoke. macOS and Windows run their
documented subsets: Homebrew's ffmpeg has no `libvorbis` encoder, and the Windows
asset tools wait for 18.2. The workflow has no secrets, a read-only token,
SHA-pinned actions, CODEOWNERS, and Dependabot. The run also found and fixed a
macOS case collision between `LICENSE` and `license/`, and a Windows CRLF
mismatch in the API index check.

### 18.2 Windows (M)

Offer a native MSYS2 path.

- Detect MSYS/Cygwin in the Makefile.
- Set `RENDER_native=d3d11` and `AUDIO_native=waveout`.
- Handle `.exe` output and Windows paths. The vendored game rules in
  `tools/game.mk` need the same treatment, because `check-game` builds through
  them.
- Extend `tools/doctor.sh` with MSYS2, gcc, make, tar, unzip, and SDL3 checks.
- Add `docs/guides/platforms/windows.md` with pacman commands, SDL3 setup,
  line-ending notes, and the WSL2 alternative.
- Restore the asset tool tests, formatting, assets, tracks, dist, and the
  archive check. Run the full gate, a headless run, and the web check. The
  assetlib OGG tests use a fake encoder built from `tests/fake_ffmpeg.odin`.

**Files:** `Makefile`, `tools/game.mk`, `tools/doctor.sh`,
`tools/check-web-smoke.sh`, `tests/fake_ffmpeg.odin`,
`tools/assetlib/audio_test.odin`, `tools/assetlib/song_render_test.odin`,
`docs/guides/platforms/windows.md`, `.github/workflows/gate.yml`, `README.md`,
`docs/guides/testing.md`.

**Done when:** the Windows CI job passes the full gate, a headless run, and the
web check. A clean MSYS2 shell running `make run` stays a manual check until a
Windows host is available.

**Done:** The Windows job passes the full gate, a headless run, and the web
check on https://github.com/total-function/robi2d/actions/runs/47438486700. The
native path sets `.exe` outputs, d3d11, and waveout, and the vendored game rules
use `pwd -W`. The assetlib tests run an Odin fake encoder, so they need no shell
script and no C compiler. The run also found and fixed Windows path separator
bugs in `asset_build` and a `file://` fetch issue in `tools/robi2d.sh`.
`make assets` and `check-assets-repro` still need a SoundFont, so Windows CI
runs `check-assets`. The manual `make run` check stays open until a Windows host
is available.

### 18.3 macOS (S to M)

macOS is listed as supported but has no CI.

- Add `docs/guides/platforms/macos.md` with Xcode command line tools, Homebrew
  packages, and Apple Silicon and Intel notes.
- Add a `macos-latest` CI job.
- Verify `make run`, screenshots, the Command-key patch, and CoreAudio.
- Restore the asset tool tests and the archive game build in CI. Homebrew's
  ffmpeg has no `libvorbis` encoder, so those targets need another ffmpeg or a
  skip when the encoder is missing.

**Files:** `docs/guides/platforms/macos.md`, `.github/workflows/gate.yml`.

**Done when:** the macOS CI job passes and a game runs from a clean checkout.

**Done:** The macOS job runs the full gate, the native build, a headless run,
and the web check on
https://github.com/total-function/robi2d/actions/runs/47535817609. The job
installs `lld` and `ffmpeg-full` for the `libvorbis` encoder. `make ci` builds
the native app and the web build on every platform, so the native build checks
that `platform_mac` and `core_audio` link.
`docs/guides/platforms/macos.md` covers Xcode tools, Homebrew packages, Apple
Silicon and Intel, screenshots, the Command-key patch, and CoreAudio. The manual
checks passed on a Mac: `make run`, screenshots, Cmd+C in a text box, and audio
playback through CoreAudio. `make ci` now runs the full gate on every platform.

### 18.4 Android (XL)

Treat Android as a platform project, not a vendor sync.

- Build rules: `make android` using `vendor/karl2d/build_android`, GL ES, and
  AAudio.
- Asset loading: add an Android adapter for `/android_asset/`.
- Saves: keep `.saves`. Android sets the working directory to the app files
  directory, so the default root already resolves under app storage.
- Input and lifecycle: touch, a two-mode back button, suspend, and resume. A
  small karl2d patch adds the opt-in Escape mode.
- Tooling: `tools/setup-android.sh` using karl2d's SDK/NDK/Java setup.
- Commands: `make android` and `make android-run`.
- Docs: `docs/guides/platforms/android.md`.
- CI: build the APK on `ubuntu-latest`, then run an emulator job with
  `reactivecircus/android-emulator-runner`. Install with `adb`, launch, check
  logcat, capture a screenshot, and press Back.

**Files:** `Makefile`, `tools/game.mk`, `engine/asset_file*.odin`,
`engine/back_button*.odin`, `game/examples/main.odin`,
`game/android_probe/main.odin`, `tools/patches/0009-android-back-button.patch`,
`tools/setup-android.sh`, `tools/check-android-smoke.sh`,
`tools/check-android-probe.sh`, `docs/guides/platforms/android.md`,
`.github/workflows/gate.yml`.

**Done when:** the examples app builds an APK, installs on an emulator, starts,
and renders without a crash.

**Done:** The `android` job builds the examples APK for `x86_64` and runs it on
an API 30 `aosp_atd` emulator in
https://github.com/total-function/robi2d/actions/runs/48170774368. The smoke
script confirms a rendered frame, a pause and resume, and the Back button. The
job also builds and runs `game/android_probe`. The probe confirms APK asset
reads, saves under app storage, audio clip loading, touch, Escape from Back,
clean quit from Back, a known color pattern, and no leaked allocations in the
debug build. The job enables KVM before the emulator and allows software
emulation as a fallback. `tools/setup-android.sh` installs the SDK, NDK, and
Java into `vendor/karl2d/build_android/sdk`, which CI caches.

`engine/asset_file_android.odin` reads APK assets under `/android_asset`.
`engine.back_button_set_mode` defaults to `.Quit`; the examples opt into
`.Escape`, and patch `0009` adds the karl2d path. Saves keep the relative
`.saves` root, which resolves under the app files directory on Android. The
guide covers setup, ABIs, assets, saves, input, lifecycle, CI, and
troubleshooting.

`make gate`, `make android` for `examples` and `game_test`, and the web build
pass locally. The local machine has no KVM, so the emulator check ran in CI. A
physical arm64 device check stays open.

---

## Phase 19: Isometric tile support (P2)

**Problem:** `World_Map` assumes square tiles. Tile to pixel, pixel to tile, the
draw loop, the streaming range, and `ray_world_map` all treat a tile as a square
on screen. An isometric game cannot use the map API without a second
implementation.

**Entry criterion:** a game needs diamond tiles, or the examples need an
isometric scene. Met by the 2026-12-02 request for isometric support.

**Decisions:**

- Layout lives on `World_Map`. A separate helper module would create two
  coordinate systems, two render paths, and two streaming paths. One map type
  serves both layouts.
- `tile_size` is the tile width in pixels. Add `tile_height`; the zero value
  means `tile_size`. A 2:1 diamond sets `tile_height = tile_size / 2`.
- The tile anchor is the diamond top vertex. `world_map_tile_center` returns the
  actor anchor.
- Depth sorts by plane, then level. `World_Map_Depth` holds both. The plane is
  `tile.x + tile.y` in tile space, and a flat map leaves the level at 0. The game
  owns the two-pass sorted draw: ground tiles first, then props and actors. A
  scene-wide sorted renderer stays in phase 15.
- Ortho behavior does not change. `layout` defaults to `.Orthogonal` and
  `tile_height` defaults to `tile_size`.
- Isometric requires an even tile width, because the projection uses half the
  width.
- Dual grid and tile physics assert `.Orthogonal`. Silent wrong output is worse
  than a clear assert.

### 19.1 Layout and coordinates (M)

Add `World_Map_Layout` with `.Orthogonal` and `.Isometric`. Add `tile_height`
and `layout` to `World_Map_Config` and `World_Map`. `world_map_init` fills a
zero `tile_height` from `tile_size` and asserts an even width for iso. Branch
the coordinate procs on the layout. Add `world_map_tile_center`,
`world_map_tile_polygon`, `world_map_tile_depth`, and `world_map_depth_less`.
`World_Map_Depth` holds `plane` and `level`.

**Files:** `engine/world_map.odin`, `engine/world_map_test.odin`,
`docs/reference/api_index.md`.

**Depends on:** none.

**Done when:** ortho tests pass unchanged, iso round trips cover positive,
negative, and edge tiles, and the polygon and depth sort have tests.

### 19.2 View range and streaming (S)

Add `world_map_visible_tile_range`. In iso, multiply the logical screen size by
`camera.camera_scale`, project the four corners through
`camera_screen_to_world`, invert them, and pad the result by one tile. Change
the load and drop helpers to take a tile range. `world_map_update` picks the
range by layout.

**Files:** `engine/world_map.odin`, `engine/world_map_test.odin`.

**Depends on:** 19.1.

**Done when:** the ortho range matches `camera_visible_tile_range`, the iso
range covers every diamond that touches the view, and streaming loads and drops
the same chunks as a manual range across a chunk edge.

### 19.3 Tile render (M)

Branch `world_map_render_draw_plain`, `world_map_render_draw_animated`, and
`world_map_render_draw_chunk_borders`. Iso draws anti-diagonals, so a tile in
front is painted after a tile behind it. Both layouts draw at
`world_map_tile_to_pixel_vec`. `world_map_render_draw_dual_grid` asserts
`.Orthogonal`.

**Files:** `engine/world_map_render.odin`, `engine/world_map_render_test.odin`,
`tests/integration/`.

**Depends on:** 19.1, 19.2.

**Done when:** an iso draw queues every visible tile once in back-to-front
order, a test checks the order, chunk borders follow the projection, and the
dual grid asserts.

### 19.4 Raycast (M)

Walk `ray_world_map` in tile space. Convert the ray origin and endpoint with the
layout inverse, run the DDA in tile units, and convert the hit point and edge
normal back to world pixels.

**Files:** `engine/raycast.odin`, `engine/raycast_test.odin`.

**Depends on:** 19.1.

**Done when:** a ray between the same two tile centers hits the same tiles in
both layouts, `Ray_Hit.distance` stays in world pixels, and a negative tile case
passes.

### 19.5 Isometric example (M)

Add `Iso_Town` to the examples app. It has a 32 by 32 map, a ground layer, props
stored as game entities, a hover highlight, tile-by-tile movement, and a
following camera. Diamond tiles are built in code like the platformer in-code
atlas, so the asset pack does not change. Add a scripted scenario.

**Files:** `game/examples/iso_town_scene.odin`,
`game/examples/iso_town_world.odin`, `game/examples/iso_town_test.odin`,
`game/examples/example_game.odin`, `game/examples/example_play.odin`,
`game/examples/scenarios/iso_town_walk.json`, `docs/examples/iso_town.md`,
`docs/examples/README.md`.

**Depends on:** 19.1 to 19.4.

**Done when:** the actor walks behind and then in front of a tree, a click on a
diamond edge picks the right tile, and `make test-game GAME=examples` and
`make check-play` pass.

### 19.6 Docs and API index (S)

Write the isometric recipe. It covers the layout config, the art origin rule,
the two-pass sorted draw, tile-space logic, and the limits. Regenerate the API
index.

**Files:** `docs/recipes/isometric.md`, `docs/start_here.md`,
`docs/reference/api_index.md`, `docs/plans/backlog.md`.

**Depends on:** 19.5.

**Done when:** every new public proc appears in the API index, a reader can
build a flat iso scene from the recipe alone, and the limits for the later
phases are stated in the recipe.

**Next:** phases 20 to 22 add elevation, terrain physics, and the staggered,
rotated, and dual-grid views. Phase 19 ships the flat diamond first.

---

## Phase 20: Elevation and cliffs (L)

**Problem:** Phase 19 gives one flat plane. A raised plaza, a bridge, or a cliff
cannot be drawn, picked, or walked. The projection, the depth sort, and the
raycast all assume one height.

**Entry criterion:** a game needs height differences, or a level design shows a
raised area.

**Decisions:**

- Height is map data. `World_Map` stores one height per tile position per chunk.
  Layers keep the visuals.
- Height is allocated lazily on the first `world_map_set_height`, so a flat map
  pays no memory.
- `height_step` is the screen pixels per level and defaults to `tile_height`. One
  level moves the anchor up by one diamond height.
- Depth is `(plane, level)`. The `World_Map_Depth` from phase 19 uses its `level`
  field. A flat map leaves it at 0.
- Picking tests the top face and the two visible wall faces from `max_height`
  down. A click returns the tile that owns the hit surface and the level.
- A column draws as ground, visible wall faces, then the top. A face is visible
  only when the neighbor is lower.
- `world_map_tile_to_pixel` adds the height offset. The anchor stays the top
  vertex of the top face.
- `world_map_tile_polygon` returns the top face. Add
  `world_map_tile_face_polygon` for a side face.
- Render options gain `left_walls` and `right_walls` arrays indexed by tile type,
  in a new `Elevated_Draw_Options`.
- Very tall columns can overlap a nearer base. Keep towers as sprites. The recipe
  states the limit.
- `max_height` is stored on the map for culling and picking bounds.

### 20.1 Height storage and projection (M)

Add `has_heights`, `max_height`, and `height_step` to the map and config. Add
`world_map_set_height`, `world_map_get_height`,
`world_map_tile_height_pixels`, and `world_map_tile_face_polygon`.
`world_map_tile_to_pixel` adds the height offset. Chunk load and unload carry the
heights. Expand the visible range on the -x and -y side by `max_height`, because
a tall column reaches into the view above its base.

**Files:** `engine/world_map.odin`, `engine/world_map_test.odin`,
`docs/reference/api_index.md`.

**Depends on:** 19.1, 19.2.

**Done when:** a tile round trips at heights 0, 1, and 4, a negative tile works,
a chunk keeps its heights across unload and load, and the visible range includes
a tall column whose base is off screen.

### 20.2 Height-aware picking and depth (M)

Add `world_map_pick_tile(world_map, world_position) -> (tile, level, found)`. It
tests tops and visible faces from `max_height` down. Extend `World_Map_Depth`
and `world_map_depth_less` to sort by plane, then level.

**Files:** `engine/world_map.odin`, `engine/world_map_test.odin`.

**Depends on:** 20.1.

**Done when:** a click on a raised top returns its level, a click on a wall face
returns the wall's tile, and two columns on the same plane sort by level.

### 20.3 Cliff faces and draw order (M)

Add `Elevated_Draw_Options` with `left_walls` and `right_walls`. Extend the plain
draw to draw ground, visible faces, and the top per diagonal. A face is skipped
when the neighbor is at or above the height. An unloaded neighbor counts as
height 0, so a streamed edge draws its faces.

**Files:** `engine/world_map_render.odin`, `engine/world_map_render_test.odin`,
`tests/integration/`.

**Depends on:** 20.1.

**Done when:** a one-level cliff draws two faces, a two-level cliff draws stacked
faces, a flat map draws no faces, and the order is ground, walls, top.

### 20.4 Height-aware raycast (M)

Walk columns in tile space. Test the top plane and the two visible wall planes.
Return the nearest hit, with the normal in world space.

**Files:** `engine/raycast.odin`, `engine/raycast_test.odin`.

**Depends on:** 20.1.

**Done when:** a ray hits a cliff face, a ray passes over a low tile and hits a
tall tile behind it, and the normal faces the ray.

### 20.5 Elevated example (S)

Extend `Iso_Town` with a raised plaza and stairs. Update the scenario and the
docs page.

**Files:** `game/examples/iso_town_world.odin`,
`game/examples/iso_town_scene.odin`, `game/examples/iso_town_test.odin`,
`game/examples/scenarios/iso_town_walk.json`, `docs/examples/iso_town.md`,
`docs/recipes/isometric.md`.

**Depends on:** 20.1 to 20.4.

**Done when:** the actor walks up a stair, the plaza shows its side faces, and a
click picks the plaza or the wall correctly.

---

## Phase 21: Isometric terrain physics (L)

**Problem:** `physics_collide_tiles` and `Physics_Terrain` build AABBs from
`tile_size`. On an iso map, the floor is a diamond and a cliff is a vertical
face. Square contacts do not match the diamond floor.

**Entry criterion:** a game needs physics bodies on an iso map.

**Decisions:**

- Physics runs in projected space. That is the space the sprites occupy, so a
  resting body looks right.
- Terrain contacts are built on demand from the map around each body. Do not add
  a static body per tile.
- Rigid bodies collide with diamond polygons. Soft particles use the closest
  point on a diamond edge.
- Cliff faces are vertical polygons for rigid bodies and edges for soft
  particles.
- `Physics_Terrain` stays ortho. Only the `World_Map` path gains iso.
- Friction and restitution still come from the game tile callback.

### 21.1 Rigid diamond terrain (M)

Add the diamond contact query for rigid bodies. Reuse the polygon contact path.

**Files:** `engine/physics_rigid.odin`, `engine/physics.odin`,
`engine/physics_rigid_test.odin`, `docs/guides/physics.md`.

**Depends on:** 19.1.

**Done when:** a box rests on a diamond floor, a ball rolls down a diamond ramp,
and a body at a tile edge does not catch.

### 21.2 Soft diamond terrain (M)

Add the diamond closest-point contact for soft particles.

**Files:** `engine/physics_soft.odin`, `engine/physics.odin`,
`engine/physics_soft_test.odin`, `docs/guides/physics.md`.

**Depends on:** 19.1.

**Done when:** cloth drapes over a diamond edge, a blob rests on a diamond floor,
and the contact count is stable.

### 21.3 Cliff and stair contacts (M)

Add the vertical face contacts. This needs the phase 20 heights.

**Files:** `engine/physics_rigid.odin`, `engine/physics_soft.odin`,
`engine/physics_rigid_test.odin`, `engine/physics_soft_test.odin`.

**Depends on:** 20.1, 21.1, 21.2.

**Done when:** a box slides down a cliff face, a ball bounces off a wall, and a
body on stairs does not fall through a step.

### 21.4 Physics example and docs (S)

Extend `Iso_Town` with a crate, a ramp, and a soft body. Update the physics
guide.

**Files:** `game/examples/iso_town_scene.odin`, `docs/guides/physics.md`,
`docs/recipes/isometric.md`.

**Depends on:** 21.1 to 21.3.

**Done when:** the step stays under the frame budget and the example shows a
rigid and a soft body on the terrain.

---

## Phase 22: Isometric view variants (L)

**Problem:** Phase 19 has one diamond view. A game may need rectangular screen
bounds, four view sides, or smooth tile transitions.

**Entry criterion:** a game needs one of the three variants.

**Decisions:**

- Staggered is a third layout value, not a replacement. It keeps diamond art.
- The view rotation is a map setting, so picking, physics, and draw order use the
  same axes. It is not `camera.rotation`, which would turn a 2:1 diamond into a
  1:2 diamond.
- Dual grid draws one diamond per shared corner and keeps the 4-bit mask. It
  needs a new 4x4 iso tileset.
- Dual grid on cliffs falls back to per-tile tops. Blending across a height step
  is not supported.

### 22.1 Staggered layout (M)

Add `.Isometric_Staggered`. Offset odd rows by half a tile. Sort by row, then
level, then x. Draw the chunk outline as a stepped edge.

**Files:** `engine/world_map.odin`, `engine/world_map_render.odin`,
`engine/world_map_test.odin`, `engine/world_map_render_test.odin`.

**Depends on:** 19.1 to 19.3.

**Done when:** odd and even rows round trip, negative rows work, the draw order
is row-major, and the chunk outline covers the staggered chunk.

### 22.2 Quarter-turn view rotation (M)

Add a view enum on the map. Permute the tile axes before projection. Use the same
permutation in picking, depth, and raycast. Heights stay vertical.

**Files:** `engine/world_map.odin`, `engine/raycast.odin`,
`engine/world_map_render.odin`, `engine/world_map_test.odin`,
`engine/raycast_test.odin`.

**Depends on:** 19.1, 19.4, 20.1.

**Done when:** a tile round trips at all four views, the sort changes with the
view, a click maps to the same logical tile, and the example documents the
four-direction art rule.

### 22.3 Isometric dual grid (M)

Draw a diamond per shared corner, compute the mask from the four logical tiles,
and add an iso mask table when the art orientation needs it. Keep the ortho
path.

**Files:** `engine/world_map_render.odin`, `engine/dual_grid.odin`,
`engine/world_map_render_test.odin`, an asset source, and the examples pack.

**Depends on:** 19.3.

**Done when:** the corner mask matches the four tile fills, the draw order is
correct, and the example shows a blended path.

---

## Order

| Order | Track | Depends on | Priority |
|---|---|---|---|
| 1 | 18.3 macOS | 18.1 | P1 |
| 2 | 18.4 Android | 18.1 | P1 |
| 3 | 19.x Isometric tile support | none | P2 |
| 4 | 20.x Elevation and cliffs | 19.x | P2 |
| 5 | 21.x Isometric terrain physics | 20.x | P2 |
| 6 | 22.x Isometric view variants | 19.x; 20.x for 22.2 | P3 |
| 7 | 9.2 SAT if needed | 9.1 | P1 |
| 8 | 11.x Assets | game need | P2 |
| 9 | 12.x UI | game need | P2 |
| 10 | 14.2 Browser screenshots | game need | P2 |
| 11 | 14.3 Offscreen capture | none | P2 |
| 12 | 15.x Scene graph and prefabs | game need | P3 |
| 13 | 16.x ECS | game need | P3 |

Done: 9.1, 9.3 to 9.20, 10.1, 10.2, 12.1, 13.1 to 13.8, 14.1, 17.1 to 17.6,
18.1, and 18.2.

## Decision log

- 2026-11-07: 9.4 is complete. It started as a bike-first slice because the
  Trials example needed a real chassis, wheel joints, and weight transfer. It
  now also has two-point polygon contact manifolds for box stacks, one-way soft
  to rigid coupling for cloth on a box, and a rigid body toggle in the physics
  demo.

- 2026-11-07: An XPBD rigid spike passed. It stacks six boxes, holds a revolute
  anchor, and turns wheel spin into rolling. The spike led to 9.5, which moves
  the rigid solver onto XPBD behind the `Physics_World` facade. The public API
  did not change. See `docs/archive/xpbd_rigid_spike.md`.

- 2026-11-07: 9.5 is complete. `engine/physics_rigid.odin` replaces sequential
  impulses with predicted poses, position constraints, and velocity recovery.
  The rigid tests, the Trials bike, and the physics demo pass. Coupling is now
  two-way and sequential.

- 2026-11-07: 9.6 is complete. `Physics_World` is the only public physics type.
  `physics_world_step` runs one substep loop for soft and rigid bodies and
  solves coupling inside each substep. Public names no longer carry XPBD or a
  separate rigid world.

- 2026-11-07: 9.7 is complete. Dynamic rigid bodies use a spatial hash and a
  bounding-circle test. Static bodies test each dynamic body. The measured step
  cost fell from 24 ms to 8.6 ms at 100 bodies and from 341 ms to 20 ms at 400.

- 2026-11-07: 9.8 is complete. Dynamic bodies sleep after a quiet period and
  wake on impulse, moving contact, moving joint partner, or soft coupling. A
  settled 400-body scene fell from 20 ms to 2.4 ms per step.

- 2026-11-07: 9.9 is complete. The step raises its substep count when a fast
  rigid body would move more than half the smallest shape feature. The count is
  capped at 64. A fast circle no longer crosses a thin wall in one step.

- 2026-11-07: 9.10 is complete. Soft bodies sleep after a quiet period and wake
  on a particle move, a moving contact, coupling, or `physics_soft_wake`. A
  settled 20x20 cloth fell from 16.1 ms to 0.56 ms per step.

- 2026-11-07: 9.11 is complete. Edge-particle contacts use the particle spatial
  hash, and edge-edge pairs skip same-body checks unless self-collision is on.
  Awake 20x20 cloth fell from 16.1 ms to 2.7 ms per step.

- 2026-11-07: 9.12 is complete. Self-collision sorts edge AABBs on x and sweeps
  the overlap. A compressed 20x20 cloth fell from 110 ms to 33.6 ms per step.
  An edge spatial hash measured 126 ms and was replaced by the sweep.

- 2026-11-07: 9.13 is complete. Small static rigid bodies use a spatial hash;
  very large statics stay linear. A level with 100 platforms and 100 dynamic
  boxes fell from 6.7 ms to 3.4 ms per step.

- 2026-11-07: 9.14 is complete. Large static boxes sweep against sorted dynamic
  boxes. A level with 100 large platforms and 100 dynamic boxes fell from
  7.5 ms to 3.8 ms per step.

- 2026-11-07: A two-point edge-edge manifold was implemented and measured. On a
  resting blob stack it reduced horizontal drift from 0.59 px to 0.43 px but
  raised vertical jitter from 2.1 px to 3.1 px. It was not enabled. The
  single-point resolver stays.

- 2026-11-07: 9.15 is complete. Soft bodies form contact islands with one sleep
  timer, and waking any member wakes the island. A squeezed blob pair slept
  after 150 steps.

- 2026-11-07: 9.16 is complete. Fast dynamic circles sweep against static
  shapes before the substep loop. A 60000 px/s bullet stops at a thin wall
  instead of tunneling through it.

- 2026-11-07: 9.17 is complete. The sweep uses relative motion for dynamic
  targets and applies an inelastic impulse to both bodies. A 60000 px/s bullet
  stops at a thin moving box.

- 2026-11-07: 9.18 is complete. `physics_rigid_add_chain(..., closed = true)`
  adds a closing segment and two-sided contacts. A box rests inside a closed
  loop without falling through.

- 2026-11-07: 9.19 is complete. Fast polygons use a bounding-circle sweep. A
  60000 px/s box stops at a thin wall instead of tunneling through it.

- 2026-11-07: 9.20 is complete. Fast polygon against polygon uses swept SAT.
  A grazing box passes and a head-on box stops. Polygon against circle or chain
  keeps the bounding circle.

- 2026-11-07: Shape matching comes before a rigid body layer. It fits one
  rotation per body and keeps the soft solver, contacts, and body handles. It
  does not add mass or inertia, so a stack still needs the rigid layer later.
- 2026-11-07: Batch state is a read-only getter. `VERTEX_BUFFER_MAX` stays a
  compile-time limit because a runtime size touches the CPU buffer and every
  backend GPU buffer.
- 2026-11-07: Shader errors are a vendor patch, not an engine workaround. The
  backends copy their log into `Render_Backend_State`, so D3D11, GL, and WebGL
  share one path and the engine can show real compiler text.
- 2026-11-07: Blob edge contacts use an inside test as well as particle-edge and
  edge-edge contacts. Parallel polygon edges can overlap without crossing, so a
  distance-only edge test leaves a gap. The circle stays a broad-phase test.
- 2026-11-07: The phase 5 to 8 plan is archived in
  `docs/archive/roadmap_phase_5_8.md`. The active plan restarts at phase 9.
- 2026-11-07: 2D SAT is cheap and returns the minimum translation vector. EPA is
  not needed in 2D. Try blob edge contacts before SAT.
- 2026-11-07: Hard bodies are a separate layer. Use shape matching for stiff
  blobs first. Add a rigid body layer only when a game needs boxes or planks.
  Affine body dynamics and a unified soft and rigid solver are deferred.
- 2026-11-07: Add shader error diagnostics as a vendor patch. Add a read-only
  batch state query only if a renderer needs it. Do not make
  `VERTEX_BUFFER_MAX` a runtime option without a game need.
- 2026-11-07: The asset pipeline waits for a visible load stall. A loading screen
  covers the first version of most games.
- 2026-11-07: Scene graph, prefabs, and ECS wait for `Object_Pool` to fail a real
  query. Prefabs depend on the scene graph and the save format.
- 2026-11-10: The asset authoring pipeline uses Odin tools and text sources.
  M0 and M1 are complete. The plan and remaining milestones are in
  `docs/archive/asset_pipeline.md`.
- 2026-11-14: M6 is complete. The pipeline has source schemas, recipes, an
  agent workflow guide, web load and audio duration budgets, pivot data, and
  animation strips. M6.1 hardened the SF2 parser and the asset CLI flags.
- 2026-11-15: The asset pipeline uses a system SoundFont package. The repository
  no longer fetches fonts or ships their license text.
- 2026-11-16: A docs audit checked every open item against the code. 13.2 is
  done because no engine proc calls `panic` on bad input; 12.1, 9.1, 9.3, 10.1,
  10.2, 13.1, and 13.4 now carry a Done note. The backlog moved panic-free
  defaults, return value docs, the vet gate, and the `UI_Real` alias to Done.
  The status list and order table were refreshed.
- 2026-11-16: The build-time pack manifest is not a runtime manifest.
  `asset_cache` still has no manifest loader, reload path, or worker, so phase 11
  stays open. The phase text now says this.
- 2026-11-16: 13.7 is complete. `Object_Pool`, `Scene`, and `Scene_Manager` carry
  `// Use:` examples, and the architecture guide lists imports for all 95
  non-test files. 13.3 is partly done: the allocator audit is complete, and the
  parameter order and boolean rules remain.
- 2026-11-16: Integration tests use `KARL2D_PLATFORM=nil` with the nil render
  and audio backends. A test-owned platform state covers the window and screen
  calls, including a `ui_render` draw. They no longer need a display.
- 2026-11-16: The allocator audit found two latent defects. The tracker is
  freed with the wrong allocator for a custom backing, and `save_path` does not
  free the env clone for a heap allocator. They are track 13.8.
- 2026-11-23: 13.8 is complete. The tracker comes from `backing`, and
  `save_path` frees the `ROBI2D_SAVE_ROOT` clone with the caller allocator. Both
  have regression tests. The status list, order table, and allocator audit were
  refreshed.
- 2026-11-24: 13.3 is complete. `docs/guides/coding.md` section 4 defines the
  parameter order and boolean parameter rules, and public two-state options use
  named enums.
- 2026-11-24: 13.5 is complete. The Debug overlay draws world hitboxes, shows
  draw and batch counts, and adds `Scenes` (arena usage and force switch) and
  `Perf` (frame-time histogram and `Debug_Watch_List`) tabs.
- 2026-11-24: 13.6 is complete. `Gif_Recorder` encodes animated GIF89a files in
  pure Odin, F3 in `game_test` writes `shots/capture_<n>.gif`, and
  `--shot-frames` supports both `.gif` animations and numbered PNG sequences.
  `Game_Repro_State` saves and reloads the shared game state, camera, and active
  scene. Phase 13 is complete.
- 2026-12-02: The karl2d `beta-2026-12` sync merged at `cab9883`. Adopt the
  remaining API in phase 17 before platform work. Precompiled shaders are
  optional, and runtime compilation stays the default. The built-in shaders
  stay as source because karl2d compiles its default shader at init.
- 2026-12-02: Platform work is phase 18. Windows uses MSYS2 UCRT64. Android uses
  an emulator in CI. The gate stays headless and needs no Xvfb. Linux screenshot
  checks are a separate optional job if wanted.
- 2026-12-02: Isometric support is phase 19. Layout lives on `World_Map`, not in
  a separate helper module, so one coordinate API, one render path, and one
  streaming path serve both layouts. The first cut is the flat 2:1 diamond.
  Elevation, tile physics, staggered layout, view rotation, and dual grid stay
  out of phase 19 and are planned in phases 20 to 22.
- 2026-12-02: Elevation, terrain physics, and the iso view variants are phases
  20 to 22. `World_Map_Depth` carries a level from 19.1, so phase 20 does not
  change the depth API. Flat iso ships first, then height, then physics, then the
  variants.
- 2026-12-02: The order table puts Karl2D adoption and CI first, then the
  isometric phases, then 9.2. CI covers Windows, macOS, and Android. Karl2D and
  CI are the P1 unblockers, the isometric work is the active request, and 9.2 is
  conditional, so it waits.
- 2026-12-03: 17.6 is done. The Wayland trailing-comma fix and the shader error
  getter are draft pull requests upstream (#344 and #345). The local patches
  stay until a karl2d tag includes both fixes. Phase 17 is complete.
- 2026-12-03: The null platform is renamed to nil to match karl2d pull request
  #341. The define is now `KARL2D_PLATFORM=nil` and the file is
  `platform_nil.odin`. The local patch keeps the name until a karl2d tag
  includes the platform.
- 2026-12-04: CI starts with 18.1. The workflow uses `pull_request`, a
  read-only token, no secrets, SHA-pinned actions, CODEOWNERS, and Dependabot.
  `make ci` runs the full gate plus the headless run and web smoke on Linux.
  macOS and Windows run narrower subsets until 18.3 and 18.2.
- 2026-12-04: 18.1 is done. All three jobs pass on run 47416240595. macOS needs
  `licenses/` instead of `license/` because APFS is case-insensitive, and the
  API index check now ignores CRLF so Windows checkouts pass.
- 2026-12-04: 18.2 runs the full gate, a headless run, and the web check on
  Windows. The Odin Windows archive ships `wasm-ld.exe`, and the Makefile adds
  it to `PATH`. The assetlib OGG tests use a fake encoder built from
  `tests/fake_ffmpeg.odin`, so they keep the child-process boundary without a
  shell script or a C compiler. `make assets` and `check-assets-repro` still
  need a SoundFont, so the Windows gate runs `check-assets` only. The manual
  `make run` check stays open until a Windows host is available, and a
  screenshot job waits because karl2d asks for a hardware D3D11 device.
- 2026-12-04: 18.2 is done. The Windows job passes the full gate, a headless
  run, and the web check on run 47438486700. The first runs found path
  separator bugs in `asset_build`, a `file://` fetch failure in
  `tools/robi2d.sh`, and an `ETXTBSY` race in the test fake encoder. The manual
  `make run` check stays open.
