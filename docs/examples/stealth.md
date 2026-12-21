# Stealth

One 30x17 room with a player, two guards, vision cones, one light pass, and one
exit. You sneak below two stationary guards and reach the green exit on the east
wall. A guard that sees you raises the alert, chases you, and catches you. Press
`R` to reset the room.

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move the player | `W`, `A`, `S`, `D` or arrow keys | Left stick or D-pad |
| Reset the room and both guards | `R` | Left shoulder |
| Confirm or cancel the result modal | `Enter` or `Escape` | South face or East face |
| Pause from the shell | `P` or `Escape` | Start |
| Toggle the shell debug overlay | `F3` | Back / Select button |

Movement from keys and the gamepad combines into one vector and is clamped to
length 1 before the fixed step. Gameplay input uses the Gameplay layer, so the
result modal still owns UI navigation.

The HUD shows the alert state, the exit hint, the player's light exposure and
guard sight range, the vision ray count, the fixed-step time, and the room
message. It also has `Reset (R or LB)` and `Back to launcher` buttons.

## Loop

`stealth_scene_fixed_update` runs `stealth_world_step` at 1/60 s:

1. Read the held keys, left stick, and D-pad into one direction vector.
2. Move the player on each axis with a wall check at four circle corners.
3. Update `world.exposure` (`Shadow` or `Lit`) from the room lights and walls.
4. If the player is within `STEALTH_EXIT_RADIUS` of the exit, set the run to
   `Won`.
5. Cast one vision ray for each guard that has the player inside its cone and
   range. A guard that sees the player sets `alerted` and the room alert rises
   to `Alert`.
6. Move every alerted guard toward the player. A guard that reaches
   `STEALTH_CATCH_RADIUS` sets the run to `Lost`.

The movement and the guard order are fixed. The same inputs always give the
same result.

## Vision and light

`stealth_world_point_is_lit` checks whether the target sits inside any room
light radius and `engine.ray_world_map` reaches the target from the light before
a `Wall` tile. A wall between a light and the player casts a shadow.

`stealth_world_guard_can_see` checks three facts in order:

1. The player is within `stealth_world_vision_range_for_target`:
   `STEALTH_VISION_RANGE` (240 px) when lit, or `STEALTH_SHADOW_VISION_RANGE`
   (112 px) when in shadow.
2. The player direction is within `STEALTH_VISION_HALF_ANGLE` of the guard
   facing.
3. `engine.ray_world_map` reaches the player before a `Wall` tile.

`stealth_world_tile_blocks_sight` treats a wall and an unloaded tile as solid.
The render draws each cone as a fan of short rays using the current sight range,
so stepping into a light pool expands the guard vision cones on screen and a
wall clips the cone.

The room has one wall at column 18 from row 2 to row 12. It blocks both guard
cones and the east light. The safe route stays in shadow down the left side,
along row 14 below the wall, and up the right side behind the second guard.

## Light pass and shader

The scene owns its own `engine.Post_Process`. `stealth_scene_draw` follows the
engine order:

1. `engine.post_process_begin` selects the first render texture.
2. Draw the room, the lights, the vision cones, the guards, and the player.
3. `engine.post_process_end` returns drawing to the screen.
4. `engine.post_process_draw` runs the custom pass and blits the result.

The pass loads `shaders/stealth_light_gl.glsl` on native targets and
`shaders/stealth_light_webgl.glsl` on the web target. The vertex source is the
engine post-process vertex shader. The fragment shader takes four `vec4`
uniforms:

| Uniform | Content |
|---|---|
| `params0` | West static light center in UV, radius in width units |
| `params1` | East static light center in UV, radius in width units |
| `params2` | Reserved third light, zero to disable |
| `params3` | `x` darkness from 0 to 1, `y` height/width for round lights |

The west light at tile `{14, 4}` holds 144 px and covers the upper patrol lane.
The east light at tile `{24, 8}` holds 156 px near the exit. Pixels outside
both lights are tinted and darkened by `STEALTH_DARKNESS`. The pass calls
`shader_get_last_error` and logs the text when the shader fails.

`stealth_scene_resize_post_process` checks the physical screen size every frame
and calls `post_process_resize` on a change. A failed resize keeps the old
textures and logs a warning.

## Spatial audio

Each guard has a footstep timer. The calm interval is 0.70 s and the alert
interval is 0.30 s. A step calls `engine.audio_spatial_placement` with the
player as the listener and the guard as the source. The returned `pan` and
`attenuation` go to `engine.audio_clip_play` through the shared sound-effects
bus.

