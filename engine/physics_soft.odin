package engine

import "core:math"
import "core:sort"

// Positions are in world pixels. Compliance values are tuned at that scale.
// PHYSICS_DEFAULT_COMPLIANCE is the distance constraint compliance. Larger values stretch more.
PHYSICS_DEFAULT_COMPLIANCE :: 0.0001
// PHYSICS_DEFAULT_BENDING_COMPLIANCE is the compliance for bending constraints. Larger values bend more.
PHYSICS_DEFAULT_BENDING_COMPLIANCE :: 0.001
// PHYSICS_DEFAULT_SUBSTEPS is the number of substeps per solver step.
PHYSICS_DEFAULT_SUBSTEPS :: 8
// PHYSICS_DEFAULT_ITERATIONS is the number of constraint passes per substep.
PHYSICS_DEFAULT_ITERATIONS :: 1

// Physics_Particle is one simulated point. Positions and radius are in world pixels.
Physics_Particle :: struct {
	// position is the current position in world pixels.
	position:      Vec2,
	// previous is the position before the last substep.
	previous:      Vec2,
	// step_start is the position at the start of the last solver step. Use it
	// with physics_particle_interpolated_position for smooth drawing.
	step_start:    Vec2,
	// velocity is in pixels per second.
	velocity:      Vec2,
	// inverse_mass is 1/mass. Zero pins the particle.
	inverse_mass:  f32,
	// gravity_scale multiplies the solver gravity for this particle.
	gravity_scale: f32,
	// radius is the collision radius in pixels.
	radius:        f32,
	// rest_position is the position when the body was built. Shape matching
	// pulls the particle back toward this shape.
	rest_position: Vec2,
	// body_index is the owning body, or -1 while unassigned.
	body_index:    int,
}

// physics_particle_interpolated_position returns the draw position between the
// last two fixed steps. `alpha` is engine_state.time.fixed_alpha, clamped to
// [0, 1] so a long frame cannot overshoot.
physics_particle_interpolated_position :: proc(particle: Physics_Particle, alpha: f32) -> Vec2 {
	fraction := clamp(alpha, 0, 1)
	return particle.step_start + (particle.position - particle.step_start) * fraction
}

// Physics_Constraint_Kind selects the constraint equation. Distance keeps two
// particles apart; Area keeps a triangle area.
Physics_Constraint_Kind :: enum {
	Distance,
	Area,
}

// Physics_Constraint is one distance or area constraint between particles.
Physics_Constraint :: struct {
	kind:       Physics_Constraint_Kind,
	// a, b, and c are particle indices. Area uses c; Distance leaves it at 0.
	a:          int,
	b:          int,
	c:          int,
	// rest is the target distance in pixels or the target area in square pixels.
	rest:       f32,
	// compliance controls softness. Larger values stretch or bend more.
	compliance: f32,
	// lambda is the accumulated impulse for the current substep.
	lambda:     f32,
}

// Physics_Edge is a collision segment between two particles.
Physics_Edge :: struct {
	a:      int,
	b:      int,
	// radius is the segment thickness in pixels.
	radius: f32,
}

// Soft_Body is one group of particles and constraints. The ranges index the
// solver arrays and shrink when another body is removed.
Soft_Body :: struct {
	particle_start:   int,
	particle_count:   int,
	constraint_start: int,
	constraint_count: int,
	edge_start:       int,
	edge_count:       int,
	// collision_radius is non-zero when the body also collides as a circle.
	collision_radius: f32,
	// shape_stiffness pulls the particles toward the rest shape each substep.
	// Zero disables shape matching.
	shape_stiffness:  f32,
	// sleeping is true when every particle is slow and the solver skips the
	// body.
	sleeping:         bool,
	// sleep_time is how long the body has been below the sleep speed.
	sleep_time:       f32,
	// island_root is the representative body of the last contact island.
	island_root:      int,
}

// Soft_Body_Handle identifies one body in a solver. The slot index stays
// stable while the body lives. The generation rejects a handle whose slot was
// reused after the body was removed. Copy the value; do not rebuild it.
Soft_Body_Handle :: struct {
	index:      int,
	generation: u32,
}

// SOFT_BODY_HANDLE_NONE is the invalid body handle. It matches no body.
SOFT_BODY_HANDLE_NONE :: Soft_Body_Handle {
	index      = -1,
	generation = 0,
}

// Soft_Body_Slot is one entry in the solver's handle table. One live body owns
// one slot. A removal marks the slot dead and raises its generation.
Soft_Body_Slot :: struct {
	generation: u32,
	body_index: int,
	alive:      bool,
}

// _XPBD_CONTACT_MAX_CACHE clears the contact cache when it grows past this
// size, so a long session cannot grow the map without a bound.
@(private)
_XPBD_CONTACT_MAX_CACHE :: 4096
// _XPBD_CONTACT_SLOP is the overlap left untouched to stop resting jitter.
@(private)
_XPBD_CONTACT_SLOP :: 0.01
// _XPBD_CONTACT_WARM_START scales the last position correction for a pair that
// is still touching.
@(private)
_XPBD_CONTACT_WARM_START :: 0.5
// _XPBD_CONTACT_RESTITUTION_SPEED is the closing speed below which restitution
// is zero, so a resting contact does not bounce.
@(private)
_XPBD_CONTACT_RESTITUTION_SPEED :: 1.0

// _XPBD_Contact caches the stable normal and last correction for one particle
// pair. The key orders the two particle indices, so the normal always points
// from the lower index to the higher one.
@(private)
_XPBD_Contact :: struct {
	normal:     Vec2,
	correction: f32,
}

// _physics_soft_prepare records the draw start position for every particle.
_physics_soft_prepare :: proc(solver: ^Physics_World) {
	for &particle in solver.particles {
		particle.step_start = particle.position
	}
}

// _soft_pair_active decides whether a contact pair should run. It wakes a
// sleeping body only when the other body is moving, so resting neighbors do
// not trade sleep.
@(private)
_soft_pair_active :: proc(world: ^Physics_World, a_index, b_index: int) -> bool {
	if a_index < 0 || b_index < 0 {
		return true
	}
	if a_index == b_index {
		return !world.soft_bodies[a_index].sleeping
	}
	a := &world.soft_bodies[a_index]
	b := &world.soft_bodies[b_index]
	if a.sleeping && b.sleeping {
		return false
	}
	if a.sleeping {
		if _soft_body_is_moving(world, b_index) {
			_soft_body_wake(world, a_index)
			return true
		}
		return false
	}
	if b.sleeping {
		if _soft_body_is_moving(world, a_index) {
			_soft_body_wake(world, b_index)
			return true
		}
		return false
	}
	return true
}

// _soft_particle_sleeping reports that a particle belongs to a sleeping body.
@(private)
_soft_particle_sleeping :: proc(solver: ^Physics_World, particle: Physics_Particle) -> bool {
	if particle.body_index < 0 || particle.body_index >= len(solver.soft_bodies) {
		return false
	}
	return solver.soft_bodies[particle.body_index].sleeping
}

// _soft_body_is_moving reports that a body is awake and above the sleep speed.
@(private)
_soft_body_is_moving :: proc(solver: ^Physics_World, body_index: int) -> bool {
	if body_index < 0 || body_index >= len(solver.soft_bodies) {
		return false
	}
	body := &solver.soft_bodies[body_index]
	if body.sleeping {
		return false
	}
	limit := solver.soft_sleep_speed * solver.soft_sleep_speed
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		if solver.particles[index].inverse_mass <= 0 {
			continue
		}
		if vec_length_squared(solver.particles[index].velocity) > limit {
			return true
		}
	}
	return false
}

// _physics_soft_predict integrates soft particles for one substep.
_physics_soft_predict :: proc(solver: ^Physics_World, substep_time: f32) {
	for &particle in solver.particles {
		if _soft_particle_sleeping(solver, particle) {
			particle.previous = particle.position
			particle.velocity = {}
			continue
		}
		if particle.inverse_mass <= 0 {
			particle.previous = particle.position
			particle.velocity = {}
			continue
		}
		particle.previous = particle.position
		particle.velocity += solver.gravity * (substep_time * particle.gravity_scale)
		particle.position += particle.velocity * substep_time
	}
}

// _physics_soft_solve runs soft constraints and shape matching for one substep.
_physics_soft_solve :: proc(solver: ^Physics_World, substep_time: f32) {
	for &constraint in solver.constraints {
		constraint.lambda = 0
	}
	for _ in 0 ..< solver.soft_iterations {
		for &constraint in solver.constraints {
			if _soft_particle_sleeping(solver, solver.particles[constraint.a]) {
				continue
			}
			switch constraint.kind {
			case .Distance:
				_xpbd_solver_solve_distance(solver, &constraint, substep_time)
			case .Area:
				_xpbd_solver_solve_area(solver, &constraint, substep_time)
			}
		}
	}

	for &body in solver.soft_bodies {
		if body.sleeping {
			continue
		}
		if body.shape_stiffness > 0 {
			_xpbd_solver_solve_shape_matching(solver, &body)
		}
	}
}

// _physics_soft_recover derives soft particle velocity from the pose change.
_physics_soft_recover :: proc(solver: ^Physics_World, substep_time: f32) {
	for &particle in solver.particles {
		if _soft_particle_sleeping(solver, particle) {
			particle.velocity = {}
			continue
		}
		if particle.inverse_mass <= 0 {
			continue
		}
		particle.velocity = (particle.position - particle.previous) / substep_time
		particle.velocity *= solver.damping
	}
}

@(private)
_soft_record_pair :: proc(world: ^Physics_World, a_index, b_index: int) {
	if a_index < 0 || b_index < 0 || a_index == b_index {
		return
	}
	append(&world.soft_island_pairs, [2]int{a_index, b_index})
}

@(private)
_soft_island_find :: proc(parent: []int, index: int) -> int {
	root := index
	for parent[root] != root {
		root = parent[root]
	}
	current := index
	for parent[current] != current {
		next := parent[current]
		parent[current] = root
		current = next
	}
	return root
}

