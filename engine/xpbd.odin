package engine

import "base:runtime"
import "core:math"

// Positions are in world pixels. Compliance values are tuned at that scale.
XPBD_DEFAULT_COMPLIANCE :: 0.0001
XPBD_DEFAULT_BENDING_COMPLIANCE :: 0.001
XPBD_DEFAULT_SUBSTEPS :: 8
XPBD_DEFAULT_ITERATIONS :: 1

XPBD_Particle :: struct {
	position:      Vec2,
	previous:      Vec2,
	velocity:      Vec2,
	inverse_mass:  f32,
	gravity_scale: f32,
	radius:        f32,
	body_index:    int,
}

XPBD_Constraint_Kind :: enum {
	Distance,
	Area,
}

XPBD_Constraint :: struct {
	kind:       XPBD_Constraint_Kind,
	a:          int,
	b:          int,
	c:          int,
	rest:       f32,
	compliance: f32,
	lambda:     f32,
}

XPBD_Body :: struct {
	particle_start:   int,
	particle_count:   int,
	constraint_start: int,
	constraint_count: int,
}

XPBD_Body_Handle :: distinct int

XPBD_Solver :: struct {
	particles:       [dynamic]XPBD_Particle,
	constraints:     [dynamic]XPBD_Constraint,
	bodies:          [dynamic]XPBD_Body,
	gravity:         Vec2,
	damping:         f32,
	substeps:        int,
	iterations:      int,
	contact_scratch: [dynamic]int,
	allocator:       runtime.Allocator,
}

xpbd_solver_init :: proc(solver: ^XPBD_Solver, allocator := context.allocator) {
	solver^ = XPBD_Solver {
		damping    = 1,
		substeps   = XPBD_DEFAULT_SUBSTEPS,
		iterations = XPBD_DEFAULT_ITERATIONS,
		allocator  = allocator,
	}
	solver.particles = make([dynamic]XPBD_Particle, 0, 0, allocator)
	solver.constraints = make([dynamic]XPBD_Constraint, 0, 0, allocator)
	solver.bodies = make([dynamic]XPBD_Body, 0, 0, allocator)
	solver.contact_scratch = make([dynamic]int, 0, 64, allocator)
}

xpbd_solver_destroy :: proc(solver: ^XPBD_Solver) {
	delete(solver.particles)
	delete(solver.constraints)
	delete(solver.bodies)
	delete(solver.contact_scratch)
	solver^ = {}
}

xpbd_solver_step :: proc(solver: ^XPBD_Solver, delta_time: f32) {
	assert(delta_time > 0, "xpbd_solver_step: delta_time must be > 0")
	assert(solver.substeps > 0, "xpbd_solver_step: substeps must be > 0")
	assert(solver.iterations > 0, "xpbd_solver_step: iterations must be > 0")

	substep_delta_time := delta_time / f32(solver.substeps)
	for _ in 0 ..< solver.substeps {
		for &particle in solver.particles {
			if particle.inverse_mass <= 0 {
				particle.previous = particle.position
				particle.velocity = {}
				continue
			}
			particle.previous = particle.position
			particle.velocity += solver.gravity * (substep_delta_time * particle.gravity_scale)
			particle.position += particle.velocity * substep_delta_time
		}

		for &constraint in solver.constraints {
			constraint.lambda = 0
		}
		for _ in 0 ..< solver.iterations {
			for &constraint in solver.constraints {
				switch constraint.kind {
				case .Distance:
					_xpbd_solver_solve_distance(solver, &constraint, substep_delta_time)
				case .Area:
					_xpbd_solver_solve_area(solver, &constraint, substep_delta_time)
				}
			}
		}

		for &particle in solver.particles {
			if particle.inverse_mass <= 0 {
				continue
			}
			particle.velocity = (particle.position - particle.previous) / substep_delta_time
			particle.velocity *= solver.damping
		}
	}
}

