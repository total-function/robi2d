# Engine Improvements

> Status tracking for planned engine system enhancements.

## Legend

- `[x]` — implemented
- `[ ]` — planned
- `[~]` — in progress

---

## Finished

### Camera configurability

- [x] **Expose camera constants** — `camera.odin:8` `//TODO: We should be able to set this up from the game`. `CAMERA_MOVE_SPEED`, `CAMERA_ROTATION_SPEED`, etc. are hardcoded package-level constants instead of configurable fields.

### Screen size tracking

- [x] **`screen_set_size` now accepts `^Game_State`** — Automatically re-centers `camera.offset` on resize. Used by the resolution dropdown in the test UI.

### VM arena allocators

Replaced scattered per-frame and per-scene allocations with dedicated arena regions. Dramatically reduces allocator pressure, GC overhead, and memory fragmentation.

- [x] **Frame arena** — `context.temp_allocator` is freed every frame. UI toasts now use `context.temp_allocator` instead of `context.allocator` (`ui_widgets.odin:648`).
- [x] **Scene arena** — `Game_State.scene_arena` cleared on scene transition via `arena_reset` in `scene_manager_switch_scene_instant`. Used for scene-local allocations (bullet pool, etc.).
- [x] **Gameplay arena** — `Game_State.gameplay_arena` initialized at startup, available for persistent game data (inventory, player state).
- [x] Add `arena_init_fixed`, `arena_init_growing`, `arena_reset`, `arena_allocator`, `arena_destroy_growing` helpers wrapping `mem.Arena` / `mem.Dynamic_Arena` (`engine/arena.odin`).
- [x] Store arena fields on `Game_State` (`game_state.odin:12-13`).
- [x] Pass arenas explicitly to subsystems via `arena_allocator` (e.g. `bullet_pool_init`, `test_scene_init`) rather than overriding `context.allocator`.

---

## Critical bugs

- [ ] **`world_map.odin` references undefined type `Size_In_Chunk`** — `world_map.odin:13-14` uses `Size_In_Chunk` for width/height fields but the type is never defined anywhere. File will not compile.
- [ ] **`grid_map_init` uses `Entity` instead of `Cell`** — `grid_map.odin:18` creates `make([dynamic]Entity, allocator)` instead of `make([dynamic]Cell, allocator)`, breaking the polymorphic `$Cell` type parameter.
- [ ] **`grid_map_add` typo and missing position arg** — `grid_map.odin:29` parameter name is `drid_map_position` (missing 'g'). At `grid_map.odin:31`, `grid_map_calculate_index(grid_map)` is called **without** the position, always returning index 0.
- [ ] **`grid_map_calculate_index` no bounds checking** — `grid_map.odin:45-50` performs no validation that `x/y` are within grid dimensions. Out-of-bounds access causes panic or memory corruption.
- [ ] **UI command list overflow in release builds** — `ui_core.odin:463-471` asserts on overflow, but asserts are stripped in release builds, leading to silent command buffer corruption.

---

## High priority

### Clipboard support

- [ ] **Copy/paste in text fields** — `ui_core.odin:124` `//TODO: Add copyboard support`. `ui_init` does not pass clipboard callbacks to `_ui_init`, so text entry widgets cannot copy/paste.

### Delayed scene switch

- [x] **`scene_manager_switch_scene_delayed`** — Queued switch processed at the start of the next `scene_manager_update_scene` call. `Scene_Manager` now holds `pending_scene: Maybe(Scene_Id)`; the instant switch clears any queued request.

### Dual grid tilemap

Binary tile transition system using a 4-corner neighbor mask and half-tile offset rendering. Enables smooth visual blending between two tile types (e.g. grass/path) with only 16 tileset entries.

- [ ] **`Dual_Grid_Tileset` struct** — wraps a `Texture`, `tile_size: int`, and `mask_to_txty: [16][2]int` lookup table.
- [ ] **`dual_grid_draw_tiles` function** — iterates visible tile range, computes the 4-bit mask from 4 corner samples, picks source rect from lookup table, draws at half-tile offset.
- [ ] **Integration with `Grid_Map($Cell)`** — accepts `active_type: Cell` param (the path-type value to test against). Works with enum-based tile types.
- [ ] **Tileset asset template** — 4×4 grid of 16 transition sub-images, each `tile_size × tile_size`.