@(private)
_soft_island_union :: proc(parent: []int, a_index, b_index: int) {
	root_a := _soft_island_find(parent, a_index)
	root_b := _soft_island_find(parent, b_index)
	if root_a != root_b {
		parent[root_b] = root_a
	}
}

// _physics_soft_update_sleep groups touching soft bodies into islands and uses
// one sleep timer per island. One moving body keeps its whole island awake.
@(private)
_physics_soft_update_sleep :: proc(solver: ^Physics_World, delta_time: f32) {
	count := len(solver.soft_bodies)
	if count == 0 {
		return
	}
	resize(&solver.soft_island_parent, count)
	resize(&solver.soft_island_timer, count)
	resize(&solver.soft_island_speed, count)
	resize(&solver.soft_island_sleeping, count)
	for index in 0 ..< count {
		solver.soft_island_parent[index] = index
		solver.soft_island_timer[index] = 1e30
		solver.soft_island_speed[index] = 0
		solver.soft_island_sleeping[index] = false
	}
	for pair in solver.soft_island_pairs {
		_soft_island_union(solver.soft_island_parent[:], pair[0], pair[1])
	}

	speed_squared := solver.soft_sleep_speed * solver.soft_sleep_speed
	tolerated_squared := speed_squared * 16
	for &body, index in solver.soft_bodies {
		root := _soft_island_find(solver.soft_island_parent[:], index)
		body.island_root = root
		solver.soft_island_timer[root] = min(solver.soft_island_timer[root], body.sleep_time)
		for particle_index in body.particle_start ..< body.particle_start + body.particle_count {
			particle := solver.particles[particle_index]
			if particle.inverse_mass <= 0 {
				continue
			}
			solver.soft_island_speed[root] = max(
				solver.soft_island_speed[root],
				vec_length_squared(particle.velocity),
			)
		}
	}

	for root in 0 ..< count {
		if solver.soft_island_timer[root] == 1e30 {
			continue
		}
		if !solver.soft_sleep_enabled {
			solver.soft_island_timer[root] = 0
			continue
		}
		if solver.soft_island_speed[root] <= speed_squared {
			solver.soft_island_timer[root] += delta_time
		} else if solver.soft_island_speed[root] > tolerated_squared {
			solver.soft_island_timer[root] = 0
		}
		if solver.soft_island_timer[root] >= solver.soft_sleep_time {
			solver.soft_island_sleeping[root] = true
		}
	}

	for &body, index in solver.soft_bodies {
		root := _soft_island_find(solver.soft_island_parent[:], index)
		body.sleep_time = solver.soft_island_timer[root]
		body.sleeping = solver.soft_island_sleeping[root]
		if body.sleeping {
			for particle_index in body.particle_start ..< body.particle_start + body.particle_count {
				solver.particles[particle_index].velocity = {}
			}
		}
	}
}

// Soft_Pin_Mode selects whether a cloth top row or a rope start particle is
// pinned in place or free to move.
Soft_Pin_Mode :: enum {
	Free,
	Pinned,
}

// physics_soft_add_cloth adds a grid cloth of column_count by row_count
// particles, spaced by spacing pixels. pin_top fixes the top row when set to
// .Pinned. It returns the new body handle.
physics_soft_add_cloth :: proc(
	solver: ^Physics_World,
	origin: Vec2,
	column_count: int,
	row_count: int,
	spacing: f32,
	pin_top: Soft_Pin_Mode,
	compliance: f32 = PHYSICS_DEFAULT_COMPLIANCE,
	bending_compliance: f32 = PHYSICS_DEFAULT_BENDING_COMPLIANCE,
) -> Soft_Body_Handle {
	assert(column_count >= 2, "physics_soft_add_cloth: column_count must be >= 2")
	assert(row_count >= 2, "physics_soft_add_cloth: row_count must be >= 2")
	assert(spacing > 0, "physics_soft_add_cloth: spacing must be > 0")

	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
	edge_start := len(solver.edges)
	particle_radius := spacing / 4
	edge_radius := spacing / 6

	for row in 0 ..< row_count {
		for column in 0 ..< column_count {
			position := origin + Vec2{f32(column) * spacing, f32(row) * spacing}
			inverse_mass: f32 = 1
			if pin_top == .Pinned && row == 0 {
				inverse_mass = 0
			}
			_xpbd_solver_add_particle(solver, position, inverse_mass, radius = particle_radius)
		}
	}

	diagonal_rest := spacing * math.sqrt_f32(2)
	bending_rest := spacing * 2
	for row in 0 ..< row_count {
		for column in 0 ..< column_count {
			index := particle_start + row * column_count + column
			if column + 1 < column_count {
				_xpbd_solver_add_distance_constraint(solver, index, index + 1, spacing, compliance)
			}
			if row + 1 < row_count {
				_xpbd_solver_add_distance_constraint(
					solver,
					index,
					index + column_count,
					spacing,
					compliance,
				)
			}
			if column + 1 < column_count && row + 1 < row_count {
				_xpbd_solver_add_distance_constraint(
					solver,
					index,
					index + column_count + 1,
					diagonal_rest,
					compliance,
				)
				_xpbd_solver_add_distance_constraint(
					solver,
					index + 1,
					index + column_count,
					diagonal_rest,
					compliance,
				)
			}
			if column + 2 < column_count {
				_xpbd_solver_add_distance_constraint(
					solver,
					index,
					index + 2,
					bending_rest,
					bending_compliance,
				)
			}
			if row + 2 < row_count {
				_xpbd_solver_add_distance_constraint(
					solver,
					index,
					index + column_count * 2,
					bending_rest,
					bending_compliance,
				)
			}
		}
	}

	for row in 0 ..< row_count {
		for column in 0 ..< column_count {
			index := particle_start + row * column_count + column
			if column + 1 < column_count {
				_xpbd_solver_add_edge(solver, index, index + 1, edge_radius)
			}
			if row + 1 < row_count {
				_xpbd_solver_add_edge(solver, index, index + column_count, edge_radius)
			}
			if column + 1 < column_count && row + 1 < row_count {
				_xpbd_solver_add_edge(solver, index, index + column_count + 1, edge_radius)
			}
		}
	}

	return _xpbd_solver_add_body(solver, particle_start, constraint_start, edge_start)
}

// physics_soft_add_rope adds a rope body from start to end. The rope has
// segment_count segments, and pin_start fixes the first particle in place when
// set to .Pinned. It returns a handle for physics_soft_get and the other body
// procs.
//
// Example:
//
//	rope := physics_soft_add_rope(&solver, {0, 0}, {0, 30}, 3, .Pinned)
//
// See docs/recipes/physics_body.md for the solver setup.
physics_soft_add_rope :: proc(
	solver: ^Physics_World,
	start: Vec2,
	end: Vec2,
	segment_count: int,
	pin_start: Soft_Pin_Mode,
	compliance: f32 = PHYSICS_DEFAULT_COMPLIANCE,
	bending_compliance: f32 = PHYSICS_DEFAULT_BENDING_COMPLIANCE,
) -> Soft_Body_Handle {
	assert(segment_count >= 1, "physics_soft_add_rope: segment_count must be >= 1")

	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
	edge_start := len(solver.edges)
	direction := end - start
	segment_length := math.sqrt_f32(_collision_distance_squared(direction)) / f32(segment_count)
	particle_radius := segment_length / 4

	for index in 0 ..= segment_count {
		position := start + direction * (f32(index) / f32(segment_count))
		inverse_mass: f32 = 1
		if pin_start == .Pinned && index == 0 {
			inverse_mass = 0
		}
		_xpbd_solver_add_particle(solver, position, inverse_mass, radius = particle_radius)
	}

	for index in 0 ..< segment_count {
		_xpbd_solver_add_distance_constraint(
			solver,
			particle_start + index,
			particle_start + index + 1,
			segment_length,
			compliance,
		)
		_xpbd_solver_add_edge(
			solver,
			particle_start + index,
			particle_start + index + 1,
			particle_radius,
		)
	}
	for index in 0 ..< segment_count - 1 {
		_xpbd_solver_add_distance_constraint(
			solver,
			particle_start + index,
			particle_start + index + 2,
			segment_length * 2,
			bending_compliance,
		)
	}

	return _xpbd_solver_add_body(solver, particle_start, constraint_start, edge_start)
}

// physics_soft_add_blob adds a closed ring of segment_count particles around
// center with the given radius in pixels. The body also collides as a circle.
// It returns the new body handle.
physics_soft_add_blob :: proc(
	solver: ^Physics_World,
	center: Vec2,
	radius: f32,
	segment_count: int,
	compliance: f32 = PHYSICS_DEFAULT_COMPLIANCE,
	bending_compliance: f32 = PHYSICS_DEFAULT_BENDING_COMPLIANCE,
	area_compliance: f32 = 0.00001,
	particle_radius: f32 = 2,
) -> Soft_Body_Handle {
	assert(segment_count >= 3, "physics_soft_add_blob: segment_count must be >= 3")
	assert(radius > 0, "physics_soft_add_blob: radius must be > 0")
	assert(particle_radius > 0, "physics_soft_add_blob: particle_radius must be > 0")

	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
	edge_start := len(solver.edges)
	center_index := _xpbd_solver_add_particle(solver, center, 1, radius = 1)

	for index in 0 ..< segment_count {
		angle := 2 * math.PI * f32(index) / f32(segment_count)
		position := center + Vec2{math.cos_f32(angle) * radius, math.sin_f32(angle) * radius}
		_xpbd_solver_add_particle(solver, position, 1, radius = particle_radius)
	}

	chord := 2 * radius * math.sin_f32(math.PI / f32(segment_count))
	for index in 0 ..< segment_count {
		ring_index := particle_start + 1 + index
		next_index := particle_start + 1 + (index + 1) % segment_count
		_xpbd_solver_add_distance_constraint(solver, ring_index, next_index, chord, compliance)
		_xpbd_solver_add_edge(solver, ring_index, next_index, particle_radius)
		_xpbd_solver_add_distance_constraint(solver, center_index, ring_index, radius, compliance)
		area := _xpbd_triangle_area(
			solver.particles[center_index].position,
			solver.particles[ring_index].position,
			solver.particles[next_index].position,
		)
		_xpbd_solver_add_area_constraint(
			solver,
			center_index,
			ring_index,
			next_index,
			area,
			area_compliance,
		)
	}

	for index in 0 ..< segment_count {
		ring_index := particle_start + 1 + index
		next_index := particle_start + 1 + (index + 2) % segment_count
		delta := solver.particles[next_index].position - solver.particles[ring_index].position
		bending_rest := math.sqrt_f32(_collision_distance_squared(delta))
		_xpbd_solver_add_distance_constraint(
			solver,
			ring_index,
			next_index,
			bending_rest,
			bending_compliance,
		)
	}
	for index in 0 ..< segment_count / 2 {
		ring_index := particle_start + 1 + index
		opposite_index := particle_start + 1 + (index + segment_count / 2) % segment_count
		_xpbd_solver_add_distance_constraint(
			solver,
			ring_index,
			opposite_index,
			radius * 2,
			bending_compliance,
		)
	}

	return _xpbd_solver_add_body(solver, particle_start, constraint_start, edge_start, radius)
}

