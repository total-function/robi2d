# Engine Improvements

> Status tracking for planned engine system enhancements.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Completed

- [x] **Camera configurability** — `camera.odin:8` `//TODO: We should be able to set this up from the game`. `CAMERA_MOVE_SPEED`, `CAMERA_ROTATION_SPEED`, etc. are hardcoded package-level constants instead of configurable fields.
- [x] **Screen size tracking** — `screen_set_size` now accepts `^Game_State`. Automatically re-centers `camera.offset` on resize. Used by the resolution dropdown in the test UI.
- [x] **VM arena allocators** — Replaced scattered per-frame and per-scene allocations with dedicated arena regions. Dramatically reduces allocator pressure, GC overhead, and memory fragmentation.
  - **Frame arena** — `context.temp_allocator` is freed every frame. Do **not** allocate multi-frame data from it (e.g. toast text lives ~180 frames; a temp allocation there would be use-after-free after the first frame wipe).
  - **Scene arena** — `Game_State.scene_arena` cleared on scene transition via `arena_reset` in `scene_manager_switch_scene_instant`. Used for scene-local allocations (bullet pool, etc.). The World scene's `World_Map` is initialized in `world_scene_init` with the scene arena allocator and only its GPU texture is released in `world_scene_destroy`; chunk memory is reclaimed by the arena reset.
  - **Gameplay arena** — `Game_State.gameplay_arena` initialized at startup, available for persistent game data (inventory, player state).
  - Add `arena_init_fixed`, `arena_init_growing`, `arena_reset`, `arena_allocator`, `arena_destroy_growing` helpers wrapping `mem.Arena` / `mem.Dynamic_Arena` (`engine/arena.odin`).
  - Store arena fields on `Game_State` (`game_state.odin:12-13`).
  - Pass arenas explicitly to subsystems via `arena_allocator` (e.g. `bullet_pool_init`, `test_scene_init`) rather than overriding `context.allocator`.
- [x] **Delayed scene switch** — `scene_manager_switch_scene_delayed`. Queued switch processed at the start of the next `scene_manager_update_scene` call. `Scene_Manager` now holds `pending_scene: Maybe(Scene_Id)`; the instant switch clears any queued request.
- [x] **Scene manager nil-check in update/draw** — `scene_manager.odin:31-47` `update_scene` and `draw_scene` deliberately carry no per-frame nil-check (hot path). The "current scene is valid" invariant is established at the single choke point where scenes change, `scene_manager_switch_scene_instant`.
- [x] **Scene key type safety** — `scene_manager_switch_scene_instant` asserts (debug builds) that `scene_id` is registered before touching the map, so a missing ID no longer silently inserts a zero-value scene; the failure surfaces at the point of the bad switch. Release builds still fail on the nil scene procs.
- [x] **`object_pool_clear`** — Batch removal. Resets the pool while retaining capacity.
- [x] **Scene / lifecycle scope** — Removed the planned lifecycle hooks (pause/resume, handle_event), scene stacking, and scene preloading from the roadmap. Overlays (pause/inventory) are handled by the UI layer + draw order + input-layer blocking; `fixed_update` is deferred to *Physics engine (XPBD)*.
- [x] **Double event iteration** — `game_state.odin:25`, `input.odin`, and `ui_engine.odin:29` each called `event_get_events()` independently, re-fetching and re-iterating the event list. `Input_Manager` now owns `events: []Event`; `input_begin` is the single per-frame fetch point, and `ui_begin` / `camera_update` read `input_manager.events`.
- [x] **Input layer event consumption** — `input.odin` used a per-peripheral bit-set that was consumed one-per-query (`keyboard.odin`, `mouse.odin`, `gamepad.odin`), so the first `*_went_down` query for a peripheral dropped all other events for that peripheral in the frame. Consumption now happens only at the UI-grab boundary (`ui_begin`: consume `.Mouse` when hovered, `.Keyboard` when focused); game-layer queries broadcast against karl2d state. Per-layer blocking (cutscenes, etc.) is unaffected — it goes through the `input_layer_block_set` gate.
- [x] **Internal helper naming convention (`_` prefix)**: `camera.odin` internal procs (`_camera_handle_*` input wrappers and `_camera_apply_*` pure helpers) use a leading underscore and `@(private)`. The unit tests in `engine/camera_test.odin` run in the same package, so they still reach the helpers. Public API stays `camera_init`, `camera_update`, `camera_begin`/`camera_end`, `camera_is_target_visible`, `camera_world_to_screen`, `camera_screen_to_world`, `camera_follow`, `camera_go_to`.

