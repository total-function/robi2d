# 4X

A 20x20 turn-based map with three cities, warriors and scouts, fog of war, and
one simple AI. A turn resolves movement, combat, and city growth.

## Controls

- Left click a blue unit to select it.
- Left click an empty tile to move the selected unit within its remaining moves.
- Left click a red unit or red city to attack it. If the target is not adjacent,
  the unit walks next to it first when its remaining moves allow the trip.
- A red target within your unit's move plus one tile gets a yellow ring.
- Right click clears the selection.
- `Space` or `End turn` runs the AI, grows cities, and starts the next turn.
- `R` resets the world.
- `Save world` and `Load world` use `.saves/examples/four_x.json`.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## Map and units

- The map is 20x20 tiles at 32 px per tile. Water blocks movement. Forest and
  hill tiles are passable.
- Three cities start the game: two player cities and one AI city. Each city has
  12 hp and 2 population.
| Unit | Owner | HP | Moves | Attack | Vision |
|---|---|---|---|---|---|
| Warrior | Player | 14 | 2 | 5 | 3 |
| Scout | Player | 9 | 4 | 3 | 5 |
| Warrior | AI | 10 | 2 | 4 | 2 |
| Scout | AI | 6 | 3 | 2 | 4 |

Your units are stronger than the AI units on purpose. They have more hit
points, one more attack, and better vision. The player scout also has one extra
move.

Two player units start by the western cities. Two AI units start near the lake
and advance toward the player.
- Fog starts around the player units and cities. A tile stays explored after it
  leaves vision, so the map shows remembered ground in dim light.

## Turn loop

1. You move or attack with each unit. A unit has one attack per turn.
2. `End turn` runs the AI. Each AI unit finds the nearest player unit or city.
   It attacks when adjacent, otherwise it steps closer.
3. Every city adds 2 food. At 3 food the population grows by one, up to 5. A
   city also heals 1 hp per turn.
4. The turn number rises, every living unit regains its moves and attack, and fog
   updates from current player units and cities.

A city at 0 hp changes owner, recovers half of its hit points, and loses one
population.

## Fog of war

`four_x_update_fog` clears the visible array, reveals tiles within each player
unit's vision and each player city's vision, then copies visible tiles into the
explored array. The scene draws unexplored tiles black and explored but unseen
tiles with a dark overlay. Enemy units and cities draw only when visible.

## Save format

`four_x_world_save` writes `Four_X_World` in the engine JSON envelope at version
`1`. The file holds the terrain, explored and visible fog, cities, units, and turn
number. A load into a temp world replaces the current world only on success.

`four_x_save_round_trip_restores_turn_map_and_fog` plays five turns, encodes the
world, decodes it, and compares every value.

## Tests

- `four_x_ten_turns_run_without_errors` plays ten turns twice, checks the same
  result, and checks the city and unit state.
- `four_x_turn_resolves_movement_combat_and_growth` checks a move, an attack, and
  city growth.
- `four_x_player_attacks_from_range` checks that a unit walks into range before
  it attacks a unit or a city.
- `four_x_player_units_are_stronger` checks the player stat bonus.
- `four_x_fog_follows_units_and_cities` moves a scout and checks visible and
  explored tiles.
- `four_x_save_round_trip_restores_turn_map_and_fog` checks the saved world.
- `four_x_turn_cost_is_under_budget` runs 200 turns against the 16 ms budget.
- `make play SCENARIO=four_x_ten_turns` presses `Space` ten times headless and
  checks the final turn.

## Files

| File | Role |
|---|---|
| `four_x_turns.odin` | Map, units, cities, path, combat, AI, fog, turn loop, save |
| `four_x_scene.odin` | Map drawing, fog draw, selection, panel, save controls |

## Pressure report

- The map, fog, cities, and units are fixed arrays. A path search uses a fixed
  queue and fixed arrays, so a move allocates nothing.
- On the dev machine, one turn took about 0.01 ms in the debug test runner over
  200 turns. The budget is 16 ms.
- Fog updates scan 400 tiles. The scene draws 400 tile rectangles and the units
  and cities that are visible.
- The AI checks a fixed list of player units and cities for its target. It uses a
  greedy step toward the target, not an engine path search.
- The scene has its own `four_x/music.ogg` march loop.

## Wall

None. The slice keeps the AI greedy and the map small. A larger map would want a
shared path or flow field and a stronger AI. The engine already provides a
single-start path query; the RTS example records the group-query gap in
`docs/plans/backlog.md`.