xpbd_body_add_cloth :: proc(
	solver: ^XPBD_Solver,
	origin: Vec2,
	column_count: int,
	row_count: int,
	spacing: f32,
	pin_top: bool,
	compliance: f32 = XPBD_DEFAULT_COMPLIANCE,
	bending_compliance: f32 = XPBD_DEFAULT_BENDING_COMPLIANCE,
) -> XPBD_Body_Handle {
	assert(column_count >= 2, "xpbd_body_add_cloth: column_count must be >= 2")
	assert(row_count >= 2, "xpbd_body_add_cloth: row_count must be >= 2")
	assert(spacing > 0, "xpbd_body_add_cloth: spacing must be > 0")

	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
	particle_radius := spacing / 2

	for row in 0 ..< row_count {
		for column in 0 ..< column_count {
			position := origin + Vec2{f32(column) * spacing, f32(row) * spacing}
			inverse_mass: f32 = 1
			if pin_top && row == 0 {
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

	return _xpbd_solver_add_body(solver, particle_start, constraint_start)
}

xpbd_body_add_rope :: proc(
	solver: ^XPBD_Solver,
	start: Vec2,
	end: Vec2,
	segment_count: int,
	pin_start: bool,
	compliance: f32 = XPBD_DEFAULT_COMPLIANCE,
	bending_compliance: f32 = XPBD_DEFAULT_BENDING_COMPLIANCE,
) -> XPBD_Body_Handle {
	assert(segment_count >= 1, "xpbd_body_add_rope: segment_count must be >= 1")

	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
	direction := end - start
	segment_length := math.sqrt_f32(_collision_distance_squared(direction)) / f32(segment_count)
	particle_radius := segment_length / 2

	for index in 0 ..= segment_count {
		position := start + direction * (f32(index) / f32(segment_count))
		inverse_mass: f32 = 1
		if pin_start && index == 0 {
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

	return _xpbd_solver_add_body(solver, particle_start, constraint_start)
}

xpbd_body_add_blob :: proc(
	solver: ^XPBD_Solver,
	center: Vec2,
	radius: f32,
	segment_count: int,
	compliance: f32 = XPBD_DEFAULT_COMPLIANCE,
	bending_compliance: f32 = XPBD_DEFAULT_BENDING_COMPLIANCE,
	area_compliance: f32 = 0.00001,
	particle_radius: f32 = 2,
) -> XPBD_Body_Handle {
	assert(segment_count >= 3, "xpbd_body_add_blob: segment_count must be >= 3")
	assert(radius > 0, "xpbd_body_add_blob: radius must be > 0")
	assert(particle_radius > 0, "xpbd_body_add_blob: particle_radius must be > 0")

	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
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

	return _xpbd_solver_add_body(solver, particle_start, constraint_start)
}

xpbd_body_add_point :: proc(
	solver: ^XPBD_Solver,
	position: Vec2,
	inverse_mass: f32 = 1,
	gravity_scale: f32 = 1,
	particle_radius: f32 = 2,
) -> XPBD_Body_Handle {
	particle_start := len(solver.particles)
	constraint_start := len(solver.constraints)
	_xpbd_solver_add_particle(solver, position, inverse_mass, gravity_scale, particle_radius)
	return _xpbd_solver_add_body(solver, particle_start, constraint_start)
}

xpbd_body_set_velocity :: proc(solver: ^XPBD_Solver, handle: XPBD_Body_Handle, velocity: Vec2) {
	body, found := xpbd_solver_get_body(solver, handle)
	if !found {
		return
	}
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		solver.particles[index].velocity = velocity
	}
}

xpbd_body_set_particle_position :: proc(
	solver: ^XPBD_Solver,
	handle: XPBD_Body_Handle,
	index: int,
	position: Vec2,
) -> bool {
	body, found := xpbd_solver_get_body(solver, handle)
	if !found || index < 0 || index >= body.particle_count {
		return false
	}
	particle := &solver.particles[body.particle_start + index]
	particle.position = position
	particle.previous = position
	particle.velocity = {}
	return true
}

xpbd_body_translate :: proc(solver: ^XPBD_Solver, handle: XPBD_Body_Handle, delta: Vec2) -> bool {
	body, found := xpbd_solver_get_body(solver, handle)
	if !found {
		return false
	}
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := &solver.particles[index]
		particle.position += delta
		particle.previous = particle.position
		particle.velocity = {}
	}
	return true
}

// `is_solid` decides which tiles block particles. The callback keeps the
// engine free of game tile names.
xpbd_solver_collide_tiles :: proc(
	solver: ^XPBD_Solver,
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
				contact, hit := collision_circle_rect(
					Circle{center = particle.position, radius = radius},
					rect,
				)
				if !hit {
					continue
				}
				particle.position += contact.normal * contact.depth
				normal_velocity := _collision_dot(particle.velocity, contact.normal)
				if normal_velocity < 0 {
					particle.velocity -= contact.normal * normal_velocity
				}
				if friction > 0 {
					tangential_velocity :=
						particle.velocity -
						contact.normal * _collision_dot(particle.velocity, contact.normal)
					particle.velocity -= tangential_velocity * clamp(friction, 0, 1)
				}
			}
		}
	}
}

