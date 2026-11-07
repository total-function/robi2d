# Repair roadmap: phases 5 to 8 (archive)

> This plan is complete. Phases 5 to 8 landed and the gate is green.
> Active work moves to `docs/plans/roadmap.md`.
> This file is a record. Do not add new work here.

> Phases 0 to 4 are done and live in `docs/archive/phase_plan.md`.
> This file plans the repair work that follows: phases 5 to 8.
> Phase 5 fixes defects. Phase 6 keeps the docs true. Phase 7 raises test
> coverage. Phase 8 is the feature backlog, scheduled by game need.

## Status

- Phase 5 is done. All eight tracks landed.
- Phase 6 is done. The tracking docs match the code again.
- Phase 7 is done. All three test tracks landed.
- Headless mode landed: a null karl2d platform, nil backends, and `make headless`.
- Visible-window screenshots landed: `make screenshot` and `--shot`.
- Runtime refactor landed: `engine_runtime/`, nested desktop wrappers,
  `engine_start`, the `time.*` split, and the starter template.
- `make check`, `make test`, `make fmt`, and `make SDL3=1 check` pass.
- Phase 8 is done except track 8.1 and a few sub-items. Tracks 8.2 to 8.11
  landed. Track 8.1 waits for a game need, because its entry criterion is not
  met.
- Open Phase 8 sub-items: the 8.6 uniform introspection and sprite batch state
  queries, the 8.9 microphone, the 8.10 polygon blob contacts, the 8.7
  `Draw_Options`, the 8.5 framed minimap widget, theme hot reload, and UI
  animation.

## Rules

- The gate is `make check`, `make test`, and `make fmt`. A track is ready to
  start when it names its files, its dependencies, and a done condition with a
  test. A track is done when all three commands pass and the docs match the
  code.
- One commit per track sub-item, the same rule as `docs/archive/phase_plan.md`.
- Put a regression test in the same commit as the fix.
- Update `docs/plans/backlog.md` in the same commit when a checkbox changes.
- Do not add CI. The gate stays local.

## Summary

| Phase | Focus | Priority | Status |
|---|---|---|---|
| 5.1 | Green gate and vendor hygiene | P0 | done |
| 5.2 | UI input and layout correctness | P0 | done |
| 5.3 | Asset cache safety | P0 | done |
| 5.4 | World map streaming and bounds | P0 | done |
| 5.5 | Physics contacts | P1 | done |
| 5.6 | Render and audio lifetime | P1 | done |
| 5.7 | Input serialization and camera spaces | P1 | done |
| 5.8 | Demo defects | P2 | done |
| 6 | Docs truth | P1 | done |
| 7.1 | UI widget tests | P1 | done |
| 7.2 | Engine unit test gaps | P1 | done |
| 7.3 | Test harness cleanup | P2 | done |
| 8.1 to 8.11 | Backlog by game need | P2 to P3 | 8.2 to 8.11 done or partly done; 8.1 open |

Phase 5 is ordered by risk. Tracks 5.1 to 5.4 block a release. Tracks 5.5 to
5.8 are correctness fixes that can land in any order after 5.1.

## Phase 5: Defects (P0 to P2)

> The line numbers and file refs in this section are from when each track was
> written. The fixes and tests are in the code.

### 5.1 Green gate and vendor hygiene (P0)

**Problem:** `make check` is red on Linux. The vet flags reach
`vendor/karl2d/platform_linux_window_wayland.odin:633-634`, which has a trailing
comma before `)`. Fewer gates run on macOS, so the failure stayed hidden. The
repo also has three unformatted integration test files, `tests/` is outside
both the fmt and vet gates, the dev container cannot run the SDL3 gate, and
`tools/sync_vendor.sh` silently drops the local karl2d patch.

**Tasks:**

1. Remove the two trailing commas in the Wayland listener. Keep the change as a
   patch file under `tools/patches/` and apply it from `tools/sync_vendor.sh`.
   Record it in `docs/vendor/karl2d_changes.md`.
2. Move the macOS Command-key patch into `tools/patches/` too, so a vendor sync
   cannot drop it.
3. Add `tests/` to the `make fmt` paths and format the three test files.
4. Add a `check-tests` target that runs `odin check tests/integration
   -no-entry-point` with the same vet flags, and call it from `make check`.
5. Add `SDL3-devel` and `pkgconf-pkg-config` to `Containerfile.dev`.
6. Free the intentional allocation in `engine/debug_test.odin` after the
   assertion, so `make test` stops printing a leak warning.

**Files:** `vendor/karl2d/platform_linux_window_wayland.odin`,
`vendor/karl2d/platform_mac.odin`, `tools/sync_vendor.sh`, `tools/patches/`,
`Makefile`, `Containerfile.dev`, `engine/debug_test.odin`,
`docs/vendor/karl2d_changes.md`, `docs/guides/coding.md`.

