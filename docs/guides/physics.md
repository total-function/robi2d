# XPBD physics

The engine runs an Extended Position Based Dynamics (XPBD) solver for soft and
hard bodies. It supports cloth, rope, closed 2D blobs, and rigid circles,
polygons, and chains.

## Units

The solver works in world pixels. The physics demo defines
`PHYSICS_PIXELS_PER_METER = 32` and sets gravity to `9.81 * 32`, about
`313.9 px/s²`.

Compliance is tuned at pixel scale. It is not a physical unit. Keep the particle
spacing and compliance values together when you retune a body.

## Fixed timestep

`Scene.scene_fixed_update` receives a fixed delta time. `Scene_Manager` owns the
clock:

- The default step is `1/60` s.
- A frame may run at most 5 steps.
- Frame time is clamped to 0.25 s.
- Time left after the cap is dropped, so the loop cannot spiral.
- `Engine_State.time.fixed_alpha` holds the leftover fraction for render
  interpolation.
- Edge-triggered input belongs in `scene_update`. Fixed update uses held and
  axis queries.

## Solver

The defaults are 8 substeps and 1 soft iteration per substep. Rigid bodies use
10 position iterations per substep by default. Reset the soft constraint
multiplier each substep. Compliance is applied as `compliance / dt²`.
A delta time that is zero or negative returns without stepping, so a paused
solver cannot divide by zero.

- Distance constraints keep rest lengths.
- Bending uses a distance between opposite vertices.
- Cloth adds structural, shear, and bending constraints.
- Rope adds segment and two-away bending constraints.
- Blobs add radial, boundary, bending, diameter, and triangle-area constraints.

## Bodies

Create bodies from scene init with the scene arena allocator:

```odin
engine.physics_world_init(&solver, allocator)
solver.gravity = {0, 313.9}
cloth := engine.physics_soft_add_cloth(&solver, {-80, -180}, 8, 8, 14, .Pinned)
rope := engine.physics_soft_add_rope(&solver, {-300, -180}, {-300, -20}, 12, .Pinned)
blob := engine.physics_soft_add_blob(&solver, {100, -140}, 26, 12)
```

The world owns the particles. One `Object_Pool` entry should hold one body
handle, not one particle. The Physics demo uses `Physics_Body_Pool` for this.
Read vertices through `physics_soft_vertex_count` and
`physics_soft_particle_position`.

Use `physics_soft_add_point` for a single free particle, such as a projectile.
It takes an inverse mass, a gravity scale, and a contact radius. A low inverse
mass makes a heavy body. A gravity scale of 0 makes a projectile fly straight.
`physics_soft_set_velocity` sets the velocity of every particle in a body.
`physics_soft_set_particle_position` moves one particle and clears its velocity.
It returns false for a pinned particle, so an anchor cannot be dragged by
accident. `physics_soft_translate` moves every particle by the same delta and
clears their velocities. Use it to drag a whole soft body without making it
spin.

Each particle has its own contact radius. Cloth uses a quarter of the grid
spacing, rope uses a quarter of the segment length, blobs use a small 2 px
radius, and point bodies default to 2 px. Edges carry the rest of the contact
surface.

## Shape matching

A body can keep the shape it had when it was built. `physics_soft_set_shape_stiffness`
fits the rigid rotation that best maps the rest offsets onto the current
offsets, then pulls each free particle toward that shape each substep:

```odin
blob := engine.physics_soft_add_blob(&solver, {100, -140}, 26, 12)
engine.physics_soft_set_shape_stiffness(&solver, blob, 0.6)
```

- A stiffness of 0 disables shape matching. 1 is fully stiff, and larger values
  are treated as 1.
- The body center is kept, so the body can still fall, be pushed, and rotate.
- A pinned particle never moves.
- The pass needs no extra constraints. It walks the body once per substep.

Use it for jelly that should not squash, or for a blob that should stay round.
It is the cheapest step toward a hard body: the soft solver and the existing
contacts stay in place.

## Body lifetime

