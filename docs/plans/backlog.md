# Backlog

> Planned work for the engine, UI, agent docs, and in-game tools. This file
> tracks features and open gaps. Open defects and their fix order stay in
> `docs/plans/roadmap.md` or the archived plan that covered them. Shipped items
> appear as short summaries at the end of each section, with any design rule
> that still matters.

## Legend

- `[x]`: implemented
- `[ ]`: planned
- `[~]`: in progress
- **Trigger:** the event that makes a planned item worth scheduling.

---

## Engine

### High priority

#### Asset loading

- [ ] **Async / background loading**: All loads are blocking. No streaming or background asset loading.
- [ ] **Asset hot-reload**: No file watcher or mechanism to reload textures/shaders/sounds on disk change.
- [ ] **Asset manifest / packing**: No runtime manifest or archive format.
  `assets/examples/pack/manifest.json` is a build-time list for `assetc`;
  `asset_cache` does not read it.

#### Desktop input backend (SDL3)

- [ ] **Event translation**: Phase 4.7 used `Gamepad_Backend` and a clipboard hook instead of translating `SDL_Event` into karl2d's `Event`. A full event bridge is deferred until karl2d blocks keyboard, mouse, or text input.
  **Trigger:** a karl2d input API cannot express an SDL3 event the game needs.

#### Web build

- [x] **Browser storage**: Web saves use localStorage under a `robi2d:` key. The value is a base64-encoded JSON envelope, and both the examples and game_test persist settings in the browser.
- [ ] **Browser screenshots**: Screenshots return false because the engine has no backbuffer readback on js/wasm. Add a canvas readback if screenshots are needed.
- [x] **Examples web build**: `make build TARGET=web` links the examples and
  `game_test`. The scripted-run file IO and the exit call moved to
  `#+build !js` files with web stubs, and the engine and game test files carry
  `#+build !js`. A headless Chromium run renders the launcher and the Stealth
  shader.
- [x] **Web build**: File IO uses js stubs, settings persist through
  localStorage, and the Makefile replaces `bin/web` on every rebuild.
  Screenshots stay desktop-only; see the open item above.

#### ECS / game object system

- [ ] **Entity-component-system**: No entity, component, or system abstractions. `Object_Pool` is a generic handle map, not an ECS.
- [ ] **Scene graph**: No parent-child transforms, no spatial hierarchy, no node tree.
- [ ] **Prefab system**: No serializable template for creating game objects with predefined components.

### Medium priority

#### Rendering / graphics

- [x] **Sprite batching control**: `engine/draw.odin` adds `draw_flush`, which forces `karl2d.draw_current_batch`. `draw_get_state` reports the queued draw call and vertex counts, and a flush resets them. Batch size stays fixed at `VERTEX_BUFFER_MAX`, because a runtime size changes the CPU and every backend GPU buffer.
- [x] **Texture atlas packer**: `atlas_pack` shelves entry sizes into rows no wider than `max_width`, with an optional gap between placements. It is a pure function with no GPU calls, so it runs headless. `atlas_pack_destroy` frees the placements.
- [x] **Shader error diagnostics**: A vendored karl2d patch keeps the last compiler or linker log and `shader_get_last_error` returns it. A successful load clears the log. See `docs/vendor/karl2d_changes.md`.
- [ ] **Shader uniform introspection**: No way to enumerate uniforms or query attributes at runtime. karl2d looks up named constants only, so this stays blocked until a vendor patch.
  **Trigger:** a game needs a uniform or attribute list, and a vendor patch adds
  introspection.

#### Audio gaps

- [ ] **Audio occlusion**: `audio_spatial_placement` returns pan and distance attenuation only. It has no wall or line-of-sight term, so a sound behind a wall is quieter only because it is farther away. The stealth guards show the gap. A small helper could scale attenuation by a `ray_world_map` result. Keep it in `engine/` only when a second example needs it.
  **Trigger:** a second example needs a wall or line-of-sight term.
- [ ] **Microphone / audio capture**: Blocked. karl2d has no recording API, so the engine cannot expose capture.
  **Trigger:** karl2d adds a recording API.
- [ ] **Real-device audio playback check**: The headless decode test is done in `tests/audio_stream/`. No automated test plays the stream through a real Linux audio backend. Run a short stream on a machine with audio and check for errors.
  **Trigger:** a release check on a machine with a Linux audio device.

#### Physics engine (XPBD softbody)

The engine has its own physics plan. It does not wrap a third-party rigid-body engine. Extended Position Based Dynamics (XPBD) handles soft bodies such as cloth, jelly, and rope. The solver runs in a fixed-timestep loop owned by the scene.

- [x] **Rigid body layer (9.4)**: `engine/physics_rigid.odin` adds circles, convex polygons, a static one-sided chain, contacts with friction and restitution, revolute joints, slider spring joints for suspension, impulses, and torques. It has two-point reference-face contact manifolds, particle coupling, and a `Rigid bodies` toggle in `game/game_test/physics_scene.odin`.

- [x] **Unified XPBD rigid layer (9.5)**: `engine/physics_rigid.odin` replaces sequential impulses with predicted poses, position constraints, and velocity recovery. Contacts use predicted anchors for the normal pass and start anchors for friction. Coupling is two-way. Tests cover a six-box stack, a dynamic box pushed by cloth, and a restitution bounce.

- [x] **Rigid broad phase**: Dynamic bodies use a spatial hash and a bounding-circle test. Static bodies test each dynamic body, which is cheap for a few large shapes. The step cost fell from 24 ms to 8.6 ms at 100 bodies and from 341 ms to 20 ms at 400. See `docs/guides/physics.md`.

