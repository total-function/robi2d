# Engine Improvements

> Status tracking for planned engine system enhancements.
> Open defects and their fix order are in `docs/roadmap.md`. This file tracks
> features, not the bugs found in the 2026-11-01 review.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Completed

- [x] **Camera configurability** — `Camera` has fields for move, rotation, and zoom speed, the default zoom, the zoom limits, follow speed, and visibility padding. The old hardcoded constants are gone. `camera_init` sets them from `DEFAULT_CAMERA`.
- [x] **Screen size tracking** — `screen_set_size(width, height)` resizes the drawing area. `camera_update` handles `Event_Screen_Resize` and `Event_Window_Scale_Changed`: it updates `camera_scale` from `window_get_scale` and re-centers `camera.offset`. Used by the resolution dropdown in the test UI.
- [x] **VM arena allocators** — Replaced scattered per-frame and per-scene allocations with dedicated arena regions. Dramatically reduces allocator pressure, GC overhead, and memory fragmentation.
  - **Frame arena** — `context.temp_allocator` is freed every frame. Do **not** allocate multi-frame data from it (e.g. toast text lives ~180 frames; a temp allocation there would be use-after-free after the first frame wipe).
  - **Scene arena** — `Engine_State.scene_arena` cleared on scene transition via `arena_reset` in `scene_manager_switch_scene_instant`. Used for scene-local allocations (bullet pool, etc.). The World scene's `World_Map` is initialized in `world_scene_init` with the scene arena allocator and only its GPU texture is released in `world_scene_destroy`; chunk memory is reclaimed by the arena reset.
  - **Gameplay arena** — `Engine_State.gameplay_arena` initialized at startup, available for persistent game data (inventory, player state).
  - Add `arena_init`, `arena_reset`, `arena_allocator`, and `arena_destroy` helpers wrapping `mem.Arena` (`engine/arena.odin`). The fixed and growing variants were not needed and are not implemented.
  - Store arena fields on `Engine_State` (`engine_state.odin`). The arenas belong to the engine state, not to the game struct behind `Engine_State.user_data`.
  - Pass arenas explicitly to subsystems via `arena_allocator` (e.g. `bullet_pool_init`, `test_scene_init`) rather than overriding `context.allocator`.
- [x] **Delayed scene switch** — `scene_manager_switch_scene_delayed`. Queued switch processed at the start of the next `scene_manager_update_scene` call. `Scene_Manager` now holds `pending_scene: Maybe(Scene_Id)`; the instant switch clears any queued request.
- [x] **Scene manager nil-check in update/draw** — `scene_manager_update_scene` and `scene_manager_draw_scene` deliberately carry no per-frame nil-check (hot path). The "current scene is valid" invariant is established at the single choke point where scenes change, `scene_manager_switch_scene_instant`.
- [x] **Scene key type safety** — `scene_manager_switch_scene_instant` asserts (debug builds) that `scene_id` is registered before touching the map, so a missing ID no longer silently inserts a zero-value scene; the failure surfaces at the point of the bad switch. Release builds still fail on the nil scene procs.
- [x] **`object_pool_clear`** — Batch removal. Resets the pool while retaining capacity.
- [x] **Scene / lifecycle scope** — Removed the planned lifecycle hooks (pause/resume, handle_event), scene stacking, and scene preloading from the roadmap. Overlays (pause/inventory) are handled by the UI layer + draw order + input-layer blocking; `fixed_update` is deferred to *Physics engine (XPBD)*.
- [x] **Double event iteration** — `engine_state_update`, `input_begin`, and `ui_begin` each called `event_get_events()` independently, re-fetching and re-iterating the event list. `Input_Manager` now owns `events: []Event`; `input_begin` is the single per-frame fetch point, and `ui_begin` / `camera_update` read `input_manager.events`.
- [x] **Input layer event consumption** — `input.odin` used a per-peripheral bit-set that was consumed one-per-query (`keyboard.odin`, `mouse.odin`, `gamepad.odin`), so the first `*_went_down` query for a peripheral dropped all other events for that peripheral in the frame. Consumption now happens only at the UI-grab boundary (`ui_begin`: consume `.Mouse` when hovered, `.Keyboard` when focused); game-layer queries broadcast against karl2d state. Per-layer blocking (cutscenes, etc.) is unaffected — it goes through the `input_layer_block_set` gate.
- [x] **Internal helper naming convention (`_` prefix)**: `camera.odin` internal procs (`_camera_handle_*` input wrappers and `_camera_apply_*` pure helpers) use a leading underscore and `@(private)`. The unit tests in `engine/camera_test.odin` run in the same package, so they still reach the helpers. Public API stays `camera_init`, `camera_update`, `camera_begin`/`camera_end`, `camera_is_target_visible`, `camera_world_to_screen`, `camera_screen_to_world`, `camera_follow`, `camera_go_to`.

