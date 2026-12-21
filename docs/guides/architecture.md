# Engine architecture

The engine is one Odin package, `engine/`. It wraps karl2d for windowing,
rendering, audio, and platform events. A game imports `engine`, builds its
scenes, and runs one frame loop. `engine_runtime/` owns that loop and the
optional platform hooks.

## Frame order

`engine_runtime.run` runs the loop. `game/game_test/game.odin` and
`game/_template/main.odin` show the required order.

1. `engine_update` resets the frame allocator, polls platform events, updates
   audio, and refreshes the frame time. It returns `false` when the user asks to
   close the window.
2. `engine_state_update` refreshes `engine_state.time.delta` and
   `engine_state.time.elapsed`, then sends window events to
   `Window_Callbacks` through `window_update`.
3. `platform_update` runs the optional backend hook. The SDL3 wrapper uses it.
4. `input_begin` snapshots the events and marks which peripherals produced one.
5. `ui_begin` starts the immediate-mode UI frame and grabs input for focused
   widgets. Navigation back presses consume input only while a UI scope owns
   input, including a remembered selection hidden by mouse movement.
6. `camera_update` applies camera input, animation, and the screen size.
7. `scene_manager_update_scene` runs pending scene switches, the fixed-step
   hook, and `scene_update`. Game actions that depend on UI grabs are read
   here.
8. `post_process_begin` selects the first render texture and clears it, or
   `screen_clear` clears the screen when post-processing is off.
9. `scene_manager_draw_scene` draws the current scene.
10. `post_process_end` and `post_process_draw` run the passes and draw the
    final texture to the screen.
11. `fade_draw` draws a scene transition overlay after `camera_end` and before
    the UI render. It uses logical screen pixels, so it covers the whole frame.
12. `ui_end` lays out the frame and `ui_render` draws the UI.
13. `screen_present` shows the frame.
14. `free_all(context.temp_allocator)` releases frame data.

A game may split simulation and drawing differently, but it must keep input
before the scene update and UI drawing after the scene draw. The game also checks
`debug_sigint_received` after `engine_update`. A Ctrl+C request returns false, so
the loop leaves through the normal shutdown path.

The loop does not store a mouse position. Call
`mouse_get_world_position(&engine_state.camera)` after `camera_update` when you
need world space. It reads the mouse when called, so the camera is already
final.

## Headless mode

`make headless` builds the game with `KARL2D_PLATFORM=nil`,
`KARL2D_RENDER_BACKEND=nil`, and `KARL2D_AUDIO_BACKEND=nil`. karl2d then creates
no window, no GPU context, and no audio device. The nil platform reports the
requested screen size, scale `1`, and no events.

`HEADLESS_FRAMES` caps the loop, so the run exits by itself. Use it to check
that init, step, and shutdown complete without a crash. It cannot check pixels
or input. See `docs/guides/testing.md`.

## Screen space

The window has one screen space for game drawing: logical pixels. The camera
projects world units into that space, and raw shapes, sprites, text, and UI draw
in the same space. `screen_get_size`, `camera_world_to_screen`,
`camera_screen_to_world`, `mouse_get_position`, `mouse_get_delta`,
`touch_get_all`, and `event_get_events` all use logical pixels on the window.

Physical pixels appear only at a real boundary: framebuffer readback,
screenshots, GIF capture, render texture allocation, and the GPU scissor rect.
`screen_set_scissor_rect` takes logical coordinates and scales them for the GPU.
A render texture keeps its own pixel space by default. A screen-sized
post-process texture binds with the window scale, so the scene camera stays in
logical pixels.

## Responsive UI

The UI draws in logical pixels, and the drawing area changes when the user or a
tiling window manager resizes the window. Do not place a panel at a fixed x for a
1280 px screen.

- `ui_screen_size` returns the logical drawing area as `UI_Vec2`.
- `ui_anchor_rect(screen, size, anchor, margin)` places the size at a screen edge
  or corner, keeps the margin, and clamps the size to the screen. A panel stays
  visible in a small tiled window.
- Pass that rect to `ui_window` with `.RESPONSIVE`. The window takes the rect on
  every frame, and the user cannot drag or resize it because the game owns it.
- Do not combine `.RESPONSIVE` with `.AUTO_SIZE`. Pick one. A responsive panel
  keeps its size and scrolls its content.
- Use `-1` widths, `ui_tab_bar`, and the window scrollbar for content that does
  not fit. One tabbed panel fits a narrow window better than two columns.

The demo tools panel and world panel use this pattern. Start, End, Physics, and
the debug overlay place their panels with `ui_anchor_rect` too.

## UI command pipeline

A widget does not draw at once. It appends a command to a byte buffer, and the
renderer walks that buffer after the scene draw. A full buffer drops the new
command and counts the drop, so one heavy frame does not overrun memory.