- [x] **Rigid sleeping**: Dynamic bodies sleep after a quiet period and wake on impulse, moving contact, moving joint partner, or soft coupling. Set `rigid_sleep_enabled` to false to keep them awake. A settled 400-body scene fell from 20 ms to 2.4 ms per step. See `docs/guides/physics.md`.

- [x] **Continuous rigid collision**: The step raises its substep count when a fast body would move more than half the smallest shape feature in one substep. The count is capped at 64. A fast-circle test hits a thin wall without crossing it.

- [x] **Soft body sleeping**: Soft bodies sleep after a quiet period and wake on a particle move, a moving contact, coupling, or `physics_soft_wake`. Settled cloth falls from 1.16 ms to 0.135 ms at 10x10 and from 16.1 ms to 0.56 ms at 20x20.

- [x] **Soft contact broad phase**: Edge-particle pairs use the particle spatial hash. Edge-edge pairs skip same-body checks unless self-collision is on. Awake cloth fell from 1.16 ms to 0.65 ms at 10x10 and from 16.1 ms to 2.7 ms at 20x20.

- [x] **Edge-edge broad phase**: Self-collision sorts edge AABBs on x and sweeps the overlapping range. A compressed 20x20 cloth fell from 110 ms to 33.6 ms per step. An edge spatial hash measured 126 ms and was rejected.

- [x] **Static rigid broad phase**: Small static bodies use a spatial hash; very large statics stay linear. A level with 100 platforms and 100 dynamic boxes fell from 6.7 ms to 3.4 ms per step.

- [x] **Large static AABB broad phase**: Large static bodies sweep against sorted dynamic boxes. A level with 100 large platforms and 100 dynamic boxes fell from 7.5 ms to 3.8 ms per step.

- [x] **Soft contact manifold points (rejected)**: A two-point edge-edge manifold reduced resting blob stack drift from 0.59 px to 0.43 px but raised vertical jitter from 2.1 px to 3.1 px. The single-point resolver stays.

- [x] **Soft body island sleeping**: Touching soft bodies form contact islands with one sleep timer. A squeezed blob pair slept after 150 steps, and waking one body woke both in one call.

- [x] **Extreme-speed rigid sweep**: Fast dynamic circles sweep against static circles, polygons, and chains when adaptive substepping would exceed the cap. A 60000 px/s bullet stops at a thin wall; without the sweep it tunneled to x=997.

- [x] **Extreme-speed dynamic pair sweep**: The sweep uses relative motion for moving targets and applies an inelastic impulse to both bodies. A 60000 px/s bullet stops at a thin moving box; without the sweep it tunneled to x=1198.

- [x] **Closed chain shape**: `physics_rigid_add_chain(..., closed = true)` adds a closing segment and two-sided contacts. A box rests on the floor of a closed loop without falling through.

- [x] **Extreme-speed polygon sweep**: Fast polygons use a bounding-circle sweep. A 60000 px/s box stops at a thin wall; without the sweep it tunneled to x=998. The bounding circle can stop up to the corner radius early.

- [x] **Exact polygon sweep**: Fast polygons use swept SAT against polygons. A grazing box passes and a head-on box stops. Polygon against circle or chain still uses the bounding circle.

- [x] **One Physics_World entry point (9.6)**: `Physics_World` owns soft particles, soft bodies, rigid bodies, joints, and contacts. `physics_world_step` runs one substep loop, solves soft-to-rigid coupling inside the substep, and runs soft body and terrain contacts after the loop. The `Rigid_World` and `XPBD_Solver` names are gone, and public names use `physics_*`. See `docs/guides/physics.md`.

- [x] **Contact stability**: Particle contacts cache the previous normal and correction. A small slop, a resting restitution cutoff, and warm-started position correction remove resting jitter. See `engine/physics_soft.odin`.
- [x] **Blob edge contacts**: Blob to blob contacts use the ring edges, with an inside test for overlapping polygons. The bounding circle is a broad-phase test only, so a squashed blob no longer collides as a circle. See `docs/guides/physics.md`.
- [x] **Shape matching**: `physics_soft_set_shape_stiffness` fits a rest shape to a rigid rotation and pulls free particles toward it each substep. A pinned particle stays put, and the body center still moves. See `docs/guides/physics.md`.

- [ ] **Per-body rigid body removal**: The engine removes no single rigid body. The physics puzzle resets the world to restore its crate. A `physics_rigid_remove` that also unlinks contacts and joints would let a scene drop one body without a world reset.
  **Trigger:** a game removes bodies often enough that a world reset is too slow
  or loses state.

#### Pathfinding

- [x] **Group path query**: `Path_Flow_Field` is one breadth-first field built backward from the goal tiles. `pathfinding_flow_field_build` fills the direction and distance slices once, `pathfinding_flow_field_direction` gives the next tile for any member of the group, and `pathfinding_flow_field_distance` reports the step count. A query allocates nothing. Tower defense and the RTS group order both read one field. See `engine/pathfinding.odin`.

### Low priority

#### Engine core

- [x] **`Window` callbacks**: `window_update` sends resize, focus, and close events to `Window_Callbacks`. `engine_state_update` dispatches them each frame.
- [x] **Hot-reload support**: `engine_set_runtime_state` exposes karl2d `set_internal_state()` for a library reload.

#### Testing

- [x] **Platform test coverage**: Integration tests build with karl2d's nil platform and the nil render and audio backends. A test-owned `fake_platform_state` supplies the screen size and window mode. Tests cover `window_get_scale`, `screen_get_width`, `screen_get_height`, `screen_get_size`, `window_set_mode`, and a `ui_render` draw through the fake backend.

#### Profiling / debugging

- [x] **Frame time / FPS counter**: `engine_get_fps` averages the last `FRAME_STATS_WINDOW` frames from `engine_update`. `engine_get_frame_stats` returns the rolling window.
- [x] **Scoped timers**: `scoped_timer_begin`, `scoped_timer_seconds`, and `scoped_timer_end` in `engine/timing.odin`. Use the end call with `defer`.

