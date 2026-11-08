# RTS

A 40x30 tile field with 20 units per side. Drag a box to select, right click to
move or attack, and send one enemy wave. A minimap shows both teams and the
camera rectangle.

## Controls

- Left drag selects blue units. A plain left click selects the nearest unit.
- Right click on open ground moves the selected group. Right click on a red unit
  orders an attack.
- `W`, `A`, `S`, `D` or the arrow keys pan the camera.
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
one goal. `rts_path_goes_around_the_wall` uses it and checks every path tile is
walkable.

A group order does not run one A* search per unit. The world builds one
breadth-first flow field from the formation goals, then each unit copies its
route from the field. The field is 40x30 tiles and fits in a plain array. This
keeps a 40-unit order under the 4 ms budget. A unit that auto-acquires a target
inside the aggro radius closes the distance directly, with no search.

Each unit keeps a lane offset from the flow route. The offset creates five
parallel lanes, so a group spreads out instead of tracing one exact line. The
offset falls back to the path tile when it would cross a wall.

## Minimap

The scene owns an `engine.Minimap` at one pixel per tile. `minimap_build` paints
the terrain, then the world adds blue and red unit markers and a white camera
rectangle. The texture draws in the bottom-right corner.

`rts_minimap_shows_units_and_camera` uses a plain pixel buffer, so it runs
without a GPU. It checks for both team colors, the camera color, and the pixel at
one player unit.

## Tests

- `rts_path_goes_around_the_wall` checks the path is walkable and uses a gap.
- `rts_commands_assign_paths_and_targets` selects the group, issues a move, and
  issues an attack.
- `rts_units_auto_acquire_and_attack` checks that a nearby target is engaged and
  damaged.
- `rts_units_do_not_stack_after_group_move` orders the whole group to one spot
  and checks that no pair ends up stacked.
- `rts_units_follow_parallel_lanes` checks that two units on one path take
  different lanes.
- `rts_minimap_shows_units_and_camera` checks markers and the camera rectangle.
- `rts_forty_units_update_under_budget` checks one group order and 120 fixed
  steps against the 4 ms budget.
- `make play SCENARIO=rts_attack` runs the scene headless and checks that the
  enemy wave starts.

## Files

| File | Role |
|---|---|
| `rts_units.odin` | Map, units, selection, flow field, pathfinding, combat, minimap fill |
| `rts_scene.odin` | Camera, drag box, commands, drawing, panel, minimap texture |

## Pressure report

- The world is a fixed 40-unit array. A group command builds one flow field and
  copies routes into fixed unit arrays. Only the standalone path query allocates.
  Combat units that acquire a nearby target close the distance directly.
- On the dev machine, a 40-unit command (one player order plus the enemy wave)
  took about 1.2 ms in the debug test runner and about 0.2 ms in a release test.
  One fixed update with separation took about 0.3 ms debug and about 0.01 ms
  release. The budget is 4 ms.
- Separation checks every living pair in four relaxation passes. At 40 units that
  is 3,120 pair tests per fixed step, which is cheap at this size.
- The map draws with 1,200 tile rectangles. The minimap refreshes ten times a
  second.
- Selection and target search scan 40 units. A spatial query is not needed at
  this size. A larger battle would want one.
- The scene has its own `rts/music.ogg` loop.

## Wall

The engine has no multi-start or flow-field path query. `pathfinding_find_path`
searches from one start, so a naive 40-unit order ran 40 A* searches and took
8.8 ms in a release test. The slice keeps the engine API for one path and builds
a game-side flow field for groups. See `docs/plans/backlog.md`.

The engine also has no shared `ui_minimap` widget. The scene draws the texture
and camera rectangle itself. The open backlog item still stands.