### Error handling on resource loading

- [ ] **Error returns everywhere** — `audio_buffer.odin`, `audio_sound.odin`, `shader.odin`, `texture.odin`, `render_texture.odin` all return zero/nil on failure with no error diagnostic. Callers cannot distinguish "file not found" from "out of memory" from "invalid format".

### Resource / asset manager

- [ ] **Asset cache** — Every `load_from_file` creates a new resource. No deduplication, reference counting, or lifetime management. Loading the same texture twice creates two GPU allocations.
- [ ] **Async / background loading** — All loads are blocking. No streaming or background asset loading.
- [ ] **Asset hot-reload** — No file watcher or mechanism to reload textures/shaders/sounds on disk change.
- [ ] **Asset manifest / packing** — No manifest file or archive format.

### Input action mapping

- [ ] **Action-based input** — Raw key checks everywhere (`keyboard_key_is_held`, etc.). No `Jump`/`Fire`/`Move` abstraction layer that can be rebound.
- [ ] **Input rebinding UI** — No system to allow players to rebind controls at runtime.
- [ ] **Gamepad deadzone** — `gamepad.odin:49-51` returns raw axis values with no deadzone normalization or configurable deadzone radius.
- [ ] **Key chords / combinations** — No ergonomic way to detect combinations like Ctrl+Shift+S.
- [ ] **Text input event** — `event.odin` has no `Event_Text_Input` for Unicode text input.

### ECS / game object system

- [ ] **Entity-component-system** — No entity, component, or system abstractions. `Object_Pool` is a generic handle map, not an ECS.
- [ ] **Scene graph** — No parent-child transforms, no spatial hierarchy, no node tree.
- [ ] **Prefab system** — No serializable template for creating game objects with predefined components.

### Particle system

- [ ] **Particle emitter** — No particle pool, emitter config, or sprite-based particle rendering.
- [ ] **Particle lifecycle** — No spawn rate, lifetime, velocity, acceleration, color-over-life, size-over-life.

### Animation system

- [ ] **Sprite animation** — No animation state machine, no playback control (play/pause/stop/loop), no animation events.
- [ ] **Tweening** — No property tweening (position, scale, rotation, color) with easing functions.
- [ ] **Texture atlas animation** — `Texture_Atlas_Animation` exists in `texture_atlas.odin` but has no playback engine using it.

### Physics / collision

- [ ] **Collision detection** — Only `rect_is_overlapping` (AABB). No circle-rect, point-in-circle, line-rect, or polygon collision.
- [ ] **Raycasting** — No ray-vs-rect, ray-vs-circle, or ray-vs-grid queries.
- [ ] **Rigidbody physics** — No physics engine integration or custom physics.
- [ ] **Spatial partitioning** — No quadtree, spatial hash, or BVH for broad-phase queries.
- [ ] **Pathfinding** — No A*, Dijkstra, or navigation mesh.

### Audio gaps

- [ ] **`audio_sound` getters** — Setters exist for volume/pan/pitch but no getters (`audio_sound_get_volume`, `audio_sound_get_pan`, `audio_sound_get_pitch`).
- [ ] **Seek / playback position** — No `audio_sound_set_position` or `audio_sound_get_position` for seeking or querying playback time.
- [ ] **`create_sound_instance` not exposed** — karl2d supports playing the same sound multiple times without duplicating data, but the engine does not wrap this.
- [ ] **Audio spatialization** — No 2D positional audio (volume falloff, pan based on listener distance).
- [ ] **Audio mixer groups / buses** — No SFX/Music/Voice/Master buses with independent volume control.
- [ ] **Audio fade in/out** — `audio_sound_play`/`stop` are instantaneous. No `audio_sound_fade_in(ctx, duration)` / `audio_sound_fade_out(ctx, duration)`.
- [ ] **Gamepad vibration duration** — `gamepad.odin:53-55` sets vibration level but no way to auto-stop after N ms.

### Scene manager safety

- [x] **Nil-check in update/draw** — `scene_manager.odin:31-47` `update_scene` and `draw_scene` deliberately carry no per-frame nil-check (hot path). The "current scene is valid" invariant is established at the single choke point where scenes change, `scene_manager_switch_scene_instant`.
- [x] **Scene key type safety** — `scene_manager_switch_scene_instant` asserts (debug builds) that `scene_id` is registered before touching the map, so a missing ID no longer silently inserts a zero-value scene; the failure surfaces at the point of the bad switch. Release builds still fail on the nil scene procs.