```text
widget (ui_button, ui_label, ...)
          |
          | build draw command
          v
_ui_push_command(ctx, Type)
          |
          | command_list full
          +--> drop command, dropped_commands += 1
          |
          v
UI_Context.command_list (UI_COMMAND_LIST_SIZE bytes)
          |
          v
ui_end
  layout, focus cleanup, jump links, tooltip and toast overlay
          |
          v
ui_render
  walk the command list and draw each command
```

## UI draw order

Every window, popup, and modal is a root container with a z index. A new or
reopened window takes a new highest z index before it selects the hover root.
Popups and modals bring themselves to the front, so they stay on top. `ui_end`
sorts roots by z index, so the highest root draws last. When the pointer presses
a lower hovered root, `ui_end` also brings that root to the front. Toasts and
tooltips draw after every root.

## Module graph

| Group | Files | Role |
|---|---|---|
| Runtime | `engine_runtime/engine_runtime.odin` | game loop, platform hooks, SIGINT handler, debug tracking allocator |
| Core loop | `engine.odin`, `window.odin`, `screen.odin` | karl2d init, update, shutdown, screen size, clear, present |
| Scenes | `scene.odin`, `scene_manager.odin`, `engine_state.odin` | scene callbacks, scene map, fixed step, engine services |
| Memory | `arena.odin`, `arena_test.odin` | reset-able arena wrapper |
| Debug | `debug.odin`, `debug_posix.odin`, `debug_windows.odin`, `logger.odin` | tracking allocator, log wrappers, SIGINT request flag |
| Input | `input.odin`, `input_settings.odin`, `keyboard.odin`, `mouse.odin`, `gamepad.odin`, `gamepad_vibration.odin`, `touch.odin`, `event.odin`, `cursor.odin` | bindings, key chords, map swap, saved binding lines, layers, timed vibration, touch, device queries, events |
| Desktop input | `engine_sdl3/` | optional gamepad, hotplug, vibration, and clipboard backend |
| Desktop wrapper | `game/<game>/desktop/desktop.odin` | `game_desktop` package; imports the game, runtime, and `engine_sdl3` |
| Render core | `camera.odin`, `texture.odin`, `texture_atlas.odin`, `sprite.odin`, `render_texture.odin`, `shader.odin`, `draw.odin`, `effects.odin`, `post_process.odin`, `text.odin`, `minimap.odin`, `screenshot.odin`, `image.odin`, `shaders/` | camera, textures, atlases, sprites, batch flush, fades, render targets, shaders, passes, fonts, minimap, screenshots, RAM images |
| Audio | `audio_clip.odin`, `audio_sound.odin`, `audio_stream.odin`, `audio_bus.odin`, `audio_fade.odin`, `audio_effect.odin`, `audio_spatial.odin` | clips, sounds, streams, buses, fades, built-in gain, spatial pan and distance |
| Shapes and math | `vec.odin`, `rect.odin`, `color.odin`, `shapes.odin`, `animation.odin`, `ease.odin` | value helpers and drawing primitives |
| UI | `ui_types.odin`, `ui_core.odin`, `ui_engine.odin`, `ui_layout.odin`, `ui_nav.odin`, `ui_containers.odin`, `ui_widgets.odin` | immediate-mode UI |
| Assets | `asset.odin`, `asset_cache.odin`, `world_map_asset.odin` | load errors, reference-counted cache, map data |
| Gameplay | `xpbd.odin`, `physics_rigid.odin`, `collision.odin`, `spatial_hash.odin`, `raycast.odin`, `pathfinding.odin`, `particles.odin`, `sprite_animation.odin`, `sprite_animation_state_machine.odin`, `world_map.odin`, `world_map_render.odin`, `dual_grid.odin` | soft and rigid physics, collision, particles, animation, tile map storage and rendering |
| Objects | `object_pool.odin` | handle-based object storage |
| Persistence | `save.odin` | versioned JSON envelope and file helpers for game-owned data |

The `engine` package does not import another engine package. Files share the
`engine` namespace, so a name only needs its file prefix. The engine imports
karl2d for windowing, rendering, audio, and events. It imports karl2d's
`shader_compiler` package to read vertex input locations from compiled shaders.
Image loading and saving go through karl2d's image module. The rest of its
imports are Odin core packages from `base:` and `core:`. `engine_sdl3` is
optional and drives the gamepad and clipboard hooks on desktop. `engine_runtime`
imports `engine` and calls the game's `init`, `step`, and `shutdown`.

## Import map

These tables list every non-test file in `engine/`, `engine_runtime/`, and
`engine_sdl3/` and the packages each file imports. A file's own package is not an
import, so it never appears. karl2d is shown as `../vendor/karl2d`, and the
core packages by name. `none` means the file imports no other package.

**`engine/`**

