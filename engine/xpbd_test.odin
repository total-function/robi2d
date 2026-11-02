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

@(test)
xpbd_point_body_moves_with_velocity :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	point := xpbd_body_add_point(&solver, {0, 0})
	testing.expect_value(t, xpbd_body_vertex_count(&solver, point), 1)
	xpbd_body_set_velocity(&solver, point, {10, 0})

	// When
	xpbd_solver_step(&solver, 1.0 / 60.0)

	// Then
	position, found := xpbd_body_particle_position(&solver, point, 0)
	testing.expect_value(t, found, true)
	testing.expectf(t, position.x > 0, "point should move, got %v", position)
}

@(test)
xpbd_point_body_can_ignore_gravity :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	solver.gravity = {0, 300}
	point := xpbd_body_add_point(&solver, {0, 0}, 1, 0)

	// When
	xpbd_solver_step(&solver, 1.0 / 60.0)

	// Then
	position, found := xpbd_body_particle_position(&solver, point, 0)
	testing.expect_value(t, found, true)
	testing.expect(t, _xpbd_test_close(position.y, 0, 0.0001))
}

@(test)
xpbd_body_can_move_one_particle :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	point := xpbd_body_add_point(&solver, {0, 0})

	// When
	moved := xpbd_body_set_particle_position(&solver, point, 0, {5, 5})
	invalid := xpbd_body_set_particle_position(&solver, point, 1, {5, 5})

	// Then
	position, found := xpbd_body_particle_position(&solver, point, 0)
	testing.expect_value(t, moved, true)
	testing.expect_value(t, invalid, false)
	testing.expect_value(t, found, true)
	testing.expect_value(t, position, Vec2{5, 5})
}

@(test)
xpbd_solver_can_be_rebuilt_after_an_arena_reset :: proc(t: ^testing.T) {
	// Given
	arena: Arena
	arena_init(&arena)
	defer arena_destroy(&arena)
	allocator := arena_allocator(&arena)
	solver: XPBD_Solver
	xpbd_solver_init(&solver, allocator)
	point := xpbd_body_add_point(&solver, {0, 0})
	xpbd_body_set_velocity(&solver, point, {10, 0})
	xpbd_solver_step(&solver, 1.0 / 60.0)

	// When
	arena_reset(&arena)
	xpbd_solver_init(&solver, allocator)
	point = xpbd_body_add_point(&solver, {0, 0})
	xpbd_solver_step(&solver, 1.0 / 60.0)

	// Then
	testing.expect_value(t, xpbd_body_vertex_count(&solver, point), 1)
	xpbd_solver_destroy(&solver)
}

Physics_Test_Tile :: enum {
	None,
	Solid,
}

@(private)
_xpbd_test_tile_is_solid :: proc(tile: Physics_Test_Tile) -> bool {
	return tile == .Solid
}

@(test)
xpbd_blob_keeps_its_ring_shape :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	solver.gravity = {0, 300}
	blob := xpbd_body_add_blob(&solver, {0, 0}, 20, 12)
	body, found := xpbd_solver_get_body(&solver, blob)
	testing.expect_value(t, found, true)
	testing.expect_value(t, body.particle_count, 13)

	// When
	for _ in 0 ..< 60 {
		xpbd_solver_step(&solver, 1.0 / 60.0)
	}

	// Then
	center_index := body.particle_start
	for index in 1 ..< body.particle_count {
		distance := _xpbd_test_distance(&solver, center_index, center_index + index)
		testing.expectf(t, distance > 15 && distance < 25, "blob radius %d is %v", index, distance)
	}
}

@(test)
xpbd_edge_collision_pushes_a_point_off_a_rope :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	xpbd_body_add_rope(&solver, {0, 0}, {10, 0}, 1, false)
	point := xpbd_body_add_point(&solver, {5, 1}, 1, 0, 1)

	// When
	xpbd_solver_collide_edges(&solver, restitution = 0.3, correction_factor = 0.5)

	// Then
	position, found := xpbd_body_particle_position(&solver, point, 0)
	testing.expect_value(t, found, true)
	testing.expectf(t, position.y > 1.5, "point should move off the rope, got %v", position)
}

