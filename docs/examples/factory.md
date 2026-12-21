# Factory

A 16x16 build grid with a miner, belts, an assembler, and a chest. Items move on
the fixed tick and the grid saves to one versioned file.

## Controls

- `1` to `5` pick miner, belt, assembler, chest, or erase.
- `R` turns the placement direction.
- Left click places the selected machine. Right click turns a placed mine, belt,
  or assembler.
- D-pad or left stick moves the grid cursor. `A` places at the cursor, `B`
  erases the cell, `X` turns the placement direction, and `Y` turns the machine
  under the cursor. `LB` and `RB` cycle the selected building.
- `Save grid` and `Load grid` use `.saves/examples/factory.json`.
- `Reset to demo` restores the starting line. `Clear grid` empties the map.
- `P` or `Escape` pauses. A paused frame skips the fixed tick. `F3` shows the
  debug overlay.

## Rules

| Building | Behavior |
|---|---|
| Miner | Pushes one ore into the cell it faces every 10 grid ticks. |
| Belt | Moves one item one cell in its facing direction per tick. |
| Assembler | Takes ore from belts and turns 2 ore into 1 plate. |
| Chest | Counts ore and plates and keeps them. |

- The grid is 16x16 cells. One cell holds one item.
- One fixed game tick runs every six fixed steps, at 0.1 s. The engine still runs
  its fixed step at 1/60 s.
- A tick runs miners, then assembler output, then belts. Belts use an occupancy
  snapshot and a claim set, so two items never swap cells and the result does
  not depend on iteration luck.
- A miner period is 10 grid ticks. The demo line is miner, belts, assembler,
  belts, chest. It delivers the first plate after about 3 s.

## Determinism

The grid has no random source. Every tick runs the same phases in the same
row-major order. `factory_same_ticks_give_same_grid` builds two demo grids, runs
500 ticks on both, and compares every cell.

## Save format

`factory_grid_save` writes `Factory_Grid` in the engine JSON envelope at version
`1`. The file holds `tick` and one cell per grid position. Each cell stores its
building, direction, item, assembler input and output counts, and chest ore and
plate counts. A load into a temp grid replaces the current grid only on success.

`factory_save_round_trip_restores_grid` fills a grid, encodes it, decodes it, and
compares the whole value.

## Tests

- `factory_belts_deliver_items_to_chest` runs a miner, a belt line, and a chest.
- `factory_same_ticks_give_same_grid` checks deterministic ticks.
- `factory_save_round_trip_restores_grid` checks the saved layout.
- `factory_tick_cost_is_under_budget` runs 10,000 ticks and checks the 2 ms
  budget.
- `make play SCENARIO=factory_production` runs the demo line headless and checks
  that the chest reaches at least one item.

## Files

| File | Role |
|---|---|
| `factory_grid.odin` | Grid, buildings, belt moves, recipe, save and load |
| `factory_scene.odin` | Grid drawing, placement input, panel, fixed tick |

## Pressure report

- One grid is 256 cells, all in a plain array. A tick allocates nothing.
- On the dev machine, one tick took about 0.01 ms in the debug test runner and
  about 0.002 ms in a release test. The scene log reported about 0.007 ms in a
  headless run. The budget is 2 ms.
- The scene draws the grid and machines with shapes. No sprite or atlas is
  needed for this slice.
- The fixed tick and pause come from the shared shell. The factory owns no
  pause code.
- The scene has its own `audio/music/factory.ogg` loop.

## Wall

None. A larger grid or many recipes would want a dirty-cell list, but 256 cells
are cheap to scan.