---

## Critical bugs

- [x] **`world_map.odin` references undefined type `Size_In_Chunk`**: `world_map.odin:13-14` used `Size_In_Chunk` for width/height fields but the type was never defined anywhere. Replaced as part of the `World_Map` rework: it is now the engine's only public map type: a **pure, layered, chunked tile store** with no rendering state (works headless for pathfinding/save data). Configured via `World_Map_Config(Tile)` (`tile_size`, `layer_count`, `chunk_width`, `chunk_height`, optional `extent`, `allocator`; zero `layer_count` means 1, zero allocator means `context.allocator`). Each `World_Map_Chunk(Tile)` owns a fixed list of layers, each a private dense `_Tile_Layer(Tile)` grid; `world_map_set`/`world_map_get` take a `layer` index (default 0) and assert the range. Chunks are addressed by `Tile_Position` via sorted-array binary search; bounded-or-unbounded via `Maybe(Tile_Position)` extent (`nil` = unbounded); heap/arena-backed so individual chunks can be loaded/dropped. Dropped chunks retire to a `free_chunks` LIFO stack and are recycled (every layer resized and zeroed) on the next `_world_map_ensure_chunk`. Coordinate conversions use floor division/mod so negative tile/chunk positions resolve correctly. Camera-driven streaming is a single `world_map_update(camera, screen_size, load_ring, unload_ring)` call that loads visible chunks (plus ring) and unloads chunks beyond the visible range + ring (`unload_ring >= load_ring` is asserted); chunk management is `_`-private. The old public `Grid_Map` type and its pixel converters were removed, so users create maps only through `World_Map`. Verified by `engine/world_map_test.odin`.
- [x] **`grid_map_init` uses `Entity` instead of `Cell`** — `grid_map.odin:18` created `make([dynamic]Entity, allocator)` instead of `make([dynamic]Cell, allocator)`, breaking the polymorphic `$Cell` type parameter.
- [x] **`grid_map_add` typo and missing position arg** — `grid_map.odin:29` parameter name was `drid_map_position` (missing 'g'). `grid_map_add` / `grid_map_delete` / `grid_map_get` now pass the position to `grid_map_calculate_index` (previously always index 0). The file was later removed with the `Grid_Map` type.
- [x] **`grid_map_calculate_index` no bounds checking** — `grid_map.odin:45-50` now asserts that `x/y` are within grid dimensions; out-of-bounds access fails loudly instead of panicking with memory corruption.
- [x] **Odin maps allocated from `Dynamic_Arena` can panic with "allocation not aligned to a cache line"** — Fixed upstream by Odin issue #4195. The pinned toolchain (`dev-2026-10`, commit `93c7cbe`) makes `mem.Dynamic_Arena` respect the requested alignment, so maps allocated from an arena are cache-line aligned, including after `arena_reset`. Regression tests live in `engine/arena_test.odin`. Arena reset still invalidates an existing map, so maps that must outlive a reset use the heap. The old failure hit the texture atlas descriptor on `gameplay_arena`; the atlas now uses the heap because it is process-lifetime data.

---

## High priority

### Dual grid tilemap

Binary tile transition system using a 4-corner neighbor mask and half-tile offset rendering. Enables smooth visual blending between two tile types (e.g. grass/path) with only 16 tileset entries.