@(test)
xpbd_blob_collision_stops_a_bullet_between_ring_particles :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	blob := xpbd_body_add_blob(&solver, {0, 0}, 26, 12)
	blob_body, blob_found := xpbd_solver_get_body(&solver, blob)
	testing.expect_value(t, blob_found, true)
	bullet := xpbd_body_add_point(&solver, {24, 7}, 0.25, 0, 6)
	xpbd_body_set_velocity(&solver, bullet, {0, -100})

	// When
	xpbd_solver_collide_blobs(&solver, restitution = 0.3, correction_factor = 0.5)

	// Then
	position, found := xpbd_body_particle_position(&solver, bullet, 0)
	testing.expect_value(t, found, true)
	distance := math.sqrt_f32(_collision_distance_squared(position))
	testing.expectf(t, distance > 26, "bullet is still inside the wheel, at %v", position)
	blob_center := solver.particles[blob_body.particle_start].position
	testing.expectf(
		t,
		abs(blob_center.y) > 0.1,
		"wheel should react to the bullet, center is %v",
		blob_center,
	)
}

@(test)
xpbd_blob_collision_pushes_a_blob_off_a_rope :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	rope := xpbd_body_add_rope(&solver, {-20, 0}, {20, 0}, 4, false)
	blob := xpbd_body_add_blob(&solver, {0, 0}, 10, 8)
	body, found := xpbd_solver_get_body(&solver, blob)
	rope_body, rope_found := xpbd_solver_get_body(&solver, rope)
	testing.expect_value(t, found, true)
	testing.expect_value(t, rope_found, true)

	// When
	xpbd_solver_collide_blobs(&solver, correction_factor = 0.5)

	// Then
	center := solver.particles[body.particle_start].position
	testing.expectf(t, abs(center.y) > 0.1, "blob should move off the rope, got %v", center)
	rope_moved := false
	for index in rope_body.particle_start ..< rope_body.particle_start + rope_body.particle_count {
		if abs(solver.particles[index].position.y) > 0.1 {
			rope_moved = true
		}
	}
	testing.expect(t, rope_moved, "the rope should move away from the blob")
}

@(test)
xpbd_edge_collision_separates_overlapping_blobs :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	first := xpbd_body_add_blob(&solver, {0, 0}, 26, 12)
	second := xpbd_body_add_blob(&solver, {40, 0}, 26, 12)
	first_body, first_found := xpbd_solver_get_body(&solver, first)
	second_body, second_found := xpbd_solver_get_body(&solver, second)
	testing.expect_value(t, first_found, true)
	testing.expect_value(t, second_found, true)

	// When
	for _ in 0 ..< 60 {
		xpbd_solver_step(&solver, 1.0 / 60.0)
		xpbd_solver_collide_blobs(&solver, restitution = 0.0, correction_factor = 0.2)
	}

	// Then
	first_center := solver.particles[first_body.particle_start].position
	second_center := solver.particles[second_body.particle_start].position
	distance := math.sqrt_f32(_collision_distance_squared(second_center - first_center))
	testing.expectf(t, distance > 50, "blob centers are still %v apart", distance)
}

@(test)
xpbd_tile_collision_pushes_a_particle_out_of_a_solid_tile :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Physics_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Physics_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, .Solid)
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	particle_index := _xpbd_solver_add_particle(&solver, {8, 8}, 1)

	// When
	xpbd_solver_collide_tiles(&solver, &world_map, _xpbd_test_tile_is_solid, 2)

	// Then
	position := solver.particles[particle_index].position
	testing.expect(t, position.x <= 0 || position.x >= 16 || position.y <= 0 || position.y >= 16)
}

@(test)
xpbd_tile_collision_applies_friction :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Physics_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Physics_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, .Solid)
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	particle_index := _xpbd_solver_add_particle(&solver, {8, 1}, 1)
	solver.particles[particle_index].velocity = {10, 0}

	// When
	xpbd_solver_collide_tiles(&solver, &world_map, _xpbd_test_tile_is_solid, 2, 0.5)

	// Then
	testing.expect(t, _xpbd_test_close(solver.particles[particle_index].velocity.x, 5, 0.001))
}

@(test)
xpbd_overlapping_blobs_do_not_explode :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	xpbd_body_add_blob(&solver, {0, 0}, 26, 12)
	xpbd_body_add_blob(&solver, {40, 0}, 26, 12)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 32, len(solver.particles))
	defer spatial_hash_destroy(&spatial_hash)

	// When
	for _ in 0 ..< 30 {
		xpbd_solver_step(&solver, 1.0 / 60.0)
		xpbd_solver_collide_particles(
			&solver,
			&spatial_hash,
			8,
			restitution = 0.3,
			correction_factor = 0.2,
		)
		xpbd_solver_collide_blobs(&solver, restitution = 0.3, correction_factor = 0.2)
		xpbd_solver_collide_edges(&solver, restitution = 0.3, correction_factor = 0.2)
	}

	// Then
	max_speed: f32 = 0
	for particle in solver.particles {
		speed := math.sqrt_f32(
			particle.velocity.x * particle.velocity.x + particle.velocity.y * particle.velocity.y,
		)
		max_speed = max(max_speed, speed)
	}
	testing.expectf(t, max_speed < 250, "overlapping blobs gained speed %v", max_speed)
}

