# Trials physics

One soft-body blob, three obstacles, a timer, reset, and a finish line. The
slice answers whether the XPBD solver and shape matching are enough for a
Trials-like run.

## Controls

- `A`/`D` or the left/right arrows push the blob.
- `R` resets the blob and the timer.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## Loop

1. The blob starts on flat ground and falls under gravity.
2. Every fixed step adds a horizontal velocity from held input, then runs one
   XPBD step.
3. The blob collides with the solid tile map. Blob edges use the circle
   broad-phase pass; tiles use `xpbd_solver_collide_tiles` with friction.
4. The timer runs until the blob center passes x = 1180.
5. Reset destroys the solver and rebuilds the blob at the spawn point.

## Level

The course is a tile map of 16 px cells, 80x48 tiles. It has:

- flat ground;
- a rising staircase slope;
- a low bump;
- a descending ramp;
- a green finish flag.

## Physics settings

| Setting | Value |
|---|---|
| Blob | 14 particles, 26 px radius |
| Shape matching | 0.9 |
| Gravity | 9.81 * 32 px/s² |
| Fixed step | 1/60 s |
| Substeps | solver default, 8 |
| Tile friction | 0.35 |
| Blob collision | `xpbd_solver_collide_blobs` |

## Files

| File | Role |
|---|---|
| `trials_level.odin` | Tile map, solver, reset, step, contact count |
| `trials_scene.odin` | Input, drawing, camera fit, HUD |

The world has no input or drawing dependency, so the tests run headless.

## Test

`trials_settles_on_slope_without_exploding`:

- teleports the blob onto the slope;
- runs 240 fixed steps;
- checks every particle is finite and bounded;
- checks the center rests above the course;
- checks at least one particle touches a solid tile.

`trials_reset_restores_body_and_timer` moves the blob, runs 30 steps, resets,
and checks the timer is zero and the center is back at spawn.

## Pressure report

| Measure | Result |
|---|---|
| Contact stability | 4 contact points at rest on flat ground |
| Shape error | the blob keeps its 26 px ring under shape matching 0.9 |
| Fixed step cost | 14 particles, no measurable cost, 60 steps per second |
| Camera | zoom fits the 1280x720 level into the window |

## Wall

None. XPBD and shape matching were enough. A rigid bike body would add joints
and a wheel model, which this slice does not need. The tile terrain is a
staircase, not a smooth slope; a mesh collider would be the next step if the
staircase looks too rough.