---

## Critical bugs

- [x] **`world_map.odin` references undefined type `Size_In_Chunk`**: The old map type used `Size_In_Chunk` for width/height fields but the type was never defined anywhere. Replaced as part of the `World_Map` rework: it is now the engine's only public map type: a **pure, layered, chunked tile store** with no rendering state (works headless for pathfinding/save data). Configured via `World_Map_Config(Tile)` (`tile_size`, `layer_count`, `chunk_width`, `chunk_height`, optional `extent`, `allocator`; zero `layer_count` means 1, zero allocator means `context.allocator`). Each `World_Map_Chunk(Tile)` owns a fixed list of layers, each a private dense `_Tile_Layer(Tile)` grid; `world_map_set`/`world_map_get` take a `layer` index (default 0) and assert the range. Chunks are addressed by `Tile_Position` via sorted-array binary search; bounded-or-unbounded via `Maybe(Tile_Position)` extent (`nil` = unbounded); heap/arena-backed so individual chunks can be loaded/dropped. Dropped chunks retire to a `free_chunks` LIFO stack and are recycled (every layer resized and zeroed) on the next `_world_map_ensure_chunk`. A map may set `on_chunk_load`, which runs after a chunk is allocated so a streamed map can refill it. `world_map_set` returns false outside a bounded extent, and `world_map_get` reports not found there. `world_map_pixel_vec_to_tile` floors a float position before the tile conversion, so negative positions land in the right tile. Coordinate conversions use floor division/mod so negative tile/chunk positions resolve correctly. Camera-driven streaming is a single `world_map_update(camera, screen_size, load_ring, unload_ring)` call that loads visible chunks (plus ring) and unloads chunks beyond the visible range + ring (`unload_ring >= load_ring` is asserted); chunk management is `_`-private. The old public `Grid_Map` type and its pixel converters were removed, so users create maps only through `World_Map`. Verified by `engine/world_map_test.odin`.
- [x] **`grid_map_init` uses `Entity` instead of `Cell`** — The removed `grid_map.odin` created `make([dynamic]Entity, allocator)` instead of `make([dynamic]Cell, allocator)`, breaking the polymorphic `$Cell` type parameter.
- [x] **`grid_map_add` typo and missing position arg** — The removed `grid_map.odin` had a parameter named `drid_map_position` (missing 'g'). `grid_map_add` / `grid_map_delete` / `grid_map_get` now pass the position to `grid_map_calculate_index` (previously always index 0). The file was later removed with the `Grid_Map` type.
- [x] **`grid_map_calculate_index` no bounds checking** — The removed `grid_map.odin` now asserted that `x/y` are within grid dimensions; out-of-bounds access fails loudly instead of panicking with memory corruption.
- [x] **Odin maps allocated from `Dynamic_Arena` can panic with "allocation not aligned to a cache line"** — Fixed upstream by Odin issue #4195. The pinned toolchain (`dev-2026-10`, commit `93c7cbe`) makes `mem.Dynamic_Arena` respect the requested alignment, so maps allocated from an arena are cache-line aligned, including after `arena_reset`. Regression tests live in `engine/arena_test.odin`. Arena reset still invalidates an existing map, so maps that must outlive a reset use the heap. The old failure hit the texture atlas descriptor on `gameplay_arena`; the atlas now uses the heap because it is process-lifetime data.

---

## High priority

### Dual grid tilemap

Binary tile transition system using a 4-corner neighbor mask and half-tile offset rendering. Enables smooth visual blending between two tile types (e.g. grass/path) with only 16 tileset entries.