@(test)
xpbd_particles_use_their_own_radii_for_contacts :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	first_particle := _xpbd_solver_add_particle(&solver, {0, 0}, 1, radius = 2)
	_xpbd_solver_add_body(&solver, first_particle, 0)
	second_particle := _xpbd_solver_add_particle(&solver, {4, 0}, 1, radius = 3)
	_xpbd_solver_add_body(&solver, second_particle, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	xpbd_solver_collide_particles(&solver, &spatial_hash, 3)

	// Then
	distance := _xpbd_test_distance(&solver, first_particle, second_particle)
	testing.expectf(t, _xpbd_test_close(distance, 5, 0.001), "distance was %v", distance)
}

@(test)
xpbd_body_translate_moves_every_particle :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	rope := xpbd_body_add_rope(&solver, {0, 0}, {10, 0}, 1, false)
	solver.particles[0].velocity = {10, 0}

	// When
	translated := xpbd_body_translate(&solver, rope, {5, 5})

	// Then
	first, first_found := xpbd_body_particle_position(&solver, rope, 0)
	second, second_found := xpbd_body_particle_position(&solver, rope, 1)
	testing.expect_value(t, translated, true)
	testing.expect_value(t, first_found, true)
	testing.expect_value(t, second_found, true)
	testing.expect_value(t, first, Vec2{5, 5})
	testing.expect_value(t, second, Vec2{15, 5})
	testing.expect_value(t, solver.particles[0].velocity, Vec2{})
}

@(test)
xpbd_particle_collision_separates_different_bodies :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	first_particle := _xpbd_solver_add_particle(&solver, {0, 0}, 1)
	_xpbd_solver_add_body(&solver, first_particle, 0)
	second_particle := _xpbd_solver_add_particle(&solver, {0.5, 0}, 1)
	_xpbd_solver_add_body(&solver, second_particle, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	xpbd_solver_collide_particles(&solver, &spatial_hash, 1)

	// Then
	distance := _xpbd_test_distance(&solver, first_particle, second_particle)
	testing.expectf(t, distance >= 1.999, "particles should be separated, got %v", distance)
}

@(test)
xpbd_particle_collision_pushes_from_a_pinned_particle :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	pinned := _xpbd_solver_add_particle(&solver, {0, 0}, 0)
	_xpbd_solver_add_body(&solver, pinned, 0)
	free := _xpbd_solver_add_particle(&solver, {0.5, 0}, 1)
	_xpbd_solver_add_body(&solver, free, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	xpbd_solver_collide_particles(&solver, &spatial_hash, 1)

	// Then
	testing.expect(t, _xpbd_test_close(solver.particles[pinned].position.x, 0, 0.0001))
	testing.expect(t, _xpbd_test_distance(&solver, pinned, free) >= 1.999)
}

@(test)
xpbd_particle_collision_changes_velocity :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	first_particle := _xpbd_solver_add_particle(&solver, {0, 0}, 1)
	_xpbd_solver_add_body(&solver, first_particle, 0)
	second_particle := _xpbd_solver_add_particle(&solver, {1, 0}, 1)
	_xpbd_solver_add_body(&solver, second_particle, 0)
	solver.particles[first_particle].velocity = {10, 0}
	solver.particles[second_particle].velocity = {-10, 0}
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	xpbd_solver_collide_particles(&solver, &spatial_hash, 1, restitution = 0.3)

	// Then
	testing.expect(t, _xpbd_test_close(solver.particles[first_particle].velocity.x, -3, 0.001))
	testing.expect(t, _xpbd_test_close(solver.particles[second_particle].velocity.x, 3, 0.001))
}