**Depends on:** none. Start here.

**Done when:** `make check`, `make test`, and `make fmt` pass on Linux. After a
`tools/sync_vendor.sh` run, the gate still passes and both local patches are
present. `make SDL3=1 check` passes inside the dev container.

### 5.2 UI input and layout correctness (P0)

**Problem:** The UI drops or misroutes clicks, and several widgets do not match
their docs.

**Tasks:**

1. `ui_widgets.odin:120`: take focus on `mouse_over && mouse_pressed`, not on
   the previous frame's `hover_id`. Clear a stale `hover_id` when a widget loses
   hover. Add a test that presses in the same frame the pointer enters.
2. `ui_containers.odin:305`: make `ui_modal` really modal. Store the modal
   container on `UI_Context`, reject hover and focus for other roots, clear
   focus when it opens, and draw a full-screen dim rect. Add `.NO_CLOSE`.
3. `ui_containers.odin:320`: lay modal buttons in one row with one `-1` width
   per button.
4. `ui_engine.odin:193`: clear `key_down_bits`, `mouse_down_bits`, `focus_id`,
   and `hover_id` on `Event_Window_Unfocused`, so held input cannot stick.
5. `ui_engine.odin:203`: keep wheel input in `f32`, multiply by a line height,
   and handle `Event_Mouse_Wheel_Horizontal`.
6. `ui_layout.odin:155`: stop writing `ctx.style.spacing` in `ui_layout_grid`.
   Clamp the widths slice to `UI_MAX_WIDTHS`.
7. `ui_core.odin:226`: `_ui_pool_init` must not index `-1`. Fall back to index 0
   or refuse the entry when every slot was used this frame.
8. `ui_widgets.odin:433`: keep the old value when `_ui_parse_real` fails.
9. `ui_containers.odin:159`: apply the drag and resize delta before the window
   rect is copied for drawing, so the window does not trail the cursor.
10. `ui_widgets.odin:731`: center the default toast rect at draw time.
11. `game/game_test/debug_overlay.odin:61`: draw the overlay from the game
    loop, so F12 works in every scene.

**Files:** `engine/ui_widgets.odin`, `engine/ui_containers.odin`,
`engine/ui_engine.odin`, `engine/ui_layout.odin`, `engine/ui_core.odin`,
`engine/ui_widgets_test.odin`, `game/game_test/debug_overlay.odin`,
`game/game_test/game.odin`.

**Depends on:** 5.1.

**Done when:** the new tests pass. By hand, check a fast click on a button, a
modal over the Settings window, wheel and trackpad scroll, a window drag, an
800x600 and a 1920x1080 toast, and F12 in the Physics and Start scenes.

### 5.3 Asset cache safety (P0)

**Problem:** `delete_key` hashes a path after the path is freed, so the erase
can miss. The entry then owns freed memory. A later release or destroy frees it
again. The cache key also ignores load options, so two loads with different
options share one resource.

**Tasks:**

1. `asset_cache.odin:258`: call `delete_key` before freeing `entry.key.path`.
2. Add the load options to `Asset_Cache_Key`, or reject a repeat load whose
   options differ and log it. Cover texture options and shader layouts.
3. Add tests for release twice, destroy with live entries, and an
   option-mismatch load.

**Files:** `engine/asset_cache.odin`, `engine/asset_cache_test.odin`,
`docs/guides/assets.md`.

**Depends on:** 5.1.

**Done when:** a doubled release fails cleanly, a destroy frees each entry once,
and an option mismatch does not return the wrong resource.

### 5.4 World map streaming and bounds (P0)

**Problem:** A dropped chunk is zeroed on reuse, and the demo loads the JSON map
only once. Walk past the unload ring and back, and the tiles are gone. A bounded
map also trusts an assert for its extent, and asset positions skip the check.
Negative pixel positions truncate toward zero before tile conversion.

**Tasks:**

1. Add a per-chunk load callback that `_world_map_ensure_chunk` calls after it
   allocates a chunk. A reused chunk stays cleared, so the callback owns the
   contents. Add a `chunk_filter` option to the asset loader, so the demo can
   refill one chunk from the JSON.
2. Make `world_map_set` reject a position outside `World_Map_Extent` at run
   time. Make `world_map_asset_load` warn and skip such positions.
3. Floor `Vec2` positions before `world_map_pixel_to_tile` in the demo, or add a
   `Vec2` overload that floors inside the engine.
4. Add a regression test: load a map, stream a chunk out and back, check the
   tiles. Add an out-of-extent asset test.

**Files:** `engine/world_map.odin`, `engine/world_map_asset.odin`,
`engine/world_map_test.odin`, `engine/world_map_asset_test.odin`,
`game/game_test/world_scene.odin`, `docs/plans/backlog.md`.