#### Builder / factory patterns

- [x] **No builder for `Engine_Init_Options`**: `engine_init_options` starts a builder, the `engine_init_options_set_*` procs override fields, and `engine_init_options_build` returns the options.
- [x] **No factory for `Camera`**: `camera_new` returns an initialized `Camera`.
- [x] **Draw options**: `Draw_Options` holds origin, rotation, tint, and segments. `*_with_options` procs cover shapes, textures, and sprites, and the old signatures are thin wrappers. A test compares the queued vertex bytes of both paths. See `engine/draw.odin`.

### Done

- **Per-frame draw totals**: `draw_get_frame_state` returns every draw call and vertex since the last `screen_clear`, including the batch that has not flushed. `draw_frame_reset` starts a new total without clearing the screen, and the queued batch still counts. Vendor patch 0008 adds `get_frame_batch_state` and `reset_frame_batch_state`: `draw_current_batch` adds each submitted batch and `clear` resets the totals. `draw_get_state` still reports only the queued batch. See `docs/vendor/karl2d_changes.md`.
- **World_Map chunk unload callback**: `World_Map.on_chunk_unload` and `chunk_unload_data` run before a dropped chunk is cleared and recycled. The platformer saves its per-chunk edits there and reapplies them in `on_chunk_load`. A test drops and reloads a chunk, then checks the edit set.
- **Soft-to-rigid joint**: `physics_joint_add_soft_rigid` pins one soft particle at a local anchor on a rigid body, and `physics_joint_remove_soft_rigid` releases it. The solver wakes both sides when one moves. The physics puzzle hangs its crate from the rope with it.
- **Web-ready games**: The examples and `game_test` link for js/wasm, and the examples launcher and Stealth shader render in a browser. Game arguments are empty on web, and screenshots create their own output directory on desktop.
- **Headless mode**: A null karl2d platform plus the nil render and audio backends run the frame loop with no window, GPU, or audio device. `make headless` builds it and stops after `HEADLESS_FRAMES`.
- **Camera and screen size**: `Camera` holds its move, rotation, and zoom speeds, default zoom, zoom limits, follow speed, and visibility padding. Wheel zoom works in Interactive and Follow modes, and the default zoom range is 0.25 to 4. `screen_set_size` resizes the drawing area, and `camera_update` handles window resize and scale changes.
- **Arenas**: Frame, scene, and gameplay arenas live on `Engine_State` (`engine/arena.odin`, `engine/engine_state.odin`). `context.temp_allocator` is freed every frame: do **not** allocate multi-frame data from it (toast text lives about 180 frames and would become a use-after-free). The scene arena resets on scene switch, so data that must outlive a reset uses the heap. The texture atlas uses the heap because it is process-lifetime data. Arena reset still invalidates an existing map.
- **Scene manager**: `scene_manager_switch_scene_delayed` queues a switch for the next update. `scene_manager_switch_scene_instant` is the single choke point that asserts the scene ID is registered, so update and draw carry no per-frame nil check. The manager is generic over the game data type and passes one typed pointer to every scene callback.
- **Events and input**: `input_begin` fetches the event list once per frame, and `ui_begin` and `camera_update` read `input_manager.events`. Input consumption happens only at the UI-grab boundary: `.Mouse` when the UI is hovered and `.Keyboard` when it is focused. Game-layer queries broadcast against karl2d state, and `input_layer_block_set` still gates layers.
- **Input action mapping**: `Input_Action_Map($Action)` covers bind, unbind, held, went down, went up, and axis queries. It includes default camera actions, key chords, saved text bindings, runtime map swaps, rebinding conflict checks, a per-map gamepad deadzone, custom input layers, and `Event_Text_Input`. `input_map_encode` and `input_map_decode` write and read the bindings for a settings file.
- **SDL3 desktop backend**: `engine_sdl3` uses `vendor:sdl3` for gamepad hotplug, normalized axes, and the native clipboard. Mouse, keyboard, and text input stay on karl2d. `make SDL3=1` gates the build.
- **World map**: `World_Map` is the only public map type: a pure, layered, chunked tile store with no rendering state, so it works headless. `engine/world_map_render.odin` provides dual-grid, plain, and animated renderers over any layer. `engine/world_map_asset.odin` loads JSON with caller-supplied tile and layer names. Coordinate conversions floor negative positions correctly and include tile-to-pixel, tile-to-pixel-vector, and tile-rect helpers. `world_map_render_draw_chunk_borders` outlines the loaded streaming chunks. The old `Grid_Map` type was removed.
- **World scene demo**: `Game_Scene_Id.World` owns its map, player movement, tile collision, camera follow, chunk streaming, bullet culling, and an editor mode. The initial map is embedded from `game/game_test/assets/world_initial.json`, and streamed chunks refill through `World_Map.on_chunk_load`.
- **Particles**, **sprite animation**, **tweening**, and **texture atlas animation** are implemented, including named animation states and transitions.
- **Collision, raycast, spatial hash, and pathfinding** are implemented in `engine/collision.odin`, `engine/raycast.odin`, `engine/spatial_hash.odin`, and `engine/pathfinding.odin`.
- **Audio** has getters, seek, multiple voices, spatial placement, buses, fade in/out, gain effects, and game-owned gamepad vibration timing. karl2d sound instances stay unwrapped because the clip API covers the case.
- **Save / load** uses a versioned JSON envelope in `engine/save.odin`. `save_write_file` writes `path.tmp` and renames it over `path`, so a crash leaves the old file intact. `save_path` puts files under `.saves/<app>/` by default. `ROBI2D_SAVE_ROOT` and `--save-dir` move the root. The demo stores settings and encoded input bindings together in `.saves/game_test/settings.json`. The template uses `.saves/my_game/settings.json`. See `docs/recipes/save_file.md`.
- **Seeded RNG** lives in `engine/rand.odin`: `rand_float`, `rand_int`, and `rand_shuffle`. The caller owns and seeds the `rand.Generator`, so the same seed and call order give the same sequence.
- **XPBD physics** runs from a 1/60 s accumulator with a 5-step cap and a 0.25 s frame clamp. It has distance, bending, and triangle-area constraints; cloth, blob, and rope builders; tile and particle collisions; generation-checked body handles; and debug drawing. See `docs/guides/physics.md`.
- **Math and utility helpers** cover `Rect`, `Vec`, `Color`, shapes, easing, and deterministic value noise.
- **Resource loading** returns `(value, err: Asset_Error)` from every loader, and `engine/asset_cache.odin` provides an optional reference-counted cache with load-option hashing. See `docs/guides/assets.md`.
- **Engine lifecycle**: `Engine_State` holds engine services only, and game data is passed to scene callbacks as a typed pointer. `engine_shutdown` is safe on a zero value, and `Window` owns its copied title. Asserts name their invariant across `engine/` and `engine_sdl3/`, except the two generic stack-depth checks in `_ui_push` and `_ui_pop`.
- **Runtime**: `engine_runtime.run` owns the desktop loop, the SIGINT handler, and the debug tracking allocator. A desktop wrapper lives in `game/<game>/desktop/`, and `SDL3=1` builds it into `bin/<game>_desktop`. `engine_start` initializes the arenas, window, camera, and UI in one call.
- **Follow animation stability**: `animation_update` and `animation_color_update` clamp the Follow step to 1. A long frame can no longer overshoot the end value, which used to make the web camera zoom diverge.
- **Atlas packer**: `engine/atlas.odin` provides `atlas_pack`, a deterministic shelf packer. It sorts entries by height, places each in the first row with room, and returns placements in input order. `atlas_pack_destroy` frees the result.