@(test)
xpbd_particle_collision_skips_same_body_by_default :: proc(t: ^testing.T) {
	// Given
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	first_particle := _xpbd_solver_add_particle(&solver, {0, 0}, 1)
	second_particle := _xpbd_solver_add_particle(&solver, {0.5, 0}, 1)
	_xpbd_solver_add_body(&solver, first_particle, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	xpbd_solver_collide_particles(&solver, &spatial_hash, 1)

	// Then
	distance := _xpbd_test_distance(&solver, first_particle, second_particle)
	testing.expectf(t, distance < 0.6, "same body particles should be ignored, got %v", distance)
}

@(test)
xpbd_zero_delta_time_leaves_the_solver_unchanged :: proc(t: ^testing.T) {
	// Given a rope with a moving particle
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	rope := xpbd_body_add_rope(&solver, {0, 0}, {10, 0}, 2, true)
	solver.particles[1].velocity = {50, 0}

	// When
	xpbd_solver_step(&solver, 0)

	// Then no position or velocity becomes NaN
	position, found := xpbd_body_particle_position(&solver, rope, 1)
	testing.expect_value(t, found, true)
	testing.expect_value(t, position, Vec2{5, 0})
	testing.expect_value(t, solver.particles[1].velocity, Vec2{50, 0})
}

@(test)
xpbd_pinned_particle_cannot_be_moved_by_position_set :: proc(t: ^testing.T) {
	// Given a cloth with a pinned top row
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	cloth := xpbd_body_add_cloth(&solver, {0, 0}, 2, 2, 10, true)

	// When the pinned anchor is moved
	moved := xpbd_body_set_particle_position(&solver, cloth, 0, {100, 100})

	// Then the move is rejected
	testing.expect_value(t, moved, false)
	position, found := xpbd_body_particle_position(&solver, cloth, 0)
	testing.expect_value(t, found, true)
	testing.expect_value(t, position, Vec2{0, 0})
}

@(test)
xpbd_blob_collision_conserves_momentum_for_unequal_blobs :: proc(t: ^testing.T) {
	// Given a small and a large blob moving toward each other
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	small := xpbd_body_add_blob(&solver, {0, 0}, 10, 6)
	large := xpbd_body_add_blob(&solver, {10, 0}, 20, 12)
	xpbd_body_set_velocity(&solver, small, {10, 0})
	xpbd_body_set_velocity(&solver, large, {-10, 0})
	before := _xpbd_test_total_momentum_x(&solver)

	// When
	xpbd_solver_collide_blobs(&solver, correction_factor = 0.5)

	// Then the impulse is split by mass, so total momentum does not change
	after := _xpbd_test_total_momentum_x(&solver)
	testing.expectf(
		t,
		abs(after - before) < 0.001,
		"momentum changed from %v to %v",
		before,
		after,
	)
}

@(test)
xpbd_blob_particles_are_not_resolved_by_the_particle_pass :: proc(t: ^testing.T) {
	// Given two overlapping blobs, which the blob pass owns
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	first := xpbd_body_add_blob(&solver, {0, 0}, 10, 6)
	second := xpbd_body_add_blob(&solver, {5, 0}, 10, 6)
	first_body, _ := xpbd_solver_get_body(&solver, first)
	second_body, _ := xpbd_solver_get_body(&solver, second)
	first_before := solver.particles[first_body.particle_start].position
	second_before := solver.particles[second_body.particle_start].position
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, len(solver.particles))
	defer spatial_hash_destroy(&spatial_hash)

	// When the particle pass runs
	xpbd_solver_collide_particles(&solver, &spatial_hash, 2)

	// Then the blob particles stay where they are
	testing.expect_value(t, solver.particles[first_body.particle_start].position, first_before)
	testing.expect_value(t, solver.particles[second_body.particle_start].position, second_before)
}

@(test)
xpbd_body_handle_unknown_is_rejected :: proc(t: ^testing.T) {
	// Given a solver with one live body
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	point := xpbd_body_add_point(&solver, {0, 0})

	// When three invalid handles are looked up
	_, none_found := xpbd_solver_get_body(&solver, XPBD_BODY_HANDLE_NONE)
	_, high_found := xpbd_solver_get_body(&solver, XPBD_Body_Handle{index = 99, generation = 0})
	_, zero_found := xpbd_solver_get_body(&solver, XPBD_Body_Handle{})

	// Then each lookup fails and the live handle still works
	testing.expect_value(t, none_found, false)
	testing.expect_value(t, high_found, false)
	testing.expect_value(t, zero_found, false)
	_, live_found := xpbd_solver_get_body(&solver, point)
	testing.expect_value(t, live_found, true)
}

@(test)
xpbd_solver_body_handle_matches_the_creation_handle :: proc(t: ^testing.T) {
	// Given a solver with one live body
	solver: XPBD_Solver
	xpbd_solver_init(&solver)
	defer xpbd_solver_destroy(&solver)
	point := xpbd_body_add_point(&solver, {0, 0})

	// When the handle is derived from the dense body index
	derived := xpbd_solver_body_handle(&solver, 0)
	missing := xpbd_solver_body_handle(&solver, 1)

	// Then the derived handle matches the creation handle
	testing.expect_value(t, derived, point)
	testing.expect_value(t, missing, XPBD_BODY_HANDLE_NONE)
}

@(private)
_xpbd_test_total_momentum_x :: proc(solver: ^XPBD_Solver) -> f32 {
	total: f32
	for particle in solver.particles {
		if particle.inverse_mass <= 0 {
			continue
		}
		total += particle.velocity.x / particle.inverse_mass
	}
	return total
}