- [x] **Renderer separation** — tiles are values in storage; how they are drawn is a renderer. `engine/world_map_render.odin` provides three explicit renderers over any layer: `world_map_render_draw_dual_grid` (4-corner mask blending for one `active_type`), `world_map_render_draw_plain` (tile value → `Texture_Atlas_Tile` via an index slice), and `world_map_render_draw_animated` (tile value → `Texture_Atlas_Animation`, frame from `elapsed_time`). Each takes a small options struct (`Dual_Grid_Draw_Options`, `Plain_Draw_Options`, `Animated_Draw_Options`) and reads through `world_map_get`; plain/animated skip unloaded chunks and are constrained to enum/integer tile types (indexed by `int(tile)`), while dual grid draws the mask-0 background tile where chunks are unloaded. A renderer can be added without touching storage.
- [x] **`dual_grid.odin` is technique-only** — holds `DUAL_GRID_DEFAULT_MASK_TO_TXTY` (4-bit corner mask → 4x4 tileset coordinate, bit order TL/TR/BR/BL) and `_dual_grid_draw_cell(texture, tile_size, position, mask, mask_to_txty)`; no map types and no tileset type. The World_Map mask/cache lives in `world_map_render.odin` (4-entry chunk cache keyed by map and layer, unloaded chunks read as inactive). The map owns `tile_size`, so there is no separate tileset struct and no tile-size assert.
- [x] **Integration with `World_Map` layers** — renderers take a `layer` index, so terrain (dual grid), decoration (plain), and overlay (animated) share one map, one `world_map_update`, and one chunk pool; the game selects the renderer per layer at draw time. The World scene (`game/game_test/world_scene.odin`) uses all three; the Test scene keeps its non-map demos.
- [x] **World scene gameplay demo** — `Game_Scene_Id.World` owns its `World_Map` in `World_Scene_Data` (no globals): a player moves with WASD/arrows/gamepad, collides against solid Tree/Rock/Water tiles (`world_map_get` + `world_map_pixel_to_tile`, axis-separated AABB), the camera follows the player, chunk streaming follows the camera, bullets are culled on solid tiles (`bullet_pool_cull_solid_tiles`), and an editor mode paints/erases all three layers. The Test scene no longer touches the map. The initial map lives in `game/game_test/assets/world_initial.json`, embedded with `#load`; the game passes its name tables to `world_map_asset_load`. A chunk that streams back in is refilled from the same JSON through `World_Map.on_chunk_load` and the `chunk_filter` load option.
- [x] **World map asset loading**: `engine/world_map_asset.odin`: `world_map_asset_load(world_map, bytes, config)` applies `{"tiles": [{layer, tile, positions}]}` JSON to any `World_Map(Tile)`. The caller supplies `tile_names` and `layer_names` tables, so the engine holds no game names. Positions are `[x, y]` tile coordinates. An unknown name or a layer index outside `layer_count` skips that group with a warning, so one bad group cannot discard the rest of the file, and a bad layer index cannot reach `world_map_set` (its range assert is compiled out in release builds). Covered by `engine/world_map_asset_test.odin`.
- [x] **Tileset asset template** — 4×4 grid of 16 transition sub-images. `vendor/karl2d/examples/dual_grid_tilemap/tileset_path.png` copied to `game/game_test/assets/` for the demo. Plain/animated layers reuse `game_texture_atlas` tiles (`tree_oak`, `rocks`) and animations (`water_drop`, `imp_blue_walk`).

### Error handling on resource loading

- [x] **Error returns everywhere** — Every loader in `audio_clip.odin`, `audio_sound.odin`, `audio_stream.odin`, `shader.odin`, `texture.odin`, and `render_texture.odin` returns `(value, err: Asset_Error)`. The kind separates a missing file, an unreadable file, out-of-memory at read time, invalid data, and a backend that refused the resource. Whole-file loaders read the file first, so read errors are exact; a decode-time out-of-memory reports `Invalid_Data` because karl2d does not expose its cause. Tests live in `engine/asset_test.odin`. See `docs/asset_system.md`.

### Resource / asset manager

- [x] **Asset cache** — `engine/asset_cache.odin` keys entries by path and kind, counts references, and frees at zero. The cache is optional, so a game can keep calling the plain loaders. Shaders key on both files. An entry also records a hash of its load options, and a later load with other options returns `Option_Mismatch` instead of the wrong resource. Tests inject a loader and a destroy callback, so no GPU is needed. See `docs/asset_system.md`.
- [ ] **Async / background loading** — All loads are blocking. No streaming or background asset loading.
- [ ] **Asset hot-reload** — No file watcher or mechanism to reload textures/shaders/sounds on disk change.
- [ ] **Asset manifest / packing** — No manifest file or archive format.

### Input action mapping