The scene uses the shared `click.wav` clip. It adds no asset pack file. A
missing clip or a zero attenuation skips the sound safely.

## Fallbacks

The light pass has two fallback points:

- If `post_process_init` cannot create both render textures, the scene does not
  begin a pass and draws straight to the screen.
- If the shader fails to compile or link, the scene logs
  `shader_get_last_error` and leaves the pass list empty.

In both cases `Stealth_Light_Mode` is `Shape_Vignette`. The scene draws three
layered dark bands around the screen edge with engine shapes. The room, the
guards, the vision, and the win and lose states keep working. A zero screen size
returns from the fallback draw without a call.

Headless runs use the nil render backend. The scene does not crash when the
render texture or the shader is unavailable.

## Scripted play

`game/examples/scenarios/stealth_exit.json` starts the `Stealth` scene at seed
`5`, moves down, east, and north, and expects `final.finished`. The route uses
455 frames to clear the bottom wall, then moves up at the exit column. A
headless play run reaches `Won` before the frame limit. `make check-play` passes
the trace check.

The shell maps these fields in `example_play.odin`:

```odin
case .Stealth:
    scene_state := &scene.scene_data.(Stealth_Scene_Data)
    world := &scene_state.world
    trace.Finished = world.state != .Playing
    trace.Score = world.state == .Won ? 1 : 0
    trace.Count = world.vision_rays
    trace.Time = world.elapsed
    trace.X = world.player_position.x
    trace.Y = world.player_position.y
```

`stealth_exit.json` sits in `game/examples/scenarios/`, so `make check-play` runs
it. The scenario only needs `Finished`. `Score = 1` marks a win, so a later
scenario can reject a lost run.

## Tests

| Test | What it checks |
|---|---|
| `stealth_wall_blocks_guard_vision` | A wall hides the player, and an open tile shows it |
| `stealth_guard_sees_player_and_raises_alert` | One fixed step sets the guard and the room alert |
| `stealth_light_extends_guard_vision_and_wall_casts_shadow` | Room light extends guard sight range, and a wall between light and player restores shadow |
| `stealth_player_reaches_exit_in_fixed_step_run` | The safe route wins without an alert |
| `stealth_light_falls_back_without_render_target_or_shader` | A missing target or shader selects the shape vignette |
| `stealth_gamepad_move_vector_combines_and_normalizes` | Stick, D-pad, and keys combine into a unit vector |
| `stealth_gamepad_left_shoulder_resets_room_and_camera` | The left shoulder resets the room and camera |
| `stealth_fixed_step_stays_under_budget` | One step stays under the 4 ms budget |

The tests are headless and use pure world state. They do not create a window,
GPU resource, or audio device.

## Pressure report

Measured in the debug test runner and the headless play log on the development
machine:

| Measure | Value |
|---|---|
| One fixed step, two guards | 0.007 to 0.011 ms |
| Step from the headless play log | 0.003 to 0.004 ms |
| Step budget | 4 ms |
| Vision rays | Up to two per fixed step |
| Safe route | 519 steps, 8.65 s |
| Room draw | 510 tile rectangles |
| Frame totals | Include the room, the UI, and the post-process blit. The live count varies with the view. |
| Custom light pass | Runs on the GL smoke run |

The frame counter resets only on the screen clear, so the offscreen
post-process clear does not drop the room totals. The visible GL smoke run
rendered the two light pools and the dark room through the custom fragment
shader. The WebGL fragment shader is included but this
machine did not run a web build. The scene draws with engine shapes and adds no
asset pack file. The shared launcher music plays until a stealth track exists.

## Audio occlusion wall

`engine.audio_spatial_placement` gives pan and distance attenuation only. It has
no wall or line-of-sight term. A guard behind the column 18 wall is quieter only
because it is farther away, not because the wall blocks the sound. The scene
does not add an occlusion API. The fix is a small engine helper that scales
attenuation by a `ray_world_map` result. Keep that helper in `engine/` only when
a second example needs it.

## Files

| File | Role |
|---|---|
| `game/examples/stealth_world.odin` | Room, movement, vision, alert, guard chase |
| `game/examples/stealth_scene.odin` | Camera, draw, light pass, audio, HUD, modal |
| `game/examples/stealth_test.odin` | Vision, alert, route, fallback, budget tests |
| `game/examples/shaders/stealth_light_gl.glsl` | Native light fragment shader |
| `game/examples/shaders/stealth_light_webgl.glsl` | WebGL light fragment shader |
| `game/examples/scenarios/stealth_exit.json` | Headless route to the exit |