### Save / load system

- [ ] **Game state serialization** — No save/load of game state, checkpoint system, or settings persistence.
- [ ] **Settings persistence** — No way to persist audio volume, resolution, control bindings, or graphics settings.

### Random number generator

- [ ] **Seeded RNG** — No `rand_range`, `rand_int`, `rand_float`, `rand_shuffle`, or seeded PRNG utilities.

### Double event iteration

- [ ] **`event_get_events` called twice per frame** — `input_manager.odin:23` and `ui_engine.odin:29` both call `event_get_events()` independently, double-iterating the event list each frame.

### Input layer event consumption

- [ ] **Multi-key event loss** — `input_manager.odin:22-39` uses a bit-set approach to track which peripheral types have events, but events are consumed one-per-query. Multiple keyboard events in a single frame get dropped after the first is consumed.

---

## Medium priority

### Audio / input polish

- [ ] **Audio DSP effects** — No low-pass filter, reverb, or effect chain support.
- [ ] **Microphone / audio capture** — No recording API.
- [ ] **Touch input** — No touch/gesture APIs for mobile/tablet builds.
- [ ] **Custom input layers** — `Input_Layer` is a fixed enum (Cinematic, UI, Dialog, Gameplay, Global). Users cannot define custom layers.

### Math / utility expansions

- [ ] **Tweening / easing** — `lerp`, `inverse_lerp`, `remap`, `smoothstep`, `ease_in_out_cubic`, `ease_out_back`, etc.
- [ ] **`Rect` expansions** — `rect_from_min_max`, `rect_from_center_size`, `rect_union`, `rect_intersection`, `rect_contains_rect`, `rect_expanded_to_contain_point`, `rect_split`.
- [ ] **`Vec` expansions** — `vec_lerp`, `vec_normalize`, `vec_length`, `vec_distance`, `vec_dot`, `vec_reflect`. Integer vector types (`Vec2i`, `Vec2u`).
- [ ] **`Color` expansions** — `color_lerp`, `color_darken`, `color_lighten`, `color_from_hex`, `color_to_hex`, `color_from_hsla`, `color_to_hsla`. Missing common constants (`COLOR_CYAN`, `COLOR_PINK`, `COLOR_TRANSPARENT`).
- [ ] **Shape drawing** — `shapes_draw_rounded_rect`, `shapes_draw_ellipse`, `shapes_draw_arc`, `shapes_draw_polygon`.
- [ ] **Noise** — Perlin noise, simplex noise, or value noise functions.

### Rendering / graphics

- [ ] **Post-processing pipeline** — No render passes, bloom, blur, color grading, or render-to-texture chains.
- [ ] **Screen-space effects** — No screen shake, fade-to-black, or scene transitions.
- [ ] **Sprite batching control** — No way to force a batch flush, set batch size, or query batch state.
- [ ] **Sub-texture / sprite type** — No `Sprite` or `SubTexture` type to hold a texture + source rect pair.
- [ ] **Texture atlas packer** — No runtime bin-packer for atlas packing.
- [ ] **Shader error diagnostics** — Compile errors are silently swallowed (`shader.odin:15-29`). Expose log/errors.
- [ ] **Shader uniform introspection** — No way to enumerate uniforms or query attributes at runtime.
- [ ] **`shader_set_constant` uses `any`** — `shader.odin:43-45` loses type safety; wrong types silently produce garbage.

### Object pool

- [x] **`object_pool_clear`** — Batch removal. Resets the pool while retaining capacity.

### Grid map

- [ ] **`grid_map_delete` and `get` also ignore position** — Same bug as `grid_map_add`: `grid_map_calculate_index(grid_map)` called without passing the position param at lines 36 and 41.

### UI performance

- [ ] **Large stack buffers** — `ui_widgets.odin:465` and `:504`: `text_buf: [4096]byte` on stack in `ui_slider` and `ui_number` each frame. Reduce to reasonable size or use arena.
- [ ] **`ui_listbox` per-frame ID allocation** — `ui_widgets.odin:737` `fmt.bprintf` called every frame on a `[64]byte` buffer.
- [ ] **`UI_Real` vs `i32` casting** — `ui_types.odin:127` defines `UI_Real :: distinct f32`, but UI layout uses `i32`, forcing constant casting.

