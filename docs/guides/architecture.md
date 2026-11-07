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
5. Game input reads actions and UI layering. Edge-triggered input belongs here.
6. `ui_begin` starts the immediate-mode UI frame.
7. `camera_update` applies camera input, animation, and the screen size.
8. `scene_manager_update_scene` runs pending scene switches, the fixed-step
   hook, and `scene_update`.
9. `post_process_begin` selects the first render texture and clears it, or
    `screen_clear` clears the screen when post-processing is off.
10. `scene_manager_draw_scene` draws the current scene.
11. `post_process_end` and `post_process_draw` run the passes and draw the
    final texture to the screen.
12. `fade_draw` draws a scene transition overlay after `camera_end` and before
    the UI render. It uses physical screen pixels, so it covers the whole frame.
13. `ui_end` lays out the frame and `ui_render` draws the UI.
14. `screen_present` shows the frame.
15. `free_all(context.temp_allocator)` releases frame data.

A game may split simulation and drawing differently, but it must keep input
before the scene update and UI drawing after the scene draw. The game also checks
`debug_sigint_received` after `engine_update`. A Ctrl+C request returns false, so
the loop leaves through the normal shutdown path.

The loop does not store a mouse position. Call
`mouse_get_world_position(&engine_state.camera)` after `camera_update` when you
need world space. It reads the mouse when called, so the camera is already
final.

## Headless mode

`make headless` builds the game with `KARL2D_PLATFORM=null`,
`KARL2D_RENDER_BACKEND=nil`, and `KARL2D_AUDIO_BACKEND=nil`. karl2d then creates
no window, no GPU context, and no audio device. The null platform reports the
requested screen size, scale `1`, and no events.

`HEADLESS_FRAMES` caps the loop, so the run exits by itself. Use it to check
that init, step, and shutdown complete without a crash. It cannot check pixels
or input. See `docs/guides/testing.md`.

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
| Render core | `camera.odin`, `texture.odin`, `texture_atlas.odin`, `sprite.odin`, `render_texture.odin`, `shader.odin`, `draw.odin`, `effects.odin`, `post_process.odin`, `text.odin`, `minimap.odin`, `screenshot.odin`, `shaders/` | camera, textures, atlases, sprites, batch flush, fades, render targets, shaders, passes, fonts, minimap, screenshots |
| Audio | `audio_clip.odin`, `audio_sound.odin`, `audio_stream.odin`, `audio_bus.odin`, `audio_fade.odin`, `audio_effect.odin`, `audio_spatial.odin` | clips, sounds, streams, buses, fades, built-in gain, spatial pan and distance |
| Shapes and math | `vec.odin`, `rect.odin`, `color.odin`, `shapes.odin`, `animation.odin`, `ease.odin` | value helpers and drawing primitives |
| UI | `ui_types.odin`, `ui_core.odin`, `ui_engine.odin`, `ui_layout.odin`, `ui_containers.odin`, `ui_widgets.odin` | immediate-mode UI |
| Assets | `asset.odin`, `asset_cache.odin`, `world_map_asset.odin` | load errors, reference-counted cache, map data |
| Gameplay | `xpbd.odin`, `physics_rigid.odin`, `collision.odin`, `spatial_hash.odin`, `raycast.odin`, `pathfinding.odin`, `particles.odin`, `sprite_animation.odin`, `sprite_animation_state_machine.odin`, `world_map.odin`, `world_map_render.odin`, `dual_grid.odin` | soft and rigid physics, collision, particles, animation, tile map storage and rendering |
| Objects | `object_pool.odin` | handle-based object storage |
| Persistence | `save.odin` | versioned JSON envelope and file helpers for game-owned data |

The `engine` package does not import another engine package. Files share the
`engine` namespace, so a name only needs its file prefix. karl2d is the only
required engine dependency. `engine_sdl3` is optional and drives the gamepad
and clipboard hooks on desktop. `engine_runtime` imports `engine` and calls the
game's `init`, `step`, and `shutdown`.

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
          |    mouse over UI  --> input_consume_peripheral_event(.Mouse)
          |    keyboard focus --> input_block_layers({.Gameplay})
          |                       input_consume_peripheral_event(.Keyboard)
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
world actions and `Global` for actions such as quitting. Do not read input
outside `scene_update` unless the callback documents it.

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