---

## UI

### High priority

#### Minimap widget

Display a scaled-down view of the game world as a texture within a UI panel.

- [x] `engine/minimap.odin` composes a 1-pixel-per-tile texture from the loaded
  chunks of a `World_Map`. `minimap_build` paints several layers in order, so
  terrain, decoration, and overlay all appear. `minimap_upload` sends the
  pixels, and unloaded chunks draw as fog. The World demo keeps a 64x64 window
  centered on the player, marks the player and bullets, and draws it with
  `ui_image`.
- [x] `ui_minimap(ctx, texture, camera_world_rect) -> (world_pos: Vec2, clicked: bool)` draws a framed minimap with a camera viewport indicator overlay.
  - Frame: uses `ui_hud_window` internally (no title, no resize, no scroll).
  - Viewport indicator: outlined rect showing what the camera currently sees, computed from `camera_world_rect`.
  - Click: converts click position within the minimap to world coordinates.
  - `UI_Minimap_Options` sets the id, pixel scale, tile size, anchor, and margin. The tower defense scene draws it in the bottom-right corner and pans the camera to a click. See `engine/ui_widgets.odin`.

### Medium priority

#### Context menu

- [ ] Optional: nested submenus via hover-triggered additional popups. Not needed yet.

#### UI performance

- [x] **Large stack buffers**: `ui_slider` and `ui_number` format into `[UI_MAX_FMT]u8` instead of `[4096]byte`.
- [x] **Per-frame ID formatting**: `ui_listbox` uses its address id directly, and `ui_tab_bar` hashes the label. Neither formats an id string each frame.

#### Core UI

- [ ] **Theme hot-reload**: Themes are structs set at init. `ui_set_theme` already swaps a theme at run time. Open: a theme file format is a game decision, so the engine keeps file IO in the game.
- [ ] **UI animation / transitions**: No hover animations, smooth color transitions, or animated show/hide.
- [x] **Layout width truncation**: `ui_layout_row` warns once when a row has more than `UI_MAX_WIDTHS` widths.
- [x] **Container pool stale data**: A new container evicts the oldest slot that is not an open ancestor. When every slot is an ancestor, it uses a frame-local overflow container and increments `dropped_containers`.

#### Builder / factory patterns

- [x] **No factory for `UI_Context`**: `ui_new` allocates and initializes a `UI`, and `ui_free` releases it.

### Done

- **`UI_Real`**: `UI_Real` is a plain `f32` alias, so UI code no longer needs
  casts for constants. The four remaining conversions in `ui_widgets.odin`
  convert an `i32` or `f64` value at the boundary, which the layout rules
  require.