| File | Imports |
|---|---|
| `engine/animation.odin` | `core:math/linalg` |
| `engine/arena.odin` | `base:runtime`, `core:mem` |
| `engine/asset.odin` | `core:fmt` |
| `engine/asset_cache.odin` | `base:runtime`, `core:strings` |
| `engine/asset_file.odin` | `base:runtime`, `core:io`, `core:os` |
| `engine/asset_file_web.odin` | none |
| `engine/atlas.odin` | `base:runtime`, `core:slice` |
| `engine/audio_bus.odin` | `../vendor/karl2d` |
| `engine/audio_clip.odin` | `../vendor/karl2d` |
| `engine/audio_effect.odin` | `../vendor/karl2d` |
| `engine/audio_fade.odin` | none |
| `engine/audio_sound.odin` | `../vendor/karl2d` |
| `engine/audio_spatial.odin` | none |
| `engine/audio_stream.odin` | `../vendor/karl2d` |
| `engine/audio_stream_file.odin` | `core:os` |
| `engine/audio_stream_file_web.odin` | none |
| `engine/camera.odin` | `../vendor/karl2d`, `core:math`, `core:math/linalg` |
| `engine/collision.odin` | `core:math` |
| `engine/color.odin` | `../vendor/karl2d`, `core:fmt`, `core:math`, `core:strconv` |
| `engine/cursor.odin` | `../vendor/karl2d` |
| `engine/debug.odin` | `base:runtime`, `core:fmt`, `core:math`, `core:mem`, `core:sync` |
| `engine/debug_posix.odin` | `core:sys/posix` |
| `engine/debug_windows.odin` | `core:sys/windows` |
| `engine/draw.odin` | `../vendor/karl2d` |
| `engine/dual_grid.odin` | none |
| `engine/ease.odin` | none |
| `engine/effects.odin` | none |
| `engine/engine.odin` | `../vendor/karl2d` |
| `engine/engine_state.odin` | none |
| `engine/event.odin` | `../vendor/karl2d` |
| `engine/gamepad.odin` | `../vendor/karl2d` |
| `engine/gamepad_vibration.odin` | none |
| `engine/gif.odin` | `base:runtime`, `core:strings` |
| `engine/image.odin` | `../vendor/karl2d` |
| `engine/input.odin` | `base:runtime`, `core:fmt`, `core:math`, `core:reflect`, `core:strconv`, `core:strings` |
| `engine/input_script.odin` | none |
| `engine/input_settings.odin` | `core:fmt`, `core:strings` |
| `engine/keyboard.odin` | `../vendor/karl2d` |
| `engine/logger.odin` | `../vendor/karl2d/log` |
| `engine/minimap.odin` | `base:runtime`, `core:mem` |
| `engine/mouse.odin` | `../vendor/karl2d` |
| `engine/noise.odin` | `core:math` |
| `engine/object_pool.odin` | `base:runtime`, `core:container/handle_map` |
| `engine/package.odin` | none |
| `engine/particles.odin` | `core:math`, `core:math/rand` |
| `engine/pathfinding.odin` | `base:runtime`, `core:math` |
| `engine/physics.odin` | `base:runtime` |
| `engine/physics_rigid.odin` | `core:math`, `core:sort` |
| `engine/physics_soft.odin` | `core:math`, `core:sort` |
| `engine/post_process.odin` | `base:runtime`, `../vendor/karl2d` |
| `engine/process_args.odin` | `core:os` |
| `engine/process_args_web.odin` | none |
| `engine/rand.odin` | `core:math/rand` |
| `engine/raycast.odin` | `core:math` |
| `engine/rect.odin` | `../vendor/karl2d` |
| `engine/render_texture.odin` | `../vendor/karl2d` |
| `engine/save.odin` | `core:encoding/json`, `core:fmt` |
| `engine/save_file.odin` | `base:runtime`, `core:fmt`, `core:io`, `core:os`, `core:path/filepath` |
| `engine/save_file_web.odin` | `base:runtime`, `core:encoding/base64`, `core:strings`, `core:sys/wasm/js` |
| `engine/save_path.odin` | `base:runtime`, `core:fmt`, `core:os`, `core:path/filepath` |
| `engine/save_path_web.odin` | `core:strings` |
| `engine/scene.odin` | `base:runtime` |
| `engine/scene_manager.odin` | none |
| `engine/screen.odin` | `../vendor/karl2d` |
| `engine/screenshot.odin` | `core:fmt`, `core:strconv`, `core:strings` |
| `engine/screenshot_capture.odin` | `core:os`, `core:path/filepath`, `core:sync`, `core:thread` |
| `engine/screenshot_capture_web.odin` | none |
| `engine/screenshot_platform.odin` | none |
| `engine/screenshot_platform_web.odin` | none |
| `engine/shader.odin` | `../vendor/karl2d`, `../vendor/karl2d/shader_compiler`, `core:mem` |
| `engine/shapes.odin` | `../vendor/karl2d`, `core:math` |
| `engine/skeleton.odin` | `base:runtime`, `core:encoding/json`, `core:math`, `core:strings` |
| `engine/skeleton_animation.odin` | `core:math` |
| `engine/skeleton_ik.odin` | `core:math` |
| `engine/spatial_hash.odin` | `base:runtime`, `core:math` |
| `engine/sprite.odin` | none |
| `engine/sprite_animation.odin` | `core:math` |
| `engine/sprite_animation_state_machine.odin` | none |
| `engine/text.odin` | `../vendor/karl2d` |
| `engine/texture.odin` | `../vendor/karl2d` |
| `engine/texture_atlas.odin` | `base:runtime`, `core:encoding/json`, `core:mem`, `core:slice`, `core:strings` |
| `engine/timing.odin` | `core:time` |
| `engine/touch.odin` | `../vendor/karl2d` |
| `engine/ui_containers.odin` | none |
| `engine/ui_core.odin` | `core:strings` |
| `engine/ui_engine.odin` | `core:sort`, `core:strings`, `core:text/edit` |
| `engine/ui_layout.odin` | none |
| `engine/ui_nav.odin` | none |
| `engine/ui_types.odin` | `core:strings`, `core:text/edit` |
| `engine/ui_widgets.odin` | `core:fmt`, `core:math`, `core:strconv`, `core:strings`, `core:text/edit` |
| `engine/vec.odin` | `../vendor/karl2d`, `core:math` |
| `engine/window.odin` | `base:runtime`, `core:strings`, `../vendor/karl2d` |
| `engine/world_map.odin` | `base:runtime`, `core:math`, `core:slice` |
| `engine/world_map_asset.odin` | `base:runtime`, `core:encoding/json`, `core:mem` |
| `engine/world_map_render.odin` | `base:intrinsics` |