Every body builder returns an `Soft_Body_Handle`. The handle holds a slot index
and a generation. The solver keeps a slot table beside the dense body list, and
the table maps the slot to a body index. A handle stays valid while its body
lives. Pass the handle to `physics_soft_get` and check `found` before you
read the body.

`physics_soft_remove` frees the body's particles, constraints, and edges. The
remaining ranges shift down, and every stored particle, constraint, edge, body,
and slot index is remapped. The other bodies keep their handles and positions.
Removal marks the slot dead and raises its generation, so the old handle fails.
A repeated removal, or an unknown handle, returns false.

Call `physics_soft_remove` between fixed steps. `physics_world_step` sets a
`stepping` guard, and removal asserts that the guard is clear. Never remove a
body from a collision callback or from inside the step.

## Demo controls

The Physics demo has three controls:

- **Left drag**: pull the nearest particle toward the mouse. Blobs are
  translated as a whole body, so the wheel does not spin.
- **Right click or Space**: fire a point body from the cannon.
- **Reset**: rebuild the solver in a dedicated arena.

The cannon keeps 32 bullets. A bullet despawns when
`camera_is_target_visible` reports that it left the camera view. When the pool
is full, the next shot despawns the oldest bullet first, then fires. Despawn
frees the solver body, the object-pool entry, and the bullet slot, so the
particle count stays bounded.

Set `Show solver` to see the particle and constraint view. The default view
draws filled cloth, rope, and blobs.

The cannon is at the left side of the floor. A gray line shows its aim.

## Contacts

Step the world in `scene_fixed_update`:

```odin
engine.physics_world_step(&world, fixed_delta_time)
```

One call runs soft constraints, soft body and terrain contacts, rigid bodies,
and the soft to rigid coupling. The built-in soft contact passes are controlled
by `Physics_World` fields:

- `soft_collide_particles`, `soft_collide_blobs`, and `soft_collide_edges`
  enable the passes. All three default to true.
- `soft_self_collision` includes contacts inside one body. It defaults to false.
- `soft_restitution` and `soft_correction_factor` tune bounce and positional
  softness. `correction_factor` of 0.2 reduces the pop when bodies overlap.
- `soft_max_particle_radius` is the broad-phase radius margin for the particle
  pass.
- `terrain` sets a tile grid and a tile callback for soft particle collision.
  Set `terrain.is_solid` to nil to disable it.
- `soft_rigid_friction` sets the coupling friction.

The particle pass uses each pair's summed particle radii. The radius argument
is the largest particle radius, used only for the broad-phase query. It also
resolves normal velocity.

Blobs use their bounding circle as a broad-phase test. When two circles
overlap, the blobs collide through their ring edges. Blob to cloth or rope
contacts use the circle against the other body's edges. Point bodies such as
bullets collide with the blob circle. Blob particles stay out of the particle
pass.

The edge pass resolves edge-particle contacts through the particle spatial
hash. Blob ring edges are skipped because the blob pass owns them. Edge-edge
pairs skip same-body checks unless `soft_self_collision` is on. Cross-body
edge pairs use body ranges. Self-collision sorts edge AABBs on x and sweeps
the overlapping range.

The terrain pass takes a game callback for solid tiles. It applies friction to
stop sliding and rolling. A radius of 0 uses each particle's own radius.

The particle pass caches the contact normal and last correction for each pair.
A pair keeps its normal while the two particles stay on the same side. The
cache leaves a small slop, turns restitution off at low closing speed, and
reuses half of the last correction. This removes resting jitter.

Contacts with pinned particles push the free particle. Soft body and terrain
contacts run once per fixed step, after the substep loop. Rigid contacts run
inside every substep.

## Debug view

`physics_debug_draw` draws points and constraints. The physics demo toggles it from
its HUD.

## Rigid bodies

`engine/physics_rigid.odin` adds hard bodies to the same XPBD model and the same
`Physics_World`. The step shares the world gravity, substep count, allocator,
and contact list. Use rigid bodies for a chassis, a wheel, a crate, or a plank.