- **Keyboard and gamepad navigation**: `ui_begin` records focusable widgets in a fixed per-frame list and counts dropped items when the list is full. Arrow keys and the D-pad or left stick move focus by geometry, Tab and the shoulder buttons move linearly with wrap inside the active root or modal, and Confirm, Back, and horizontal adjust drive the wired widgets. Navigation starts from `.DEFAULT_FOCUS`, popup or modal open, or a new window that opens while another root has focus. It does not start from stray unhandled keys. Focus persists in `nav_id` and `nav_active`. Mouse movement hides the focus ring by clearing `nav_active` and keeps `nav_id` remembered, so Back still finds the panel and the next navigation key shows focus again. Window unfocus and widget loss clear focus. Focus restores the previous widget when a new window closes, including a hidden remembered selection, and scrolls visible focused widgets into view. Textboxes keep caret keys in edit mode. Visible navigation blocks `Gameplay` but consumes keyboard and gamepad events only when the UI used them, so unrelated Global actions still work. Back and cancel are reported only while a UI scope owns input: visible or remembered navigation focus, a modal, text edit, or an open popup. Otherwise Escape and gamepad East remain normal game actions. `ui_nav_focus`, `ui_nav_clear`, `ui_nav_is_active`, and `ui_nav_back_pressed` are public. See `docs/recipes/ui_nav.md`.
- **Widget set**: Progress bar, toggle, radio, toast, HUD window, grid layout, listbox, modal, dropdown, tab bar, tooltip, image, separator, groupbox, spinner, dummy spacer, same-line layout, font stack, context menu, and menu item. A row with several `-1` widths shares the remaining space, so modal buttons no longer collapse.
- **Color roles and themes**: `UI_Color_Role` replaces `UI_Color_Type`, and `DARK_THEME` and `LIGHT_THEME` are package constants. `_ui_default_draw_frame` switches exhaustively, so a new role fails the build until handled.
- **Disabled blocks and layout**: `ui_begin_disabled` and `ui_end_disabled` skip hover, focus, and submit while halving alpha. `ui_screen_size`, `ui_anchor_rect`, and the `.RESPONSIVE` window option keep panels inside a small window. DPI scaling uses logical units. The window scale is applied in the projection and the scissor conversion, not in UI draw commands.
- **Clipboard**: Copy, paste, and cut run through `textedit`, and `ui_set_clipboard` accepts callbacks. `engine_sdl3` supplies the native backend on desktop; the web build has none yet.
- **Command overflow**: `_ui_push_command` returns nil when the buffer is full, the draw is skipped, and `UI_Context.dropped_commands` counts the drop.
- **Feature polish**: Long dropdown lists scroll the selected row into view, `ui_tab_bar` accepts per-tab widths, widget and text shadows are style flags, and `ui_destroy` frees toast texts and the text-input builder.
- **Rounded frames**: `UI_Style.corner_radius` defaults to `4` in both themes. The radius is stored on each rect command and drawn with `shapes_draw_rounded_rect`. Radio markers scale the frame radius to the marker size; progress bars, listbox selection, toasts, and tooltips use the same radius. A clipped rect falls back to square corners. Title bars, scrollbars, separators, and the modal dim stay square.
- **Tooltip layering**: `ui_tooltip` records the tooltip and `ui_end` draws it above every window and toast, so a later window cannot cover it.

---

## Tooling and agent docs

### High priority

#### Doc comments on all engine exports

- [x] **Gameplay and support files**: Every exported top-level name in `engine/` now has a `//` comment, including `xpbd.odin`, `particles.odin`, `animation.odin`, `collision.odin`, `raycast.odin`, `pathfinding.odin`, `world_map*.odin`, `sprite_animation*.odin`, `shapes.odin`, `rect.odin`, `color.odin`, `vec.odin`, `arena.odin`, `asset*.odin`, and `audio_*.odin`.

#### Agent visual feedback

- [x] **Visible-window screenshots**: `engine/screenshot.odin` reads the
  backbuffer after drawing and writes a PNG through `engine/image.odin`.
  `make screenshot GAME=x` runs the game, captures after `SCREENSHOT_FRAME`,
  and exits. Any game built from the template reads `--shot <path>` and
  `--shot-frame <n>`. It needs a visible window and a real renderer.
- [ ] **Offscreen screenshots**: Capture with no visible window, or at a fixed
  size. The nil render backend has no pixels, so this needs a real GL context
  under Xvfb, or a render texture readback, or a surfaceless EGL context.
  Keep exact pixel tests out of the gate, because llvmpipe and GPU output can
  differ.

### Medium priority

#### API signature reference in code

- [x] **Type-annotated signatures**: `Object_Pool`, `Scene`, and `Scene_Manager` carry `// Use:` examples with a concrete instantiation and one typical call. The examples compile in a game package.
- [x] **Allocator convention**: `docs/guides/architecture.md` has a complete allocator audit. It covers 66 proc definitions in 64 rows across 31 files, names the allocator and the owner for each, and records the three findings. The rule is in `docs/guides/coding.md` section 5.

#### Naming consistency

- [x] **Parameter order convention**: `docs/guides/coding.md` section 4 defines the `(subject, inputs..., outputs..., options, allocator, loc)` order.
- [x] **Boolean parameter convention**: `docs/guides/coding.md` section 4 limits bare `bool` parameters to single-property toggle setters and `^bool` widget bindings. Two-state choices use named enums (`Rect_Split_Direction`, `Color_Hex_Format`, `Cursor_Visibility`, `Skeleton_Flip`, `Sprite_Animation_Loop`, `Sprite_Animation_Switch`, `Soft_Pin_Mode`, `Rigid_Chain_Topology`).

### Low priority

#### Code generation / scaffolding tooling

- [x] **Odin codegen script (scene)**: `tools/generate_scene.odin` that prints a scene boilerplate.
- [x] **Odin codegen script (game)**: `tools/generate_game.odin` copies `game/_template` to `game/<name>` behind `make new GAME=<name>`. It refuses an existing directory and every copied file stays under the target.
- [x] **Entity generator**: `tools/generate_entity.odin` prints an `Object_Pool` entity with a handle alias, init, destroy, add, remove, and update. Extra fields come from `name:type` arguments.

#### IDE / LSP improvements

- [x] **`package.odin` files**: `engine/package.odin` and `engine_sdl3/package.odin` carry a package doc comment for LSP hover. `engine_runtime` keeps its package comment in `engine_runtime.odin`.

#### LLM context optimization

- [x] **Import map**: `docs/guides/architecture.md` lists the imports for all 97 non-test files in `engine/`, `engine_runtime/`, and `engine_sdl3/`. The engine imports `vendor/karl2d` and the core library. Image loading and saving go through karl2d's image module.

#### Documentation format

