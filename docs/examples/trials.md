# Trials physics

One bike, a smooth course, a timer, reset, and a finish line. The bike uses the
engine's rigid body layer: a triangle chassis, two circle wheels, and two
revolute joints.

## Controls

- `W`/`Up`, gamepad `RT`, D-pad up, or left stick up accelerates.
- `S`/`Down`, gamepad `LT`, D-pad down, or left stick down brakes.
- `A`/`Left`, D-pad left, or left stick left leans back.
- `D`/`Right`, D-pad right, or left stick right leans forward.
- `R` or gamepad `LB` resets the bike and the timer.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

Keyboard, D-pad, trigger, and stick values add together and clamp to -1 to 1.
The scene sets the camera to static mode and fits the course every update.

## Bike

The bike has three rigid bodies:

| Body | Shape | Mass | Role |
|---|---|---|---|
| Chassis | Triangle polygon | 2.2 | Frame, rider mount |
| Rear wheel | Circle, 16 px | 0.45 | Drive wheel |
| Front wheel | Circle, 16 px | 0.45 | Rolling wheel |

Two slider spring joints connect the chassis to the wheel centers. Each joint
keeps its wheel on a line through a chassis mount, allows the wheel to spin,
and adds a spring along the line. The wheel can move 10 to 38 px from the
mount. Rest offsets are 30 px rear and 32 px front, with 80 stiffness and 8
damping. The spring compresses under load and extends over a crest. The pair
does not collide with itself.

The rear mount is at `(-12, -6)` and the front mount at `(14, -14)` in chassis
space. The suspension lines are drawn from the mounts to the wheel centers,
with a spring zigzag on top.

- **Throttle**: torque on the rear wheel. The tire friction turns the torque
  into forward force.
- **Brake**: an opposing torque on both wheels, limited by the brake torque.
- **Lean**: a PD torque on the chassis toward the terrain pitch plus up to
  0.35 rad. The torque is large enough to lift a wheel, so left and right shift
  weight instead of only tilting a drawing.
- **Suspension**: the slider springs absorb bumps. The chassis bobs while the
  wheels follow the ground.
- **Rider**: a visual attached to the chassis. It leans with the real body.

The tire sprite is the `tire` tile in `assets/examples/pack/sprites/atlas.png`. Both
tires are drawn at the wheel body position and rotation, so the spokes turn as
the wheels roll.

## Course

The course is a piecewise-linear chain from x = 0 to x = 1280:

- a long rise and dip;
- a steeper hill;
- a roller before the finish.

The chain is static and one-sided. A wheel can leave the surface but cannot fall
through it.

## Physics module

The bike uses `engine.Physics_World` from `engine/physics_rigid.odin`:

- XPBD position contacts with friction and restitution;
- circle, convex polygon, and static chain shapes;
- revolute joints and slider spring joints;
- mass and inertia per body.

The world has three dynamic bodies and one static chain. Brute-force pair checks
are enough at this size.

## Tests

`trials_bike_settles_on_the_course` runs 180 fixed steps with no input and checks
both wheels rest near the ground, the chassis stays finite, and contacts exist.

`trials_reset_restores_bike_and_timer` runs the bike, resets, and checks the
timer is zero and the chassis is back at spawn.

`trials_bike_drives_over_the_course` holds throttle for up to 60 seconds and
requires the bike to reach the finish. This is the regression test for the
whole course.

`trials_lean_changes_pitch` settles the bike, leans back for one second, and
checks the chassis pitches up. It repeats with lean forward and checks the
opposite sign.

`trials_brake_slows_the_bike` accelerates, brakes for 90 steps, and checks the
forward speed drops.

`trials_suspension_travels` settles the bike, checks the spring is compressed
under the bike, then drives the course and checks the rear travel varies by at
least 0.5 px and stays inside the 10 to 38 px range.

## Pressure report

| Measure | Result |
|---|---|
| Bodies | 3 dynamic, 1 static chain |
| Contacts | 2 at rest, one per wheel |
| Fixed step cost | no measurable cost for 3 bodies and 10 iterations |
| Drive test | reaches the finish in about 9.5 s |
| Lean | PD target of plus or minus 0.35 rad, 140k stiffness, 12k damping |
| Suspension | slider springs, 80 stiffness, 8 damping, 10 to 38 px travel |
| Rest travel | about 27 px rear and 29 px front |
| Course render | one 320-strip fill and one polyline per frame |
| Music | own `audio/music/trials.ogg` loop |

## XPBD or rigid body?

The earlier version was a single soft ring plus a drawn frame. The engine's
particle-only XPBD had no mass, inertia, or joints, so the frame could not carry
the rider or lift a wheel.

The rigid body version fixes that. The chassis is a real body, the wheels are
connected by slider springs, and lean and braking change the contact patch. It
uses the same XPBD idea, with rigid state and position constraints.

## Wall

The rigid layer is complete for roadmap 9.4. It runs on the XPBD position
solver, has two-point polygon contact manifolds, two-way XPBD particle
coupling, and a rigid body toggle in the physics demo. The bike uses a subset:
circles, one convex chassis, slider joints, and a static chain.

The remaining limits are a sequential coupling pass, brute-force pair checks,
and no sleeping or continuous collision. The bike does not need them.
