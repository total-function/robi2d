# Roguelike

One 40x30 floor with rooms, corridors, three monster kinds, field of view,
stairs, one potion, and a four-slot inventory. You take one action, then every
living monster takes one action. Reach the stairs to win. Lose all hit points
and the run ends.

## Controls

| Input | Action |
|---|---|
| `W`, `A`, `S`, `D` or arrow keys | Move one tile in that direction |
| Gamepad D-pad or left stick | Move one tile in that direction |
| `Space` or gamepad `A` | Wait one turn |
| `I` or gamepad `X` | Drink the first potion |
| `T` or gamepad `Y` | Travel one step along the path to the stairs |
| `R` or gamepad `LB` | Generate a new floor from the current seed |
| Mouse | Select an inventory item and press `Drink selected` |
| `P` or `Escape` | Pause from the shell |
| `F3` | Toggle the shell debug overlay |

A held movement key repeats after 0.11 s. A held `T` repeats the travel step. A
fresh gamepad direction moves on the first frame. A held gamepad direction
repeats after 0.35 s, then every 0.10 s. Moving into a wall does not spend a
turn. Moving into a monster attacks it. The result menu uses the UI D-pad and
gamepad `A` or `B`.

The HUD has `Save floor`, `Load floor`, `Restart`, and `Back to launcher`
buttons. The save file is `.saves/examples/roguelike.json`.

## Turn loop

1. The player moves, attacks, waits, drinks, or travels.
2. If the player reached the stairs, the run is won and monsters do not act.
3. Otherwise every living monster acts in array order. A monster attacks when
   it is next to the player. A distant monster takes one path step.
4. The turn number rises, the player's hit points are checked, and the field of
   view updates.

The order is fixed. Monsters are stored in a fixed array and a dead monster
stays in the array with `alive = false`, so indices never move.

## Floor generation

`roguelike_world_generate` fills the floor with walls, places up to eight
rooms, and connects room centers in order with L-shaped corridors. Each new
room must keep a one-tile gap from every existing room. Because every room
joins the previous room, the start and the stairs are always connected.

The generator uses a small linear congruential generator seeded from the floor
seed. The same seed always builds the same floor. The player starts in the
first room, the stairs sit in the last room, and six monsters of three kinds
fill rooms after the first. The potion sits in a middle room.

The scene reads the seed with `example_play_seed`, so `--seed` and the scenario
`seed` field both work. The seed is stored in the world as `floor_seed`.

## Field of view

`roguelike_world_update_fov` clears the visible set and casts one ray from the
player tile center to every tile center inside a radius of eight tiles. It uses
`engine.ray_world_map` with `roguelike_tile_blocks_sight`.

- A wall is visible and stops the ray.
- A tile behind a wall is hidden.
- A monster behind a wall is hidden.
- A tile stays explored after it leaves view, and the floor draws it dim.

A radius of eight covers 196 candidate tiles. The scene reports this count in
the debug overlay as `particles`.

## Pathfinding

`roguelike_world_player_move`, `roguelike_world_travel_step`, and each monster
turn call `engine.pathfinding_find_path` with four-way movement over the
`engine.World_Map` floor. A wall blocks the search. `roguelike_tile_walkable`
checks the chunked map, so the same callback serves the player travel path and
every monster.

Turn paths use the caller allocator, which defaults to the frame temporary
allocator, and free the returned slice before the turn returns. A floor turn
therefore leaves no long-lived allocation.

## Save format

`roguelike_world_save` writes `Roguelike_Save` in the engine JSON envelope at
version `2`. The snapshot holds the plain terrain array, explored and visible
sets, player, monsters, item, inventory, stairs, turn, state, and `floor_seed`.
The chunked `World_Map` is rebuilt from the terrain array on load, so the file
holds no runtime chunk data.

`floor_seed` is the version 2 field. `roguelike_world_migrate` sets it to zero
for any save older than version 2. A version 1 fixture therefore loads with a
zero seed and keeps every old field.

`roguelike_world_load` reads into a temporary snapshot and applies it only on
success. A missing file leaves the current floor unchanged.

## Scripted play

`game/examples/scenarios/roguelike_floor.json` starts the `Roguelike` scene at
seed `7`, holds `T`, and expects `final.finished`. The travel step moves one
tile per repeat. A test plays the same seed and wins in 22 turns with 5 hit
points left.

The shell maps these fields in `example_play.odin`:

```odin
case .Roguelike:
    scene_state := &scene.scene_data.(Roguelike_Scene_Data)
    world := &scene_state.world
    trace.Finished = world.state != .Playing
    trace.Score = world.state == .Won ? 1 : 0
    trace.Health = f32(world.player.hp)
    trace.Count = roguelike_world_alive_monsters(world)
    trace.Time = f32(world.turn)
    trace.X = f32(world.player.position.x)
    trace.Y = f32(world.player.position.y)
```

`roguelike_floor.json` sits in `game/examples/scenarios/`, so `make check-play`
runs it. The scenario only needs `Finished`. `Score = 1` marks a win, so a later
scenario can reject a lost run.

## Tests

| Test | What it checks |
|---|---|
| `roguelike_floor_connects_start_to_stairs_over_100_seeds` | Flood fill reaches the stairs on 100 seeds |
| `roguelike_wall_hides_a_tile_and_a_monster` | A wall hides the tile and monster behind it |
| `roguelike_monster_paths_around_a_wall_and_takes_a_turn` | A monster uses the wall gap and reaches the player |
| `roguelike_v1_save_migrates_to_v2_with_default_seed` | A version 1 fixture loads and defaults `floor_seed` |
| `roguelike_v2_save_round_trips_floor_seed` | A version 2 save round-trips every field |
| `roguelike_player_picks_up_and_drinks_the_potion` | Pickup fills the inventory and the potion heals |
| `roguelike_zero_hit_points_loses_the_run` | A killing blow sets the lost state |
| `roguelike_travel_reaches_the_stairs_on_the_scenario_seed` | The scenario seed wins by travel |
| `roguelike_turn_stays_under_budget` | One turn stays under the 8 ms budget |

Run the floor scenario with:

```sh
make play SCENARIO=roguelike_floor
```

## Pressure report

Measured in the debug test runner on the development machine:

| Measure | Value |
|---|---|
| One turn, six monsters | 2.1 to 2.5 ms |
| Turn budget | 8 ms |
| Field-of-view rays | 196 per update |
| Map draw | 1200 tile rectangles, shapes only |
| Saved floor | 17,709 bytes |
| Scenario run | 22 turns, 5 hit points left |

The scene draws with engine shapes and the shared example palette. The slice
adds no files to the asset pack. The shared launcher music plays until a
roguelike track exists.

## Files

| File | Role |
|---|---|
| `game/examples/roguelike_world.odin` | Generation, turn loop, field of view, pathfinding, save |
| `game/examples/roguelike_scene.odin` | Draw, camera, input, HUD, inventory, modal |
| `game/examples/roguelike_test.odin` | Connection, vision, path, save, scenario, budget tests |
| `game/examples/scenarios/roguelike_floor.json` | Headless travel run |

## Wall

None. The slice keeps one floor, one item, and simple chase behavior on
purpose. The plan leaves multiple floors, classes, and meta progression for
later. A larger floor would want a shared group path query and a remembered
monster target instead of one path search per monster turn.