- [x] **ASCII art diagrams**: For complex systems (input layer model, UI command pipeline), add ASCII diagrams.

### Done

- **Architecture diagrams**: `docs/guides/architecture.md` shows the input layer flow from platform events to a gameplay query. It also shows the UI command pipeline from a widget to `ui_render`, including the drop when the command buffer is full.
- **Scene generator**: `tools/generate_scene.odin` prints a scene skeleton with init, update, fixed update, draw, and destroy callbacks. Run `make scene ARGS=<SceneName>`.
- **Generated API index**: `docs/reference/api_index.md` comes from `tools/generate_api_index.odin`. It groups procs by task and shows one-line signatures with a short intent. `make api-index` writes it and `make check` fails when it is stale.
- **Task recipes and start guide**: `docs/recipes/` covers scene, sprite, UI panel, input action, asset load, image, shader, physics body, save file, settings menu, pause menu, autosave, and audio playback. `docs/start_here.md` covers the gate commands, the frame loop, the scene lifecycle, the engine state and game state split, and the starter template.
- **Starter template**: `game/_template/` compiles and runs, and `make new GAME=my_game` copies it, including `desktop/desktop.odin`. It has `Menu` and `Play` scenes, a settings panel, input bindings, audio buses, saved settings, a fullscreen toggle, and a rebind UI. `make check` also checks that the template still compiles.
- **Architecture docs**: `docs/guides/architecture.md` covers the frame order, runtime and platform hooks, module graph, per-file import map, arena rules, allocator audit, input layers, fixed step, and save format. `engine/package.odin` and `engine_sdl3/package.odin` add package comments.
- **Doc comments**: Every exported top-level name in `engine/` has a `//` comment, and non-obvious struct fields are documented. `odin doc engine` shows them.
- **Panic-free defaults**: No engine proc calls `panic` on bad input. A recoverable failure returns an error, a `found` flag, or `false`; an `assert` covers a programmer error. `logger_panic` exists but no engine proc calls it. The rule is in `docs/guides/coding.md` section 7.
- **Return value docs**: The `(T, bool)` procs name the condition in the doc comment, for example "returns found = false for a stale handle". No wrapper says only "returns true on success".
- **Vet gate**: `make check` vets the game, the integration tests, and the standalone tools with the vet flags, and needs no suppressions. The one omitted compiler flag is `-disallow-do`, because `vendor/karl2d` uses `do`; the exception is in `docs/guides/coding.md` section 9.
- **Tests as documentation**: `engine/` has 61 `*_test.odin` files: 59 hold the unit cases, `ui_test.odin` holds the shared UI test helpers, and `ui_api_test.odin` is the compile check. The Linux gate runs 831 cases; one macOS-only case is skipped there. Tests use `@(test)` + `core:testing` with Given/When/Then style in `package engine`; `tests/integration/` has 82 test cases that run with a karl2d fake for the render and audio backends and the nil platform for window calls. `tests/audio_stream/` decodes an OGG fixture with the nil platform and nil audio. Test procs follow `<subject>_<behavior>`, and files use `<subject>_test.odin`.
- **Error annotations**: Every proc in `engine/` that returns an error or an error with a value carries `@(require_results)`. `engine_sdl3/` has no error-returning proc, and call sites handle or explicitly discard the result.
- **Rejected patterns**: A new defect gets a regression test and a roadmap track, not a `// KNOWN BUG` comment, because the comment outlives the fix. No OpenCode skill copies the API into `.opencode/skills/`: the copy drifts from the code, so the repo stays the source.
- **Cross-references**: The main entry procs name their recipe with `See docs/recipes/<name>.md` and carry a short `Example:` line. This is a plain comment convention; Odin has no example attribute.
- **Visual harness**: `make shots` captures every example and builds a contact sheet. `make shots-ui` captures the debug, settings, and paused panels. Images stay in `shots/`.
- **Scripted play and trace**: `make play SCENARIO=<name>` runs a JSON scenario with no window and checks a JSONL trace. `make check-play` runs every scenario. The format is in `docs/examples/README.md`.
- **Doctor and gate**: `make doctor` lists missing tools without installing them. `make gate` runs the check, the formatting check, the tests, the game tests, `make check-assets`, and `make check-tracks`.
- **Review CLI**: `--example` is strict, `--list-examples` prints every scene name, and screenshot failures name the cause. The flags are in `docs/examples/README.md`.

---

## Game examples

### Wave 1

- [x] **Shared shell**: `game/examples` has a launcher, a font-safe settings panel, pause, a debug overlay, and `.saves/examples/settings.json`. A headless test checks that every `Example_Id` is registered.
- [x] **Bullet heaven**: 1000 pooled enemies, a spatial hash, XP gems, one upgrade choice, and a win or lose state. See `docs/examples/bullet_heaven.md`.
- [x] **Auto chess**: 8x8 board, three unit types, buy phase, one opponent, and a seeded deterministic battle. See `docs/examples/auto_chess.md`.
- [x] **Trials physics**: A bike with a 16-particle rear wheel, shape matching, a smooth height-field course, a cosmetic front wheel, frame, and rider. A regression test drives the whole course to the finish. See `docs/examples/trials.md`.
- [x] **Bunnymark**: 1000 to 20,000 code-built sprites, live controls, and a once-per-second print. See `docs/examples/bunnymark.md`.

### Wave 2

- [x] **Factory**: A 16x16 grid with a miner, belts, an assembler, one recipe, a fixed tick, and a versioned grid save. A test runs the same ticks twice and compares every cell. See `docs/examples/factory.md`.
- [x] **RTS**: 20 units per side, box select, move and attack orders, unit separation, parallel movement lanes, one enemy wave, a single-start engine path query, a game-side group flow field, and a minimap with units and the camera rectangle. See `docs/examples/rts.md`.