The input system lives in a single file, `engine/input.odin` (manager + bindings + action maps). Its internal sections (manager / bindings / action map / action queries) are the intended split lines if the action layer ever grows into its own subsystem.

- [x] **Action-based input** — `Input_Action_Map($Action)` with `input_bind`/`input_unbind`, plus `input_action_is_held` / `went_down` / `went_up` / `axis` queries. See `game/game_test/game.odin` for usage.
- [x] **Engine-provided camera actions** — `Input_Camera_Action` enum + `Input_Action_Map` on `Engine_State` (`camera_action_map`). `input_camera_map_init` applies default bindings (`input_camera_map_bind_defaults` re-applies after clearing); `camera_update` consumes the map in Interactive mode: WASD/arrows/left stick move, Z/X/right stick rotate, wheel/±/shoulders zoom, R/Back reset. Games override or extend via the normal `input_bind` / `input_unbind` / `input_clear_bindings` procs. Mouse-drag pan and wheel zoom stay raw (no binding types for motion/wheel).
- [x] **Input rebinding UI** — `input_bindings_conflict`, `input_action_has_conflict`, and `input_capture_binding` exist. The Settings window has a Controls group with capture, Save, Load, and Reset. `input_capture_binding` handles key, mouse, and gamepad buttons from events, and polls gamepad axes because karl2d has no axis event.
- [x] **Gamepad deadzone** — `_gamepad_apply_deadzone` in `gamepad.odin`; per-map configurable via `Input_Action_Map.deadzone` (`input_map_init` defaults to `GAMEPAD_DEFAULT_DEADZONE`).
- [x] **Key chords / combinations** — `Input_Chord_Binding` is one additive `Input_Binding` variant with a fixed `INPUT_CHORD_MAX_KEYS` (4) key array, so a chord copies as a value and needs no allocation. `input_chord_binding` rejects an empty list and more than four keys. A chord is held when every key is held, goes down in either press order, and reports one release when the chord breaks. It contributes 0 to `input_action_axis`. Chords with the same key set conflict, whatever the order; a chord and a single key or mouse binding do not. The text form is `chord:Left_Control+S`, and the parser rejects an empty chord, an unknown key, and an over-cap list.
- [x] **Saved / serialized bindings** — `input_binding_to_string` and `input_binding_from_string` cover every binding kind. A keyboard or mouse binding keeps its modifiers and its direction, written as `keyboard:A+Control:-1`, so a reversed binding survives a reload. Text without a direction suffix loads as direction 1. The demo writes `input_bindings.txt` and loads it at startup. Unions and `bit_set[Keyboard_Modifier]` use an explicit `kind:value` format.
- [x] **Multiple maps swapped at runtime** — Action maps stay game-owned and the engine has no global active map. `input_map_swap` exchanges two prebuilt maps in place, so a game can switch control schemes without rebinding. The caller keeps ownership of both maps, must destroy both as usual, and both maps must use compatible allocators that outlive the bindings.
- [x] **Text input event** — `Event_Text_Input` wraps karl2d's typed rune event. The UI prefers typed runes and keeps the key-code fallback.
- [x] **SIGINT-safe leak reporting** — `debug_install_sigint_handler` installs a `SIGINT` handler with `core:sys/posix` `sigaction` on Linux and macOS, and `SetConsoleCtrlHandler` on Windows. The handler only sets an atomic flag: it does not allocate, lock, format, or call karl2d. The demo and template loops check `debug_sigint_received` after `engine_update` and return false, so the normal shutdown runs `debug_report_tracking_allocator` once. A second report is a no-op, so each leak prints once. The web build does nothing. Unit tests cover the flag through a private setter and the report-once guard; send Ctrl+C to a running debug build for the real signal path.

### Desktop input backend (SDL3)

SDL3 (Simple DirectMedia Layer 3) supplies the desktop gamepad backend and the native clipboard. The karl2d platform backends (X11/Wayland/Win32/macOS) keep owning windowing, rendering, keyboard, mouse, and text. The backend initializes `SDL_INIT_EVENTS | SDL_INIT_GAMEPAD | SDL_INIT_VIDEO`. It needs the video subsystem because its clipboard requires a window, and it opens no SDL window of its own.

