# Tower defense

A 20x20 build grid with one entrance and one exit. Build walls and three tower
types, then hold ten waves. Enemies follow one shared flow field through the
maze the player builds. A minimap shows the maze, the towers, the enemies, and
the camera rectangle.

## Controls

- `1` selects a wall. `2`, `3`, and `4` select the rapid, slow, and splash tower.
  `5` selects erase.
- Left click builds. Right click erases.
- `W`, `A`, `S`, `D` or the arrow keys pan the camera. The minimap click also
  moves the camera.
- Left stick pans the camera. Triggers zoom in and out.
- D-pad moves the tile cursor. A builds the selected mode at the cursor. B
  erases at the cursor.
- X cycles the build mode through wall, rapid, slow, splash, and erase. Y starts
  the next wave.
- LB and RB decrease and increase the game speed.
- `-` and `=` change the game speed. The buttons set 1x, 2x, and 4x.
- `Space` starts the next wave.
- `B` builds the demo maze. `R` resets the grid.
- `P` or `Escape` pauses the shell. A paused frame skips the fixed update.
- `F3` shows the debug overlay.

## Loop

1. The player spends gold on walls and towers.
2. A build rebuilds the flow field from the exit.
3. The build is rejected when it would close the route from the entrance.
4. A wave spawns enemies at the entrance. They follow the flow field to the exit.
5. Towers query the spatial hash, fire homing projectiles, and damage enemies.
6. A leaked enemy costs lives. Zero lives ends the run.
7. A cleared wave pays a bonus. The next wave starts after a short break, or
   when the player presses Space.

The world starts with 160 gold and 20 lives. Wave 1 has 14 enemies. Wave 10 has
50, the peak. Ten waves cover 10 to 50 enemies.

## Rules

| Tower | Range | Damage | Cooldown | Notes |
|---|---|---|---|---|
| Rapid | 112 px | 7 | 0.15 s | Short range, high rate |
| Slow | 270 px | 34 | 1.2 s | Long range, slows the target for 1.5 s |
| Splash | 158 px | 18 | 0.8 s | 52 px area damage |

| Enemy | Base HP | Speed | Gold | Lives lost |
|---|---|---|---|---|
| Runner | 30 | 96 px/s | 6 | 1 |
| Brute | 120 | 60 px/s | 14 | 2 |

Enemy HP grows with the wave. Wave 1 adds one step of growth. Wave 10 adds ten.

Walls and towers both block the grid. The entrance and exit stay open. A tower
also lifts its tile to a wall, so the flow field needs one walkability rule.

## Engine features

- `engine.World_Map` holds the 20x20 build grid.
- `engine.Object_Pool` holds the enemies and the projectiles.
- `engine.Spatial_Hash` answers tower target queries.
- `engine.Path_Flow_Field` is the group path query.
- `engine.ui_minimap` is the shared minimap widget.
- `engine.Save_*` writes the version 1 save file.
- `engine.draw_get_frame_state` returns the per-frame draw total.

## Group path query

The engine now has `Path_Flow_Field`:

```odin
field := engine.pathfinding_flow_field_build(
	&world.tile_map,
	goals,
	bounds,
	is_walkable,
	allocator,
)
defer engine.pathfinding_flow_field_destroy(&field)

direction, found := engine.pathfinding_flow_field_direction(field, tile)
distance, found := engine.pathfinding_flow_field_distance(field, tile)
```

`pathfinding_flow_field_build` runs one breadth-first search backward from the
goal tiles. The field stores the next tile and the step count for every tile in
bounds. A query reads the slices and allocates nothing.

The tower defense world builds one field from the exit. All enemies read the
same field. The scene rebuilds the field only when the maze changes. A group of
50 enemies therefore costs one search, not 50.

`tower_defense_group_shares_one_flow_field` spawns 50 enemies and checks that no
step rebuilds the field and that every enemy reads a direction.

## Shared minimap widget

`engine.ui_minimap(ctx, minimap, camera_world_rect, options)` draws a framed HUD
window with no title, resize, or scroll. It draws the minimap texture with
`ui_image` and outlines the camera rectangle. A press inside the map returns the
world position under the pointer and `clicked = true`. A press outside the map
returns `clicked = false`.

The scene fills the minimap with terrain, tower colors, enemy markers, and the
entrance and exit. The widget owns the frame, the texture draw, the camera
outline, and the click mapping.