- [x] **Renderer separation** — tiles are values in storage; how they are drawn is a renderer. `engine/world_map_render.odin` provides three explicit renderers over any layer: `world_map_render_draw_dual_grid` (4-corner mask blending for one `active_type`), `world_map_render_draw_plain` (tile value → `Texture_Atlas_Tile` via an index slice), and `world_map_render_draw_animated` (tile value → `Texture_Atlas_Animation`, frame from `elapsed_time`). Each takes a small options struct (`Dual_Grid_Draw_Options`, `Plain_Draw_Options`, `Animated_Draw_Options`) and reads through `world_map_get`; plain/animated skip unloaded chunks and are constrained to enum/integer tile types (indexed by `int(tile)`), while dual grid draws the mask-0 background tile where chunks are unloaded. A renderer can be added without touching storage.
- [x] **`dual_grid.odin` is technique-only** — holds `DUAL_GRID_DEFAULT_MASK_TO_TXTY` (4-bit corner mask → 4x4 tileset coordinate, bit order TL/TR/BR/BL) and `_dual_grid_draw_cell(texture, tile_size, position, mask, mask_to_txty)`; no map types and no tileset type. The World_Map mask/cache lives in `world_map_render.odin` (4-entry chunk cache keyed by map and layer, unloaded chunks read as inactive). The map owns `tile_size`, so there is no separate tileset struct and no tile-size assert.
- [x] **Integration with `World_Map` layers** — renderers take a `layer` index, so terrain (dual grid), decoration (plain), and overlay (animated) share one map, one `world_map_update`, and one chunk pool; the game selects the renderer per layer at draw time. The World scene (`game/game_test/world_scene.odin`) uses all three; the Test scene keeps its non-map demos.
- [x] **World scene gameplay demo** — `Game_Scene_Id.World` owns its `World_Map` in `World_Scene_Data` (no globals): a player moves with WASD/arrows/gamepad, collides against solid Tree/Rock/Water tiles (`world_map_get` + `world_map_pixel_to_tile`, axis-separated AABB), the camera follows the player, chunk streaming is player-centered, bullets are culled on solid tiles (`bullet_pool_cull_solid_tiles`), and an editor mode paints/erases all three layers. The Test scene no longer touches the map. The initial map lives in `game/game_test/assets/world_initial.json`, embedded with `#load`; the game passes its name tables to `world_map_asset_load`.
- [x] **World map asset loading**: `engine/world_map_asset.odin`: `world_map_asset_load(world_map, bytes, config)` applies `{"tiles": [{layer, tile, positions}]}` JSON to any `World_Map(Tile)`. The caller supplies `tile_names` and `layer_names` tables, so the engine holds no game names. Positions are `[x, y]` tile coordinates. An unknown name or a layer index outside `layer_count` skips that group with a warning, so one bad group cannot discard the rest of the file, and a bad layer index cannot reach `world_map_set` (its range assert is compiled out in release builds). Covered by `engine/world_map_asset_test.odin`.
- [x] **Tileset asset template** — 4×4 grid of 16 transition sub-images. `vendor/karl2d/examples/dual_grid_tilemap/tileset_path.png` copied to `game/game_test/assets/` for the demo. Plain/animated layers reuse `game_texture_atlas` tiles (`tree_oak`, `rocks`) and animations (`water_drop`, `imp_blue_walk`).

### Error handling on resource loading

- [x] **Error returns everywhere** — Every loader in `audio_clip.odin`, `audio_sound.odin`, `audio_stream.odin`, `shader.odin`, `texture.odin`, and `render_texture.odin` returns `(value, err: Asset_Error)`. The kind separates a missing file, an unreadable file, out-of-memory at read time, invalid data, and a backend that refused the resource. Whole-file loaders read the file first, so read errors are exact; a decode-time out-of-memory reports `Invalid_Data` because karl2d does not expose its cause. Tests live in `engine/asset_test.odin`. See `docs/asset_system.md`.

### Resource / asset manager

- [x] **Asset cache** — `engine/asset_cache.odin` keys entries by path and kind, counts references, and frees at zero. The cache is optional, so a game can keep calling the plain loaders. Shaders key on both files. Tests inject a loader and a destroy callback, so no GPU is needed. See `docs/asset_system.md`.
- [ ] **Async / background loading** — All loads are blocking. No streaming or background asset loading.
- [ ] **Asset hot-reload** — No file watcher or mechanism to reload textures/shaders/sounds on disk change.
- [ ] **Asset manifest / packing** — No manifest file or archive format.

### Input action mapping

The input system lives in a single file, `engine/input.odin` (manager + bindings + action maps). Its internal sections (manager / bindings / action map / action queries) are the intended split lines if the action layer ever grows into its own subsystem.