### Wave 3

- [x] **Colony sim**: Eight colonists, three needs, four jobs, a 60 s day cycle, and one raid. A fixed-array world saves to `.saves/examples/colony.json` at version 1. A test runs one day without starvation or deadlock, and one step stays under the 2 ms budget. See `docs/examples/colony_sim.md`.
- [x] **4X**: A 20x20 map, three cities, warriors and scouts, a turn loop, fog from unit and city vision, and a simple greedy AI. The world saves to `.saves/examples/four_x.json` at version 2. A test plays ten turns twice, compares the results, and checks the 16 ms turn budget. See `docs/examples/four_x.md`.

### Wave 4

- [x] **Wave 4 scenes**: Platformer, Physics Puzzle, Tower Defense, Roguelike,
  and Stealth. Each page is in `docs/examples/`.
- [x] **Save migrations**: The 4X world and the roguelike floor save at version 2. A version 1 fixture for each loads and fills the new field, `last_event` for 4X and `floor_seed` for the roguelike. See `docs/examples/four_x.md` and `docs/examples/roguelike.md`.

### Wave 5

- [x] **Skeleton demo**: A rigged hero with idle, walk, and slash clips, plus a
  two-bone IK aim. See `docs/recipes/skeleton.md`.

### Asset pack (milestone 5)

The authoring pipeline is archived in `docs/archive/asset_pipeline.md`. M0 through M5 are
complete, so the Odin `assetc` pipeline builds the examples pack, the nine tracks
play SF2 presets, and no Python remains. The game_test demo later gained its own
sprite-only pack.

- [x] **Shared palette**: One 16-color palette drives every pixel.
  `assets/examples/pack/palette.json` is a build output copied from
  `assets/examples/source/palette.json`.
- [x] **Manifest and checker**: `assets/examples/pack/manifest.json` lists
  every file.
  `bin/assetc check` checks both directions, PNG size/alpha/palette, WAV and OGG
  facts, OGG peak with `ffmpeg` when present, and atlas tile bounds. It needs
  only `ffmpeg` for the level check.
- [x] **Deterministic generator**: `make assets` rebuilds every procedural file
  byte-for-byte on one machine with the same Odin tool and the same
  `ffmpeg`/libvorbis version. The OGG bytes depend on the encoder version, even
  with the fixed serial and CRCs.
- [x] **Shared audio**: Six synthesized SFX and nine sampled tracks. The tracks
  play SF2 presets from FluidR3_GM, an MIT-licensed General MIDI font, and each
  instrument keeps an oscillator fallback. The font is a system package
  (`soundfont-fluid` on Arch or `fluid-soundfont-gm` on Debian), and the
  manifest records its SHA-256. The launcher and the scenes that own a track
  have their own track.
  The Wave 4 scenes and `Skeleton_Demo` reuse the launcher track. The sources are
  `assets/examples/source/audio/music/*.song.json`. `bin/trackc` renders them at
  44.1 kHz stereo, and `assetc build` writes the OGG. See
  `docs/guides/music.md`. The temporary M3 synth is gone.
- [x] **Pilot integration**: Bullet heaven sprites and sound, the bunnymark
  bunny, the trials tire, the launcher logo, the shared menu background, the
  hero rig, and the settings badge. Every path falls back when the pack or GPU
  is missing.
- [x] **Per-scene music switching**: The shell starts the current scene's loop
  and stops the previous one on a scene change.
- [x] **Procedural-only art**: No image generation model is used. Every image
  and sound effect comes from `bin/assetc` and is reproducible on one machine
  with the same tool versions. The music renders sampled SF2 presets, and the
  font hash is in the manifest.
- [x] **Audio preview**: `make preview` writes a waveform and a spectrogram per
  track under `shots/assets/audio/`. It also writes a waveform and a piano roll
  per song under `shots/assets/tracks/`.
- [x] **Asset contact sheet**: `make preview` writes `shots/assets/sprites.png`
  with every image and a palette strip.

### Asset pipeline hardening (milestone 6)

M6 is complete. See `docs/archive/asset_pipeline.md`.

- [x] **SF2 parser hardening**: Reject duplicate generators for every operator,
  require the final `pbag` and `ibag` terminator, reject a loop that starts
  before the sample in a looping mode, reject `sample_rate == 0`, and apply the
  preset zone's `scale_tuning`. Add synthetic-font tests for each case. Run the
  real FluidR3_GM font and `make assets`.
- [x] **Tracker CLI flag validation**: Reject `--fallback-osc` with
  `--require-soundfont`, `--soundfont` with `--fallback-osc`, and
  `--soundfont-license` without `--soundfont`. Clone the `ROBI2D_SOUNDFONT`
  base name with the caller's allocator in `tools/trackc/main.odin`. Add CLI
  tests.
- [x] **Doctor font check**: `tools/doctor.sh` reports whether a SoundFont is
  present. The pack hash check stays in `bin/assetc check`, so doctor needs no
  external hash tool and no pinned font hash.
- [x] **Source schemas**: `docs/schemas/` holds draft 2020-12 schemas for
  `.vec.json`, `.rig.json`, `.song.json`, and `pack.json`. The parser stays the
  source of truth.
- [x] **Recipes and agent guide**: `docs/guides/asset_workflow.md` covers the
  build, check, preview, and repair loop. `docs/recipes/vector_asset.md`,
  `rig.md`, and `music_track.md` are short end-to-end examples.
- [x] **Web load and audio budgets**: `assetc check` caps the web `#load` total
  at 4 MiB, one music OGG at 20 s, and one effect WAV at 1.0 s. Atlas and pack
  size budgets stay in place.
- [x] **Preview index and animation strips**: `preview.json` records each atlas
  pivot. Each compiled rig writes one twelve-frame strip per animation.