**`engine_runtime/`**

| File | Imports |
|---|---|
| `engine_runtime/engine_runtime.odin` | `../engine` |

**`engine_sdl3/`**

| File | Imports |
|---|---|
| `engine_sdl3/engine_sdl3.odin` | `core:c`, `core:os`, `core:strings`, `vendor:sdl3`, `../engine` |
| `engine_sdl3/package.odin` | none |

## Runtime and platform

`engine_runtime.run(procs, platform)` installs the SIGINT handler and, in a
debug build, the tracking allocator. It then runs `procs.init`, `procs.step`,
and `procs.shutdown`. `procs.step` returns false to stop the loop.

The game calls `engine_start(&engine_state, config)` at the top of `init`.
`Engine_Start_Config` holds the width, height, title, window mode, and UI theme.
`engine_start` initializes the arenas, window, camera, and UI in one call.

`Platform` has `init`, `update`, and `shutdown` callbacks. The game calls
`platform_init`, `platform_update`, and `platform_shutdown` at the matching
points in its own procs. A zero `Platform` makes each call a no-op, so web and
headless builds need no backend.

A desktop build uses `game/<game>/desktop/desktop.odin`. That package imports
the game, `engine_runtime`, and `engine_sdl3`, installs the SDL3 `Platform`, and
calls `engine_runtime.run`. `make run GAME=my_game SDL3=1` builds it into
`bin/my_game_desktop`. The common game package does not import `engine_sdl3`.

## State ownership

The engine and the game keep separate state. The split decides where new data
belongs.

- `Engine_State` holds engine services: `engine_state.time`, window, UI, the
  input manager, the camera, the camera action map, and the two arenas. The
  engine owns it and has no game types. `Time_State` holds `delta`,
  `fixed_delta`, `fixed_alpha`, and `elapsed`.
- `Scene_Data` holds data for one scene. The scene manager passes it to the
  scene callbacks. A scene allocates its internal data from `scene_arena`, so
  that data dies on a scene switch.
- The game keeps shared data in one struct that it owns. `Scene_Manager` is
  generic over that type and holds one `^Game_Data` pointer. It passes the
  pointer to every scene callback. The engine never reads it, and `nil` is
  valid.
- `Engine_State` has no game field. A scene reaches shared game data through the
  `game_data` parameter, not through a cast.

Do not put engine services in the game struct, and do not put game types in
`engine/`.

## Save format

`save.odin` writes one JSON object: `{ "version": <u32>, "data": <game value> }`.
The game chooses the type, the version, and the file path. The engine only
encodes and decodes.

- A saved version equal to the current version loads unchanged.
- A saved version lower than the current version loads and reports its version,
  so the game can migrate the fields.
- A saved version higher than the current version fails with
  `Save_Error_Kind.Version_Too_New`. The message names both versions.