- [x] **Action-based input** — `Input_Action_Map($Action)` with `input_bind`/`input_unbind`, plus `input_action_is_held` / `went_down` / `went_up` / `axis` queries. See `game/game_test/game.odin` for usage.
- [x] **Engine-provided camera actions** — `Input_Camera_Action` enum + `Input_Action_Map` on `Game_State` (`camera_action_map`). `input_camera_map_init` applies default bindings (`input_camera_map_bind_defaults` re-applies after clearing); `camera_update` consumes the map in Interactive mode: WASD/arrows/left stick move, Z/X/right stick rotate, wheel/±/shoulders zoom, R/Back reset. Games override or extend via the normal `input_bind` / `input_unbind` / `input_clear_bindings` procs. Mouse-drag pan and wheel zoom stay raw (no binding types for motion/wheel).
- [x] **Input rebinding UI** — `input_bindings_conflict`, `input_action_has_conflict`, and `input_capture_binding` exist. The Settings window has a Controls group with capture, Save, Load, and Reset. `input_capture_binding` handles key, mouse, and gamepad buttons from events, and polls gamepad axes because karl2d has no axis event.
- [x] **Gamepad deadzone** — `_gamepad_apply_deadzone` in `gamepad.odin`; per-map configurable via `Input_Action_Map.deadzone` (`input_map_init` defaults to `GAMEPAD_DEFAULT_DEADZONE`).
- [ ] **Key chords / combinations** — No ergonomic way to detect combinations like Ctrl+Shift+S. Landing spot: additive `Chord_Binding` variant in the `Input_Binding` union (one new case per query switch); `required_modifiers` on keyboard/mouse bindings is the existing mini-version.
- [x] **Saved / serialized bindings** — `input_binding_to_string` and `input_binding_from_string` cover every binding kind. The demo writes `input_bindings.txt` and loads it at startup. Unions and `bit_set[Keyboard_Modifier]` use an explicit `kind:value` format.
- [ ] **Multiple maps swapped at runtime** — Control-scheme switching (on-foot vs vehicle, gameplay vs photo mode). No engine change needed: game code holds several `Input_Action_Map(Game_Action)` values and selects per frame; signatures already take the map as a parameter.
- [x] **Text input event** — `Event_Text_Input` wraps karl2d's typed rune event. The UI prefers typed runes and keeps the key-code fallback.
- [ ] **SIGINT-safe leak reporting** — The debug tracking allocator (`engine/debug.odin`) reports at graceful exits only: Escape / Start (Quit action), Exit Game button, or window close. Ctrl+C sends SIGINT and kills the process before any report can run. Proper handling needs per-platform signal code (`core:linux.sigaction` on Linux, `SetConsoleCtrlHandler` on Windows) that flags the main loop to exit gracefully.

### Desktop input backend (SDL3)

SDL3 (Simple DirectMedia Layer 3) for **peripheral input only** — keyboard, mouse, gamepad, text. The karl2d platform backends (X11/Wayland/Win32/macOS) keep owning windowing and render glue; SDL3 is initialized with `SDL_INIT_EVENTS | SDL_INIT_GAMEPAD` only (`SDL_INIT_GAMEPAD` implies joystick/events; no `SDL_INIT_VIDEO`).

- [ ] **Existing `vendor:sdl3` bindings** — Use Odin's bundled package (present in dev-2026-07-nightly: `sdl3_events.odin`, `sdl3_gamepad.odin`, `sdl3_init.odin`, etc.) via `import sdl3 "vendor:sdl3"`. No vendoring required.
- [ ] **System dependency** — Bindings link against `system:SDL3` (`SDL3.lib` on Windows). Desktop builds need the SDL3 runtime (`libSDL3.so`) installed; build gating needs a decision for systems without it.
- [ ] **Event translation** — Bridge `SDL_Event` (`SDL_EVENT_KEY_DOWN/UP`, `SDL_EVENT_MOUSE_*`, `SDL_EVENT_GAMEPAD_*`, `SDL_EVENT_TEXT_INPUT`, `SDL_EVENT_JOYSTICK_*`) into karl2d's `Event` union; desktop platforms optionally read events from SDL3 instead of the native loop, feeding the existing `Input_Manager` / `input_begin`.
- [ ] **Text input event** — Expose SDL3 native text/IME input as `Event_Text_Input` (files the `event.odin` gap listed under *Input action mapping*).
- [ ] **Gamepad hotplug** — `SDL_EVENT_GAMEPAD_ADDED/REMOVED` → connect/disconnect events; karl2d currently has no hotplug notification.
- [ ] **Axes + deadzone** — Normalize axis values with a configurable deadzone via the SDL3 gamepad API (`GetGamepadAxis`, `SDL_EVENT_GAMEPAD_AXIS_MOTION`) instead of raw values (`gamepad.odin:49-51`), and a gamepad count query (`SDL_GAMEPAD_COUNT`).
- [ ] **Mouse caveat** — Mouse position/delta may still come from the platform backend where SDL requires window-attached events; SDL3 supplies keyboard/gamepad/text where window-free operation suffices. Scope decision documented at implementation time.

