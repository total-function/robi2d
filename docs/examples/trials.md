# Trials physics

One bike, a smooth course, a timer, reset, and a finish line. The bike uses the
engine's rigid body layer: a triangle chassis, two circle wheels, and two
revolute joints.

## Controls

- `W`/`Up` accelerates. `S`/`Down` brakes.
- `A`/`Left` leans back, `D`/`Right` leans forward.
- `R` resets the bike and the timer.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## Bike

The bike has three rigid bodies:

| Body | Shape | Mass | Role |
|---|---|---|---|
| Chassis | Triangle polygon | 2.2 | Frame, rider mount |
| Rear wheel | Circle, 16 px | 0.45 | Drive wheel |
| Front wheel | Circle, 16 px | 0.45 | Rolling wheel |

Two revolute joints connect the chassis corners to the wheel centers. The
joints allow the wheels to spin and keep the axles on the frame. The pair does
not collide with itself.

- **Throttle**: torque on the rear wheel. The tire friction turns the torque
  into forward force.
- **Brake**: an opposing torque on both wheels, limited by the brake torque.
- **Lean**: a PD torque on the chassis toward the terrain pitch plus up to
  0.35 rad. The torque is large enough to lift a wheel, so left and right shift
  weight instead of only tilting a drawing.
- **Rider**: a visual attached to the chassis. It leans with the real body.

The tire sprite comes from `assets/examples/trials/atlas.png`. Both tires are
drawn at the wheel body position and rotation, so the spokes turn as the wheels
roll.

## Course

The course is a piecewise-linear chain from x = 0 to x = 1280:

- a long rise and dip;
- a steeper hill;
- a roller before the finish.

The chain is static and one-sided. A wheel can leave the surface but cannot fall
through it.

## Physics module

The bike uses `engine.Rigid_World` from `engine/rigid_body.odin`:

- sequential impulse contacts with friction, restitution, and position bias;
- circle, convex polygon, and static chain shapes;
- revolute joints;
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

## Pressure report

| Measure | Result |
|---|---|
| Bodies | 3 dynamic, 1 static chain |
| Contacts | 2 at rest, one per wheel |
| Fixed step cost | no measurable cost for 3 bodies and 10 iterations |
| Drive test | reaches the finish in about 9.5 s |
| Lean | PD target of plus or minus 0.35 rad, 140k stiffness, 12k damping |
| Course render | one 320-strip fill and one polyline per frame |
| Music | own `trials/music.ogg` loop |

## XPBD or rigid body?

The earlier XPBD version was a single soft ring plus a drawn frame. Shape
matching kept the ring nearly round, but it had no mass, inertia, or joints, so
the frame could not carry the rider or lift a wheel.

The rigid version fixes that. The chassis is a real body, the wheels are jointed
to it, and lean and braking change the contact patch. The cost is a new engine
module and more tuning.

## Wall

The rigid layer is complete for roadmap 9.4. It has two-point polygon contact
manifolds, one-way XPBD cloth on rigid body coupling, and a rigid body toggle
in the physics demo. The bike uses a subset: circles, one convex chassis,
revolute joints, and a static chain.

The remaining limits are a one-way soft coupling, brute-force pair checks, and
no sleeping or continuous collision. The bike does not need them.
