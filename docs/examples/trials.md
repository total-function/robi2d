# Trials physics

One bike, a smooth course, a timer, reset, and a finish line. The slice answers
whether the XPBD solver and shape matching are enough for a Trials-like run.

## Controls

- `A`/`D` or the left/right arrows throttle the bike.
- `W`/`Up` leans back, `S`/`Down` leans forward.
- `R` resets the bike and the timer.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## Bike

The physics body is the rear tire: a 16-particle XPBD ring with shape matching
at 1.0. The tire sprite comes from `assets/examples/trials/atlas.png`.

The rest of the bike is drawn in code around the physics body:

- a cosmetic front tire that follows the terrain height;
- a frame from the rear axle to the seat, foot peg, handlebar, and front fork;
- a rider with a body, arm, leg, and helmet.

The bike pitch comes from the rear and front tire centers, so it follows the
slope. `W` and `S` add a lean angle around the rear contact. Leaning back lifts
the cosmetic front tire; leaning forward keeps it on the ground. The front tire
is not simulated. That keeps the slice to one soft body while the bike still
reads as a bike.

The lean is visual. It does not move mass, change traction, or lift the rear
wheel, because the physics body is a single circular wheel.

## Course

The course is a piecewise-linear height field from x = 0 to x = 1280:

- a long rise and dip;
- a steeper hill;
- a roller before the finish.

The level has no tile steps. The original tile staircase snagged the tire on
each 90-degree corner. The course is now drawn as a filled height field and a
polyline, and collision uses the same segments.

## Collision

Each fixed step:

1. Add throttle velocity to every wheel particle.
2. Run `xpbd_solver_step`.
3. Resolve each particle against the terrain segments.
4. Clamp each particle to the terrain height.

The height clamp is the important part. A segment pass with a 4 px particle
radius is thin: a fast wheel can pass the line in one step and then fall through.
The clamp keeps every particle at or above the surface, so the tire cannot sink
into a slope. Contact friction slows the tangential velocity so the wheel rolls
instead of sliding.

## Physics settings

| Setting | Value |
|---|---|
| Wheel | 16 particles, 22 px radius, 4 px contact radius |
| Shape matching | 1.0 |
| Gravity | 9.81 * 32 px/s² |
| Fixed step | 1/60 s |
| Substeps | solver default, 8 |
| Terrain | segments plus height clamp |
| Friction | 4 * fixed delta, capped at 0.2 |

## Files

| File | Role |
|---|---|
| `trials_level.odin` | Terrain, solver, reset, step, collision, contact count |
| `trials_scene.odin` | Input, bike drawing, camera fit, HUD, music |

The world has no input or drawing dependency, so the tests run headless.

## Test

`trials_settles_on_slope_without_exploding`:

- teleports the wheel onto the slope;
- runs 240 fixed steps;
- checks every particle is finite and bounded;
- checks the center rests above the course;
- checks at least one particle touches the terrain.

`trials_reset_restores_body_and_timer` moves the wheel, runs 30 steps, resets,
and checks the timer is zero and the center is back at spawn.

`trials_wheel_drives_over_the_hill` starts before the hill and throttles right.
It runs up to 3600 fixed steps and requires the bike to reach the finish. This
is the regression test for the snagging tire.

## XPBD or rigid body?

The wheel body is stiff enough for this slice. A settled wheel keeps its
22 px radius to within about 0.4 px, so shape matching behaves like a rigid ring.
The floating-wheel bug was not a physics problem: the atlas fit draw used the
tile origin as a pivot and shifted every sprite up and left. Drawing the source
rect with a zero origin fixed it.

The frame and lean are example-owned visuals. XPBD has no mass, inertia, or
joints, so it cannot model a real bike:

- no weight transfer between the two wheels;
- no wheelie or stoppie that changes the contact patch and traction;
- no suspension travel or damping;
- no wheel joint or motor torque.

The current slice is an arcade bike. A physically correct Trials bike needs the
separate rigid body layer in roadmap 9.4: a chassis with position, rotation,
mass, and inertia, two wheel circles with joints, and friction at the contacts.
XPBD alone is enough to look right and to keep the course playable, but not to
simulate the bike.

## Pressure report

| Measure | Result |
|---|---|
| Contact stability | 3 contact points at rest on flat ground |
| Shape error | about 0.4 px at shape matching 1.0 |
| Lean | visual, plus or minus 0.42 rad around the rear contact |
| Fixed step cost | 16 particles and 16 terrain segments, no measurable cost |
| Course render | one 320-strip fill and one polyline per frame |
| Drive test | reaches the finish inside the 60 s cap |
| Music | own `trials/music.ogg` loop |

## Wall

The slice works as an arcade bike. Real lean, weight transfer, suspension, and
wheel joints are the wall. They need the rigid body layer in roadmap 9.4, which
is not started. Until then, the lean is visual and the rear wheel carries the
whole simulation.
