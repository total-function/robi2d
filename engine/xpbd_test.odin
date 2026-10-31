package engine

import "core:math"
import "core:testing"

@(private)
_xpbd_test_distance :: proc(solver: ^XPBD_Solver, index_a, index_b: int) -> f32 {
	delta := solver.particles[index_b].position - solver.particles[index_a].position
	return math.sqrt_f32(delta.x * delta.x + delta.y * delta.y)
}

@(private)
_xpbd_test_close :: proc(a, b, tolerance: f32) -> bool {
	return abs(a - b) <= tolerance
}

@(test)
xpbd_rope_keeps_its_rest_length :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	rope := xpbd_body_add_rope(&solver, {0, 0}, {10, 0}, 1, true)
	body, found := xpbd_solver_get_body(&solver, rope)
	testing.expect_value(t, found, true)

	// When
	for _ in 0 ..< 10 {
		xpbd_solver_step(&solver, 1.0 / 60.0)
	}

	// Then
	testing.expect(
		t,
		_xpbd_test_close(
			_xpbd_test_distance(&solver, body.particle_start, body.particle_start + 1),
			10,
			0.01,
		),
	)
	testing.expect(
		t,
		_xpbd_test_close(solver.particles[body.particle_start].position.x, 0, 0.0001),
	)
	testing.expect(
		t,
		_xpbd_test_close(solver.particles[body.particle_start].position.y, 0, 0.0001),
	)
}

@(test)
xpbd_rope_hangs_under_gravity :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	solver.gravity = {0, 300}
	rope := xpbd_body_add_rope(&solver, {0, 0}, {0, 30}, 3, true)
	body, found := xpbd_solver_get_body(&solver, rope)
	testing.expect_value(t, found, true)

	// When
	for _ in 0 ..< 120 {
		xpbd_solver_step(&solver, 1.0 / 60.0)
	}

	// Then
	for index in 0 ..< body.particle_count - 1 {
		distance := _xpbd_test_distance(
			&solver,
			body.particle_start + index,
			body.particle_start + index + 1,
		)
		testing.expectf(
			t,
			distance < 12 && distance > 8,
			"rope segment %d has length %v",
			index,
			distance,
		)
	}
}

@(test)
xpbd_cloth_hangs_from_a_pinned_row :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	solver.gravity = {0, 300}
	cloth := xpbd_body_add_cloth(&solver, {0, 0}, 3, 3, 10, true)
	body, found := xpbd_solver_get_body(&solver, cloth)
	testing.expect_value(t, found, true)

	// When
	for _ in 0 ..< 120 {
		xpbd_solver_step(&solver, 1.0 / 60.0)
	}

	// Then
	for column in 0 ..< 3 {
		position, position_found := xpbd_body_particle_position(&solver, cloth, column)
		testing.expect_value(t, position_found, true)
		testing.expectf(t, _xpbd_test_close(position.y, 0, 0.0001), "pinned row moved")
	}
	for row in 0 ..< 3 {
		for column in 0 ..< 2 {
			index := body.particle_start + row * 3 + column
			distance := _xpbd_test_distance(&solver, index, index + 1)
			testing.expectf(
				t,
				distance < 12 && distance > 8,
				"cloth edge at %d,%d has length %v",
				row,
				column,
				distance,
			)
		}
	}
}

@(test)
xpbd_area_constraint_restores_the_rest_area :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	solver.substeps = 1
	solver.iterations = 20
	particle_a := _xpbd_solver_add_particle(&solver, {0, 0}, 1)
	particle_b := _xpbd_solver_add_particle(&solver, {10, 0}, 1)
	particle_c := _xpbd_solver_add_particle(&solver, {0, 10}, 1)
	_xpbd_solver_add_area_constraint(&solver, particle_a, particle_b, particle_c, 50, 0)
	solver.particles[particle_c].position = {0, 20}
	solver.particles[particle_c].previous = {0, 20}

	// When
	xpbd_solver_step(&solver, 1.0 / 60.0)

	// Then
	area := _xpbd_triangle_area(
		solver.particles[particle_a].position,
		solver.particles[particle_b].position,
		solver.particles[particle_c].position,
	)
	testing.expectf(t, area > 40 && area < 60, "area should return near 50, got %v", area)
}

@(test)
xpbd_body_particle_position_rejects_bad_indices :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	rope := xpbd_body_add_rope(&solver, {0, 0}, {10, 0}, 1, false)

	// When
	_, found_negative := xpbd_body_particle_position(&solver, rope, -1)
	_, found_high := xpbd_body_particle_position(&solver, rope, 2)

	// Then
	testing.expect_value(t, found_negative, false)
	testing.expect_value(t, found_high, false)
}