**Depends on:** 5.1.

**Done when:** the World demo keeps its tiles after a long walk, a bounded map
cannot allocate an out-of-extent chunk, and negative positions map to the right
tile.

### 5.5 Physics contacts (P1)

**Problem:** Blob contacts are resolved twice, blob velocity response ignores
mass, a zero delta time can produce NaN, and the demo can drag pinned particles.

**Tasks:**

1. Weight the blob-to-blob velocity impulse by inverse mass, the same way the
   position correction is weighted.
2. Skip blob bodies in `xpbd_solver_collide_particles`, or skip blob pairs and
   let the circle pass own them. Keep point and cloth contacts unchanged.
3. Return early from `xpbd_solver_step` when `delta_time <= 0`.
4. Skip pinned particles (`inverse_mass == 0`) in the demo's particle pick.
   Reject `inverse_mass == 0` in `xpbd_body_set_particle_position` as well.
5. Filter broad-phase candidates against the current particle position, and
   rebuild the hash before the pinned pass, so a pushout in the same call is
   seen.
6. Add tests for momentum exchange between two blobs of different size, a zero
   delta time, and a pinned particle.

**Files:** `engine/xpbd.odin`, `engine/xpbd_test.odin`,
`game/game_test/physics_scene.odin`, `docs/guides/physics.md`.

**Depends on:** 5.1.

**Done when:** a large blob pushes a small one without the small one gaining
speed, a zero step leaves the solver finite, and the pinned cloth row cannot be
dragged.

### 5.6 Render and audio lifetime (P1)

**Problem:** The shader loader frees the fragment source before the compile
call. The scene manager can hand out a pointer into a growable map. The texture
atlas leaks on a second init and accepts a second destroy. Audio stream
wrappers call karl2d with a zero handle.

**Tasks:**

1. `shader.odin:45`: move the fragment-source `defer` to proc scope, or free
   both sources after `shader_load_from_bytes`.
2. `scene_manager.odin:55`: store `current_scene_id` and resolve the pointer at
   each use, or assert that no scene is added after the first switch. Clear
   `current_scene`, `pending_scene`, and the accumulator in `destroy`.
3. `texture_atlas.odin:124`: destroy the old texture in `texture_atlas_init`.
   Clear `texture_atlas.texture` in `texture_atlas_destroy`.
4. `audio_stream.odin:50`: return early when `stream.handle ==
   AUDIO_STREAM_NONE` in every wrapper.
5. `engine_sdl3/engine_sdl3.odin:315`: normalize the trigger axis before the
   `0.5` compare.
6. `world_map_asset.odin:54`: parse into a temporary arena, or destroy the JSON
   value with a `defer`.
7. Document the unit on the camera helpers, or make them accept logical pixels
   consistently. Handle `Event_Window_Scale_Changed` in
   `_camera_handle_screen_resize`.

**Files:** `engine/shader.odin`, `engine/scene_manager.odin`,
`engine/texture_atlas.odin`, `engine/audio_stream.odin`,
`engine_sdl3/engine_sdl3.odin`, `engine/world_map_asset.odin`,
`engine/camera.odin`, plus tests.

**Depends on:** 5.1.

**Done when:** the new lifetime tests pass under a real allocator, a second init
and destroy is safe, and a missing stream logs nothing.

### 5.7 Input serialization and camera spaces (P1)

**Problem:** A saved binding loses `direction` for keyboard and mouse, and mouse
modifiers. A camera binding saved with `direction = -1` comes back reversed. The
mouse world position is also computed before the camera moves.

**Tasks:**

1. Encode and parse `direction` for keyboard and mouse in
   `input_binding_to_string` and `input_binding_from_string`.
2. Encode and parse mouse `required_modifiers`, the same as keyboard modifiers.
3. Add a round-trip test with `direction = -1`, mouse modifiers, gamepad axes,
   and opposite axis directions.
4. Convert the mouse to world space on demand with `mouse_get_world_position`
   after `camera_update`. Update `docs/guides/architecture.md` frame order.
5. Add a test with a scaled and rotated camera.

**Files:** `engine/input.odin`, `engine/input_binding_test.odin`,
`engine/engine_state.odin`, `game/game_test/game.odin`,
`docs/guides/architecture.md`.

**Depends on:** 5.1.

**Done when:** every binding kind survives a save and load with the same
behavior, and painting with a zoomed camera lands under the cursor.

### 5.8 Demo defects (P2)

**Problem:** The Physics demo stops firing after 32 bullets, because a bullet
has no despawn. The overlay claims it works in every scene.

**Tasks:**

1. Recycle the oldest bullet once the pool is full. The solver has no body
   removal, so the demo moves an existing point body back to the cannon instead
   of freeing it. The bullet count and the particle count stay bounded.