- [x] **Existing `vendor:sdl3` bindings** — `engine_sdl3` imports `vendor:sdl3` from the pinned toolchain. No vendoring is required.
- [x] **System dependency** — Bindings link against `system:SDL3`. The Makefile reads the link flags from `pkg-config --libs sdl3`, and `make SDL3=1` gates the build. The dev container does not install SDL3 yet; see `docs/roadmap.md` 5.1.
- [ ] **Event translation** — Phase 4.7 used `Gamepad_Backend` and a clipboard hook instead of translating `SDL_Event` into karl2d's `Event`. A full event bridge is deferred until karl2d blocks keyboard, mouse, or text input.
- [x] **Text input event** — `Event_Text_Input` wraps karl2d's typed rune event. SDL3 does not supply text input; karl2d stays the source.
- [x] **Gamepad hotplug** — `SDL_EVENT_GAMEPAD_ADDED` and `SDL_EVENT_GAMEPAD_REMOVED` feed `input_gamepad_connected` and `input_gamepad_count`.
- [x] **Axes + deadzone** — The SDL3 backend supplies normalized axes, and `Input_Action_Map.deadzone` applies `GAMEPAD_DEFAULT_DEADZONE`.
- [x] **Mouse caveat** — Mouse position and deltas stay on karl2d. The SDL3 backend covers gamepad and clipboard only.

### ECS / game object system

- [ ] **Entity-component-system** — No entity, component, or system abstractions. `Object_Pool` is a generic handle map, not an ECS.
- [ ] **Scene graph** — No parent-child transforms, no spatial hierarchy, no node tree.
- [ ] **Prefab system** — No serializable template for creating game objects with predefined components.

### Particle system

- [x] **Particle emitter** — `engine/particles.odin` has a fixed-capacity pool, a seeded emitter, and sprite rendering. The Test scene fires a burst.
- [x] **Particle lifecycle** — Spawn rate, lifetime range, velocity angle and spread, acceleration, color over life, size over life, and spin are supported.

### Animation system

- [x] **Sprite animation** — `engine/sprite_animation.odin` adds play, pause, stop, restart, loop, and speed. `engine/sprite_animation_state_machine.odin` adds named states, an allowed transition list, and frame, finished, and state events. The World demo uses idle, walk, and attack.
- [x] **Tweening** — `animation.odin` provides `Animation($T)` (Follow/GoTo modes), `Tween_Ease` (Linear/EaseOut/SmoothStep), `animation_apply_ease`, `animation_set_follow` / `animation_set_go_to` / `animation_update`, and `animation_color_update`; used by the camera. `animation_update` tweens `Vec2` scale and `f32` rotation through `linalg.lerp`. `animation_color_update` tweens `Color` through `color_lerp` with the same Follow and GoTo behavior. Named easing procs live in `ease.odin`. Tests cover the end value and the midpoint for scale, rotation, and color.
- [x] **Texture atlas animation** — Playback exists: `texture_atlas_draw_animation` / `texture_atlas_get_animation_index` in `texture_atlas.odin` support Forward/Backward/Ping_Pong_Forward/Ping_Pong_Backward.

### Physics / collision

- [x] **Collision detection** — `engine/collision.odin` adds circle, line, and polygon queries plus contact normal, depth, and point.
- [x] **Raycasting** — `engine/raycast.odin` adds ray vs rect, circle, segment, and `World_Map` with DDA.
- [x] **Spatial partitioning** — `engine/spatial_hash.odin` uses a fixed-capacity bucket table for broad-phase queries.
- [x] **Pathfinding** — `engine/pathfinding.odin` adds bounded A* with an octile heuristic, optional 8-way movement, no corner cutting, and a node cap.

### Audio gaps

- [x] **`audio_sound` getters** — `audio_sound_get_volume`, `audio_sound_get_pan`, `audio_sound_get_pitch`, `audio_sound_get_loop`, and `audio_sound_get_duration` exist. Streams have the same getters.
- [x] **Seek / playback position** — `audio_sound_set_time`, `audio_sound_get_time`, and the stream pair exist.
- [x] **Multiple voices** — `audio_clip_play` plays a clip while other voices keep playing, and `audio_clip_count_instances` reports the voice count. karl2d's `create_sound_instance` stays unwrapped because the clip API covers the case.
- [x] **Audio spatialization** — `audio_spatial_placement` maps a listener position, a source position, and a maximum distance to a pan and a distance attenuation. Pan is the x offset over the maximum distance, clamped to -1 to 1. Attenuation is `1 - distance / max_distance`, clamped to 0 to 1. A zero or negative maximum distance is silent. `audio_spatial_apply` writes the result to an `Audio_Sound` from a base volume that the caller passes on every update.
- [x] **Audio mixer groups / buses** — `Audio_Bus` groups sounds and streams with independent volume and pan. The demo has Music and SFX buses.
- [x] **Audio fade in/out** — `Audio_Fade` provides `audio_fade_to`, `audio_fade_out`, and `audio_fade_update`. The caller owns the state and advances it each frame.
- [x] **Gamepad vibration duration** — `Gamepad_Vibration` holds a game-owned timed vibration. `gamepad_vibration_start` stores the two strengths and a duration, `gamepad_vibration_update` returns strengths that fall in a straight line to zero, and `gamepad_vibration_stop` clears them. The caller passes the strengths to `gamepad_set_vibration`, so no global timer or background thread runs.