`save_encode` returns bytes from the caller's allocator. The caller frees them
with `delete(bytes, allocator)`. The file helpers free their own buffers. If the
game type holds strings or slices, `save_decode` allocates them from the same
allocator, and the game frees them.

On desktop, `save_write_file` is atomic. It writes `path.tmp`, then renames it
over `path`. A crash during the write leaves the old file intact. On web, the
same call stores a base64-encoded JSON envelope in localStorage under `robi2d:`
followed by the save path. Missing keys return `.Not_Found` on both platforms.

A missing file is a normal result: `save_read_file` returns `.Not_Found` and
leaves the destination at the zero value. Corrupt JSON and an empty file return
`.Invalid_Data`. `save_path` chooses the default location under `.saves/<app>/`
and honors `ROBI2D_SAVE_ROOT` and `--save-dir` on desktop; the game still owns
the file name. A game may keep settings and encoded input bindings in one file.

## Arena rules

`Engine_State` owns two arenas.

- `scene_arena` is reset on every scene switch. Allocate scene-local data from
  it. A scene callback must not keep a pointer into it after the switch.
- `gameplay_arena` persists until shutdown. Use it for data that crosses scene
  switches, such as input maps, atlases, and long-lived game data.

The arenas belong to `Engine_State`, not to the game's shared struct.
The game may allocate from `gameplay_arena`, but it does not own or reset it.

A map or other growable container belongs to the arena that owns its lifetime.
`arena_reset` invalidates every allocation from that arena, including maps. If a
map grows or frees at run time, allocate it from the heap. Process-lifetime maps
such as `Scene_Manager.scene_map` use the heap for this reason.

Frame data may use `context.temp_allocator`. The loop frees it at the end of
every frame.

A proc that takes an allocator puts it last and defaults to `context.allocator`
when the caller has no reason to choose. The doc comment says who frees the
result.

## Allocator audit

The tables below list every proc in `engine/` that takes an allocator or stores
one in a struct field. Test files are excluded. Each row names the allocator the
proc uses and the proc that frees the result. `caller` means the caller frees it,
and the expected call follows.

**`engine/arena.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `arena_init` | `allocator` (default `context.allocator`) | `arena_destroy` |

**`engine/asset_cache.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `asset_cache_init` | `allocator` (default `context.allocator`) | `asset_cache_destroy` |
| `_asset_cache_shader_path` | `allocator` (required) | caller: `delete(path, allocator)`; every call passes `context.temp_allocator`, so the frame frees it |

**`engine/asset_file.odin`, `engine/asset_file_web.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `_asset_read_file` | `allocator` (default `context.temp_allocator`) | caller: `delete(data, allocator)`; every call uses the temp allocator |

**`engine/atlas.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `atlas_pack` | `allocator` (default `context.allocator`) | `atlas_pack_destroy` |

**`engine/color.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `color_to_hex` | `allocator` (default `context.temp_allocator`) | caller: `delete(text, allocator)` |

**`engine/debug.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `debug_tracker_create` | `backing` (required); the tracker and its bookkeeping use `backing` | `debug_tracker_destroy`; the backing allocator stays caller-owned |
| `debug_install_tracking_allocator` | `context.allocator` (implicit) | `debug_report_tracking_allocator` |

**`engine/engine.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `engine_init` | `allocator` (default `context.allocator`) | `engine_shutdown` |
| `engine_start` | `allocator` (default `context.allocator`) | `engine_shutdown`; the allocator goes to `engine_init`, and the arenas and UI have their own allocators |

**`engine/gif.odin`, `engine/screenshot_capture.odin`, `engine/screenshot_capture_web.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `gif_recorder_begin` | `allocator` (default `context.allocator`) | `gif_recorder_destroy` |
| `gif_recorder_capture_frame` | `allocator` (default `context.allocator`) | `gif_recorder_destroy` |

**`engine/input.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `input_map_init` | `allocator` (default `context.allocator`) | `input_map_destroy` |
| `input_binding_to_string` | `allocator` (default `context.allocator`) | caller: `delete(text, allocator)` |
| `input_camera_map_init` | `allocator` (default `context.allocator`) | `input_map_destroy` |

**`engine/input_settings.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `input_map_encode` | `allocator` (default `context.allocator`) | `input_map_lines_destroy` |
| `input_map_lines_destroy` | `allocator` (default `context.allocator`) | frees each line and `lines^` |

**`engine/minimap.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `minimap_init` | `allocator` (default `context.allocator`) | `minimap_destroy` |

**`engine/object_pool.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `object_pool_init` | `allocator` (required) | `object_pool_destroy` |

**`engine/particles.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `particle_pool_init` | `allocator` (default `context.allocator`) | `particle_pool_destroy` |

**`engine/pathfinding.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `pathfinding_flow_field_build` | `allocator` (default `context.allocator`) | `pathfinding_flow_field_destroy` |
| `pathfinding_find_path` | `options.allocator` (zero means `context.allocator`) | caller: `delete(path, options.allocator)` |