2. Confirm the F12 overlay fix from 5.2 in every scene.
3. Add a bullet count check to the demo HUD, or remove the counter's cap.

**Files:** `game/game_test/physics_scene.odin`,
`game/game_test/debug_overlay.odin`.

**Depends on:** 5.2.

**Done when:** the cannon fires without a cap for a five minute session, and the
solver particle count stays bounded.

## Phase 6: Docs truth (P1, done)

**Problem:** The tracking docs list shipped work as open. Line numbers and proc
names no longer exist. The architecture graph omits the audio files. Test counts
are stale.

**First pass:**

- Marked the shipped Phase 3 and 4 work as done in
  `docs/plans/backlog.md`.
- Replaced the stale per-file doc-comment list in `docs/plans/backlog.md`
  with one done entry.
- Added the audio files and `world_map_render.odin` to the module graph in
  `docs/guides/architecture.md`.
- Corrected the arena helper names, the `screen_set_size` signature, and the
  modal claim.
- Recorded the vendor patch rule in `docs/vendor/karl2d_changes.md`.

**Second pass, after Phase 5:**

- Removed the stale DPI note from the screen size entry, because the camera now
  handles `Event_Window_Scale_Changed`.
- Marked the frame allocator entry done: `context.temp_allocator` is the
  per-frame allocator, and the loop frees it.
- Changed settings persistence to in progress: the demo saves control bindings,
  but audio, resolution, and graphics settings have no file.
- Marked the Phase 5 annotation item done. The defects are fixed, so no
  annotations were needed.
- Marked the `#config` documentation item done. All 16 values sit at the top of
  `ui_types.odin` with a comment.
- Updated the stale line numbers and the shader constant line in
  `docs/plans/backlog.md`.
- Recorded the allocator parameter rule in `docs/guides/architecture.md`.
- Replaced `docs/guides/coding.md`. The old copy carried Gladiator VM
  sections, `.gla` rules, and `runtime/` examples from another project. The new
  guide covers this repo: engine, game, tests, tooling, the gate, and the real
  allocator and pixel units.
- Added the responsive panel work to `docs/plans/backlog.md` and the decision log.

**Ongoing rule:** a track that changes a checkbox updates the doc in the same
commit. A track that changes a public API updates the doc comment at the same
time.

**Done:** every open box now names work that is still missing, and every done
box names code that exists. The remaining boxes are Phase 8 backlog.

## Phase 7: Test coverage (P1 to P2, done)

### 7.1 UI widget tests (P1)

At the start, the UI test harness covered only a few of the 36 public widget
and container procs. Add tests in this order:
`ui_textbox`, `ui_listbox`, `ui_modal`, `ui_dropdown`, `ui_slider`,
`ui_number`, `ui_checkbox`, `ui_toggle`, `ui_radio`, `ui_progressbar`,
`ui_tab_bar`, `ui_popup`, `ui_tooltip`, `ui_toast`, `ui_image`, `ui_window`.

Each test covers hover, press, focus, submit, and the disabled path where it
applies. Modal tests cover blocked background input and cleared focus.

**Files:** `engine/ui_widgets_test.odin`, `engine/ui_engine_test.odin`, new
`engine/ui_containers_test.odin`.

**Done when:** every exported widget has at least one behavior test, and the
press and modal bugs from 5.2 cannot come back.

**Done:** `ui_widgets_test.odin`, `ui_containers_test.odin`, and
`ui_engine_test.odin` cover every widget in the list: hover, press, focus,
submit, the disabled path, modal blocking and focus clearing, popup open and
close, and window drag, resize, and close.

### 7.2 Engine unit test gaps (P1)

Phase 5 covered several gaps already: game state, binding round trip, cache
options, streaming reload, extent rejection, and zero-step physics. What is
left:

- `dual_grid.odin`: the 4-corner mask to tileset coordinate mapping, including
  every mask value and the bit order.
- `ui_anchor_rect`: already covered. Keep the tests beside new anchors.
- The compile-check test from 7.3 covers the rest of the public API.

Name the device-bound gaps in `docs/plans/backlog.md` instead of pretending
they are covered. Those are `window`, `screen`, `texture`, `render_texture`,
`shader` without the fake, `audio` playback, `mouse`, `keyboard`, and `gamepad`.

**Done when:** `dual_grid` has a direct test, and the docs list what still needs
a real device.

**Done:** `engine/dual_grid_test.odin` checks all 16 mask values, the 4x4
bijection, and the TL/TR/BR/BL bit order. `ui_anchor_rect_places_every_anchor`
covers all nine anchors, and `docs/plans/backlog.md` lists the
device-bound modules.

### 7.3 Test harness cleanup (P2)

- Move `_ui_widget_test_begin` and `_ui_widget_test_end` into a shared
  `engine/ui_test.odin`.