### ECS / game object system

- [ ] **Entity-component-system** — No entity, component, or system abstractions. `Object_Pool` is a generic handle map, not an ECS.
- [ ] **Scene graph** — No parent-child transforms, no spatial hierarchy, no node tree.
- [ ] **Prefab system** — No serializable template for creating game objects with predefined components.

### Particle system

- [x] **Particle emitter** — `engine/particles.odin` has a fixed-capacity pool, a seeded emitter, and sprite rendering. The Test scene fires a burst.
- [x] **Particle lifecycle** — Spawn rate, lifetime range, velocity angle and spread, acceleration, color over life, size over life, and spin are supported.

### Animation system

- [x] **Sprite animation** — `engine/sprite_animation.odin` adds play, pause, stop, restart, loop, and speed. `engine/sprite_animation_state_machine.odin` adds named states, an allowed transition list, and frame, finished, and state events. The World demo uses idle, walk, and attack.
- [~] **Tweening** — `animation.odin` now provides `Animation($T)` (Follow/GoTo modes), `Tween_Ease` (Linear/EaseOut/SmoothStep), `animation_apply_ease`, `animation_set_follow` / `animation_set_go_to` / `animation_update`; used by the camera. Missing: named easing procs (`ease_in_out_cubic`, `ease_out_back`) and tweening of scale/rotation/color.
- [x] **Texture atlas animation** — Playback exists: `texture_atlas_draw_animation` / `texture_atlas_get_animation_index` in `texture_atlas.odin` support Forward/Backward/Ping_Pong_Forward/Ping_Pong_Backward.

### Physics / collision

- [x] **Collision detection** — `engine/collision.odin` adds circle, line, and polygon queries plus contact normal, depth, and point.
- [x] **Raycasting** — `engine/raycast.odin` adds ray vs rect, circle, segment, and `World_Map` with DDA.
- [x] **Spatial partitioning** — `engine/spatial_hash.odin` uses a fixed-capacity bucket table for broad-phase queries.
- [x] **Pathfinding** — `engine/pathfinding.odin` adds bounded A* with an octile heuristic, optional 8-way movement, no corner cutting, and a node cap.

### Audio gaps

- [ ] **`audio_sound` getters** — Setters exist for volume/pan/pitch but no getters (`audio_sound_get_volume`, `audio_sound_get_pan`, `audio_sound_get_pitch`).
- [ ] **Seek / playback position** — No `audio_sound_set_position` or `audio_sound_get_position` for seeking or querying playback time.
- [ ] **`create_sound_instance` not exposed** — karl2d supports playing the same sound multiple times without duplicating data, but the engine does not wrap this.
- [ ] **Audio spatialization** — No 2D positional audio (volume falloff, pan based on listener distance).
- [ ] **Audio mixer groups / buses** — No SFX/Music/Voice/Master buses with independent volume control.
- [ ] **Audio fade in/out** — `audio_sound_play`/`stop` are instantaneous. No `audio_sound_fade_in(ctx, duration)` / `audio_sound_fade_out(ctx, duration)`.
- [ ] **Gamepad vibration duration** — `gamepad.odin:53-55` sets vibration level but no way to auto-stop after N ms.

### Save / load system

- [ ] **Game state serialization** — No save/load of game state, checkpoint system, or settings persistence.
- [ ] **Settings persistence** — No way to persist audio volume, resolution, control bindings, or graphics settings.