// physics_soft_add_point adds a single particle. An inverse_mass of 0 pins it in
// place. It returns the new body handle.
physics_soft_add_point :: proc(
	solver: ^Physics_World,
	position: Vec2,
	inverse_mass: f32 = 1,
	gravity_scale: f32 = 1,
	particle_radius: f32 = 2,
) -> Soft_Body_Handle {
	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
	_xpbd_solver_add_particle(solver, position, inverse_mass, gravity_scale, particle_radius)
	return _xpbd_solver_add_body(solver, particle_start, constraint_start)
}

@(private)
_soft_body_wake :: proc(world: ^Physics_World, body_index: int) {
	if body_index < 0 || body_index >= len(world.soft_bodies) {
		return
	}
	body := &world.soft_bodies[body_index]
	root := body.island_root
	body.sleeping = false
	body.sleep_time = 0
	if root >= 0 {
		for &other in world.soft_bodies {
			if other.island_root == root {
				other.sleeping = false
				other.sleep_time = 0
			}
		}
	}
}

// physics_soft_wake wakes a sleeping soft body. Call it after you change a
// particle directly.
physics_soft_wake :: proc(world: ^Physics_World, handle: Soft_Body_Handle) -> bool {
	body, found := physics_soft_get(world, handle)
	if !found {
		return false
	}
	_soft_body_wake(world, world.particles[body.particle_start].body_index)
	return true
}

// physics_soft_set_velocity sets every particle velocity in the body to velocity
// in pixels per second. It wakes the body.
physics_soft_set_velocity :: proc(
	solver: ^Physics_World,
	handle: Soft_Body_Handle,
	velocity: Vec2,
) {
	body, found := physics_soft_get(solver, handle)
	if !found {
		return
	}
	_soft_body_wake(solver, solver.particles[body.particle_start].body_index)
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		solver.particles[index].velocity = velocity
	}
}

// physics_soft_set_shape_stiffness sets how strongly shape matching pulls a body
// toward the shape it had when it was built. 0 disables it, 1 sets the free
// particles to the fitted shape each substep, and larger values are treated as
// 1. Pinned particles never move. It returns false for a stale handle.
physics_soft_set_shape_stiffness :: proc(
	solver: ^Physics_World,
	handle: Soft_Body_Handle,
	stiffness: f32,
) -> bool {
	body, found := physics_soft_get(solver, handle)
	if !found {
		return false
	}
	body.shape_stiffness = max(stiffness, 0)
	_soft_body_wake(solver, solver.particles[body.particle_start].body_index)
	return true
}

// physics_soft_set_particle_position moves one particle and clears its velocity.
// It returns false for an unknown handle, a bad index, or a pinned particle.
physics_soft_set_particle_position :: proc(
	solver: ^Physics_World,
	handle: Soft_Body_Handle,
	index: int,
	position: Vec2,
) -> bool {
	body, found := physics_soft_get(solver, handle)
	if !found || index < 0 || index >= body.particle_count {
		return false
	}
	particle := &solver.particles[body.particle_start + index]
	// A pinned particle must stay where the body builder put it.
	if particle.inverse_mass <= 0 {
		return false
	}
	_soft_body_wake(solver, particle.body_index)
	particle.position = position
	particle.previous = position
	particle.step_start = position
	particle.velocity = {}
	return true
}

// physics_soft_translate moves every particle by delta pixels and clears the
// velocity. It returns false for an unknown handle.
physics_soft_translate :: proc(
	solver: ^Physics_World,
	handle: Soft_Body_Handle,
	delta: Vec2,
) -> bool {
	body, found := physics_soft_get(solver, handle)
	if !found {
		return false
	}
	_soft_body_wake(solver, solver.particles[body.particle_start].body_index)
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := &solver.particles[index]
		particle.position += delta
		particle.previous = particle.position
		particle.step_start = particle.position
		particle.velocity = {}
	}
	return true
}

@(private)
_physics_resolve_tile_contact :: proc(
	particle: ^Physics_Particle,
	rect: Rect,
	radius: f32,
	friction: f32,
) {
	contact, hit := collision_circle_rect(
		Circle{center = particle.position, radius = radius},
		rect,
	)
	if !hit {
		return
	}
	particle.position += contact.normal * contact.depth
	normal_velocity := _collision_dot(particle.velocity, contact.normal)
	if normal_velocity < 0 {
		particle.velocity -= contact.normal * normal_velocity
	}
	if friction > 0 {
		tangential_velocity :=
			particle.velocity - contact.normal * _collision_dot(particle.velocity, contact.normal)
		particle.velocity -= tangential_velocity * clamp(friction, 0, 1)
	}
}

// _soft_any_body_awake reports that a soft body or an unowned particle can
// still move.
@(private)
_soft_any_body_awake :: proc(world: ^Physics_World) -> bool {
	for &body in world.soft_bodies {
		if !body.sleeping {
			return true
		}
	}
	for particle in world.particles {
		if particle.body_index < 0 && particle.inverse_mass > 0 {
			return true
		}
	}
	return false
}

// _physics_soft_contacts runs the enabled soft contact passes once per fixed
// step. These are body and terrain contacts, not the per-substep soft to rigid
// coupling.
@(private)
_physics_soft_contacts :: proc(world: ^Physics_World) {
	if !_soft_any_body_awake(world) {
		return
	}
	clear(&world.soft_island_pairs)
	if world.soft_collide_particles {
		_physics_ensure_soft_hash(world)
		if world.soft_hash_capacity > 0 {
			physics_collide_particles(
				world,
				&world.soft_spatial_hash,
				world.soft_max_particle_radius,
				world.soft_self_collision,
				world.soft_restitution,
				world.soft_correction_factor,
			)
		}
	}
	if world.soft_collide_blobs {
		physics_collide_blobs(world, world.soft_restitution, world.soft_correction_factor)
	}
	if world.soft_collide_edges {
		physics_collide_edges(
			world,
			world.soft_restitution,
			world.soft_correction_factor,
			world.soft_self_collision,
		)
	}
	if world.terrain.is_solid != nil {
		_physics_collide_terrain(world)
	}
}

@(private)
_physics_ensure_soft_hash :: proc(world: ^Physics_World) {
	if len(world.particles) <= world.soft_hash_capacity {
		return
	}
	if world.soft_hash_capacity > 0 {
		spatial_hash_destroy(&world.soft_spatial_hash)
	}
	capacity := max(len(world.particles), 32)
	spatial_hash_init(
		&world.soft_spatial_hash,
		world.soft_hash_cell_size,
		capacity,
		world.allocator,
	)
	world.soft_hash_capacity = capacity
}

@(private)
_physics_collide_terrain :: proc(world: ^Physics_World) {
	terrain := world.terrain
	if terrain.is_solid == nil || terrain.tile_size <= 0 {
		return
	}
	tile_size := terrain.tile_size
	for &particle in world.particles {
		if particle.inverse_mass <= 0 {
			continue
		}
		if _soft_particle_sleeping(world, particle) {
			continue
		}
		radius := terrain.particle_radius
		if radius <= 0 {
			radius = particle.radius
		}
		tile_x := int(math.floor(particle.position.x / tile_size))
		tile_y := int(math.floor(particle.position.y / tile_size))
		for offset_y in -1 ..= 1 {
			for offset_x in -1 ..= 1 {
				world_x := tile_x + offset_x
				world_y := tile_y + offset_y
				if !terrain.is_solid(terrain.user_data, world_x, world_y) {
					continue
				}
				rect := Rect {
					f32(world_x) * tile_size,
					f32(world_y) * tile_size,
					tile_size,
					tile_size,
				}
				_physics_resolve_tile_contact(&particle, rect, radius, terrain.friction)
			}
		}
	}
}

// `is_solid` decides which tiles block particles. The callback keeps the
// engine free of game tile names.
@(private)
physics_collide_tiles :: proc(
	solver: ^Physics_World,
	world_map: ^World_Map($Tile),
	is_solid: proc(tile: Tile) -> bool,
	particle_radius: f32 = 0,
	friction: f32 = 0,
) {
	tile_size := f32(world_map.tile_size)
	for &particle in solver.particles {
		if particle.inverse_mass <= 0 {
			continue
		}

		tile_x := int(math.floor(particle.position.x / tile_size))
		tile_y := int(math.floor(particle.position.y / tile_size))
		for offset_y in -1 ..= 1 {
			for offset_x in -1 ..= 1 {
				tile_position := Tile_Position{tile_x + offset_x, tile_y + offset_y}
				tile, found := world_map_get(world_map, tile_position)
				if !found || !is_solid(tile) {
					continue
				}
				rect := Rect {
					f32(tile_position.x) * tile_size,
					f32(tile_position.y) * tile_size,
					tile_size,
					tile_size,
				}
				radius := particle_radius
				if radius <= 0 {
					radius = particle.radius
				}
				_physics_resolve_tile_contact(&particle, rect, radius, friction)
			}
		}
	}
}