- Remove the 22 repeated `new(UI)` blocks in `ui_engine_test.odin`.
- Add a compile-check test file for the public API, so a signature change fails
  the build.

**Done when:** one helper starts a UI test, and the public API has a compile
check.

**Done:** `engine/ui_test.odin` owns the frame helper and the shared mouse,
command, and allocation helpers. The repeated `new(UI)` blocks in
`ui_engine_test.odin` call `_ui_test_create`. `engine/ui_api_test.odin` pins the
public UI API, so a signature change fails `make test`.

## Phase 8: Backlog by game need (P2 to P3)

These tracks start only when a game needs them or a maintainer picks one. Each
track keeps its existing checkbox in `docs/plans/backlog.md`.

### Readiness

A track is ready to start when it has a `Files` list, a `Depends on` line, and a
`Done when` line with at least one test. The table records the state today.

| Track | Ready? | Decision or blocker |
|---|---|---|
| 8.1 Asset pipeline | Not started | The entry criterion is not met. A game must first show a visible load stall. |
| 8.2 Input | Done | Chord bindings, runtime map swaps, and SIGINT-safe leak reporting landed. |
| 8.3 Persistence | Done | Versioned JSON save helpers and demo settings landed. |
| 8.4 Utility | Done | Seeded RNG, value noise, flat index table, and tweens landed. |
| 8.5 UI features | Partly done | Spinner, font stack, context menu, inspector outline and role, shadows, dropdown scrolling, and variable tabs landed. A minimap composer landed; the framed `ui_minimap` widget, theme hot reload, and nested submenus stay open. |
| 8.6 Rendering | Partly done | Shake, fade, forced flush, `Sprite`, typed constants, and the runtime atlas packer landed. Uniform introspection and batch state queries stay open. |
| 8.7 Ergonomics | Partly done | Shutdown guard, `window_destroy`, window callbacks, hot-reload state restore, the init options builder, `@(require_results)`, descriptive asserts, `camera_new`, and `ui_new` landed. `Draw_Options` stays open. |
| 8.8 Agent docs | Done | The generated API index, recipes, start-here guide, template, and `make new` landed. |
| 8.9 Audio and platform | Partly done | Spatial pan and distance, a gain effect, timed vibration, touch wrappers, and custom layers landed. Microphone stays blocked by karl2d. |
| 8.10 XPBD physics | Partly done | Stable handles, body removal, contact cache with warm-started position correction, self-collision toggle, and fixed-alpha demo drawing landed. Polygon blob contacts stay open. |
| 8.11 State split | Done | `Engine_State` and `Scene_Data` are split. `Scene_Manager` passes a typed game data pointer. |

### Start order

1. **8.11.** The rename touches every scene, the demo, and the tests. Land it
   before 8.10, 8.8, 8.3, and 8.6.
2. **8.10 body removal.** After 8.11. Contact stability stays a later sub-item.
3. **8.7 and 8.4.** Small and independent.
4. **8.5.** Independent UI work.
5. **8.8.** After the API names settle.
6. **8.1, 8.3, 8.6, and 8.9.** After each design decision or game need.

Track 8.2 Input landed after the start order. It was missing from the original
list, and it is independent of the other tracks.

Use one branch and one agent per track, named `phase8/<track>`. Do not run 8.11
and a track that edits the same scene or demo files at the same time. One commit
per sub-item.

### Blocked by karl2d

- **Shader uniform introspection** (8.6): karl2d looks up a named constant. It
  does not enumerate uniforms. A vendor patch is needed.
- **Microphone capture** (8.9): karl2d has no recording API. A platform backend
  would be needed, and that is out of scope.

### 8.1 Asset pipeline (P2)

- Async loading with a worker and a completion queue.
- Hot reload with a file watcher.
- A manifest or pack format.

Entry criterion: a game ships enough assets that a load stall is visible.

**Design decision:** Decode on a worker and upload on the main thread. karl2d
GPU calls are not thread-safe. Keep the pack format out until a game needs it.

**Files:** `engine/asset_cache.odin`, `engine/texture.odin`,
`engine/shader.odin`, `engine/audio_clip.odin`, `engine/audio_sound.odin`, new
`engine/async_loader.odin`, `engine/asset_cache_test.odin`,
`docs/guides/assets.md`.

**Depends on:** none.

**Done when:** a fake loader runs on the worker and a texture is created on the
main thread; a second load returns the cached handle; a hot reload frees the old
resource once; the queue, completion, and cancel paths have tests.

### 8.2 Input (P2)

- Key chords in the `Input_Binding` union.
- Multiple action maps swapped at runtime.
- SIGINT-safe leak reporting through `core:linux.sigaction` and
  `SetConsoleCtrlHandler`.

**Design decision:** Action maps stay game-owned. The engine gets no global
active map. A chord is one new `Input_Binding` variant.

