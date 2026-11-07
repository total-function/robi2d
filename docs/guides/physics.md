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

The defaults are 8 substeps and 1 iteration per substep. Reset the constraint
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
cloth := engine.physics_soft_add_cloth(&solver, {-80, -180}, 8, 8, 14, true)
rope := engine.physics_soft_add_rope(&solver, {-300, -180}, {-300, -20}, 12, true)
blob := engine.physics_soft_add_blob(&solver, {100, -140}, 26, 12)
```

The solver owns the particles. One `Object_Pool` entry should hold one body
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

Step the solver in `scene_fixed_update`:

```odin
engine.physics_world_step(&solver, fixed_delta_time)
engine.physics_collide_particles(&solver, &spatial_hash, 6)
engine.physics_collide_blobs(&solver)
engine.physics_collide_edges(&solver)
engine.physics_collide_tiles(&solver, &world_map, is_solid, 0)
```

- `physics_collide_particles` uses each pair's summed particle radii. The
  radius argument is the largest particle radius, used only for the broad-phase
  query. It also resolves normal velocity. Pass `restitution` to add bounce and
  `correction_factor` to soften positional separation.
- `physics_collide_blobs` uses each blob's bounding circle as a broad-phase
  test. When two circles overlap, the blobs collide through their ring edges:
  a ring particle inside the other ring is pushed out along the nearest edge,
  outside particles use particle-edge contacts, and crossing edges use
  edge-edge contacts. The circle is not a second pushout, so a contact is not
  resolved twice and a squashed blob no longer leaves a circle-shaped gap. Blob
  to cloth or rope contacts use the circle against the other body's edges. Point
  bodies such as bullets collide with the blob circle, so they cannot slip
  between ring particles. Blob particles stay out of the particle pass.
- `physics_collide_edges` resolves particle-edge and edge-edge contacts for
  cloth and rope. Blob ring edges are skipped because `collide_blobs` owns them.
- `physics_collide_tiles` takes a game callback for solid tiles. Pass
  `friction` to stop sliding and rolling. Pass 0 as the radius to use each
  particle's own radius.
- A low `correction_factor` reduces the pop when bodies overlap. The demo uses
  `0.2`.
- The particle pass caches the contact normal and last correction for each pair.
  A pair keeps its normal while the two particles stay on the same side. The
  cache leaves a small slop, turns restitution off at low closing speed, and
  reuses half of the last correction. This removes resting jitter.
- Contacts with pinned particles push the free particle.
- Run particle and body contacts before tile contacts, so a body push cannot
  leave a particle inside a wall.
- Self-collision is off by default. Pass `self_collision = true` to enable it.
- The spatial hash must have room for every particle.

## Debug view

`physics_debug_draw` draws points and constraints. The physics demo toggles it from
its HUD.

## Rigid bodies

`engine/rigid_body.odin` adds hard bodies to the same XPBD model. It keeps its
own body list, but the step has the same shape as the soft solver: predict,
solve position constraints, recover velocity. Use it for a chassis, a wheel, a
crate, or a plank.

```odin
world: engine.Rigid_World
engine.rigid_world_init(&world)
world.gravity = {0, 9.81 * 32}

chassis := engine.rigid_body_add_polygon(
	&world,
	{120, 560},
	[]engine.Vec2{{-32, 8}, {0, -22}, {32, 8}},
	2.2,
	.Dynamic,
	0.4,
)
wheel := engine.rigid_body_add_circle(
	&world,
	{88, 568},
	16,
	0.45,
	.Dynamic,
	1.0,
)
_ = engine.rigid_joint_add_revolute(&world, chassis, wheel, {88, 568})
engine.rigid_world_step(&world, 1.0 / 60.0)
```

- Bodies store position, rotation, linear and angular velocity, mass, inertia,
  friction, and restitution.
- Shapes are a circle, a convex polygon, or a static one-sided chain. Polygons
  are limited to `RIGID_MAX_POLYGON_POINTS` (16).
- Each fixed step runs 8 substeps. Each substep predicts position and rotation,
  rebuilds contacts, solves joints and contacts by position, then recovers
  velocity from the pose change. `Rigid_World.iterations` sets the position
  pass count per substep. The default is 10.
- Contacts push along the predicted anchors. Friction uses anchors captured at
  the start of the substep, so the motion of the substep becomes the tangent
  error. The tangent response is clamped by the normal response.
- Restitution is a velocity pass after the position solve. It only applies
  above a minimum approach speed, so a resting body does not bounce.
- `rigid_joint_add_revolute` pins two local anchors together and lets both
  bodies rotate. Jointed pairs do not collide.
- `rigid_joint_add_slider` keeps one anchor on a line through the other and
  adds a spring along it. Use it for suspension: the wheel slides on the line,
  spins freely, and the spring stiffness and damping carry the chassis.
  `joint.offset` holds the last travel for display and tests.
- `rigid_body_apply_impulse`, `rigid_body_apply_angular_impulse`, and
  `rigid_body_apply_torque` add forces between steps.
- `rigid_world_clear` rebuilds a scene without reallocating the arrays.

The Trials bike is the first user: a triangle chassis, two circle wheels, and
two slider spring joints. Throttle and brake torques drive the rear wheel,
lean applies a chassis torque, and the springs absorb the bumps.

### Soft and rigid coupling

Call `rigid_world_collide_particles` after `physics_world_step`:

```odin
engine.physics_world_step(&solver, fixed_delta_time)
engine.rigid_world_step(&world, fixed_delta_time)
engine.rigid_world_collide_particles(&world, &solver, 0.2)
```

The contact pass is two-way and sequential. The particle and a dynamic body
share the position correction and the contact impulse by inverse mass. A static
body leaves the whole correction to the particle. Use it for cloth on a crate
or a soft body on a moving platform.

### Limits

- Up to two contact points per polygon pair with reference face clipping. A
  six-box stack settles with the default substeps and iterations.
- Coupling is a separate pass, not one shared contact solve. A very heavy body
  or a stiff cloth may need a smaller step or more substeps.
- Brute-force pair checks. A spatial hash can replace them when a scene has
  many bodies.
- No sleeping or continuous collision.
- The chain is one-sided and static. It is for terrain, not for a closed mesh.

## Limits

- Contacts use particle and edge pushout.
- Shape matching keeps the rest shape. It does not add mass, inertia, or hard
  contacts, so a stack of blobs can still deform under load.
- Blob to blob contacts use the ring edges and an inside test. The bounding
  circle only decides whether the pair can touch, so a folded ring can still
  miss a thin overlap.
- Compliance values apply at one particle spacing. Retune them when spacing
  changes.

## Deferred

- **Self-collision** is off by default. The demo has a toggle. Cloth can fold
  through itself, and a squashed blob can self-intersect.
- **Contact manifolds have one point.** The particle cache stores one normal per
  pair. A polygon or multi-point manifold is not implemented.
- **2D SAT** is not needed for the current blob edge pass. Add it only if a
  convex stack still shows a gap.