### UI feature gaps

- [ ] **Dropdown scrolling** — `ui_widgets.odin:767-802` dropdown popup does not scroll; long lists overflow the screen.
- [ ] **Tab bar fixed width** — `ui_widgets.odin:808-841` tabs always auto-distribute evenly. No text-sized or scrollable tabs.
- [ ] **`_ui_default_draw_frame` `#partial switch`** — `ui_core.odin:111` silently ignores new `UI_Color_Role` values.

### Scene / lifecycle

- [ ] **Scene lifecycle hooks** — `scene.odin:3-9` only has init/update/draw/destroy. Missing `pause`, `resume`, `enter`, `exit`, `handle_event`, `fixed_update`.
- [ ] **Scene stacking** — No overlay/popup scenes (e.g. pause menu rendered over gameplay). Only one "current" scene.
- [ ] **Scene resource preloading** — No mechanism to preload assets for the next scene while the current scene is still active.

---

## Low priority

### Engine core

- [ ] **`engine_shutdown` nil-guard** — `engine.odin:25-27` does not check if internal state is nil before shutdown.
- [ ] **`Game_State` extensibility** — `game_state.odin:3-13` has no `user_data` pointer or allocator field. Users must build their own state alongside it.
- [ ] **`Window` lifecycle** — `window.odin` has no `window_destroy`. `title` string is never freed. No resize/focus/close callbacks.
- [ ] **Frame allocator exposure** — karl2d uses an internal frame arena, but the engine does not expose it for user allocations.
- [ ] **Hot-reload support** — karl2d has `set_internal_state()` for hot reload; the engine does not expose it.

### UI

- [ ] **DPI scaling** — `ui_core.odin:10-44` themes use hardcoded pixel sizes. No automatic scaling based on window DPI.
- [ ] **Theme hot-reload** — Themes are structs set at init. No runtime file reload.
- [ ] **UI animation / transitions** — No hover animations, smooth color transitions, or animated show/hide.
- [ ] **Toast memory leak** — `ui_widgets.odin:633-656` toasts clone text with `strings.clone` but dynamic array is never freed on shutdown.
- [ ] **Layout width truncation** — `ui_layout.odin:108-118` `UI_MAX_WIDTHS` (16) silently truncates extra widths.
- [ ] **Container pool stale data** — `ui_layout.odin:39-58` FIFO eviction may silently overwrite active containers.

### Documentation

- [ ] **Zero doc comments in engine** — None of the 35 `.odin` files have any doc comments (`///` or `/* */`).
- [ ] **No package-level docs** — No overview explaining architecture, module relationships, or design philosophy.
- [ ] **Undocumented camera constants** — `camera.odin:9-19` no units or explanation for speed/rotation/zoom values.
- [ ] **Undocumented `Input_Manager` model** — The peripheral event consumption pattern is subtle and undocumented.
- [ ] **Undocumented `Texture_Atlas_Animation_Type`** — No explanation of `Ping_Pong_Forward` vs `Ping_Pong_Backward`.

### Testing

- [ ] **No unit tests** — Zero `*_test.odin` files in engine. Only 2 visual demo tests in `tests/engine/`.
- [ ] **No mock/stub patterns** — Input, asset loading, and rendering are tightly coupled to global karl2d state.
- [ ] **No CI test configuration** — No test runner configuration visible.

### Profiling / debugging

- [ ] **Frame time / FPS counter** — No utility for measuring and displaying frame performance.
- [ ] **Scoped timers** — No `$scoped_timer` or RAII-style timing instrumentation.
- [ ] **UI inspector overlay** — No dev tool to inspect widget IDs, rects, and state at runtime.

### Builder / factory patterns

- [ ] **No builder for `Engine_Init_Options`** — Struct is opaque, no builder with defaults + overrides.
- [ ] **No factory for `Camera`** — `camera_init` mutates in-place instead of returning a value.
- [ ] **No factory for `UI_Context`** — `ui_init` takes a pointer instead of returning a new `UI`.
- [ ] **Sprawling draw signatures** — `shapes.odin`, `texture.odin` use many optional params instead of a `Draw_Options` struct.
