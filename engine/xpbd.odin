package engine

import "base:runtime"
import "core:math"

// Positions are in world pixels. Compliance values are tuned at that scale.
XPBD_DEFAULT_COMPLIANCE :: 0.0001
XPBD_DEFAULT_BENDING_COMPLIANCE :: 0.001
XPBD_DEFAULT_SUBSTEPS :: 8
XPBD_DEFAULT_ITERATIONS :: 1

XPBD_Particle :: struct {
	position:     Vec2,
	previous:     Vec2,
	velocity:     Vec2,
	inverse_mass: f32,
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
	particles:   [dynamic]XPBD_Particle,
	constraints: [dynamic]XPBD_Constraint,
	bodies:      [dynamic]XPBD_Body,
	gravity:     Vec2,
	damping:     f32,
	substeps:    int,
	iterations:  int,
	allocator:   runtime.Allocator,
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
}

xpbd_solver_destroy :: proc(solver: ^XPBD_Solver) {
	delete(solver.particles)
	delete(solver.constraints)
	delete(solver.bodies)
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
			particle.velocity += solver.gravity * substep_delta_time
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

	for row in 0 ..< row_count {
		for column in 0 ..< column_count {
			position := origin + Vec2{f32(column) * spacing, f32(row) * spacing}
			inverse_mass: f32 = 1
			if pin_top && row == 0 {
				inverse_mass = 0
			}
			_xpbd_solver_add_particle(solver, position, inverse_mass)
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

	for index in 0 ..= segment_count {
		position := start + direction * (f32(index) / f32(segment_count))
		inverse_mass: f32 = 1
		if pin_start && index == 0 {
			inverse_mass = 0
		}
		_xpbd_solver_add_particle(solver, position, inverse_mass)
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
_xpbd_solver_add_particle :: proc(solver: ^XPBD_Solver, position: Vec2, inverse_mass: f32) -> int {
	append(
		&solver.particles,
		XPBD_Particle{position = position, previous = position, inverse_mass = inverse_mass},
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
	append(
		&solver.bodies,
		XPBD_Body {
			particle_start = particle_start,
			particle_count = len(solver.particles) - particle_start,
			constraint_start = constraint_start,
			constraint_count = len(solver.constraints) - constraint_start,
		},
	)
	return XPBD_Body_Handle(len(solver.bodies) - 1)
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