**`engine/physics.odin`, `engine/physics_rigid.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `physics_world_init` | `allocator` (default `context.allocator`) | `physics_world_destroy` |
| `_rigid_xpbd_init` | `allocator` (default `context.allocator`) | `_rigid_xpbd_destroy`, called by `physics_world_destroy` |

**`engine/post_process.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `post_process_init` | `allocator` (default `context.allocator`) | `post_process_destroy` |

**`engine/save.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `save_encode` | `allocator` (default `context.allocator`) | caller: `delete(bytes, allocator)` |
| `save_decode` | `allocator` (default `context.allocator`) | caller: `delete(field, allocator)` for each string and slice in `dst^` |

**`engine/save_file.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `save_write_file` | `allocator` (default `context.allocator`) | itself: `delete(bytes, allocator)` before return |
| `save_read_file` | `allocator` (default `context.allocator`) | itself frees the read buffer; the caller frees the decoded fields with `delete(field, allocator)` |

**`engine/save_file_web.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `save_write_file` | `allocator` (default `context.allocator`) | itself: frees the bytes and the base64 text before return |
| `save_read_file` | `allocator` (default `context.allocator`) | itself frees the stored and decoded buffers; the caller frees the decoded fields with `delete(field, allocator)` |
| `_web_save_read` | `allocator` (required) | caller: `delete(bytes, allocator)` |

**`engine/save_path.odin`, `engine/save_path_web.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `save_path` | `allocator` (default `context.temp_allocator`) | caller: `delete(path, allocator)` |
| `_save_root_from_config` | `allocator` (required) | `save_path` frees the env clone with `allocator`; the `--save-dir` value points into `os.args` |
| `_save_path_join` | `allocator` (required) | caller (`save_path`): `delete(path, allocator)` |

**`engine/scene_manager.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `scene_manager_init` | `allocator` (default `context.allocator`) | `scene_manager_destroy` |

**`engine/screenshot.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `screenshot_sequence_path` | `allocator` (default `context.temp_allocator`) | caller: `delete(path, allocator)` when `total_frames > 1` |

**`engine/shapes.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `shapes_rounded_rect_points` | `allocator` (default `context.temp_allocator`) | caller: `delete(points, allocator)` |
| `shapes_ellipse_points` | `allocator` (default `context.temp_allocator`) | caller: `delete(points, allocator)` |
| `shapes_arc_points` | `allocator` (default `context.temp_allocator`) | caller: `delete(points, allocator)` |

**`engine/skeleton.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `skeleton_load_from_bytes` | `allocator` (default `context.allocator`) | `skeleton_destroy` |
| `_skeleton_parse_bone` | `allocator` (required) | `skeleton_destroy`, through the returned skeleton |
| `_skeleton_parse_slot` | `allocator` (required) | `skeleton_destroy`, through the returned skeleton |
| `_skeleton_parse_animation` | `allocator` (required) | `_skeleton_destroy_animation`, then `skeleton_destroy` |
| `_skeleton_parse_track` | `allocator` (required) | `_skeleton_track_destroy`, then `skeleton_destroy` |
| `_skeleton_parse_rotate_keys` | `allocator` (required) | `_skeleton_track_destroy`; on error it frees its partial slice |
| `_skeleton_parse_vec2_keys` | `allocator` (required) | `_skeleton_track_destroy`; on error it frees its partial slice |
| `_skeleton_parse_events` | `allocator` (required) | `_skeleton_destroy_animation`; on error it frees the partial slice |
| `_skeleton_event_keys_destroy` | `allocator` (required) | frees the event names and the slice |
| `_skeleton_destroy_animation` | `allocator` (required) | frees the tracks, the event names, and the name |
| `_skeleton_track_destroy` | `allocator` (required) | frees the rotate, translate, and scale slices |
| `_skeleton_make_slice` | `allocator` (required) | caller: `delete(slice, allocator)`; an error returns no slice |
| `_skeleton_clone_string` | `allocator` (required) | caller: `delete(cloned, allocator)`; the skeleton destroy helpers free it |

**`engine/spatial_hash.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `spatial_hash_init` | `allocator` (default `context.allocator`) | `spatial_hash_destroy` |

**`engine/texture_atlas.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `texture_atlas_init_with_descriptor` | `allocator` (default `context.allocator`) | `texture_atlas_destroy` |
| `_texture_atlas_build_tile_entries` | `allocator` (required) | `_texture_atlas_tile_entries_destroy`, called by `texture_atlas_destroy` |
| `_texture_atlas_build_animation_entries` | `allocator` (required) | `_texture_atlas_animation_entries_destroy`, called by `texture_atlas_destroy` |
| `_texture_atlas_make_origins` | `allocator` (required) | `_texture_atlas_animation_entries_destroy` |
| `_texture_atlas_parse_descriptor` | `allocator` (default `context.allocator`) | the caller's arena; the only call passes a temp arena that `texture_atlas_init_with_descriptor` destroys |
| `_texture_atlas_tile_entries_destroy` | `allocator` (required) | frees each name and the slice |
| `_texture_atlas_animation_entries_destroy` | `allocator` (required) | frees the sources, origins, names, and the slice |