// Fills the hash with the bodies that use particle contacts. Blob bodies
// collide as circles in `physics_collide_blobs`, so their particles stay
// out of this pass.
@(private)
_xpbd_solver_fill_particle_hash :: proc(solver: ^Physics_World, spatial_hash: ^Spatial_Hash(int)) {
	spatial_hash_clear(spatial_hash)
	for particle, index in solver.particles {
		if particle.body_index >= 0 && particle.body_index < len(solver.soft_bodies) {
			if solver.soft_bodies[particle.body_index].collision_radius > 0 {
				continue
			}
		}
		if !spatial_hash_insert(spatial_hash, particle.position, index) {
			break
		}
	}
}

// Pushes particles from different bodies apart. The caller sizes the spatial
// hash for the particle count. Self-collision is off by default.
@(private)
physics_collide_particles :: proc(
	solver: ^Physics_World,
	spatial_hash: ^Spatial_Hash(int),
	max_particle_radius: f32 = 1,
	self_collision := false,
	restitution: f32 = 0,
	correction_factor: f32 = 1,
) {
	_xpbd_solver_fill_particle_hash(solver, spatial_hash)
	if len(solver.soft_contact_cache) > _XPBD_CONTACT_MAX_CACHE {
		clear(&solver.soft_contact_cache)
	}

	correction := clamp(correction_factor, 0, 1)
	for &particle_a, index_a in solver.particles {
		if particle_a.inverse_mass <= 0 {
			continue
		}
		query_radius := particle_a.radius + max_particle_radius
		clear(&solver.soft_contact_scratch)
		query_rect := Rect {
			particle_a.position.x - query_radius,
			particle_a.position.y - query_radius,
			query_radius * 2,
			query_radius * 2,
		}
		spatial_hash_query(spatial_hash, query_rect, &solver.soft_contact_scratch)
		for index_b in solver.soft_contact_scratch {
			if index_b <= index_a {
				continue
			}
			particle_b := &solver.particles[index_b]
			if particle_b.inverse_mass <= 0 {
				continue
			}
			if !self_collision && particle_a.body_index == particle_b.body_index {
				continue
			}
			if !_soft_pair_active(solver, particle_a.body_index, particle_b.body_index) {
				continue
			}
			_soft_record_pair(solver, particle_a.body_index, particle_b.body_index)
			_xpbd_solver_resolve_particle_contact(
				solver,
				index_a,
				index_b,
				restitution,
				correction,
			)
		}
	}

	// The free particles moved in the first pass. Rebuild the hash so the
	// pinned pass sees their current positions.
	_xpbd_solver_fill_particle_hash(solver, spatial_hash)

	for &pinned, pinned_index in solver.particles {
		if pinned.inverse_mass > 0 {
			continue
		}
		query_radius := pinned.radius + max_particle_radius
		clear(&solver.soft_contact_scratch)
		query_rect := Rect {
			pinned.position.x - query_radius,
			pinned.position.y - query_radius,
			query_radius * 2,
			query_radius * 2,
		}
		spatial_hash_query(spatial_hash, query_rect, &solver.soft_contact_scratch)
		for index_b in solver.soft_contact_scratch {
			particle_b := &solver.particles[index_b]
			if particle_b.inverse_mass <= 0 {
				continue
			}
			if !self_collision && pinned.body_index == particle_b.body_index {
				continue
			}
			if !_soft_pair_active(solver, pinned.body_index, particle_b.body_index) {
				continue
			}
			_soft_record_pair(solver, pinned.body_index, particle_b.body_index)
			_xpbd_solver_resolve_particle_contact(
				solver,
				pinned_index,
				index_b,
				restitution,
				correction,
			)
		}
	}
}

@(private)
_xpbd_contact_key :: proc(index_a, index_b: int) -> u64 {
	low := index_a
	high := index_b
	if low > high {
		low = index_b
		high = index_a
	}
	return (u64(low) << 32) | u64(high)
}

@(private)
_xpbd_solver_resolve_particle_contact :: proc(
	solver: ^Physics_World,
	index_a: int,
	index_b: int,
	restitution: f32,
	correction: f32,
) {
	particle_a := &solver.particles[index_a]
	particle_b := &solver.particles[index_b]
	weight_sum := particle_a.inverse_mass + particle_b.inverse_mass
	if weight_sum <= 0 {
		return
	}
	contact_distance := particle_a.radius + particle_b.radius

	delta := particle_b.position - particle_a.position
	distance_squared := _collision_distance_squared(delta)
	if distance_squared >= contact_distance * contact_distance {
		return
	}

	key := _xpbd_contact_key(index_a, index_b)
	cached, cached_found := solver.soft_contact_cache[key]
	cached_normal: Vec2
	if cached_found {
		cached_normal = index_a < index_b ? cached.normal : -cached.normal
	}

	normal: Vec2
	distance: f32
	if distance_squared <= 1e-12 {
		normal = cached_found ? cached_normal : Vec2{1, 0}
		distance = 0
	} else {
		distance = math.sqrt_f32(distance_squared)
		normal = delta / distance
		// Keep the previous normal while the pair stays on the same side. A
		// flipping normal is the main source of resting contact jitter.
		if cached_found && _collision_dot(normal, cached_normal) > 0.5 {
			normal = cached_normal
		}
	}

	applied: f32
	depth := contact_distance - distance
	if depth > _XPBD_CONTACT_SLOP {
		base := (depth - _XPBD_CONTACT_SLOP) * correction
		warm: f32
		if cached_found {
			warm = min(cached.correction * _XPBD_CONTACT_WARM_START, depth - _XPBD_CONTACT_SLOP)
		}
		applied = min(base + warm, depth)
		particle_a.position -= normal * (applied * particle_a.inverse_mass / weight_sum)
		particle_b.position += normal * (applied * particle_b.inverse_mass / weight_sum)
	}

	relative_velocity := particle_b.velocity - particle_a.velocity
	normal_velocity := _collision_dot(relative_velocity, normal)
	// A slow closing speed is a resting contact, so restitution stays off.
	active_restitution := restitution
	if normal_velocity > -_XPBD_CONTACT_RESTITUTION_SPEED {
		active_restitution = 0
	}
	if normal_velocity < 0 {
		impulse := -(1 + active_restitution) * normal_velocity / weight_sum
		particle_a.velocity -= normal * (impulse * particle_a.inverse_mass)
		particle_b.velocity += normal * (impulse * particle_b.inverse_mass)
	}

	solver.soft_contact_cache[key] = _XPBD_Contact {
		normal     = index_a < index_b ? normal : -normal,
		correction = applied,
	}
}

// physics_soft_get returns the body for a handle. It returns nil and false
// for a stale or dead handle. The pointer is valid until the next body add or
// remove.
physics_soft_get :: proc(
	solver: ^Physics_World,
	handle: Soft_Body_Handle,
) -> (
	body: ^Soft_Body,
	found: bool,
) {
	if handle.index < 0 || handle.index >= len(solver.soft_body_slots) {
		return nil, false
	}
	slot := solver.soft_body_slots[handle.index]
	if !slot.alive || slot.generation != handle.generation {
		return nil, false
	}
	if slot.body_index < 0 || slot.body_index >= len(solver.soft_bodies) {
		return nil, false
	}
	return &solver.soft_bodies[slot.body_index], true
}

// physics_soft_handle returns the stable handle for a dense body index.
// It returns SOFT_BODY_HANDLE_NONE when the index is out of range. Keep the
// handle from body creation when one is available.
physics_soft_handle :: proc(solver: ^Physics_World, body_index: int) -> Soft_Body_Handle {
	if body_index < 0 || body_index >= len(solver.soft_bodies) {
		return SOFT_BODY_HANDLE_NONE
	}
	for slot, index in solver.soft_body_slots {
		if slot.alive && slot.body_index == body_index {
			return Soft_Body_Handle{index = index, generation = slot.generation}
		}
	}
	return SOFT_BODY_HANDLE_NONE
}

// physics_soft_remove frees a body's particles, constraints, and edges, then
// compacts the remaining ranges. It returns false for a stale, dead, or unknown
// handle, so a second removal is safe. Call it between steps, never inside
// physics_world_step. Remaining bodies keep their handles and positions.
physics_soft_remove :: proc(solver: ^Physics_World, handle: Soft_Body_Handle) -> bool {
	assert(
		!solver.stepping,
		"physics_soft_remove: remove a body between steps, not inside physics_world_step",
	)
	body, found := physics_soft_get(solver, handle)
	if !found {
		return false
	}

	// Particle indices shift below, so every cached pair is invalid.
	clear(&solver.soft_contact_cache)

	// Read the ranges before any array changes invalidates the body pointer.
	body_index := solver.soft_body_slots[handle.index].body_index
	particle_start := body.particle_start
	particle_count := body.particle_count
	particle_end := particle_start + particle_count
	constraint_start := body.constraint_start
	constraint_count := body.constraint_count
	constraint_end := constraint_start + constraint_count
	edge_start := body.edge_start
	edge_count := body.edge_count
	edge_end := edge_start + edge_count

	_xpbd_solver_remove_range(&solver.particles, particle_start, particle_count)
	_xpbd_solver_remove_range(&solver.constraints, constraint_start, constraint_count)
	_xpbd_solver_remove_range(&solver.edges, edge_start, edge_count)
	_xpbd_solver_remove_range(&solver.soft_bodies, body_index, 1)

	for &particle in solver.particles {
		if particle.body_index > body_index {
			particle.body_index -= 1
		}
	}
	for &constraint in solver.constraints {
		if constraint.a >= particle_end {
			constraint.a -= particle_count
		}
		if constraint.b >= particle_end {
			constraint.b -= particle_count
		}
		// A distance constraint leaves `c` unused, so only an area constraint
		// gets remapped here.
		if constraint.kind == .Area && constraint.c >= particle_end {
			constraint.c -= particle_count
		}
	}
	for &edge in solver.edges {
		if edge.a >= particle_end {
			edge.a -= particle_count
		}
		if edge.b >= particle_end {
			edge.b -= particle_count
		}
	}
	for &remaining_body in solver.soft_bodies {
		if remaining_body.particle_start >= particle_end {
			remaining_body.particle_start -= particle_count
		}
		if remaining_body.constraint_start >= constraint_end {
			remaining_body.constraint_start -= constraint_count
		}
		if remaining_body.edge_start >= edge_end {
			remaining_body.edge_start -= edge_count
		}
	}
	for &slot in solver.soft_body_slots {
		if slot.alive && slot.body_index > body_index {
			slot.body_index -= 1
		}
	}

	slot := &solver.soft_body_slots[handle.index]
	slot.alive = false
	slot.generation += 1
	slot.body_index = -1
	append(&solver.soft_free_slots, handle.index)
	return true
}