`ui_minimap_frame_and_viewport_follow_the_pixel_scale` checks the frame and the
viewport. `ui_minimap_maps_a_click_to_world_and_ignores_a_click_outside` checks
the world mapping and an outside press. `ui_minimap_ignores_a_zero_minimap`
checks the empty case.

## Per-frame draw totals

`draw_get_state` still reports only the batch that has not flushed. The new
`draw_get_frame_state` adds every flushed batch to the queued one, so a frame
with more than one batch reports a true total. `screen_clear` starts a new total,
and `draw_frame_reset` starts one early.

The counters live in karl2d. Patch `0008-frame-batch-state.patch` adds
`get_frame_batch_state` and `reset_frame_batch_state`, and the vendor note is in
`docs/vendor/karl2d_changes.md`. The live counter needs the karl2d backend, so
its regression test belongs in `tests/integration`, which already owns the fake
render backend. The engine unit tests cannot start a renderer.

The RTS minimap and the bunnymark draw total use the new API.

## Save file

`Save` writes `.saves/examples/tower_defense.json` at version 1. The payload
holds the wall grid, the tower grid, the wave, the cleared wave count, gold,
lives, and kills. `Load` restores the maze, the towers, and the wave, then
rebuilds the flow field.

## Scenario

`game/examples/scenarios/tower_defense_wave.json` presses `B` to build the demo
maze, `=` twice for 4x speed, then `Space` to start wave 1. It runs for 1,500
frames. The scene clears three waves in about 1,250 frames at 4x.

The scenario reads these scene fields for the trace. The shell maps them in
`example_play_observe`:

| Trace field | Scene field |
|---|---|
| `score` | `world.waves_cleared` |
| `finished` | `world.finished` |
| `count` | live enemy count |
| `health` | `world.lives` |
| `time` | `world.elapsed` |

## Tests

- `tower_defense_fifty_enemies_path_through_a_maze_under_budget` spawns 50
  enemies, runs two simulated seconds, and checks the group moves toward the
  exit under the 4 ms budget.
- `tower_defense_towers_acquire_and_damage_targets` builds a rapid tower beside
  the path and checks a runner is damaged and killed.
- `tower_defense_group_shares_one_flow_field` checks one field serves 50 enemies.
- `tower_defense_save_round_trip_restores_maze_towers_and_wave` encodes and
  decodes version 1 and compares the grid, the towers, and the wave.
- `tower_defense_step_and_flow_field_cost_are_under_budget` reports one rebuild
  and one fixed step.
- `make play SCENARIO=tower_defense_wave` runs the scenario and checks the trace.

## Files

| File | Role |
|---|---|
| `tower_defense_world.odin` | Grid, rules, flow field, pools, towers, waves, save |
| `tower_defense_scene.odin` | Camera, input, drawing, HUD, minimap widget |
| `tower_defense_test.odin` | Path, combat, save, group field, and cost tests |

## Pressure report

- The grid is 20x20 tiles at 64 px per tile, or 1280x1280 world pixels.
- The enemy pool holds 64 objects. The projectile pool holds 256. The spatial
  hash holds 64 targets.
- One flow field rebuild over 400 tiles took 0.13 to 0.27 ms in the debug test
  runner and 0.0237 ms in an aggressive release test.
- One fixed step with 50 enemies and no towers took 0.19 to 0.25 ms in the debug
  test runner and 0.0210 ms in an aggressive release test. The budget is 4 ms.
- The scene draws the ground, the grid lines, the walls, the towers, the
  enemies, and the projectiles with shapes. The minimap refreshes ten times a
  second.
- A demo frame with 8 to 21 enemies reported 35 draw calls and 9,144 to 10,632
  vertices from `draw_get_frame_state`. The value includes the HUD and the
  minimap.
- The demo maze clears three waves in 59.5 s of game time with all 20 lives. It
  killed 54 enemies and earned 644 gold.

## Engine changes

| Change | Why |
|---|---|
| `Path_Flow_Field` and four procs | One group path search for many enemies |
| `UI_Minimap_Options` and `ui_minimap` | Second scene needs the same minimap |
| `draw_get_frame_state` and `draw_frame_reset` | A frame total across flushes |
| karl2d patch 0008 | The batch flush is inside karl2d |