// Pushes particles from different bodies apart. The caller sizes the spatial
// hash for the particle count. Self-collision is off by default.
xpbd_solver_collide_particles :: proc(
	solver: ^XPBD_Solver,
	spatial_hash: ^Spatial_Hash(int),
	max_particle_radius: f32 = 1,
	self_collision := false,
	restitution: f32 = 0,
	correction_factor: f32 = 1,
) {
	spatial_hash_clear(spatial_hash)
	for particle, index in solver.particles {
		if !spatial_hash_insert(spatial_hash, particle.position, index) {
			break
		}
	}

	correction := clamp(correction_factor, 0, 1)
	for &particle_a, index_a in solver.particles {
		if particle_a.inverse_mass <= 0 {
			continue
		}
		query_radius := particle_a.radius + max_particle_radius
		clear(&solver.contact_scratch)
		query_rect := Rect {
			particle_a.position.x - query_radius,
			particle_a.position.y - query_radius,
			query_radius * 2,
			query_radius * 2,
		}
		spatial_hash_query(spatial_hash, query_rect, &solver.contact_scratch)
		for index_b in solver.contact_scratch {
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
			_xpbd_solver_resolve_particle_contact(
				solver,
				index_a,
				index_b,
				restitution,
				correction,
			)
		}
	}

	for &pinned, pinned_index in solver.particles {
		if pinned.inverse_mass > 0 {
			continue
		}
		query_radius := pinned.radius + max_particle_radius
		clear(&solver.contact_scratch)
		query_rect := Rect {
			pinned.position.x - query_radius,
			pinned.position.y - query_radius,
			query_radius * 2,
			query_radius * 2,
		}
		spatial_hash_query(spatial_hash, query_rect, &solver.contact_scratch)
		for index_b in solver.contact_scratch {
			particle_b := &solver.particles[index_b]
			if particle_b.inverse_mass <= 0 {
				continue
			}
			if !self_collision && pinned.body_index == particle_b.body_index {
				continue
			}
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
_xpbd_solver_resolve_particle_contact :: proc(
	solver: ^XPBD_Solver,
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
	normal: Vec2
	distance: f32
	if distance_squared <= 1e-12 {
		normal = {1, 0}
		distance = 0
	} else {
		distance = math.sqrt_f32(distance_squared)
		normal = delta / distance
	}
	overlap := (contact_distance - distance) * correction
	particle_a.position -= normal * (overlap * particle_a.inverse_mass / weight_sum)
	particle_b.position += normal * (overlap * particle_b.inverse_mass / weight_sum)

	relative_velocity := particle_b.velocity - particle_a.velocity
	normal_velocity := _collision_dot(relative_velocity, normal)
	if normal_velocity < 0 {
		impulse := -(1 + restitution) * normal_velocity / weight_sum
		particle_a.velocity -= normal * (impulse * particle_a.inverse_mass)
		particle_b.velocity += normal * (impulse * particle_b.inverse_mass)
	}
}

xpbd_solver_get_body :: proc(
	solver: ^XPBD_Solver,
	handle: XPBD_Body_Handle,
) -> (
	body: ^XPBD_Body,
	found: bool,
) {
	index := int(handle)
	if index < 0 || index >= len(solver.bodies) {
		return nil, false
	}
	return &solver.bodies[index], true
}

xpbd_body_vertex_count :: proc(solver: ^XPBD_Solver, handle: XPBD_Body_Handle) -> int {
	body, found := xpbd_solver_get_body(solver, handle)
	if !found {
		return 0
	}
	return body.particle_count
}

xpbd_body_particle_position :: proc(
	solver: ^XPBD_Solver,
	handle: XPBD_Body_Handle,
	index: int,
) -> (
	position: Vec2,
	found: bool,
) {
	body, body_found := xpbd_solver_get_body(solver, handle)
	if !body_found || index < 0 || index >= body.particle_count {
		return {}, false
	}
	return solver.particles[body.particle_start + index].position, true
}

xpbd_solver_draw :: proc(
	solver: ^XPBD_Solver,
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

@(private)
_xpbd_solver_add_particle :: proc(
	solver: ^XPBD_Solver,
	position: Vec2,
	inverse_mass: f32,
	gravity_scale: f32 = 1,
	radius: f32 = 1,
) -> int {
	append(
		&solver.particles,
		XPBD_Particle {
			position = position,
			previous = position,
			inverse_mass = inverse_mass,
			gravity_scale = gravity_scale,
			radius = radius,
			body_index = -1,
		},
	)
	return len(solver.particles) - 1
}

@(private)
_xpbd_solver_add_distance_constraint :: proc(
	solver: ^XPBD_Solver,
	a: int,
	b: int,
	rest: f32,
	compliance: f32,
) {
	append(
		&solver.constraints,
		XPBD_Constraint{kind = .Distance, a = a, b = b, rest = rest, compliance = compliance},
	)
}

@(private)
_xpbd_solver_add_area_constraint :: proc(
	solver: ^XPBD_Solver,
	a: int,
	b: int,
	c: int,
	rest: f32,
	compliance: f32,
) {
	append(
		&solver.constraints,
		XPBD_Constraint{kind = .Area, a = a, b = b, c = c, rest = rest, compliance = compliance},
	)
}

@(private)
_xpbd_solver_add_body :: proc(
	solver: ^XPBD_Solver,
	particle_start: int,
	constraint_start: int,
) -> XPBD_Body_Handle {
	body_index := len(solver.bodies)
	for index in particle_start ..< len(solver.particles) {
		solver.particles[index].body_index = body_index
	}
	append(
		&solver.bodies,
		XPBD_Body {
			particle_start = particle_start,
			particle_count = len(solver.particles) - particle_start,
			constraint_start = constraint_start,
			constraint_count = len(solver.constraints) - constraint_start,
		},
	)
	return XPBD_Body_Handle(body_index)
}

@(private)
_xpbd_solver_solve_distance :: proc(
	solver: ^XPBD_Solver,
	constraint: ^XPBD_Constraint,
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
	solver: ^XPBD_Solver,
	constraint: ^XPBD_Constraint,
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