// physics_soft_vertex_count returns the particle count, or 0 for an unknown
// handle.
physics_soft_vertex_count :: proc(solver: ^Physics_World, handle: Soft_Body_Handle) -> int {
	body, found := physics_soft_get(solver, handle)
	if !found {
		return 0
	}
	return body.particle_count
}

// physics_soft_particle_position returns one particle position in world pixels.
// It returns false for an unknown handle or a bad index.
physics_soft_particle_position :: proc(
	solver: ^Physics_World,
	handle: Soft_Body_Handle,
	index: int,
) -> (
	position: Vec2,
	found: bool,
) {
	body, body_found := physics_soft_get(solver, handle)
	if !body_found || index < 0 || index >= body.particle_count {
		return {}, false
	}
	return solver.particles[body.particle_start + index].position, true
}

// physics_debug_draw draws every constraint as a line and every particle as a
// circle. It draws in world space.
physics_debug_draw :: proc(
	solver: ^Physics_World,
	point_radius: f32 = 2,
	point_color: Color = COLOR_RED,
	line_color: Color = COLOR_WHITE,
) {
	for constraint in solver.constraints {
		switch constraint.kind {
		case .Distance:
			shapes_draw_line(
				solver.particles[constraint.a].position,
				solver.particles[constraint.b].position,
				1,
				line_color,
			)
		case .Area:
			shapes_draw_line(
				solver.particles[constraint.a].position,
				solver.particles[constraint.b].position,
				1,
				line_color,
			)
			shapes_draw_line(
				solver.particles[constraint.b].position,
				solver.particles[constraint.c].position,
				1,
				line_color,
			)
			shapes_draw_line(
				solver.particles[constraint.c].position,
				solver.particles[constraint.a].position,
				1,
				line_color,
			)
		}
	}
	for particle in solver.particles {
		shapes_draw_circle(particle.position, point_radius, point_color)
	}
}

// _xpbd_solver_remove_range removes count entries at start and shifts the tail
// down. It keeps the array order, so callers remap indices with one delta.
@(private)
_xpbd_solver_remove_range :: proc(items: ^[dynamic]$T, start: int, count: int) {
	if count <= 0 || start < 0 || start + count > len(items^) {
		return
	}
	if start + count < len(items^) {
		copy(items[start:], items[start + count:])
	}
	resize(items, len(items^) - count)
}

@(private)
_xpbd_solver_add_particle :: proc(
	solver: ^Physics_World,
	position: Vec2,
	inverse_mass: f32,
	gravity_scale: f32 = 1,
	radius: f32 = 1,
) -> int {
	append(
		&solver.particles,
		Physics_Particle {
			position = position,
			previous = position,
			step_start = position,
			inverse_mass = inverse_mass,
			gravity_scale = gravity_scale,
			radius = radius,
			rest_position = position,
			body_index = -1,
		},
	)
	return len(solver.particles) - 1
}

@(private)
_xpbd_solver_add_distance_constraint :: proc(
	solver: ^Physics_World,
	a: int,
	b: int,
	rest: f32,
	compliance: f32,
) {
	append(
		&solver.constraints,
		Physics_Constraint{kind = .Distance, a = a, b = b, rest = rest, compliance = compliance},
	)
}

@(private)
_xpbd_solver_add_edge :: proc(solver: ^Physics_World, a: int, b: int, radius: f32) {
	append(&solver.edges, Physics_Edge{a = a, b = b, radius = radius})
}

@(private)
_xpbd_solver_add_area_constraint :: proc(
	solver: ^Physics_World,
	a: int,
	b: int,
	c: int,
	rest: f32,
	compliance: f32,
) {
	append(
		&solver.constraints,
		Physics_Constraint {
			kind = .Area,
			a = a,
			b = b,
			c = c,
			rest = rest,
			compliance = compliance,
		},
	)
}

@(private)
_xpbd_solver_add_body :: proc(
	solver: ^Physics_World,
	particle_start: int,
	constraint_start: int,
	edge_start: int = -1,
	collision_radius: f32 = 0,
) -> Soft_Body_Handle {
	body_index := len(solver.soft_bodies)
	edge_begin := edge_start
	if edge_begin < 0 {
		edge_begin = len(solver.edges)
	}
	for index in particle_start ..< len(solver.particles) {
		solver.particles[index].body_index = body_index
	}
	append(
		&solver.soft_bodies,
		Soft_Body {
			particle_start = particle_start,
			particle_count = len(solver.particles) - particle_start,
			constraint_start = constraint_start,
			constraint_count = len(solver.constraints) - constraint_start,
			edge_start = edge_begin,
			edge_count = len(solver.edges) - edge_begin,
			collision_radius = collision_radius,
			island_root = -1,
		},
	)

	slot_index: int
	if len(solver.soft_free_slots) > 0 {
		slot_index = pop(&solver.soft_free_slots)
	} else {
		slot_index = len(solver.soft_body_slots)
		append(&solver.soft_body_slots, Soft_Body_Slot{})
	}
	slot := &solver.soft_body_slots[slot_index]
	slot.generation += 1
	slot.body_index = body_index
	slot.alive = true
	return Soft_Body_Handle{index = slot_index, generation = slot.generation}
}

@(private)
_xpbd_solver_solve_distance :: proc(
	solver: ^Physics_World,
	constraint: ^Physics_Constraint,
	delta_time: f32,
) {
	particle_a := &solver.particles[constraint.a]
	particle_b := &solver.particles[constraint.b]
	weight_sum := particle_a.inverse_mass + particle_b.inverse_mass
	if weight_sum <= 0 {
		return
	}

	delta := particle_b.position - particle_a.position
	length := math.sqrt_f32(_collision_distance_squared(delta))
	if length <= 1e-6 {
		return
	}

	normal := delta / length
	alpha_tilde := constraint.compliance / (delta_time * delta_time)
	delta_lambda :=
		(-(length - constraint.rest) - alpha_tilde * constraint.lambda) /
		(weight_sum + alpha_tilde)
	constraint.lambda += delta_lambda
	particle_a.position -= normal * (particle_a.inverse_mass * delta_lambda)
	particle_b.position += normal * (particle_b.inverse_mass * delta_lambda)
}

@(private)
_xpbd_solver_solve_area :: proc(
	solver: ^Physics_World,
	constraint: ^Physics_Constraint,
	delta_time: f32,
) {
	particle_a := &solver.particles[constraint.a]
	particle_b := &solver.particles[constraint.b]
	particle_c := &solver.particles[constraint.c]
	area := _xpbd_triangle_area(particle_a.position, particle_b.position, particle_c.position)
	gradient_a := Vec2 {
		0.5 * (particle_b.position.y - particle_c.position.y),
		0.5 * (particle_c.position.x - particle_b.position.x),
	}
	gradient_b := Vec2 {
		0.5 * (particle_c.position.y - particle_a.position.y),
		0.5 * (particle_a.position.x - particle_c.position.x),
	}
	gradient_c := Vec2 {
		0.5 * (particle_a.position.y - particle_b.position.y),
		0.5 * (particle_b.position.x - particle_a.position.x),
	}

	weighted_gradients :=
		particle_a.inverse_mass * _collision_distance_squared(gradient_a) +
		particle_b.inverse_mass * _collision_distance_squared(gradient_b) +
		particle_c.inverse_mass * _collision_distance_squared(gradient_c)
	if weighted_gradients <= 0 {
		return
	}

	alpha_tilde := constraint.compliance / (delta_time * delta_time)
	delta_lambda :=
		(-(area - constraint.rest) - alpha_tilde * constraint.lambda) /
		(weighted_gradients + alpha_tilde)
	constraint.lambda += delta_lambda
	particle_a.position += gradient_a * (particle_a.inverse_mass * delta_lambda)
	particle_b.position += gradient_b * (particle_b.inverse_mass * delta_lambda)
	particle_c.position += gradient_c * (particle_c.inverse_mass * delta_lambda)
}

@(private)
_xpbd_triangle_area :: proc(a, b, c: Vec2) -> f32 {
	return 0.5 * ((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x))
}

// _xpbd_solver_solve_shape_matching fits the best rigid rotation from the rest
// offsets to the current offsets, then pulls each free particle toward that
// rest shape. The body center is kept, so a falling or pushed body still moves.
@(private)
_xpbd_solver_solve_shape_matching :: proc(solver: ^Physics_World, body: ^Soft_Body) {
	rest_center: Vec2
	current_center: Vec2
	total_mass: f32
	particle_end := body.particle_start + body.particle_count
	for index in body.particle_start ..< particle_end {
		particle := solver.particles[index]
		if particle.inverse_mass <= 0 {
			continue
		}
		mass := 1 / particle.inverse_mass
		rest_center += particle.rest_position * mass
		current_center += particle.position * mass
		total_mass += mass
	}
	if total_mass <= 0 {
		return
	}
	rest_center /= total_mass
	current_center /= total_mass

	dot_sum: f32
	cross_sum: f32
	for index in body.particle_start ..< particle_end {
		particle := solver.particles[index]
		if particle.inverse_mass <= 0 {
			continue
		}
		mass := 1 / particle.inverse_mass
		rest_offset := particle.rest_position - rest_center
		current_offset := particle.position - current_center
		dot_sum += mass * _collision_dot(rest_offset, current_offset)
		cross_sum += mass * (rest_offset.x * current_offset.y - rest_offset.y * current_offset.x)
	}

	angle: f32
	if dot_sum != 0 || cross_sum != 0 {
		angle = math.atan2_f32(cross_sum, dot_sum)
	}
	cos_angle := math.cos_f32(angle)
	sin_angle := math.sin_f32(angle)
	stiffness := clamp(body.shape_stiffness, 0, 1)

	for index in body.particle_start ..< particle_end {
		particle := &solver.particles[index]
		if particle.inverse_mass <= 0 {
			continue
		}
		rest_offset := particle.rest_position - rest_center
		goal :=
			current_center +
			Vec2 {
					rest_offset.x * cos_angle - rest_offset.y * sin_angle,
					rest_offset.x * sin_angle + rest_offset.y * cos_angle,
				}
		particle.position += (goal - particle.position) * stiffness
	}
}