### Random number generator

- [ ] **Seeded RNG** — No `rand_range`, `rand_int`, `rand_float`, `rand_shuffle`, or seeded PRNG utilities.

---

## Medium priority

### Audio / input polish

- [ ] **Audio DSP effects** — No low-pass filter, reverb, or effect chain support.
- [ ] **Microphone / audio capture** — No recording API.
- [ ] **Touch input** — No touch/gesture APIs for mobile/tablet builds.
- [ ] **Custom input layers** — `Input_Layer` is a fixed enum (Cinematic, UI, Dialog, Gameplay, Global). Users cannot define custom layers.

### Math / utility expansions

- [~] **Tweening / easing** — `animation_apply_ease` (`animation.odin`) covers Linear/EaseOut/SmoothStep; linear lerp via `linalg`. Missing `inverse_lerp`, `remap`, `smoothstep`, `ease_in_out_cubic`, `ease_out_back`.
- [~] **`Rect` expansions** — `rect.odin` now wraps overlap/intersection (`rect_overlap`), point-in-rect, middle/corner points, `rect_create`, shrink/expand, and the four `rect_cut_*` helpers. Missing `rect_from_min_max`, `rect_from_center_size`, `rect_union`, `rect_contains_rect`, `rect_expanded_to_contain_point`, `rect_split`.
- [ ] **`Vec` expansions** — `vec_lerp`, `vec_normalize`, `vec_length`, `vec_distance`, `vec_dot`, `vec_reflect`. Integer vector types (`Vec2i`, `Vec2u`).
- [ ] **`Color` expansions** — `color_lerp`, `color_darken`, `color_lighten`, `color_from_hex`, `color_to_hex`, `color_from_hsla`, `color_to_hsla`. Missing common constants (`COLOR_CYAN`, `COLOR_PINK`, `COLOR_TRANSPARENT`).
- [ ] **Shape drawing** — `shapes_draw_rounded_rect`, `shapes_draw_ellipse`, `shapes_draw_arc`, `shapes_draw_polygon`.
- [ ] **Noise** — Perlin noise, simplex noise, or value noise functions.

### Data structures

- [ ] **`Flat_Index_Table`** — Arena-friendly open-addressing index table for build-once/read-many lookups. Uses one contiguous `[]u32` probe array, an explicit allocator, and a single allocation/free lifecycle instead of Odin's built-in `map`. Candidate use: `texture_atlas_get_tile` / `texture_atlas_get_animation` if sorted slices plus binary search are insufficient for a hot path or large atlas. Related to the `Dynamic_Arena` map alignment problem documented under Critical bugs.

### Rendering / graphics

- [ ] **Post-processing pipeline** — No render passes, bloom, blur, color grading, or render-to-texture chains.
- [ ] **Screen-space effects** — No screen shake, fade-to-black, or scene transitions.
- [ ] **Sprite batching control** — No way to force a batch flush, set batch size, or query batch state.
- [ ] **Sub-texture / sprite type** — No `Sprite` or `SubTexture` type to hold a texture + source rect pair.
- [ ] **Texture atlas packer** — No runtime bin-packer for atlas packing.
- [ ] **Shader error diagnostics** — Compile errors are silently swallowed (`shader.odin:15-29`). Expose log/errors.
- [ ] **Shader uniform introspection** — No way to enumerate uniforms or query attributes at runtime.
- [ ] **`shader_set_constant` uses `any`** — `shader.odin:43-45` loses type safety; wrong types silently produce garbage.

### Grid map

- [x] **`grid_map_delete` and `get` also ignore position**: Same bug as `grid_map_add`: `grid_map_calculate_index(grid_map)` was called without passing the position param at lines 36 and 41. Now passes `grid_map_position`. The old `test_grid_map` test file was removed with the `Grid_Map` type; tile position handling is covered by `engine/world_map_test.odin`.

### Physics engine (XPBD softbody)

The engine has its own physics plan. It does not wrap a third-party rigid-body
engine. Extended Position Based Dynamics (XPBD) handles soft bodies such as
cloth, jelly, and rope. The solver runs in a fixed-timestep loop owned by the
scene.