```odin
world: engine.Physics_World
engine.physics_world_init(&world)
world.gravity = {0, 9.81 * 32}

chassis := engine.physics_rigid_add_polygon(
	&world,
	{120, 560},
	[]engine.Vec2{{-32, 8}, {0, -22}, {32, 8}},
	2.2,
	.Dynamic,
	0.4,
)
wheel := engine.physics_rigid_add_circle(
	&world,
	{88, 568},
	16,
	0.45,
	.Dynamic,
	1.0,
)
_ = engine.physics_joint_add_revolute(&world, chassis, wheel, {88, 568})
engine.physics_world_step(&world, 1.0 / 60.0)
```

- Bodies store position, rotation, linear and angular velocity, mass, inertia,
  friction, and restitution.
- Shapes are a circle, a convex polygon, or a static chain. Open chains are
  one-sided terrain. Closed chains are two-sided loops with a closing segment.
  Polygons are limited to `PHYSICS_RIGID_MAX_POLYGON_POINTS` (16).
- Each fixed step runs 8 substeps. Each substep predicts position and rotation,
  rebuilds contacts, solves joints and contacts by position, then recovers
  velocity from the pose change. `Physics_World.rigid_iterations` sets the
  position pass count per substep. The default is 10.
- Contacts push along the predicted anchors. Friction uses anchors captured at
  the start of the substep, so the motion of the substep becomes the tangent
  error. The tangent response is clamped by the normal response.
- Restitution is a velocity pass after the position solve. It only applies
  above a minimum approach speed, so a resting body does not bounce.
- `physics_joint_add_revolute` pins two local anchors together and lets both
  bodies rotate. Jointed pairs do not collide.
- `physics_joint_add_slider` keeps one anchor on a line through the other and
  adds a spring along it. Use it for suspension: the wheel slides on the line,
  spins freely, and the spring stiffness and damping carry the chassis.
  `joint.offset` holds the last travel for display and tests.
- `physics_rigid_apply_impulse`, `physics_rigid_apply_angular_impulse`, and
  `physics_rigid_apply_torque` add forces between steps.
- `physics_world_clear` rebuilds a scene without reallocating the arrays.

The Trials bike is the first user: a triangle chassis, two circle wheels, and
two slider spring joints. Throttle and brake torques drive the rear wheel,
lean applies a chassis torque, and the springs absorb the bumps.

### Sleeping

Rigid bodies and soft bodies both sleep when they are slow enough. A sleeping
body skips gravity, integration, constraints, and contacts. Its velocity is
zero.

**Rigid sleep.** A dynamic body sleeps after `rigid_sleep_time` seconds below
both `rigid_sleep_linear_speed` and `rigid_sleep_angular_speed`.

The solver wakes a rigid body when:

- `physics_rigid_apply_impulse`, `physics_rigid_apply_angular_impulse`, or
  `physics_rigid_apply_torque` touches it;
- a moving awake body contacts it;
- a moving awake joint partner moves;
- a soft particle touches it.

Call `physics_rigid_wake` after you change `position` or `velocity` directly.
Read `Rigid_Body.sleeping` to check the state.

**Soft sleep.** Touching soft bodies form a contact island with one shared
sleep timer. An island sleeps after `soft_sleep_time` seconds when every free
particle in every island member stays below `soft_sleep_speed`.

The solver wakes a soft island when:

- `physics_soft_set_particle_position`, `physics_soft_translate`, or
  `physics_soft_set_velocity` moves it;
- a moving particle or body contacts any member;
- a moving rigid body touches a member through coupling;
- you call `physics_soft_wake` on any member.

Read `Soft_Body.sleeping` to check the state. `Soft_Body.island_root` reports
the last island representative. Set `soft_sleep_enabled` or
`rigid_sleep_enabled` to false to keep those bodies awake.

### Fast bodies