**`engine/ui_engine.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `ui_new` | `allocator` (default `context.allocator`) | `ui_free` |
| `ui_free` | `allocator` (default `context.allocator`) | frees `ui` |

**`engine/window.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `window_init` | `allocator` (default `context.allocator`) | `window_destroy` |

**`engine/world_map.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `_world_map_tile_layer_init` | `allocator` (required) | `_world_map_tile_layer_destroy`, called by `world_map_destroy` |
| `world_map_init` | `World_Map_Config.allocator` (zero means `context.allocator`) | `world_map_destroy` |

**`engine/world_map_asset.odin`**

| Proc | Allocator | Freed by |
|---|---|---|
| `world_map_asset_load` | `World_Map_Asset_Config.allocator` (zero means `context.allocator`) | itself; the parse arena is destroyed on return |

The audit covers 70 proc definitions across 35 files: 66 with an allocator
parameter, 3 with an allocator in a config or options struct, and 1 that uses
`context.allocator` directly. The desktop and web builds each define
`_asset_read_file`, `save_path`, and `gif_recorder_capture_frame`, so the table
has 67 rows.

**Violations.**

- `scene_manager_init` does not name `scene_manager_destroy` as the owner of the
  scene map. This audit did not change that file.

Two allocator defects found by the audit are fixed. `debug_tracker_create`
allocates the tracker from `backing`, so destroy frees it with the same
allocator. `save_path` frees the environment clone with the caller allocator.
See `docs/plans/roadmap.md` track 13.8.

**Deliberate departures.** `object_pool_init` requires an allocator and has no
default. The frame-lifetime helpers `color_to_hex`, `screenshot_sequence_path`,
`shapes_rounded_rect_points`, `shapes_ellipse_points`, `shapes_arc_points`,
`save_path`, and `_asset_read_file` default to `context.temp_allocator` rather
than `context.allocator`. Their doc comments say so. `engine_init` and
`engine_start` keep `#caller_location` after the allocator, which is the Odin
idiom.

## Input layers

`Input_Layer` keeps one part of the game from reading input that another part
owns. The layers are `Cinematic`, `UI`, `Dialog`, `Gameplay`, and `Global`.
Four custom slots, `Custom_1` to `Custom_4`, sit after them. `input_layer_add`
claims a free custom slot and stores its name on the manager.
`input_layer_name` returns a built-in enum name or a stored custom name. The
engine never claims a custom slot on its own, and a full table makes the add
return false.

The frame flows from platform events to a gameplay query. The UI grab runs in
`ui_begin` and hides a device or a layer before the scene update reads it.

```text
Platform event list from karl2d
          |
          v
input_begin
  fills events and peripheral_events_to_process
          |
          v
Input_Manager
  events []Event
  peripheral_events_to_process
  input_layer_block_set
          |
          |  ui_begin: UI grab boundary
          |    mouse over UI     --> input_consume_peripheral_event(.Mouse)
          |    text or nav focus --> input_block_layers({.Gameplay})
          |    UI used keys/buttons or text focus or back
          |                      --> input_consume_peripheral_event(.Keyboard)
          |                          input_consume_peripheral_event(.Gamepad)
          v
Input_Action_Map
  input_action_held / went_down / went_up / axis
          |
          v
Gameplay query in scene_update or scene_fixed_update
```

A consumed event is invisible to later event reads in the same frame. A blocked
layer reads as no input. Held checks still work after a consume.

- `input_block_layers` blocks the listed layers.
- `input_block_other_layers` blocks every layer except one.
- `input_is_layer_active` gates every device query. A blocked layer reads as no
  input.
- `input_consume_peripheral_event` stops later queries from seeing a mouse,
  keyboard, or gamepad event.

UI code blocks the layers below the active UI. Game code reads `Gameplay` for
world actions and `Global` for actions such as quitting. Visible navigation
focus blocks `Gameplay`, but keyboard and gamepad events are consumed only when
the UI used them on that frame or text or mouse focus is active. Unrelated keys
and buttons still reach `Global` actions. Mouse movement hides the focus ring by
clearing `nav_active` and keeps `nav_id` as a remembered selection. A hidden
selection does not block `Gameplay`; Back still finds the panel, and the next
navigation key shows focus again. Window unfocus clears both. `ui_nav_back_pressed`
lets game code close a panel or modal on back or Escape. Back is reported and
consumed only while a UI scope owns input: a navigation widget with visible or
remembered hidden focus, an open modal, a text edit, or an open popup closed by
back. With no UI scope, back remains a normal game input event. When a UI back
press is reported, `ui_begin` consumes keyboard and gamepad events and blocks
`Gameplay` for that frame. Do not read input outside `scene_update` unless the
callback documents it. Games may also read shell actions right after `ui_begin`,
as the examples do, so UI grabs run first.