**Files:** `engine/input.odin`, `engine/input_binding_test.odin`,
`engine/input_test.odin`, `docs/guides/architecture.md`.

**Depends on:** none.

**Done when:** a chord fires only when every key is held; two maps can be
swapped at runtime without rebinding; a SIGINT prints each leak once and exits;
tests cover chord order, map swap, and the leak report.

### 8.3 Persistence (P2)

- Save and load of game state, with a version field.
- Settings persistence for audio, resolution, bindings, and graphics.

**Design decision:** Use JSON with a `version` field. The engine encodes and
decodes; the game owns the file path and the save data. Settings use the same
format.

**Files:** new `engine/save.odin`, new `engine/save_test.odin`,
`game/game_test/game.odin`, `docs/guides/architecture.md`.

**Depends on:** 8.11. The split decides what is game state.

**Done when:** a save round-trips; a newer version is rejected with a clear
error; a missing file returns a zero value; settings survive a restart.

### 8.4 Utility (P2)

- Seeded RNG helpers: `rand_range`, `rand_int`, `rand_float`, `rand_shuffle`.
- Noise: Perlin, simplex, or value noise.
- Tween scale, rotation, and color on top of `Animation($T)`.

**Files:** new `engine/rand.odin`, new `engine/noise.odin`,
`engine/animation.odin`, `engine/ease.odin`, `engine/animation_test.odin`.

**Depends on:** none.

**Done when:** the RNG is deterministic for a seed; noise stays in range; scale,
rotation, and color tweens have tests.

**Done:** the RNG is seeded and repeatable; value noise stays in `[0, 1]`;
scale, rotation, and color tweens are covered. The `Flat_Index_Table` was
removed because no code used it and the atlas uses a sorted slice with binary
search.

### 8.5 UI features (P2)

- Minimap composer (`engine/minimap.odin`). A framed `ui_minimap` widget stays open.
- Spinner.
- Font size stack.
- Context menu.
- Inspector outline and color role display.
- Widget and text shadows.
- Dropdown scrolling, variable-width tabs.
- Theme hot reload.

**Design decision:** One widget per commit. The minimap composer lives in the
engine; a framed `ui_minimap` widget waits for a second game. Theme hot reload
keeps file IO in the game.

**Files:** `engine/ui_widgets.odin`, `engine/ui_containers.odin`,
`engine/ui_types.odin`, `engine/ui_widgets_test.odin`,
`engine/ui_containers_test.odin`, `game/game_test/test_ui.odin`,
`docs/plans/backlog.md`.

**Depends on:** none.

**Done when:** each new widget has a behavior test and a demo use; the test
counts in the docs match.

### 8.6 Rendering (P2)

- Screen shake, fade, and scene transitions.
- Sprite batching control and a `Sprite` or `SubTexture` type.
- Runtime atlas packer.
- Typed `shader_set_constant`.
- Uniform introspection.

Shader compile diagnostics stay blocked: karl2d logs the error and does not
return it. A fix needs a vendored patch, so it stays out until a game needs it.

**Design decision:** Screen shake is a camera offset with decay. Fade is a
full-screen rect or a post-process pass. Batch control calls
`karl2d.draw_current_batch`. A typed `shader_set_constant` uses overloads or a
tagged union.

**Files:** `engine/camera.odin`, `engine/shapes.odin`, new
`engine/effects.odin`, `engine/shader.odin`, `engine/shader_test.odin`, new
`engine/sprite.odin`, `engine/texture_atlas.odin`, `engine/post_process.odin`,
tests.

**Depends on:** none for shake, fade, batch, and typed constants. Land 8.11
before changing `engine/camera.odin`.

**Done when:** a shake decays to zero; a fade covers the frame; a forced flush
empties the batch; a wrong-type constant fails at compile time. Uniform
introspection stays blocked.

**Done:** `camera_shake` decays a sine and cosine offset to zero. `Fade` covers
the frame and the demo uses it for a scene transition. `draw_flush` forces the
batch and the integration fake proves it reaches the backend. `Sprite` draws a
texture region centered on its position. `shader_set_constant` is generic and
rejects other types with `#assert`. `atlas_pack` shelves entry sizes into rows
with a deterministic order and no GPU calls. Uniform introspection stays
blocked by karl2d, and batch state queries have no karl2d API.

### 8.7 Engine ergonomics (P3)

- `engine_shutdown` nil guard.
- `window_destroy` and a tracked title string.
- Value-returning constructors and `Draw_Options` structs.
- `@(require_results)` on error-returning procs.
- Descriptive asserts.

**Files:** `engine/engine.odin`, `engine/window.odin`, `engine/*_test.odin`.

**Depends on:** none.

**Done when:** `engine_shutdown` on a zero value is safe; `window_destroy` frees
the title and clears it; every error-returning proc has `@(require_results)`;
each assert names its invariant.