- [x] **Docs cleanup**: The M5 Python pilot notes moved to
  `docs/archive/asset_lessons.md`. The current guides, roadmap, and this backlog
  match the code.
- [ ] **SF2 feature gaps (trigger-based)**: Do not schedule these until a song
  or font needs them.
  **Trigger:** a chosen preset, font, or song uses a missing feature.
  - [ ] Modulators and filter generators: when a chosen preset relies on them.
  - [ ] Stereo-linked samples: when a stereo font is used or the mix needs
    width.
  - [ ] Velocity: when the song format gains a velocity column.
  - [ ] Polyphony: when a song needs chords on one channel, or a preset layers
    more than 8 zones.
  - [ ] Duration cap: when a song exceeds the memory budget.

---

## Demo and in-game tools

### High priority

#### Debug overlay

- [x] **World / hitbox visualizer**: Settings "Show Hitboxes" and the Debug overlay toggle draw the camera world rectangle, solid grid cells, object-pool AABBs, and active collision pairs.
  - [x] Grid map cells, camera world rect, object-pool AABBs, collision pairs.
  - [x] Draw-call / batch flush count exposed in the Debug overlay `Stats` tab via `draw_get_frame_state` and `draw_get_state`.

#### Asset preview

- [ ] **Inline preview thumbnails**: Show preview thumbnails in a panel via `ui_image`. The file-watcher reload half is the engine "Asset hot-reload" item.
  **Trigger:** asset hot-reload (11.2) lands.

#### Input debug panel

- [x] **Live raw state**: The Debug overlay `Input` tab lists held keys, mouse position, held mouse buttons, and gamepad axes and buttons from the engine query procs.
- [x] **Rolling event log**: The existing `Events` tab already keeps the last `DEBUG_OVERLAY_EVENT_LOG_SIZE` events for two seconds and collapses repeats.

#### Scene / pool introspection

- [x] **Scene list**: The Debug overlay `Scenes` tab shows `arena_usage` for the scene and gameplay arenas and lists every `Game_Scene_Id` with an instant force-switch button.
- [x] **Pool counters**: The Debug overlay `Stats` tab shows the current scene name and id, plus bullet, particle, and physics body pool length and capacity where the scene owns them.

### Medium priority

#### Per-frame perf panel

- [x] **In-game histograms**: The Debug overlay `Perf` tab shows a four-bucket frame-time histogram over `FRAME_STATS_WINDOW`, average and peak frame times, and arena/pool capacities.
- [x] **Watch-list**: `Debug_Watch_List` and `debug_watch_set*` in `engine/debug.odin` let game code register named values without heap allocation, and the Debug overlay `Perf` tab renders them.

#### Screenshot & capture

- [x] **Screenshot command**: `--shot` and `--shot-frame` save one PNG. `make screenshot` wraps them.
- [x] **F-key screenshot**: Press F2 in the running game to write `shots/screenshot_<n>.png`. A toast shows the saved path or the error.
- [x] **GIF / frame-sequence capture**: `Gif_Recorder` (`engine/gif.odin`, `engine/screenshot_capture.odin`) encodes animated GIF89a files in pure Odin with a 256-color palette and LZW compression. Pressing F3 in `game_test` records `SCREENSHOT_SEQUENCE_FRAMES` consecutive frames into `shots/capture_<n>.gif`, and `--shot <path.gif> --shot-frames <count>` writes an animated GIF from the CLI (`.png` paths write a numbered PNG sequence via `screenshot_sequence_path`).

#### State save / replay

- [x] **Serialize shared game state**: `Game_Repro_State`, `game_repro_save`, and `game_repro_load` in `game/game_test/game_settings.odin` serialize the shared game settings, active scene ID, camera state, and active scene fields to `.saves/game_test/repro.json` and reload into the same scene.

### Done

- **Debug overlay (F12)**: `game/game_test/debug_overlay.odin` has `Stats`, `Events`, `Input`, and `Inspector` tabs. It shows FPS, frame time, camera state, mouse position, screen size, and the UI command drop count. The rolling event log keeps entries visible for two seconds, collapses consecutive events of one kind, and skips mouse and touch moves. The panel follows a window resize and sits at the top right.
- **F2 screenshot and input tab**: F2 saves `shots/screenshot_<n>.png` and shows a toast with the path or the error. The Debug overlay `Input` tab shows live held keys, mouse state, and gamepad axes and buttons.
- **UI inspector**: Hover reads a widget's id, kind, rect, focus state, and color role. The panel keeps the last widget seen, a draggable title bar moves it, and a bright outline marks the hovered rect. No click means inspecting never activates the widget. Labels, images, separators, and groupbox borders have no id and never appear. Engine fields live on `UI_Context`.
- **Stats HUD**: `test_ui_stats` shows frame time, fps, UI command drops, bullet and particle pool usage, camera state, and mouse world position.
- **Scene controls**: `test_ui_camera` has camera mode buttons, reset, and scene switch.
- **Settings**: `test_ui_settings` covers fullscreen, mute, show hitboxes, audio buses, difficulty, control bindings, and resolution.
- **Progress and widget demos**: Pool, HP, and power readouts, plus tab bar, resolution dropdown, listbox, modal, toast, tooltip, and image preview in `test_ui_widgets`.
- **Rebind window**: The Settings tab has a Controls group with capture, a conflict warning, and Reset. Save Settings writes the bindings into `.saves/game_test/settings.json` with the other settings.
- **Settings save**: The Settings tab has a Save Settings button. The demo loads `.saves/game_test/settings.json` at startup and saves it at shutdown. Audio, UI, graphics, window values, and input bindings use the versioned save format in `engine/save.odin`. `ROBI2D_SAVE_ROOT` and `--save-dir` move the save root.