### Save / load system

- [x] **Game state serialization** — `engine/save.odin` encodes a versioned JSON envelope `{ version, data }` and decodes it with a current-version check. The game supplies the type and the path. The demo uses it for settings, not live scene state yet.
- [x] **Settings persistence** — The demo writes `settings.json` at the repo root with music and SFX volume, mute, UI volume, hitboxes, shadows, difficulty, resolution, fullscreen, and the post-process toggle. It loads at init and saves from the Settings window and at shutdown. Bindings stay in `input_bindings.txt` with their own text format. See `docs/recipes/save_file.md`.

### Random number generator

- [x] **Seeded RNG** — `engine/rand.odin` adds `rand_float` in `[min, max)`, `rand_int` in `[min, max]`, and generic `rand_shuffle`. The caller owns and seeds the `rand.Generator`; the same seed and call order give the same sequence. The particle emitter keeps its own internal generator. Tests cover repeatability, range, shuffle contents, and an empty slice.

---

## Medium priority

### Audio / input polish

- [x] **Audio DSP effects** — `audio_bus_set_effect` runs a custom `Audio_Effect_Proc` on each mixed chunk. `engine/audio_effect.odin` adds a built-in `Audio_Gain` with `audio_effect_gain`, a pure sample transform that scales both channels. Filters, reverb, and effect chains stay out; a game can write its own proc or combine work inside one.
- [ ] **Microphone / audio capture** — Blocked. karl2d has no recording API, so the engine cannot expose capture.
- [x] **Touch input** — `Touch` aliases karl2d's touch value, `touch_get_all` returns the current-frame touches, and `touch_set_mouse_emulation` controls the touch-to-mouse conversion. The touch events `Event_Touch_Went_Down`, `Event_Touch_Moved`, `Event_Touch_Went_Up`, and `Event_Touch_Cancelled` stay in `engine/event.odin`.
- [x] **Custom input layers** — `Input_Layer` keeps its five fixed layers and adds `Custom_1` to `Custom_4`. `input_layer_add` claims a free slot, stores the name on the manager, and returns false when all four slots are full. `input_layer_name` returns a built-in enum name or a stored custom name. Block, unblock, and active checks work with custom layers. The engine never claims a custom slot on its own.

### Math / utility expansions

- [x] **Tweening / easing** — `animation.odin` has `Animation($T)`, `Tween_Ease`, `animation_apply_ease`, and the follow and go-to modes. `ease.odin` has the named procs, including `ease_in_out_cubic` and `ease_out_back`. Scale and rotation use `animation_update`; color uses `animation_color_update`. Tests cover the end value and midpoint for all three.
- [x] **`Rect` expansions** — `rect.odin` adds `rect_from_min_max`, `rect_from_center_size`, `rect_union`, `rect_contains_rect`, `rect_expanded_to_contain_point`, and `rect_split`, on top of overlap, intersection, and the cut helpers.
- [x] **`Vec` expansions** — `vec.odin` adds `vec_length`, `vec_length_squared`, `vec_distance`, `vec_dot`, `vec_normalize`, `vec_lerp`, `vec_reflect`, `vec_angle`, `vec_from_angle`, `Vec2i`, and `Vec2u`.
- [x] **`Color` expansions** — `color.odin` adds `color_lerp`, `color_darken`, `color_lighten`, `color_from_hex`, `color_to_hex`, `color_from_hsla`, `color_to_hsla`, `COLOR_CYAN`, `COLOR_PINK`, and `COLOR_TRANSPARENT`.
- [x] **Shape drawing** — `shapes.odin` adds rounded rects, ellipses, arcs, polygons, and polylines, with outline variants and separate point helpers.
- [x] **Noise** — `engine/noise.odin` adds deterministic value noise. `noise_value_2d` returns smooth output in `[0, 1]`; `noise_fbm_2d` sums octaves and clamps the count to at least 1. Value noise is the smallest smooth implementation. Tests cover range, repeatability, seed differences, and safe octave clamping.