### 8.8 Agent-facing docs (P3)

**Problem:** An agent needs fast, accurate answers about how to use the engine.
A skill file copies the API into a second place and goes stale. The repo should
be the only source.

- Generate `docs/reference/api_index.md` from `odin doc` or an AST script. Group the procs
  by task (scene, sprite, input, UI, audio, physics) and show one-line
  signatures with a short intent. `make api-index` regenerates it, and
  `make check` fails when the file is stale.
- Add short task recipes: scene, sprite, UI panel, input action, asset load,
  physics body, and save file. Each recipe points at a compiled test or the
  template, so the example cannot rot.
- Add a start-here guide. Name the gate commands, the scene lifecycle, the
  engine state and game state split, and the first example to copy.
- Add a minimal game template with a `make new GAME=...` target. The template
  is the first runnable example.
- Add cross-references and `@(example)` snippets to doc comments.
- Do not add `.opencode/skills/make-game.md`. A skill file duplicates the API
  index and the recipes, and the copy drifts. See the decision log.

Entry criterion: an agent or a new user asks the same "how do I..." question
twice.

**Design decision:** Generate the index from an Odin AST script, not by parsing
`odin doc` text. Recipes live in `docs/recipes/` and each points at a compiled
test or the template.

**Files:** new `tools/generate_api_index.odin`, new `docs/reference/api_index.md`, new
`docs/start_here.md`, new `docs/recipes/`, `Makefile`, `game/_template/`,
`docs/plans/backlog.md`.

**Depends on:** 8.11.

**Done when:** `make check` fails on a stale index; every public proc appears
once; each recipe compiles; a new game can be created with `make new` and run;
no `.opencode/skills` file exists.

### 8.9 Audio and platform (P3)

- Spatial audio.
- Built-in DSP effects on top of `audio_bus_set_effect`.
- Vibration with a duration.
- Touch input.
- Custom input layers.

**Design decision:** Spatial audio is pan plus distance attenuation. karl2d has
pan but no 3D listener. DSP effects build on `audio_bus_set_effect`. Touch
exposes karl2d's touch events. Microphone stays blocked.

**Files:** `engine/audio_sound.odin`, `engine/audio_stream.odin`,
`engine/audio_bus.odin`, `engine/event.odin`, `engine/input.odin`,
`engine/audio_test.odin`, `engine_sdl3/engine_sdl3.odin`, docs.

**Depends on:** none.

**Done when:** a sound follows a listener position; an effect changes the mix; a
touch generates an event; custom layers can be added; microphone stays blocked.

### 8.10 XPBD physics issues (P2)

**Problem:** `XPBD_Body_Handle` is an index into `solver.bodies`, and the solver
has no body removal. The Physics demo recycles the oldest bullet because it
cannot free a body. Resting contacts jitter because the solver has no manifolds
or warm starting. Blobs collide as circles, and self-collision is off.

- Add stable body handles: a slot index plus a generation, or a handle table.
  `xpbd_solver_get_body` must reject a stale handle.
- Add `xpbd_body_remove`. Free the body's particles, constraints, and edges,
  then remap the remaining indices or compact with a free list. Remove between
  steps, never in the middle of a step.
- Replace the demo bullet recycling with real despawn. Keep the 32-bullet cap.
- Add tests for a stale handle, removal, repeated removal, and particle indices
  after compaction.
- Add contact manifolds and warm starting as a separate sub-item. Done: the
  particle contact cache stores a stable normal and the last correction. A slop
  and a resting restitution cutoff remove jitter. The demo draws with
  `fixed_alpha`.
- Add optional self-collision and polygon blob contacts as separate sub-items.
  Self-collision has a demo toggle. Polygon blob contacts stay open.

Entry criterion: a game needs to despawn a body, or resting contacts jitter
enough to see.

**Design decision:** Use a slot table with a generation for stable handles.
Bodies stay dense; the table maps handle to body index. On removal, swap-remove
the body, compact the particle, constraint, and edge ranges, remap every
constraint, edge, and body index after the removed range, and remove only
between steps.

**Files:** `engine/xpbd.odin`, `engine/xpbd_test.odin`,
`game/game_test/physics_scene.odin`, `game/game_test/bullet_pool.odin`,
`docs/guides/physics.md`.

**Depends on:** 8.11 for a clean demo diff.

**Done when:** `xpbd_body_remove` frees a body; a stale handle returns false;
repeated removal is safe; particle indices stay valid after compaction; the
demo despawns bullets and keeps the solver count bounded.

### 8.11 Engine state and game state split (P2)

**Problem:** `Game_State` is passed to every scene and holds the window, UI,
input, camera, timing, and arenas. That is engine state. Game data lives in
`Scene_Data` and game-owned structs, but the name invites games to mix the two.