// Closed blobs collide through their ring edges. A circle around each blob is
// the broad-phase test, so a pair only runs the edge pass when the circles
// overlap. Blob to cloth, rope, and point-body contacts still use the circle.
@(private)
physics_collide_blobs :: proc(
	solver: ^Physics_World,
	restitution: f32 = 0,
	correction_factor: f32 = 1,
) {
	correction := clamp(correction_factor, 0, 1)
	for body_index in 0 ..< len(solver.soft_bodies) {
		body_a := &solver.soft_bodies[body_index]
		if body_a.collision_radius <= 0 {
			continue
		}
		center_a := _xpbd_solver_body_center(solver, body_index)
		for other_index in body_index + 1 ..< len(solver.soft_bodies) {
			body_b := &solver.soft_bodies[other_index]
			if body_b.collision_radius <= 0 {
				continue
			}
			center_b := _xpbd_solver_body_center(solver, other_index)
			if !_soft_pair_active(solver, body_index, other_index) {
				continue
			}
			_soft_record_pair(solver, body_index, other_index)
			_xpbd_solver_collide_blob_blob(
				solver,
				body_a,
				body_b,
				center_a,
				center_b,
				restitution,
				correction,
			)
		}
		for edge_index in 0 ..< len(solver.edges) {
			edge := &solver.edges[edge_index]
			edge_body_index := solver.particles[edge.a].body_index
			if edge_body_index == body_index {
				continue
			}
			if solver.soft_bodies[edge_body_index].collision_radius > 0 {
				continue
			}
			if !_soft_pair_active(solver, body_index, edge_body_index) {
				continue
			}
			_soft_record_pair(solver, body_index, edge_body_index)
			_xpbd_solver_collide_blob_edge(solver, body_a, center_a, edge, restitution, correction)
		}

		for particle_index in 0 ..< len(solver.particles) {
			particle := &solver.particles[particle_index]
			if particle.body_index == body_index {
				continue
			}
			particle_body := &solver.soft_bodies[particle.body_index]
			if particle_body.collision_radius > 0 || particle_body.particle_count != 1 {
				continue
			}
			if !_soft_pair_active(solver, body_index, particle.body_index) {
				continue
			}
			_soft_record_pair(solver, body_index, particle.body_index)
			_xpbd_solver_collide_blob_particle(
				solver,
				body_a,
				center_a,
				particle_index,
				restitution,
				correction,
			)
		}
	}
}

@(private)
_xpbd_solver_body_inverse_mass :: proc(solver: ^Physics_World, body: ^Soft_Body) -> f32 {
	total_mass: f32
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		inverse_mass := solver.particles[index].inverse_mass
		if inverse_mass <= 0 {
			continue
		}
		total_mass += 1 / inverse_mass
	}
	if total_mass <= 0 {
		return 0
	}
	return 1 / total_mass
}

@(private)
_xpbd_solver_body_velocity :: proc(solver: ^Physics_World, body: ^Soft_Body) -> Vec2 {
	total: Vec2
	count := 0
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := solver.particles[index]
		if particle.inverse_mass <= 0 {
			continue
		}
		total += particle.velocity
		count += 1
	}
	if count == 0 {
		return {}
	}
	return total / f32(count)
}

@(private)
_xpbd_solver_translate_body :: proc(solver: ^Physics_World, body: ^Soft_Body, delta: Vec2) {
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		solver.particles[index].position += delta
	}
}

@(private)
_xpbd_solver_collide_blob_blob :: proc(
	solver: ^Physics_World,
	body_a: ^Soft_Body,
	body_b: ^Soft_Body,
	center_a: Vec2,
	center_b: Vec2,
	restitution: f32,
	correction: f32,
) -> (
	contact_count: int,
) {
	// The circles are a broad phase only. If they overlap, the ring edges
	// decide where the blobs touch, so a squashed blob does not leave a
	// circle-shaped gap.
	delta := center_a - center_b
	radius_sum := body_a.collision_radius + body_b.collision_radius
	if _collision_distance_squared(delta) >= radius_sum * radius_sum {
		return 0
	}
	return _xpbd_solver_collide_blob_edges(solver, body_a, body_b, restitution, correction)
}

// _xpbd_solver_collide_blob_edges resolves particle-edge and edge-edge contacts
// between two closed blobs. It returns the number of contacts that met. A ring
// particle that lies inside the other ring is pushed out along the nearest
// edge, so two overlapping polygons separate even when their edges run parallel.
@(private)
_xpbd_solver_collide_blob_edges :: proc(
	solver: ^Physics_World,
	body_a: ^Soft_Body,
	body_b: ^Soft_Body,
	restitution: f32,
	correction: f32,
) -> (
	contact_count: int,
) {
	// A blob stores its center particle first, then one ring particle per edge.
	ring_a_start := body_a.particle_start + 1
	ring_a_end := ring_a_start + body_a.edge_count
	ring_b_start := body_b.particle_start + 1
	ring_b_end := ring_b_start + body_b.edge_count
	edge_a_end := body_a.edge_start + body_a.edge_count
	edge_b_end := body_b.edge_start + body_b.edge_count

	for particle_index in ring_b_start ..< ring_b_end {
		if _xpbd_solver_resolve_inside_particle(
			solver,
			body_a,
			particle_index,
			restitution,
			correction,
		) {
			contact_count += 1
			continue
		}
		for edge_index in body_a.edge_start ..< edge_a_end {
			edge := &solver.edges[edge_index]
			if _xpbd_solver_resolve_edge_particle(
				solver,
				edge,
				particle_index,
				restitution,
				correction,
			) {
				contact_count += 1
			}
		}
	}
	for particle_index in ring_a_start ..< ring_a_end {
		if _xpbd_solver_resolve_inside_particle(
			solver,
			body_b,
			particle_index,
			restitution,
			correction,
		) {
			contact_count += 1
			continue
		}
		for edge_index in body_b.edge_start ..< edge_b_end {
			edge := &solver.edges[edge_index]
			if _xpbd_solver_resolve_edge_particle(
				solver,
				edge,
				particle_index,
				restitution,
				correction,
			) {
				contact_count += 1
			}
		}
	}
	for edge_index in body_a.edge_start ..< edge_a_end {
		edge_a := &solver.edges[edge_index]
		for other_index in body_b.edge_start ..< edge_b_end {
			edge_b := &solver.edges[other_index]
			if !_xpbd_edge_aabb_overlap(solver, edge_a, edge_b) {
				continue
			}
			if _xpbd_solver_resolve_edge_edge(solver, edge_a, edge_b, restitution, correction) {
				contact_count += 1
			}
		}
	}
	return
}

// _xpbd_solver_resolve_inside_particle pushes a particle out of a blob ring
// when it lies inside the ring. It returns false when the particle is outside,
// so the caller can use the normal edge distance test.
@(private)
_xpbd_solver_resolve_inside_particle :: proc(
	solver: ^Physics_World,
	body: ^Soft_Body,
	particle_index: int,
	restitution: f32,
	correction: f32,
) -> (
	contacted: bool,
) {
	particle := &solver.particles[particle_index]
	inside, edge_index, closest, distance_squared := _xpbd_solver_ring_hit(
		solver,
		body,
		particle.position,
	)
	if !inside || edge_index < 0 {
		return false
	}
	edge := &solver.edges[edge_index]
	t, _ := _xpbd_closest_point_on_segment(
		particle.position,
		solver.particles[edge.a].position,
		solver.particles[edge.b].position,
	)
	normal := _xpbd_solver_edge_outward_normal(solver, edge, closest)
	if _collision_distance_squared(normal) <= 1e-12 {
		return false
	}
	distance := math.sqrt_f32(distance_squared)
	penetration := edge.radius + particle.radius + distance
	return _xpbd_solver_apply_edge_particle(
		solver,
		edge,
		particle_index,
		t,
		normal,
		penetration,
		restitution,
		correction,
	)
}

// _xpbd_solver_ring_hit reports whether point is inside the ring polygon and
// returns the nearest edge and closest point on that edge.
@(private)
_xpbd_solver_ring_hit :: proc(
	solver: ^Physics_World,
	body: ^Soft_Body,
	point: Vec2,
) -> (
	inside: bool,
	edge_index: int,
	closest: Vec2,
	distance_squared: f32,
) {
	edge_index = -1
	edge_end := body.edge_start + body.edge_count
	for index in body.edge_start ..< edge_end {
		edge := solver.edges[index]
		a := solver.particles[edge.a].position
		b := solver.particles[edge.b].position
		if (a.y > point.y) != (b.y > point.y) {
			crossing_x := a.x + (point.y - a.y) * (b.x - a.x) / (b.y - a.y)
			if crossing_x > point.x {
				inside = !inside
			}
		}
		_, candidate := _xpbd_closest_point_on_segment(point, a, b)
		candidate_distance := _collision_distance_squared(point - candidate)
		if edge_index < 0 || candidate_distance < distance_squared {
			edge_index = index
			closest = candidate
			distance_squared = candidate_distance
		}
	}
	return
}

// _xpbd_solver_edge_outward_normal returns the edge normal that points away
// from the body center. The flip keeps the normal stable when a ring folds.
@(private)
_xpbd_solver_edge_outward_normal :: proc(
	solver: ^Physics_World,
	edge: ^Physics_Edge,
	point_on_edge: Vec2,
) -> Vec2 {
	a := solver.particles[edge.a].position
	b := solver.particles[edge.b].position
	direction := b - a
	length := math.sqrt_f32(_collision_distance_squared(direction))
	if length <= 1e-6 {
		return {}
	}
	normal := Vec2{direction.y, -direction.x} / length
	center := _xpbd_solver_body_center(solver, solver.particles[edge.a].body_index)
	if _collision_dot(normal, point_on_edge - center) < 0 {
		normal = -normal
	}
	return normal
}