### Data structures

- [x] **`Flat_Index_Table`** — `engine/flat_index_table.odin` maps `u64` keys to `int` values with open addressing and linear probing. Remove shifts later entries back, so no tombstones build up. The caller passes the allocator to init; grow rehashes into a new block and frees the old one with `delete`. Candidate use: `texture_atlas_get_tile` / `texture_atlas_get_animation` if sorted slices plus binary search are insufficient for a hot path or large atlas. Related to the `Dynamic_Arena` map alignment problem documented under Critical bugs. Tests cover insert, get, remove, overwrite, grow, reinsert, missing keys, and zero capacity.

### Rendering / graphics

- [x] **Post-processing pipeline** — `post_process.odin` owns two render textures and a pass list. Built-in vignette and color grade passes ship for GLSL, WebGL, and HLSL.
- [x] **Screen-space effects** — `engine/camera.odin` adds `camera_shake`, which decays a sine and cosine offset to zero without random state. `engine/effects.odin` adds `Fade` with start, update, alpha, finished, and a full-screen draw. The Test demo fades out, switches scene, and fades in.
- [~] **Sprite batching control** — `engine/draw.odin` adds `draw_flush`, which forces `karl2d.draw_current_batch`. Batch size control and batch state queries remain open.
- [x] **Sub-texture / sprite type** — `engine/sprite.odin` adds `Sprite`, `Sprite_Draw_Rect`, `sprite_draw_rect`, and `sprite_draw`. The draw centers the source on its position and uses the center as the pivot.
- [ ] **Texture atlas packer** — No runtime bin-packer for atlas packing. This is a larger sub-item, so it stays open for a later track.
- [~] **Shader error diagnostics** — karl2d logs compile errors and does not return them, so the engine reports `Invalid_Data` with no log text. A fix needs a vendored patch.
- [ ] **Shader uniform introspection** — No way to enumerate uniforms or query attributes at runtime. karl2d looks up named constants only, so this stays blocked until a vendor patch.
- [x] **`shader_set_constant` uses `any`** — `shader.odin` replaces `any` with a generic proc. `f32`, `Vec2`, `Vec3`, `Vec4`, `Color`, and `i32` are supported; any other type fails at compile time with `#assert`. The typed setters stay.

### Grid map

- [x] **`grid_map_delete` and `get` also ignore position**: Same bug as `grid_map_add`: `grid_map_calculate_index(grid_map)` was called without passing the position param at lines 36 and 41. Now passes `grid_map_position`. The old `test_grid_map` test file was removed with the `Grid_Map` type; tile position handling is covered by `engine/world_map_test.odin`.

### Physics engine (XPBD softbody)

The engine has its own physics plan. It does not wrap a third-party rigid-body
engine. Extended Position Based Dynamics (XPBD) handles soft bodies such as
cloth, jelly, and rope. The solver runs in a fixed-timestep loop owned by the
scene.

- [x] **Fixed-timestep loop**: `Scene.scene_fixed_update` runs from a 1/60 s
  accumulator with a 5-step cap and a 0.25 s frame clamp. `Engine_State` exposes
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
- [x] **Body lifetime**: `XPBD_Body_Handle` holds a slot index and a generation.
  The solver keeps a slot table with a free list, so a stale handle fails
  `xpbd_solver_get_body`. `xpbd_body_remove` frees a body's particles,
  constraints, and edges, compacts the remaining ranges, and remaps every stored
  index. It asserts that no step is running. The Physics demo despawns a bullet
  when it leaves the camera view, and frees the oldest bullet when the cap is
  full. See roadmap 8.10.
- [ ] **Contact stability**: No manifolds or warm starting. Resting contacts can
  jitter. See roadmap 8.10.

---

## Low priority

### Engine core

