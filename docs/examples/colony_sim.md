# Colony sim

Eight colonists choose work, eat, rest, and build one hut through a day cycle.
A single raid steals food near nightfall. The world saves to one versioned file.

## Controls

- `R` or gamepad `LB` resets the colony.
- Gamepad `X` saves the colony and gamepad `B` loads it.
- `Save colony` and `Load colony` use `.saves/examples/colony.json`.
- `P` or `Escape` pauses. A paused frame skips the fixed step. `F3` shows the
  debug overlay.

## Rules

| Job | Behavior |
|---|---|
| Haul | Walk to the wood pile, carry one wood to the stockpile, and finish. |
| Build | Walk to the build site, work 3 s, spend 1 wood, and add 1 build point. |
| Farm | Walk to a field, work 3 s, and add 1 food. Food stops at the cap. |
| Rest | Walk to a bed and restore rest to 95%. |

- A day lasts 60 s. Night starts at 65% of the day.
- Food falls by 0.012 per second. Rest falls by 0.006 per second while awake.
- A colonist eats from the stockpile when food drops to 50%. One food restores
  45% of the need.
- Mood falls when food or rest is below 20%. A finished job raises mood.
- Job priority is urgent rest, haul, build, night rest, farm, then rest.
- The build site needs 3 build points. It becomes a hut when the work finishes.
- One raid starts at 62% of the day. The raider walks to the stockpile, steals up
  to 4 food, lowers mood, and leaves.
- Eight colonists share three fields, one stockpile, one build site, and eight
  beds. The map is drawn with shapes.
- The colonists are Ada, Ben, Cleo, Dev, Eve, Finn, Gus, and Hana.
- Shared work spots give each colonist its own standing position. A separation
  pass also pushes any pair that gets too close, so colonists do not stack.
- The HUD lists each name and job. The console log prints one line when a
  colonist changes job, plus a once-per-second line with every name and job.

## Determinism

The colony has no random source. Jobs, movement, needs, and the raid use fixed
order and fixed amounts. The same starting state and the same fixed steps give
the same result.

## Save format

`colony_world_save` writes `Colony_World` in the engine JSON envelope at version
`1`. The file holds the map tiles, every colonist with its job and needs, the
stores, build progress, day clock, raid state, and job counters. A load into a
temp world replaces the current world only on success.

`colony_save_round_trip_restores_state` runs 40 s, encodes the world, decodes it,
and compares the map, stores, jobs, targets, and needs.

## Tests

- `colony_runs_one_day_without_starvation` runs one day and checks that all eight
  colonists live and every job type finished.
- `colony_needs_fall_and_rise_with_the_day` checks that rest falls during work
  and rises at night.
- `colony_colonists_do_not_stack` runs the busy part of the day and checks every
  pair of colonists.
- `colony_save_round_trip_restores_state` checks the saved world, including names.
- `colony_step_cost_is_under_budget` runs 10,000 fixed steps against the 2 ms
  budget.
- `make play SCENARIO=colony_day` runs a headless day and checks that the day
  advances while all eight colonists live.

## Files

| File | Role |
|---|---|
| `colony_jobs.odin` | Map, needs, jobs, build, raid, day clock, save |
| `colony_scene.odin` | Map drawing, need bars, panel, save controls |

## Pressure report

- The world is a 24x16 tile array plus eight colonist values. One fixed step
  allocates nothing and scans a fixed number of colonists.
- On the dev machine, one step took about 0.01 ms in the debug test runner. The
  scene log reported about 0.004 to 0.011 ms in a headless run. The budget is
  2 ms.
- The scene draws 384 tile rectangles, eight colonists, three need bars each, and
  the raider. The HUD lists every colonist.
- The shell owns pause, settings, and save paths. The colony owns no pause code.
- The scene has its own `audio/music/colony.ogg` pastoral loop.

## Wall

None at this size. A larger colony would need a job queue and a spatial index for
job targets. Eight colonists scan a fixed list cheaply.