@(private)
_xpbd_solver_collide_blob_edge :: proc(
	solver: ^Physics_World,
	blob: ^Soft_Body,
	center: Vec2,
	edge: ^Physics_Edge,
	restitution: f32,
	correction: f32,
) {
	edge_a := &solver.particles[edge.a]
	edge_b := &solver.particles[edge.b]
	t, closest := _xpbd_closest_point_on_segment(center, edge_a.position, edge_b.position)
	delta := center - closest
	distance_squared := _collision_distance_squared(delta)
	radius_sum := blob.collision_radius + edge.radius
	if distance_squared >= radius_sum * radius_sum {
		return
	}
	normal: Vec2
	distance: f32
	if distance_squared <= 1e-12 {
		edge_direction := edge_b.position - edge_a.position
		edge_length := math.sqrt_f32(_collision_distance_squared(edge_direction))
		if edge_length <= 1e-6 {
			return
		}
		normal = Vec2{-edge_direction.y, edge_direction.x} / edge_length
		distance = 0
	} else {
		distance = math.sqrt_f32(distance_squared)
		normal = delta / distance
	}

	blob_weight := _xpbd_solver_body_inverse_mass(solver, blob)
	edge_weight := (1 - t) * (1 - t) * edge_a.inverse_mass + t * t * edge_b.inverse_mass
	total_weight := blob_weight + edge_weight
	if total_weight <= 0 {
		return
	}
	overlap := (radius_sum - distance) * correction
	_xpbd_solver_translate_body(solver, blob, normal * (overlap * blob_weight / total_weight))
	if edge_weight > 0 {
		edge_delta := -normal * (overlap * edge_weight / total_weight)
		edge_a.position += edge_delta * ((1 - t) * edge_a.inverse_mass / edge_weight)
		edge_b.position += edge_delta * (t * edge_b.inverse_mass / edge_weight)
	}

	blob_velocity := _xpbd_solver_body_velocity(solver, blob)
	edge_velocity := edge_a.velocity * (1 - t) + edge_b.velocity * t
	normal_velocity := _collision_dot(blob_velocity - edge_velocity, normal)
	if normal_velocity < 0 {
		impulse := -(1 + restitution) * normal_velocity / total_weight
		blob_delta_velocity := normal * (impulse * blob_weight)
		for index in blob.particle_start ..< blob.particle_start + blob.particle_count {
			solver.particles[index].velocity += blob_delta_velocity
		}
		if edge_weight > 0 {
			edge_delta_velocity := -normal * (impulse * edge_weight)
			edge_a.velocity += edge_delta_velocity * ((1 - t) * edge_a.inverse_mass / edge_weight)
			edge_b.velocity += edge_delta_velocity * (t * edge_b.inverse_mass / edge_weight)
		}
	}
}

@(private)
_xpbd_solver_collide_blob_particle :: proc(
	solver: ^Physics_World,
	blob: ^Soft_Body,
	center: Vec2,
	particle_index: int,
	restitution: f32,
	correction: f32,
) {
	particle := &solver.particles[particle_index]
	delta := particle.position - center
	distance_squared := _collision_distance_squared(delta)
	radius_sum := blob.collision_radius + particle.radius
	if distance_squared >= radius_sum * radius_sum {
		return
	}

	normal: Vec2
	distance: f32
	if distance_squared <= 1e-12 {
		velocity_length := math.sqrt_f32(_collision_distance_squared(particle.velocity))
		if velocity_length > 1e-6 {
			normal = -particle.velocity / velocity_length
		} else {
			normal = {1, 0}
		}
		distance = 0
	} else {
		distance = math.sqrt_f32(distance_squared)
		normal = delta / distance
	}

	blob_weight := _xpbd_solver_body_inverse_mass(solver, blob)
	particle_weight := particle.inverse_mass
	total_weight := blob_weight + particle_weight
	if total_weight <= 0 {
		return
	}
	overlap := (radius_sum - distance) * correction
	_xpbd_solver_translate_body(solver, blob, -normal * (overlap * blob_weight / total_weight))
	particle.position += normal * (overlap * particle_weight / total_weight)

	blob_velocity := _xpbd_solver_body_velocity(solver, blob)
	normal_velocity := _collision_dot(particle.velocity - blob_velocity, normal)
	if normal_velocity < 0 {
		impulse := -(1 + restitution) * normal_velocity / total_weight
		particle.velocity += normal * (impulse * particle_weight)
		blob_delta_velocity := -normal * (impulse * blob_weight)
		for index in blob.particle_start ..< blob.particle_start + blob.particle_count {
			solver.particles[index].velocity += blob_delta_velocity
		}
	}
}

@(private)
_Soft_Edge_Box :: struct {
	index: int,
	min_x: f32,
	max_x: f32,
	min_y: f32,
	max_y: f32,
}

// Resolves particle-edge and edge-edge contacts for cloth and rope. Blob
// edges are skipped because the blob pass owns them.
@(private)
physics_collide_edges :: proc(
	solver: ^Physics_World,
	restitution: f32 = 0,
	correction_factor: f32 = 1,
	self_collision := false,
) {
	correction := clamp(correction_factor, 0, 1)
	_physics_ensure_soft_hash(solver)
	if solver.soft_hash_capacity <= 0 {
		return
	}
	_xpbd_solver_fill_particle_hash(solver, &solver.soft_spatial_hash)

	maximum_particle_radius: f32
	for particle in solver.particles {
		if particle.body_index >= 0 &&
		   solver.soft_bodies[particle.body_index].collision_radius > 0 {
			continue
		}
		maximum_particle_radius = max(maximum_particle_radius, particle.radius)
	}

	// Edge against particle, limited to the edge AABB.
	for edge_index in 0 ..< len(solver.edges) {
		edge := &solver.edges[edge_index]
		body_a := solver.particles[edge.a].body_index
		if solver.soft_bodies[body_a].collision_radius > 0 {
			continue
		}
		position_a := solver.particles[edge.a].position
		position_b := solver.particles[edge.b].position
		margin := edge.radius + maximum_particle_radius
		query := Rect {
			min(position_a.x, position_b.x) - margin,
			min(position_a.y, position_b.y) - margin,
			abs(position_a.x - position_b.x) + margin * 2,
			abs(position_a.y - position_b.y) + margin * 2,
		}
		clear(&solver.soft_contact_scratch)
		spatial_hash_query(&solver.soft_spatial_hash, query, &solver.soft_contact_scratch)
		for particle_index in solver.soft_contact_scratch {
			if particle_index == edge.a || particle_index == edge.b {
				continue
			}
			particle := &solver.particles[particle_index]
			if particle.body_index >= 0 &&
			   solver.soft_bodies[particle.body_index].collision_radius > 0 {
				continue
			}
			if !self_collision && particle.body_index == body_a {
				continue
			}
			if !_soft_pair_active(solver, body_a, particle.body_index) {
				continue
			}
			_soft_record_pair(solver, body_a, particle.body_index)
			_ = _xpbd_solver_resolve_edge_particle(
				solver,
				edge,
				particle_index,
				restitution,
				correction,
			)
		}
	}

	// Edge against edge. Without self-collision, only different bodies need a
	// check, so skip the same-body pairs by iterating body ranges.
	if self_collision {
		boxes := &solver.soft_edge_boxes
		clear(boxes)
		for &edge, edge_index in solver.edges {
			body_index := solver.particles[edge.a].body_index
			if solver.soft_bodies[body_index].collision_radius > 0 {
				continue
			}
			position_a := solver.particles[edge.a].position
			position_b := solver.particles[edge.b].position
			append(
				boxes,
				_Soft_Edge_Box {
					index = edge_index,
					min_x = min(position_a.x, position_b.x) - edge.radius,
					max_x = max(position_a.x, position_b.x) + edge.radius,
					min_y = min(position_a.y, position_b.y) - edge.radius,
					max_y = max(position_a.y, position_b.y) + edge.radius,
				},
			)
		}
		sort.quick_sort_proc(boxes[:], proc(left, right: _Soft_Edge_Box) -> int {
			if left.min_x < right.min_x {
				return -1
			}
			if left.min_x > right.min_x {
				return 1
			}
			return 0
		})
		for box_index in 0 ..< len(boxes) {
			box_a := boxes[box_index]
			edge_a := &solver.edges[box_a.index]
			body_a := solver.particles[edge_a.a].body_index
			for other_index in box_index + 1 ..< len(boxes) {
				box_b := boxes[other_index]
				if box_b.min_x > box_a.max_x {
					break
				}
				if box_b.min_y > box_a.max_y || box_b.max_y < box_a.min_y {
					continue
				}
				edge_b := &solver.edges[box_b.index]
				body_b := solver.particles[edge_b.a].body_index
				if !_soft_pair_active(solver, body_a, body_b) {
					continue
				}
				if !_xpbd_edge_aabb_overlap(solver, edge_a, edge_b) {
					continue
				}
				_xpbd_solver_resolve_edge_edge(solver, edge_a, edge_b, restitution, correction)
			}
		}
	} else {
		for body_a_index in 0 ..< len(solver.soft_bodies) {
			body_a := &solver.soft_bodies[body_a_index]
			if body_a.collision_radius > 0 {
				continue
			}
			for body_b_index in body_a_index + 1 ..< len(solver.soft_bodies) {
				body_b := &solver.soft_bodies[body_b_index]
				if body_b.collision_radius > 0 {
					continue
				}
				if !_soft_pair_active(solver, body_a_index, body_b_index) {
					continue
				}
				_soft_record_pair(solver, body_a_index, body_b_index)
				for edge_a_index in body_a.edge_start ..< body_a.edge_start + body_a.edge_count {
					edge_a := &solver.edges[edge_a_index]
					for edge_b_index in body_b.edge_start ..< body_b.edge_start + body_b.edge_count {
						edge_b := &solver.edges[edge_b_index]
						if !_xpbd_edge_aabb_overlap(solver, edge_a, edge_b) {
							continue
						}
						_xpbd_solver_resolve_edge_edge(
							solver,
							edge_a,
							edge_b,
							restitution,
							correction,
						)
					}
				}
			}
		}
	}
}