- Rename `Game_State` to `Engine_State`, `engine/game_state.odin` to
  `engine/engine_state.odin`, and `game_state_update` to
  `engine_state_update`. Rename `game_state_update_mouse` too.
- Update the `Scene` callbacks, `Scene_Manager`, `camera_update`, the tests, and
  the demo.
- Keep per-scene game data in `Scene_Data` and shared game data in one
  game-owned struct. The engine must not know the game's types.
- Add a typed handoff for the game's top-level struct. `Scene` and
  `Scene_Manager` carry a `$Game_Data` type and pass `^Game_Data` to every
  callback. Do not add `Engine_State.user_data`.
- Update `docs/guides/architecture.md` and `docs/guides/coding.md` with the
  split and the new names.
- The engine is pre-1.0, so this is a breaking rename. Do not keep a
  `Game_State` alias.

Entry criterion: a game needs shared state outside one scene, or a new user
puts game data in `Game_State`.

**Design decision:** Rename, no alias. `Engine_State` holds engine services.
`Scene_Data` holds per-scene game data. `Scene_Manager($Scene_Id, $Scene_Data,
$Game_Data)` holds the game's top-level struct and passes it to every callback.
The engine never reads it.

**Files:** `engine/game_state.odin` -> `engine/engine_state.odin`,
`engine/game_state_test.odin` -> `engine/engine_state_test.odin`,
`engine/scene.odin`, `engine/scene_manager.odin`, `engine/camera.odin`,
`engine/camera_test.odin`, `engine/scene_manager_test.odin`,
`game/game_test/*.odin`, `docs/guides/architecture.md`,
`docs/guides/coding.md`, `docs/plans/backlog.md`.

**Depends on:** none. Land it first.

**Done when:** the engine and game use `Engine_State`; `Game_State` appears only
in historical docs; scenes read per-scene data from `Scene_Data` and shared data
from the `game_data` parameter; the gate passes.

## Phase 9: Not scheduled

- ECS, prefab, and scene graph. Entry criterion: `Object_Pool` cannot express a
  real game's queries.
- Full SDL3 event translation and IME. Entry criterion: karl2d blocks text
  input or IME.
- Platform backends beyond the SDL3 input backend.
- Rigid-body physics and box2d.
- Offscreen screenshots without a visible window, or at a fixed size. Visible
  capture landed. Entry criterion: an agent needs a frame with no display. See
  `docs/plans/backlog.md`.
- CI.

## Decision log

- 2026-11-06: The runtime refactor moved the loop into `engine_runtime/`.
  `engine_runtime.run` owns the desktop loop, the SIGINT handler, and the debug
  tracking allocator. A desktop wrapper lives in `game/<game>/desktop/` and is
  the only package that imports the game, the runtime, and `engine_sdl3`.
  `engine_start` initializes the arenas, window, camera, and UI in one call.
  `Engine_State` now groups the clocks in `time` and drops the cached mouse
  positions. Input bindings encode through `input_map_encode` and
  `input_map_decode`, and `save_write_file` writes `path.tmp` before it renames.
  The template is a menu and play starter with settings and a rebind UI.
- 2026-11-06: Animation clips stay in atlas JSON, and the state graph stays in
  code. Godot and Unity store a graph as data because they define a small
  condition vocabulary first. In robi2d a transition is only an allowed edge,
  and the real conditions are game code. A JSON graph would add a loader, an
  enum-name mapping, and a rename risk without removing decisions. Revisit
  after a parameter or trigger model exists.
- 2026-11-06: `game/game_test/minimap.odin` was deleted. It held only
  `package game_test`. The engine minimap lives in `engine/minimap.odin`.
- 2026-11-06: Follow animations clamp `speed * delta_time` to 1. A long first
  frame on web used to overshoot the end value, and the camera zoom diverged to
  36x. The web build also replaces `bin/web` instead of copying into it, so a
  rebuild no longer leaves the old wasm in place.

## Order

| Order | Track | Depends on | Priority |
|---|---|---|---|
| 1 | 5.1 Gate and vendor hygiene | none | P0 |
| 2 | 5.3 Asset cache safety | 5.1 | P0 |
| 3 | 5.4 World map streaming | 5.1 | P0 |
| 4 | 5.2 UI input and layout | 5.1 | P0 |
| 5 | 5.5 Physics contacts | 5.1 | P1 |
| 6 | 5.6 Render and audio lifetime | 5.1 | P1 |
| 7 | 5.7 Input serialization and camera | 5.1 | P1 |
| 8 | 7.1 UI widget tests | 5.2 | P1 |
| 9 | 7.2 Engine unit test gaps | 5.1 to 5.7 | P1 |
| 10 | 5.8 Demo defects | 5.2 | P2 |
| 11 | 7.3 Test harness cleanup | 7.1 | P2 |
| 12 | Phase 8 tracks | per track | P2 to P3 |
