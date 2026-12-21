# Auto chess

An 8x8 board, three unit types, a buy phase, one preset opponent, and a
deterministic auto battle.

## Controls

- Mouse:
  - Click a shop button to buy one unit into the bench. The bench holds 8.
  - Click a bench unit, then a cell on the bottom half to place it.
  - Click `Reroll (2g)` to replace the shop offers.
  - Click `Start battle` to resolve the fight. `New round` restarts the buy phase.
- Gamepad, during the buy phase:
  - D-pad or left stick moves the board cursor. The cursor clamps to the board.
  - `A` selects the first bench unit when none is selected. It places the
    selected bench unit at the cursor cell.
  - `B` clears the bench selection.
  - `X` buys the first unsold shop offer.
  - `Y` rerolls the shop.
  - `LB` or `LT` selects the previous bench unit. `RT` selects the next bench
    unit. The selection wraps around the bench.
  - `RB` starts the battle when enough units are placed. In the result phase,
    `RB` or `A` starts a new round.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## Rules

| Unit | HP | Damage | Range |
|---|---|---|---|
| Grunt | 100 | 12 | 1 |
| Archer | 70 | 16 | 3 |
| Tank | 200 | 9 | 1 |

- The player defends rows 4 to 7. The opponent starts with a Grunt, an Archer,
  and a Tank in rows 0 and 1.
- Gold starts at 12. A unit costs 3 and a reroll costs 2.
- One battle tick runs every 0.12 s. Units act in slot order.
- A unit attacks the nearest enemy in range. Otherwise it moves one cell toward
  that enemy. The larger axis goes first; a blocked cell falls back to the other
  axis.
- Damage is the base value plus a seeded roll from 0 to 4.
- The battle ends when one side has no living units, or at 2000 ticks as a draw.

## Determinism

`ac_rules_start_battle` reseeds the generator from the stored seed and restores
every unit to full HP. The tick order is fixed, so the same seed and the same
placements give the same ticks, damage, and winner.

`auto_chess_same_seed_gives_same_battle` builds two identical rules values,
places three units the same way, resolves both battles, and compares the tick
count, winner, unit count, and every unit's HP and alive flag.

`auto_chess_checks_placement_and_bench_limits` checks that:

- placement without a bench selection is rejected;
- buying stops at 8 bench units;
- placing in the opponent half is rejected;
- placing on a taken cell is rejected.

## Files

| File | Role |
|---|---|
| `auto_chess_rules.odin` | Board, shop, bench, placement, battle ticks |
| `auto_chess_scene.odin` | Board drawing, mouse placement, shop and bench panel |

## Pressure report

- The rules are plain arrays. No allocation happens during a battle.
- One battle resolves in about 0.05 ms in
  `auto_chess_battle_cost_is_under_budget`, against the 16 ms budget. The three
  auto chess tests finish in a few milliseconds.
- `auto_chess_buy.json` drives the scene with no input for 120 frames and checks
  the starting gold, unit count, and buy phase. A battle needs mouse input, so
  the battle itself stays in the rules tests.
- The scene uses the engine UI for the shop and bench, and shapes for the board.
  No sprite or atlas is needed yet.
- The scene has its own `audio/music/auto_chess.ogg` loop.

## Wall

None. The slice fits the current grid-free rules layer. A larger board or many
simultaneous battles would want a spatial query, but 16 units do not.