@(private)
_xpbd_edge_aabb_overlap :: proc(
	solver: ^Physics_World,
	edge_a: ^Physics_Edge,
	edge_b: ^Physics_Edge,
) -> bool {
	a0 := solver.particles[edge_a.a].position
	a1 := solver.particles[edge_a.b].position
	b0 := solver.particles[edge_b.a].position
	b1 := solver.particles[edge_b.b].position
	a_min_x := min(a0.x, a1.x) - edge_a.radius
	a_max_x := max(a0.x, a1.x) + edge_a.radius
	a_min_y := min(a0.y, a1.y) - edge_a.radius
	a_max_y := max(a0.y, a1.y) + edge_a.radius
	b_min_x := min(b0.x, b1.x) - edge_b.radius
	b_max_x := max(b0.x, b1.x) + edge_b.radius
	b_min_y := min(b0.y, b1.y) - edge_b.radius
	b_max_y := max(b0.y, b1.y) + edge_b.radius
	return !(a_max_x < b_min_x || a_max_y < b_min_y || b_max_x < a_min_x || b_max_y < a_min_y)
}

@(private)
_xpbd_closest_point_on_segment :: proc(point, a, b: Vec2) -> (t: f32, closest: Vec2) {
	edge := b - a
	length_squared := _collision_distance_squared(edge)
	if length_squared <= 1e-12 {
		return 0, a
	}
	t = clamp(_collision_dot(point - a, edge) / length_squared, 0, 1)
	return t, a + edge * t
}

@(private)
_xpbd_segment_closest_points :: proc(
	a0, a1, b0, b1: Vec2,
) -> (
	t: f32,
	u: f32,
	point_a: Vec2,
	point_b: Vec2,
) {
	direction_a := a1 - a0
	direction_b := b1 - b0
	offset := a0 - b0
	length_a := _collision_dot(direction_a, direction_a)
	length_b := _collision_dot(direction_b, direction_b)
	projection_b := _collision_dot(direction_b, offset)
	if length_a <= 1e-7 && length_b <= 1e-7 {
		return 0, 0, a0, b0
	}
	if length_a <= 1e-7 {
		t = 0
		u = clamp(projection_b / length_b, 0, 1)
	} else {
		projection_a := _collision_dot(direction_a, offset)
		if length_b <= 1e-7 {
			u = 0
			t = clamp(-projection_a / length_a, 0, 1)
		} else {
			dot_ab := _collision_dot(direction_a, direction_b)
			denominator := length_a * length_b - dot_ab * dot_ab
			if denominator != 0 {
				t = clamp((dot_ab * projection_b - projection_a * length_b) / denominator, 0, 1)
			} else {
				t = 0
			}
			u = (dot_ab * t + projection_b) / length_b
			if u < 0 {
				u = 0
				t = clamp(-projection_a / length_a, 0, 1)
			} else if u > 1 {
				u = 1
				t = clamp((dot_ab - projection_a) / length_a, 0, 1)
			}
		}
	}
	return t, u, a0 + direction_a * t, b0 + direction_b * u
}

@(private)
_xpbd_solver_resolve_edge_particle :: proc(
	solver: ^Physics_World,
	edge: ^Physics_Edge,
	particle_index: int,
	restitution: f32,
	correction: f32,
) -> (
	contacted: bool,
) {
	particle := &solver.particles[particle_index]
	edge_a := &solver.particles[edge.a]
	edge_b := &solver.particles[edge.b]
	t, closest := _xpbd_closest_point_on_segment(
		particle.position,
		edge_a.position,
		edge_b.position,
	)
	delta := particle.position - closest
	distance_squared := _collision_distance_squared(delta)
	radius_sum := edge.radius + particle.radius
	if distance_squared >= radius_sum * radius_sum {
		return false
	}

	normal: Vec2
	penetration: f32
	if distance_squared <= 1e-12 {
		edge_direction := edge_b.position - edge_a.position
		edge_length := math.sqrt_f32(_collision_distance_squared(edge_direction))
		if edge_length <= 1e-6 {
			return false
		}
		normal = Vec2{-edge_direction.y, edge_direction.x} / edge_length
		penetration = radius_sum
	} else {
		distance := math.sqrt_f32(distance_squared)
		normal = delta / distance
		penetration = radius_sum - distance
	}
	return _xpbd_solver_apply_edge_particle(
		solver,
		edge,
		particle_index,
		t,
		normal,
		penetration,
		restitution,
		correction,
	)
}

@(private)
_xpbd_solver_apply_edge_particle :: proc(
	solver: ^Physics_World,
	edge: ^Physics_Edge,
	particle_index: int,
	t: f32,
	normal: Vec2,
	penetration: f32,
	restitution: f32,
	correction: f32,
) -> (
	contacted: bool,
) {
	particle := &solver.particles[particle_index]
	edge_a := &solver.particles[edge.a]
	edge_b := &solver.particles[edge.b]
	edge_weight := (1 - t) * (1 - t) * edge_a.inverse_mass + t * t * edge_b.inverse_mass
	total_weight := particle.inverse_mass + edge_weight
	if total_weight <= 0 {
		return false
	}
	overlap := penetration * correction
	particle.position += normal * (overlap * particle.inverse_mass / total_weight)
	if edge_weight > 0 {
		edge_delta := -normal * (overlap * edge_weight / total_weight)
		edge_a.position += edge_delta * ((1 - t) * edge_a.inverse_mass / edge_weight)
		edge_b.position += edge_delta * (t * edge_b.inverse_mass / edge_weight)
	}

	edge_velocity := edge_a.velocity * (1 - t) + edge_b.velocity * t
	relative_velocity := particle.velocity - edge_velocity
	normal_velocity := _collision_dot(relative_velocity, normal)
	if normal_velocity < 0 {
		impulse := -(1 + restitution) * normal_velocity / total_weight
		particle.velocity += normal * (impulse * particle.inverse_mass)
		if edge_weight > 0 {
			edge_impulse := -normal * (impulse * edge_weight)
			edge_a.velocity += edge_impulse * ((1 - t) * edge_a.inverse_mass / edge_weight)
			edge_b.velocity += edge_impulse * (t * edge_b.inverse_mass / edge_weight)
		}
	}
	return true
}

@(private)
_xpbd_solver_body_center :: proc(solver: ^Physics_World, body_index: int) -> Vec2 {
	if body_index < 0 || body_index >= len(solver.soft_bodies) {
		return {}
	}
	body := solver.soft_bodies[body_index]
	if body.particle_count == 0 {
		return {}
	}
	total: Vec2
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		total += solver.particles[index].position
	}
	return total / f32(body.particle_count)
}

@(private)
_xpbd_solver_resolve_edge_edge :: proc(
	solver: ^Physics_World,
	edge_a: ^Physics_Edge,
	edge_b: ^Physics_Edge,
	restitution: f32,
	correction: f32,
) -> (
	contacted: bool,
) {
	a0 := &solver.particles[edge_a.a]
	a1 := &solver.particles[edge_a.b]
	b0 := &solver.particles[edge_b.a]
	b1 := &solver.particles[edge_b.b]
	t, u, point_a, point_b := _xpbd_segment_closest_points(
		a0.position,
		a1.position,
		b0.position,
		b1.position,
	)
	delta := point_a - point_b
	distance_squared := _collision_distance_squared(delta)
	radius_sum := edge_a.radius + edge_b.radius
	if distance_squared >= radius_sum * radius_sum {
		return false
	}

	normal: Vec2
	distance: f32
	if distance_squared <= 1e-12 {
		body_a_center := _xpbd_solver_body_center(solver, a0.body_index)
		body_b_center := _xpbd_solver_body_center(solver, b0.body_index)
		center_delta := body_a_center - body_b_center
		center_distance := math.sqrt_f32(_collision_distance_squared(center_delta))
		if center_distance > 1e-6 {
			normal = center_delta / center_distance
		} else {
			direction_a := a1.position - a0.position
			length_a := math.sqrt_f32(_collision_distance_squared(direction_a))
			if length_a <= 1e-6 {
				return false
			}
			normal = Vec2{-direction_a.y, direction_a.x} / length_a
		}
		distance = 0
	} else {
		distance = math.sqrt_f32(distance_squared)
		normal = delta / distance
	}

	weight_a := (1 - t) * (1 - t) * a0.inverse_mass + t * t * a1.inverse_mass
	weight_b := (1 - u) * (1 - u) * b0.inverse_mass + u * u * b1.inverse_mass
	total_weight := weight_a + weight_b
	if total_weight <= 0 {
		return false
	}
	overlap := (radius_sum - distance) * correction
	if weight_a > 0 {
		delta_a := normal * (overlap * weight_a / total_weight)
		a0.position += delta_a * ((1 - t) * a0.inverse_mass / weight_a)
		a1.position += delta_a * (t * a1.inverse_mass / weight_a)
	}
	if weight_b > 0 {
		delta_b := -normal * (overlap * weight_b / total_weight)
		b0.position += delta_b * ((1 - u) * b0.inverse_mass / weight_b)
		b1.position += delta_b * (u * b1.inverse_mass / weight_b)
	}

	velocity_a := a0.velocity * (1 - t) + a1.velocity * t
	velocity_b := b0.velocity * (1 - u) + b1.velocity * u
	relative_velocity := velocity_a - velocity_b
	normal_velocity := _collision_dot(relative_velocity, normal)
	if normal_velocity < 0 {
		impulse := -(1 + restitution) * normal_velocity / total_weight
		if weight_a > 0 {
			impulse_a := normal * (impulse * weight_a)
			a0.velocity += impulse_a * ((1 - t) * a0.inverse_mass / weight_a)
			a1.velocity += impulse_a * (t * a1.inverse_mass / weight_a)
		}
		if weight_b > 0 {
			impulse_b := -normal * (impulse * weight_b)
			b0.velocity += impulse_b * ((1 - u) * b0.inverse_mass / weight_b)
			b1.velocity += impulse_b * (u * b1.inverse_mass / weight_b)
		}
	}
	return true
}