The step raises the substep count when a fast rigid body would move more than
half the smallest shape feature in one substep. A thin wall counts by its
smallest local extent, not its long bounding radius. The count is capped at 64
substeps. This keeps a fast circle from crossing a thin wall inside one step.

When the cap is reached, a fast dynamic body is swept against the other
circles, polygons, and chains. Circles use their radius. Polygons use a swept
SAT against other polygons, so a graze passes and a head-on hit stops. Against
circles and chains, polygons use a conservative bounding circle. Moving targets
use relative motion, and a dynamic hit applies an inelastic impulse to both
bodies. A 60000 px/s circle stops at a thin static wall and at a thin moving
box. A 60000 px/s box also stops at a thin wall.

### Soft and rigid coupling

Coupling runs inside every substep of `physics_world_step`. The particle and a
dynamic body share the position correction and the contact impulse by inverse
mass. A static body leaves the whole correction to the particle. Use it for
cloth on a crate or a soft body on a moving platform.

The pass is sequential inside the step, not one shared contact constraint. A
very heavy body or a stiff cloth may need a smaller step or more substeps.

### Limits

- Up to two contact points per polygon pair with reference face clipping. A
  six-box stack settles with the default substeps and iterations.
- Coupling is a position projection inside the substep, not one shared contact
  constraint. A very heavy body or a stiff cloth may need a smaller step or
  more substeps.
- Soft bodies sleep as contact islands. One moving body keeps the whole island
  awake.
- Self-collision uses a sweep on edge AABBs. A very dense fold still tests many
  candidate pairs.
- Large statics use a sorted sweep. A scene where many huge statics all overlap
  still costs per dynamic body.
- Fast polygons sweep against polygons with SAT. Against circles and chains,
  polygons use a conservative bounding circle. Rotation during the step is
  ignored.
- Open chains are one-sided terrain. Closed chains are two-sided loops. Both
  are static.

## Limits

- Contacts use particle and edge pushout.
- Shape matching keeps the rest shape. It does not add mass, inertia, or hard
  contacts, so a stack of blobs can still deform under load.
- Blob to blob contacts use the ring edges and an inside test. The bounding
  circle only decides whether the pair can touch, so a folded ring can still
  miss a thin overlap.
- Compliance values apply at one particle spacing. Retune them when spacing
  changes.

## Performance

Measured on the development machine with 8 substeps and 10 rigid iterations.
Each world has one static ground and one row of boxes.

| Rigid bodies | Active | Settled |
|---|---|---|
| 20 | 1.6 ms | 0.11 ms |
| 100 | 8.6 ms | 0.62 ms |
| 400 | 20 ms | 2.4 ms |

Dynamic bodies use a spatial hash, so each body only tests nearby candidates.
Small static bodies use a second hash. Large statics sweep against sorted
dynamic boxes. A level with 100 small platforms and 100 dynamic boxes measured
6.7 ms per step before the static hash and 3.4 ms after. A level with 100 large
platforms measured 7.5 ms before the sweep and 3.8 ms after. The settled
column has every body asleep.

Soft bodies also sleep. A pinned cloth with damping 0.995 measured after 600
warmup steps:

| Cloth | Awake | Settled |
|---|---|---|
| 10x10 | 0.65 ms | 0.13 ms |
| 20x20 | 2.7 ms | 0.56 ms |

A compressed 20x20 cloth with self-collision on measured 33.6 ms per step with
the sweep. The previous all-pairs loop measured 110 ms.

The settled gain is larger because a sleeping body also skips the soft contact
passes. The numbers are a rough guide, not a gate.

## Deferred

- **Self-collision** is off by default. The demo has a toggle. Cloth can fold
  through itself, and a squashed blob can self-intersect.
- **Contact manifolds have one point.** The particle cache stores one normal per
  pair. A two-point edge-edge manifold was measured on a resting blob stack: it
  reduced horizontal drift from 0.59 px to 0.43 px but raised vertical jitter
  from 2.1 px to 3.1 px. It was not enabled.
- **2D SAT** is not needed for the current blob edge pass. Add it only if a
  convex stack still shows a gap.
