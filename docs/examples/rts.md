# RTS

A 40x30 tile field with 20 units per side. Drag a box to select, right click to
move or attack, and send one enemy wave. A minimap shows both teams and the
camera rectangle. Click the minimap to center the camera.

## Controls

- Left drag selects blue units. A plain left click selects the nearest unit.
- Right click on open ground moves the selected group. Right click on a red unit
  orders an attack.
- Left click on the minimap centers the camera on the clicked world position.
- `W`, `A`, `S`, `D` or the arrow keys pan the camera.
- Left stick pans the camera. Triggers zoom in and out.
- D-pad moves the world cursor in tile steps. Hold A to drag a selection box, or
  tap A to select the nearest player unit to the cursor.
- X orders the selected units to move to the cursor, or attack a nearby enemy.
- B clears the selection. Y sends the enemy wave early. LB selects all player
  units.
- `Send wave now` starts the enemy attack early. The wave also starts on its own
  after 12 s.
- `P` or `Escape` pauses. A paused frame skips the fixed update. `F3` shows the
  debug overlay.

## Map and units

- The map is 40x30 tiles at 32 px per tile, or 1280x960 world pixels.
- A wall sits at column 20, rows 6 to 23. Units path around it through the top or
  bottom gap.
- Each side starts with 20 units in two columns.
- A unit has 100 HP, moves at 90 px/s, and hits for 10 every 0.6 s within 26 px.
- A unit with no order attacks the nearest enemy within 140 px.
- Enemy units leave their start line after the wave starts. They move toward the
  player rally point and fight anything in range.
- Overlapping units push apart, so a shared path does not stack a group on one
  spot. Each unit also follows its path in its own lane, so a group does not walk
  one exact line. A push or lane shift never moves a unit into a wall tile.

## Pathfinding

`rts_world_path_to_tile` wraps `engine.pathfinding_find_path` for one start and
one goal. The RTS keeps it for the single-path query.

A group order does not run one A* search per unit. `rts_world_command_move`,
`rts_world_command_attack`, and `rts_world_send_wave` call
`pathfinding_flow_field_build` once for the group. The field is one
`engine.Path_Flow_Field` over the 40x30 map. Each unit copies its route with
`pathfinding_flow_field_direction`. The world stores the field and rebuilds it
only when a group order changes, then frees it with
`pathfinding_flow_field_destroy` on reset or shutdown. A unit that auto-acquires
a target inside the aggro radius closes the distance directly, with no search.

Each unit keeps a lane offset from the flow route. The offset creates five
parallel lanes, so a group spreads out instead of tracing one exact line. The
offset falls back to the path tile when it would cross a wall.

## Minimap

The scene draws the minimap with the shared `engine.ui_minimap` widget.
`rts_world_fill_minimap` paints terrain and unit markers into an `engine.Minimap`
with `minimap_build` and `minimap_set_marker`. The scene passes the camera world
rect, so the widget frames the map and outlines the camera. A click on the map
moves the camera target to the clicked world position. The texture refreshes ten
times a second.

`rts_minimap_markers_and_camera_rect` uses a plain pixel buffer, so it runs
without a GPU. It checks both team colors, the exact camera tiles, and the pixel
at one player unit.

## Tests

- `rts_path_goes_around_the_wall` checks the path is walkable and uses a gap.
- `rts_group_order_builds_one_flow_field` checks one field build per group order,
  every route follows the field through a gap, and no step rebuilds it.
- `rts_commands_assign_paths_and_targets` selects the group, issues a move, and
  issues an attack.
- `rts_units_auto_acquire_and_attack` checks that a nearby target is engaged and
  damaged.
- `rts_units_do_not_stack_after_group_move` orders the whole group to one spot
  and checks that no pair ends up stacked.
- `rts_units_follow_parallel_lanes` checks that two units on one path take
  different lanes.
- `rts_minimap_markers_and_camera_rect` checks markers and the camera rectangle.
- `rts_flow_field_build_cost_is_under_budget` checks one field rebuild against
  the 4 ms budget.
- `rts_forty_units_update_under_budget` checks one group order and 120 fixed
  steps against the 4 ms budget.
- `make play SCENARIO=rts_attack` runs the scene headless and checks that the
  enemy wave starts.

## Files

| File | Role |
|---|---|
| `rts_units.odin` | Map, units, selection, engine group flow field, single path query, combat, minimap fill |
| `rts_scene.odin` | Camera, drag box, commands, drawing, panel, shared minimap widget |
| `rts_test.odin` | Group field, minimap, and budget tests |

## Pressure report

- The world is a fixed 40-unit array. A group command rebuilds one flow field and
  copies routes into fixed unit arrays. Only the field build and the standalone
  path query allocate. Combat units that acquire a nearby target close the
  distance directly.
- On the dev machine, one flow field build over 1,200 tiles took about 0.54 ms in
  the debug test runner and about 0.07 ms in a release test.
- A 40-unit command (one player order plus the enemy wave) took about 1.30 ms in
  the debug test runner and about 0.15 ms in a release test. One fixed update with
  separation took about 0.22 ms debug and about 0.01 ms release. The budget is
  4 ms.
- Separation checks every living pair in four relaxation passes. At 40 units that
  is 3,120 pair tests per fixed step, which is cheap at this size.
- The map draws with 1,200 tile rectangles. The minimap refreshes ten times a
  second.
- Selection and target search scan 40 units. A spatial query is not needed at
  this size. A larger battle would want one.
- The scene has its own `audio/music/rts.ogg` loop.