A `Gamepad_Backend` can replace the karl2d gamepad queries. The SDL3 backend
reports its button edges to `input_begin`, so layers and capture work without
adding gamepad events to `Event`.

The SDL3 backend prefers X11 on Linux when `DISPLAY` is set. SDL's Wayland
clipboard needs a focused SDL window, and this integration never creates one.
An explicit `SDL_VIDEODRIVER` wins. If X11 init fails, the backend retries with
the default driver and keeps the in-process clipboard fallback.

## Input bindings and action maps

`Input_Binding` holds one source. The kinds are a keyboard key, a mouse button, a
gamepad button, a gamepad axis, and a key chord.

- A keyboard or mouse binding can require modifiers and has an axis direction.
- A chord holds up to `INPUT_CHORD_MAX_KEYS` (4) keys in a fixed array. It needs
  no allocation and copies as a value. Create it with `input_chord_binding`,
  which rejects an empty list or more than four keys.
- A chord is held when every key is held.
- A chord went down when every key is held and at least one key went down this
  frame. Either press order works.
- A chord went up when at least one key went up and every other key is still
  held. This fires once when the chord breaks, whatever the release order.
- A chord contributes 0 to `input_action_axis` because it has no direction. Use
  `is_held` or `went_down` for chord actions.
- Two chords conflict when they hold the same key set, whatever the order. A
  chord and a single keyboard or mouse binding do not conflict.

The text form is `chord:Left_Control+S`. `input_binding_from_string` rejects an
empty chord, an unknown key, and more than four keys.

Action maps stay game-owned. The engine has no global active map, so every query
takes the map as an argument. A game that switches control schemes keeps two
prebuilt maps and calls `input_map_swap(&map_a, &map_b)`. The caller keeps
ownership of both maps, must destroy both as usual, and both maps must use
compatible allocators that outlive the bindings. The swap moves the allocator
field too, so each map keeps the allocator that built its lists.

`input_map_encode` writes one `Action<TAB>binding` line per binding.
`input_map_decode` replaces the bindings of every action named in the lines and
skips a malformed line with a warning. An action that no line names keeps its
current bindings, so defaults survive an older file. `input_map_lines_destroy`
frees the lines.
The demo stores the lines in `.saves/game_test/settings.json`; the template
uses `.saves/my_game/settings.json`. Both keep the lines with the other
settings.

## Fixed step

`Scene_Manager` runs `Scene.scene_fixed_update` on a fixed clock.

- The default step is 1/60 s (`SCENE_MANAGER_FIXED_DELTA_TIME`).
- The frame time is clamped to 0.25 s (`SCENE_MANAGER_MAX_FRAME_TIME`).
- At most 5 steps run per frame (`SCENE_MANAGER_MAX_FIXED_STEPS`). When the cap
  is hit, the rest of the accumulator is dropped.
- The accumulator resets on a scene switch.
- If `scene_fixed_update` is nil, the manager skips the clock and leaves
  `fixed_alpha` at zero.

`Engine_State.time.fixed_delta` holds the step length. `time.fixed_alpha` holds
the fraction from 0 to 1 between the last step and the next one. A scene may use
`time.fixed_alpha` to interpolate drawing between steps. `time.delta` holds the
previous frame time, and `time.elapsed` holds seconds since engine start.

Use fixed update for held input, axis input, physics, and other simulation.
Keep edge-triggered input in `scene_update`, because one frame can run several
fixed steps.

## Signal handling and leak report

`engine_runtime.run` calls `debug_install_sigint_handler` once at startup. The
handler only sets an atomic request flag. It does not allocate, lock, format, or
call karl2d.

- Linux and macOS use `core:sys/posix` `sigaction` with `SIGINT` and `SA_RESTART`.
- Windows uses `SetConsoleCtrlHandler` for `CTRL_C_EVENT` and
  `CTRL_BREAK_EVENT`.
- Other targets, including the web build, do nothing.

The game loop calls `debug_sigint_received` after `engine_update` and returns
false. The loop then leaves through its normal `shutdown`, so
`debug_report_tracking_allocator` runs once. That proc clears the tracker, so a
second call is a no-op and each leak prints once. The demo and the template use
the check.

The real signal path needs a manual check on the host. Send Ctrl+C to a running
debug build and confirm that the leak report prints. The unit tests cover the
request flag through a private setter and the report-once guard.