- [x] **Fixed-timestep loop**: `Scene.scene_fixed_update` runs from a 1/60 s
  accumulator with a 5-step cap and a 0.25 s frame clamp. `Game_State` exposes
  `fixed_alpha`; render interpolation remains a game choice.
- [x] **Solver core**: `engine/xpbd.odin` runs position-based projection with
  inverse-mass-complemented Lagrange multipliers in the fixed update.
- [x] **Constraint types**: Distance, bending, and triangle-area constraints for
  near-incompressible 2D bodies.
- [x] **Body types**: Cloth, closed blob, and rope builders exist.
- [x] **World lifecycle**: The solver is created in `scene_init` with the scene
  arena and destroyed on scene switch.
- [x] **Soft-body collision**: Particles collide with solid world tiles and with
  particles from other bodies. Contacts use particle pushout, not edge
  manifolds. The solver owns vertices; one `Object_Pool` entry holds one body
  handle.
- [x] **Unit scale**: The solver uses world pixels. The demo defines 32 pixels
  per meter and derives gravity. See `docs/physics.md`.
- [x] **Debug rendering**: `xpbd_solver_draw` draws points and constraints. The
  Physics demo toggles it from its HUD.

---

## Low priority

### Engine core

- [~] **`engine_shutdown` nil-guard** — `engine.odin:25-27` does not check if internal state is nil before shutdown. Low value: karl2d's own `shutdown` already asserts `s != nil` with a descriptive message (`vendor/karl2d/karl2d.odin:208-210`).
- [ ] **`Game_State` extensibility** — `game_state.odin:3-13` has no `user_data` pointer or allocator field. Users must build their own state alongside it.
- [ ] **`Window` lifecycle** — `window.odin` has no `window_destroy`. `title` string is never freed. No resize/focus/close callbacks.
- [ ] **Frame allocator exposure** — karl2d uses an internal frame arena, but the engine does not expose it for user allocations.
- [ ] **Hot-reload support** — karl2d has `set_internal_state()` for hot reload; the engine does not expose it.

### Documentation

- [ ] **Zero doc comments in engine** — None of the 35 `.odin` files have any doc comments (`///` or `/* */`).
- [ ] **No package-level docs** — No overview explaining architecture, module relationships, or design philosophy.
- [ ] **Undocumented camera constants** — `camera.odin:9-19` no units or explanation for speed/rotation/zoom values.
- [ ] **Undocumented `Input_Manager` model** — The peripheral event consumption pattern is subtle and undocumented.
- [ ] **Undocumented `Texture_Atlas_Animation_Type`** — No explanation of `Ping_Pong_Forward` vs `Ping_Pong_Backward`.

### Testing

- [x] **Unit tests**: 24 `@(test)`-based files beside the source in `engine/`, including `collision_test`, `input_binding_test`, `particles_test`, `pathfinding_test`, `raycast_test`, `spatial_hash_test`, `sprite_animation_test`, `sprite_animation_state_machine_test`, and `xpbd_test`. They use `core:testing` in `package engine`. Integration tests in `tests/integration/` run with a karl2d fake for the render and audio backends. Run via `make test-unit` / `make test-integration`.
- [~] **No mock/stub patterns** — Input, asset loading, and rendering are still coupled to global karl2d state, but `tests/integration/k2_fake.odin` stubs the render and audio backends. The platform backend cannot be stubbed: karl2d beta-4 keeps it in the package constant `pf`.
- [x] **Extend `_` internal-naming convention to other engine files**: Every engine file now follows the guide: a name that starts with `_` also carries `@(private)`. The unit tests run in `package engine`, so they reach those names without widening the exported surface.

### Profiling / debugging

- [~] **Frame time / FPS counter** — `engine_get_frame_time` (`engine.odin:29-31`) exists and the game_test demo displays FPS. No engine-level FPS counter utility yet.
- [ ] **Scoped timers** — No `$scoped_timer` or RAII-style timing instrumentation.

### Builder / factory patterns

- [ ] **No builder for `Engine_Init_Options`** — Struct is opaque, no builder with defaults + overrides.
- [ ] **No factory for `Camera`** — `camera_init` mutates in-place instead of returning a value.
- [ ] **Sprawling draw signatures** — `shapes.odin`, `texture.odin` use many optional params instead of a `Draw_Options` struct.