- [x] **`engine_shutdown` nil-guard** — `engine.odin` tracks whether `engine_init` ran in a package-private flag, and `engine_shutdown` returns before it calls karl2d when the flag is clear. `engine/engine_test.odin` covers shutdown on a zero value.
- [x] **Engine state and game state split** — `Game_State` is now `Engine_State` and holds only engine services: window, UI, input, camera, timing, and arenas. Per-scene game data stays in `Scene_Data`. Shared game data lives in one game-owned struct, reached through `Engine_State.user_data`. The demo sets the pointer once in init; the engine never reads it. No `Game_State` alias remains. See roadmap 8.11.
- [x] **`Window` lifecycle** — `window_init` copies the title with the allocator stored in `Window`, and `window_destroy` frees the copy and zeroes the window. A zero-value window and a second destroy are safe.
- [ ] **`Window` callbacks** — Resize, focus, and close callbacks are still missing.
- [x] **Descriptive asserts** — Every runtime `assert` in `engine/` and `engine_sdl3/` names its invariant, except the two generic stack-depth checks in `_ui_push` and `_ui_pop`, where the condition is the whole message. `#assert` compile-time checks are unchanged.
- [x] **Frame allocator exposure** — Use `context.temp_allocator` for per-frame data. The game loop frees it with `free_all` at the end of every frame. karl2d's own frame arena stays private to the vendor code.
- [ ] **Hot-reload support** — karl2d has `set_internal_state()` (`vendor/karl2d/karl2d.odin:6270`) for hot reload. The engine does not expose it.

### Documentation

- [x] **Doc comments in engine** — Phase 4.1 added `//` doc comments to every exported name in the core, input, render, and UI files. Non-obvious struct fields are documented too.
- [x] **Package-level docs** — `docs/engine_architecture.md` covers the frame order, module graph, arena rules, input layers, and fixed step.
- [x] **Camera constants** — The camera values are fields on `Camera`, and each field has a doc comment with its unit and role.
- [x] **`Input_Manager` model** — The struct fields and `input_begin` document the per-frame event snapshot and the peripheral bits.
- [x] **`Texture_Atlas_Animation_Type`** — Each enum value has a doc comment that explains the start direction and the reverse points.

### Testing

- [x] **Unit tests**: 48 `@(test)`-based files beside the source in `engine/`, with 681 test cases on Linux. The suite has 682 `@(test)` procs; one runs on macOS only. They cover collision, input binding, particles, pathfinding, raycast, spatial hash, sprite, sprite animation, sprite state machine, effects, XPBD, world map, world map asset, world map render, shape, color, rect, vec, ease, arena, debug, camera, asset, asset cache, audio, audio spatial, audio effect, gamepad vibration, custom input layers, object pool, post-process, scene manager, shader, texture atlas, engine state, engine shutdown, window, the dual grid mask table, and the four UI files (`ui_core_test.odin`, `ui_engine_test.odin`, `ui_widgets_test.odin`, `ui_containers_test.odin`). The UI tests share one frame helper in `engine/ui_test.odin`, and `engine/ui_api_test.odin` pins the public UI signatures. Integration tests in `tests/integration/` run with a karl2d fake for the render and audio backends, with 29 test cases. The chord query tests use the fake keyboard state. Run via `make test-unit` / `make test-integration`. These still need a real window or device: `window`, `screen`, `texture`, `render_texture`, `shader` outside the fake backend, `audio` playback, `mouse`, `keyboard`, and `gamepad`.
- [~] **No mock/stub patterns** — Input, asset loading, and rendering are still coupled to global karl2d state, but `tests/integration/k2_fake.odin` stubs the render and audio backends. The platform backend cannot be stubbed: karl2d beta-4 keeps it in the package constant `pf`.
- [x] **Extend `_` internal-naming convention to other engine files**: Every engine file now follows the guide: a name that starts with `_` also carries `@(private)`. The unit tests run in `package engine`, so they reach those names without widening the exported surface.

### Profiling / debugging

- [~] **Frame time / FPS counter** — `engine_get_frame_time` (`engine.odin:42`) exists and the game_test demo displays FPS. No engine-level FPS counter utility yet.
- [ ] **Scoped timers** — No `$scoped_timer` or RAII-style timing instrumentation.

### Builder / factory patterns

- [ ] **No builder for `Engine_Init_Options`** — Struct is opaque, no builder with defaults + overrides.
- [ ] **No factory for `Camera`** — `camera_init` mutates in-place instead of returning a value.
- [ ] **Sprawling draw signatures** — `shapes.odin`, `texture.odin` use many optional params instead of a `Draw_Options` struct. This stays open: it is outside the 8.7 done condition, and the draw signatures are unchanged in this pass.
