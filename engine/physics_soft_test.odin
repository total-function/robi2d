#+build !js
package engine

import "core:math"
import "core:testing"

@(private)
_xpbd_test_distance :: proc(solver: ^Physics_World, index_a, index_b: int) -> f32 {
	delta := solver.particles[index_b].position - solver.particles[index_a].position
	return math.sqrt_f32(delta.x * delta.x + delta.y * delta.y)
}

@(private)
_xpbd_test_close :: proc(a, b, tolerance: f32) -> bool {
	return abs(a - b) <= tolerance
}

// _xpbd_test_shape_error measures how far each free particle is from its rest
// radius around the body center. Translation and rotation do not count.
@(private)
_xpbd_test_shape_error :: proc(solver: ^Physics_World, body: ^Soft_Body) -> f32 {
	current_center: Vec2
	rest_center: Vec2
	count: f32
	particle_end := body.particle_start + body.particle_count
	for index in body.particle_start ..< particle_end {
		particle := solver.particles[index]
		if particle.inverse_mass <= 0 {
			continue
		}
		current_center += particle.position
		rest_center += particle.rest_position
		count += 1
	}
	if count == 0 {
		return 0
	}
	current_center /= count
	rest_center /= count

	error: f32
	for index in body.particle_start ..< particle_end {
		particle := solver.particles[index]
		if particle.inverse_mass <= 0 {
			continue
		}
		current_radius := math.sqrt_f32(
			_collision_distance_squared(particle.position - current_center),
		)
		rest_radius := math.sqrt_f32(
			_collision_distance_squared(particle.rest_position - rest_center),
		)
		difference := current_radius - rest_radius
		error += difference * difference
	}
	return error
}

@(test)
xpbd_rope_keeps_its_rest_length :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	rope := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Pinned)
	body, found := physics_soft_get(&solver, rope)
	testing.expect_value(t, found, true)

	// When
	for _ in 0 ..< 10 {
		physics_world_step(&solver, 1.0 / 60.0)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	solver.gravity = {0, 300}
	rope := physics_soft_add_rope(&solver, {0, 0}, {0, 30}, 3, .Pinned)
	body, found := physics_soft_get(&solver, rope)
	testing.expect_value(t, found, true)

	// When
	for _ in 0 ..< 120 {
		physics_world_step(&solver, 1.0 / 60.0)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	solver.gravity = {0, 300}
	cloth := physics_soft_add_cloth(&solver, {0, 0}, 3, 3, 10, .Pinned)
	body, found := physics_soft_get(&solver, cloth)
	testing.expect_value(t, found, true)

	// When
	for _ in 0 ..< 120 {
		physics_world_step(&solver, 1.0 / 60.0)
	}

	// Then
	for column in 0 ..< 3 {
		position, position_found := physics_soft_particle_position(&solver, cloth, column)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	solver.substeps = 1
	solver.soft_iterations = 20
	particle_a := _xpbd_solver_add_particle(&solver, {0, 0}, 1)
	particle_b := _xpbd_solver_add_particle(&solver, {10, 0}, 1)
	particle_c := _xpbd_solver_add_particle(&solver, {0, 10}, 1)
	_xpbd_solver_add_area_constraint(&solver, particle_a, particle_b, particle_c, 50, 0)
	solver.particles[particle_c].position = {0, 20}
	solver.particles[particle_c].previous = {0, 20}

	// When
	physics_world_step(&solver, 1.0 / 60.0)

	// Then
	area := _xpbd_triangle_area(
		solver.particles[particle_a].position,
		solver.particles[particle_b].position,
		solver.particles[particle_c].position,
	)
	testing.expectf(t, area > 40 && area < 60, "area should return near 50, got %v", area)
}

@(test)
physics_soft_particle_position_rejects_bad_indices :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	rope := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free)

	// When
	_, found_negative := physics_soft_particle_position(&solver, rope, -1)
	_, found_high := physics_soft_particle_position(&solver, rope, 2)

	// Then
	testing.expect_value(t, found_negative, false)
	testing.expect_value(t, found_high, false)
}

@(test)
xpbd_point_body_moves_with_velocity :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	point := physics_soft_add_point(&solver, {0, 0})
	testing.expect_value(t, physics_soft_vertex_count(&solver, point), 1)
	physics_soft_set_velocity(&solver, point, {10, 0})

	// When
	physics_world_step(&solver, 1.0 / 60.0)

	// Then
	position, found := physics_soft_particle_position(&solver, point, 0)
	testing.expect_value(t, found, true)
	testing.expectf(t, position.x > 0, "point should move, got %v", position)
}

@(test)
xpbd_point_body_can_ignore_gravity :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	solver.gravity = {0, 300}
	point := physics_soft_add_point(&solver, {0, 0}, 1, 0)

	// When
	physics_world_step(&solver, 1.0 / 60.0)

	// Then
	position, found := physics_soft_particle_position(&solver, point, 0)
	testing.expect_value(t, found, true)
	testing.expect(t, _xpbd_test_close(position.y, 0, 0.0001))
}

@(test)
xpbd_body_can_move_one_particle :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	point := physics_soft_add_point(&solver, {0, 0})

	// When
	moved := physics_soft_set_particle_position(&solver, point, 0, {5, 5})
	invalid := physics_soft_set_particle_position(&solver, point, 1, {5, 5})

	// Then
	position, found := physics_soft_particle_position(&solver, point, 0)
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
	solver: Physics_World
	physics_world_init(&solver, allocator)
	point := physics_soft_add_point(&solver, {0, 0})
	physics_soft_set_velocity(&solver, point, {10, 0})
	physics_world_step(&solver, 1.0 / 60.0)

	// When
	arena_reset(&arena)
	physics_world_init(&solver, allocator)
	point = physics_soft_add_point(&solver, {0, 0})
	physics_world_step(&solver, 1.0 / 60.0)

	// Then
	testing.expect_value(t, physics_soft_vertex_count(&solver, point), 1)
	physics_world_destroy(&solver)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	solver.gravity = {0, 300}
	blob := physics_soft_add_blob(&solver, {0, 0}, 20, 12)
	body, found := physics_soft_get(&solver, blob)
	testing.expect_value(t, found, true)
	testing.expect_value(t, body.particle_count, 13)

	// When
	for _ in 0 ..< 60 {
		physics_world_step(&solver, 1.0 / 60.0)
	}

	// Then
	center_index := body.particle_start
	for index in 1 ..< body.particle_count {
		distance := _xpbd_test_distance(&solver, center_index, center_index + index)
		testing.expectf(t, distance > 15 && distance < 25, "blob radius %d is %v", index, distance)
	}
}

@(test)
xpbd_shape_matching_reduces_shape_error :: proc(t: ^testing.T) {
	// Given a blob with one ring particle pulled out of shape
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	blob := physics_soft_add_blob(&solver, {0, 0}, 20, 12)
	body, found := physics_soft_get(&solver, blob)
	testing.expect_value(t, found, true)
	testing.expect(t, physics_soft_set_shape_stiffness(&solver, blob, 1))
	solver.particles[body.particle_start + 2].position += {12, 0}
	before := _xpbd_test_shape_error(&solver, body)

	// When
	_xpbd_solver_solve_shape_matching(&solver, body)

	// Then the shape error drops
	after := _xpbd_test_shape_error(&solver, body)
	testing.expectf(t, after < before, "shape error went from %v to %v", before, after)
}

@(test)
xpbd_shape_matching_keeps_a_pinned_particle :: proc(t: ^testing.T) {
	// Given a blob with one pinned ring particle and another pulled out of shape
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	blob := physics_soft_add_blob(&solver, {0, 0}, 20, 12)
	body, found := physics_soft_get(&solver, blob)
	testing.expect_value(t, found, true)
	testing.expect(t, physics_soft_set_shape_stiffness(&solver, blob, 1))
	pinned_index := body.particle_start + 1
	solver.particles[pinned_index].inverse_mass = 0
	pinned_before := solver.particles[pinned_index].position
	solver.particles[body.particle_start + 2].position += {12, 0}

	// When
	_xpbd_solver_solve_shape_matching(&solver, body)

	// Then the pinned particle did not move
	testing.expect_value(t, solver.particles[pinned_index].position, pinned_before)
}

@(test)
xpbd_shape_matching_keeps_a_blob_shape_under_gravity :: proc(t: ^testing.T) {
	// Given a stiff blob with gravity and no floor
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	solver.gravity = {0, 300}
	blob := physics_soft_add_blob(&solver, {0, 0}, 20, 12)
	body, found := physics_soft_get(&solver, blob)
	testing.expect_value(t, found, true)
	testing.expect(t, physics_soft_set_shape_stiffness(&solver, blob, 1))

	// When
	for _ in 0 ..< 120 {
		physics_world_step(&solver, 1.0 / 60.0)
	}

	// Then the ring keeps its rest radii while the body falls
	error := _xpbd_test_shape_error(&solver, body)
	testing.expectf(t, error < 1, "shape error under gravity is %v", error)
	testing.expectf(t, solver.particles[body.particle_start].position.y > 10, "blob did not fall")
}

@(test)
xpbd_edge_collision_pushes_a_point_off_a_rope :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free)
	point := physics_soft_add_point(&solver, {5, 1}, 1, 0, 1)

	// When
	physics_collide_edges(&solver, restitution = 0.3, correction_factor = 0.5)

	// Then
	position, found := physics_soft_particle_position(&solver, point, 0)
	testing.expect_value(t, found, true)
	testing.expectf(t, position.y > 1.5, "point should move off the rope, got %v", position)
}

@(test)
xpbd_blob_collision_stops_a_bullet_between_ring_particles :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	blob := physics_soft_add_blob(&solver, {0, 0}, 26, 12)
	blob_body, blob_found := physics_soft_get(&solver, blob)
	testing.expect_value(t, blob_found, true)
	bullet := physics_soft_add_point(&solver, {24, 7}, 0.25, 0, 6)
	physics_soft_set_velocity(&solver, bullet, {0, -100})

	// When
	physics_collide_blobs(&solver, restitution = 0.3, correction_factor = 0.5)

	// Then
	position, found := physics_soft_particle_position(&solver, bullet, 0)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	rope := physics_soft_add_rope(&solver, {-20, 0}, {20, 0}, 4, .Free)
	blob := physics_soft_add_blob(&solver, {0, 0}, 10, 8)
	body, found := physics_soft_get(&solver, blob)
	rope_body, rope_found := physics_soft_get(&solver, rope)
	testing.expect_value(t, found, true)
	testing.expect_value(t, rope_found, true)

	// When
	physics_collide_blobs(&solver, correction_factor = 0.5)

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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first := physics_soft_add_blob(&solver, {0, 0}, 26, 12)
	second := physics_soft_add_blob(&solver, {40, 0}, 26, 12)
	first_body, first_found := physics_soft_get(&solver, first)
	second_body, second_found := physics_soft_get(&solver, second)
	testing.expect_value(t, first_found, true)
	testing.expect_value(t, second_found, true)

	// When
	for _ in 0 ..< 60 {
		physics_world_step(&solver, 1.0 / 60.0)
		physics_collide_blobs(&solver, restitution = 0.0, correction_factor = 0.2)
	}

	// Then
	first_center := solver.particles[first_body.particle_start].position
	second_center := solver.particles[second_body.particle_start].position
	distance := math.sqrt_f32(_collision_distance_squared(second_center - first_center))
	testing.expectf(t, distance > 50, "blob centers are still %v apart", distance)
}

@(test)
xpbd_blob_edge_contacts_report_and_separate :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first := physics_soft_add_blob(&solver, {0, 0}, 26, 12)
	second := physics_soft_add_blob(&solver, {40, 0}, 26, 12)
	first_body, first_found := physics_soft_get(&solver, first)
	second_body, second_found := physics_soft_get(&solver, second)
	testing.expect_value(t, first_found, true)
	testing.expect_value(t, second_found, true)
	before := _xpbd_solver_body_center(&solver, 0)
	before_distance := _collision_distance_squared(_xpbd_solver_body_center(&solver, 1) - before)

	// When
	contact_count := _xpbd_solver_collide_blob_blob(
		&solver,
		first_body,
		second_body,
		before,
		_xpbd_solver_body_center(&solver, 1),
		0,
		0.5,
	)

	// Then
	after_distance := _collision_distance_squared(
		_xpbd_solver_body_center(&solver, 1) - _xpbd_solver_body_center(&solver, 0),
	)
	testing.expectf(t, contact_count > 0, "expected an edge contact, got none")
	testing.expectf(
		t,
		after_distance > before_distance,
		"blobs did not separate: %v then %v",
		before_distance,
		after_distance,
	)
}

@(test)
xpbd_blob_edge_contacts_ignore_a_collapsed_ring :: proc(t: ^testing.T) {
	// Given two blobs whose bounding circles overlap, but whose second ring is
	// collapsed toward its center, so the outlines cannot touch.
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first := physics_soft_add_blob(&solver, {0, 0}, 26, 12)
	second := physics_soft_add_blob(&solver, {40, 0}, 26, 12)
	first_body, first_found := physics_soft_get(&solver, first)
	second_body, second_found := physics_soft_get(&solver, second)
	testing.expect_value(t, first_found, true)
	testing.expect_value(t, second_found, true)
	center := solver.particles[second_body.particle_start].position
	for index in second_body.particle_start + 1 ..< second_body.particle_start + second_body.particle_count {
		solver.particles[index].position =
			center + (solver.particles[index].position - center) * 0.2
	}
	before := _xpbd_solver_body_center(&solver, 1)

	// When
	contact_count := _xpbd_solver_collide_blob_blob(
		&solver,
		first_body,
		second_body,
		_xpbd_solver_body_center(&solver, 0),
		before,
		0,
		0.5,
	)

	// Then the circle must not push when the outlines are apart.
	after := _xpbd_solver_body_center(&solver, 1)
	testing.expect_value(t, contact_count, 0)
	testing.expectf(t, _xpbd_test_close(after.x, before.x, 0.0001), "blob moved to %v", after)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	particle_index := _xpbd_solver_add_particle(&solver, {8, 8}, 1)

	// When
	physics_collide_tiles(&solver, &world_map, _xpbd_test_tile_is_solid, 2)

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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	particle_index := _xpbd_solver_add_particle(&solver, {8, 1}, 1)
	solver.particles[particle_index].velocity = {10, 0}

	// When
	physics_collide_tiles(&solver, &world_map, _xpbd_test_tile_is_solid, 2, 0.5)

	// Then
	testing.expect(t, _xpbd_test_close(solver.particles[particle_index].velocity.x, 5, 0.001))
}

@(test)
xpbd_overlapping_blobs_do_not_explode :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	physics_soft_add_blob(&solver, {0, 0}, 26, 12)
	physics_soft_add_blob(&solver, {40, 0}, 26, 12)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 32, len(solver.particles))
	defer spatial_hash_destroy(&spatial_hash)

	// When
	for _ in 0 ..< 30 {
		physics_world_step(&solver, 1.0 / 60.0)
		physics_collide_particles(
			&solver,
			&spatial_hash,
			8,
			restitution = 0.3,
			correction_factor = 0.2,
		)
		physics_collide_blobs(&solver, restitution = 0.3, correction_factor = 0.2)
		physics_collide_edges(&solver, restitution = 0.3, correction_factor = 0.2)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first_particle := _xpbd_solver_add_particle(&solver, {0, 0}, 1, radius = 2)
	_xpbd_solver_add_body(&solver, first_particle, 0)
	second_particle := _xpbd_solver_add_particle(&solver, {4, 0}, 1, radius = 3)
	_xpbd_solver_add_body(&solver, second_particle, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	physics_collide_particles(&solver, &spatial_hash, 3)

	// Then
	distance := _xpbd_test_distance(&solver, first_particle, second_particle)
	testing.expectf(
		t,
		_xpbd_test_close(distance, 5 - _XPBD_CONTACT_SLOP, 0.001),
		"distance was %v",
		distance,
	)
}

@(test)
physics_soft_translate_moves_every_particle :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	rope := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free)
	solver.particles[0].velocity = {10, 0}

	// When
	translated := physics_soft_translate(&solver, rope, {5, 5})

	// Then
	first, first_found := physics_soft_particle_position(&solver, rope, 0)
	second, second_found := physics_soft_particle_position(&solver, rope, 1)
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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first_particle := _xpbd_solver_add_particle(&solver, {0, 0}, 1)
	_xpbd_solver_add_body(&solver, first_particle, 0)
	second_particle := _xpbd_solver_add_particle(&solver, {0.5, 0}, 1)
	_xpbd_solver_add_body(&solver, second_particle, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	physics_collide_particles(&solver, &spatial_hash, 1)

	// Then
	distance := _xpbd_test_distance(&solver, first_particle, second_particle)
	testing.expectf(t, distance >= 1.98, "particles should be separated, got %v", distance)
}

@(test)
xpbd_particle_collision_pushes_from_a_pinned_particle :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	pinned := _xpbd_solver_add_particle(&solver, {0, 0}, 0)
	_xpbd_solver_add_body(&solver, pinned, 0)
	free := _xpbd_solver_add_particle(&solver, {0.5, 0}, 1)
	_xpbd_solver_add_body(&solver, free, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	physics_collide_particles(&solver, &spatial_hash, 1)

	// Then
	testing.expect(t, _xpbd_test_close(solver.particles[pinned].position.x, 0, 0.0001))
	testing.expect(t, _xpbd_test_distance(&solver, pinned, free) >= 1.98)
}

@(test)
xpbd_particle_collision_changes_velocity :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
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
	physics_collide_particles(&solver, &spatial_hash, 1, restitution = 0.3)

	// Then
	testing.expect(t, _xpbd_test_close(solver.particles[first_particle].velocity.x, -3, 0.001))
	testing.expect(t, _xpbd_test_close(solver.particles[second_particle].velocity.x, 3, 0.001))
}

@(test)
xpbd_particle_collision_skips_same_body_by_default :: proc(t: ^testing.T) {
	// Given
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first_particle := _xpbd_solver_add_particle(&solver, {0, 0}, 1)
	second_particle := _xpbd_solver_add_particle(&solver, {0.5, 0}, 1)
	_xpbd_solver_add_body(&solver, first_particle, 0)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	physics_collide_particles(&solver, &spatial_hash, 1)

	// Then
	distance := _xpbd_test_distance(&solver, first_particle, second_particle)
	testing.expectf(t, distance < 0.6, "same body particles should be ignored, got %v", distance)
}

@(test)
xpbd_zero_delta_time_leaves_the_solver_unchanged :: proc(t: ^testing.T) {
	// Given a rope with a moving particle
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	rope := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 2, .Pinned)
	solver.particles[1].velocity = {50, 0}

	// When
	physics_world_step(&solver, 0)

	// Then no position or velocity becomes NaN
	position, found := physics_soft_particle_position(&solver, rope, 1)
	testing.expect_value(t, found, true)
	testing.expect_value(t, position, Vec2{5, 0})
	testing.expect_value(t, solver.particles[1].velocity, Vec2{50, 0})
}

@(test)
xpbd_pinned_particle_cannot_be_moved_by_position_set :: proc(t: ^testing.T) {
	// Given a cloth with a pinned top row
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	cloth := physics_soft_add_cloth(&solver, {0, 0}, 2, 2, 10, .Pinned)

	// When the pinned anchor is moved
	moved := physics_soft_set_particle_position(&solver, cloth, 0, {100, 100})

	// Then the move is rejected
	testing.expect_value(t, moved, false)
	position, found := physics_soft_particle_position(&solver, cloth, 0)
	testing.expect_value(t, found, true)
	testing.expect_value(t, position, Vec2{0, 0})
}

@(test)
xpbd_blob_collision_conserves_momentum_for_unequal_blobs :: proc(t: ^testing.T) {
	// Given a small and a large blob moving toward each other
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	small := physics_soft_add_blob(&solver, {0, 0}, 10, 6)
	large := physics_soft_add_blob(&solver, {10, 0}, 20, 12)
	physics_soft_set_velocity(&solver, small, {10, 0})
	physics_soft_set_velocity(&solver, large, {-10, 0})
	before := _xpbd_test_total_momentum_x(&solver)

	// When
	physics_collide_blobs(&solver, correction_factor = 0.5)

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
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first := physics_soft_add_blob(&solver, {0, 0}, 10, 6)
	second := physics_soft_add_blob(&solver, {5, 0}, 10, 6)
	first_body, _ := physics_soft_get(&solver, first)
	second_body, _ := physics_soft_get(&solver, second)
	first_before := solver.particles[first_body.particle_start].position
	second_before := solver.particles[second_body.particle_start].position
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, len(solver.particles))
	defer spatial_hash_destroy(&spatial_hash)

	// When the particle pass runs
	physics_collide_particles(&solver, &spatial_hash, 2)

	// Then the blob particles stay where they are
	testing.expect_value(t, solver.particles[first_body.particle_start].position, first_before)
	testing.expect_value(t, solver.particles[second_body.particle_start].position, second_before)
}

@(test)
xpbd_body_handle_unknown_is_rejected :: proc(t: ^testing.T) {
	// Given a solver with one live body
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	point := physics_soft_add_point(&solver, {0, 0})

	// When three invalid handles are looked up
	_, none_found := physics_soft_get(&solver, SOFT_BODY_HANDLE_NONE)
	_, high_found := physics_soft_get(&solver, Soft_Body_Handle{index = 99, generation = 0})
	_, zero_found := physics_soft_get(&solver, Soft_Body_Handle{})

	// Then each lookup fails and the live handle still works
	testing.expect_value(t, none_found, false)
	testing.expect_value(t, high_found, false)
	testing.expect_value(t, zero_found, false)
	_, live_found := physics_soft_get(&solver, point)
	testing.expect_value(t, live_found, true)
}

@(test)
physics_soft_handle_matches_the_creation_handle :: proc(t: ^testing.T) {
	// Given a solver with one live body
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	point := physics_soft_add_point(&solver, {0, 0})

	// When the handle is derived from the dense body index
	derived := physics_soft_handle(&solver, 0)
	missing := physics_soft_handle(&solver, 1)

	// Then the derived handle matches the creation handle
	testing.expect_value(t, derived, point)
	testing.expect_value(t, missing, SOFT_BODY_HANDLE_NONE)
}

@(private)
_xpbd_test_body_ranges_are_valid :: proc(t: ^testing.T, solver: ^Physics_World) {
	for body, body_index in solver.soft_bodies {
		particle_end := body.particle_start + body.particle_count
		constraint_end := body.constraint_start + body.constraint_count
		edge_end := body.edge_start + body.edge_count
		testing.expectf(
			t,
			body.particle_start >= 0 && particle_end <= len(solver.particles),
			"body %d particle range is invalid",
			body_index,
		)
		testing.expectf(
			t,
			body.constraint_start >= 0 && constraint_end <= len(solver.constraints),
			"body %d constraint range is invalid",
			body_index,
		)
		testing.expectf(
			t,
			body.edge_start >= 0 && edge_end <= len(solver.edges),
			"body %d edge range is invalid",
			body_index,
		)
		if body.particle_start < 0 || particle_end > len(solver.particles) {
			continue
		}
		for index in body.particle_start ..< particle_end {
			testing.expect_value(t, solver.particles[index].body_index, body_index)
		}
		for index in body.constraint_start ..< constraint_end {
			constraint := solver.constraints[index]
			testing.expectf(
				t,
				constraint.a >= body.particle_start && constraint.a < particle_end,
				"body %d constraint %d has a bad first index",
				body_index,
				index,
			)
			testing.expectf(
				t,
				constraint.b >= body.particle_start && constraint.b < particle_end,
				"body %d constraint %d has a bad second index",
				body_index,
				index,
			)
			if constraint.kind == .Area {
				testing.expectf(
					t,
					constraint.c >= body.particle_start && constraint.c < particle_end,
					"body %d area constraint %d has a bad third index",
					body_index,
					index,
				)
			}
		}
		for index in body.edge_start ..< edge_end {
			edge := solver.edges[index]
			testing.expectf(
				t,
				edge.a >= body.particle_start && edge.a < particle_end,
				"body %d edge %d has a bad first index",
				body_index,
				index,
			)
			testing.expectf(
				t,
				edge.b >= body.particle_start && edge.b < particle_end,
				"body %d edge %d has a bad second index",
				body_index,
				index,
			)
		}
	}
}

@(test)
xpbd_removed_body_handle_is_stale :: proc(t: ^testing.T) {
	// Given a live rope body
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	rope := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free)

	// When the body is removed
	removed := physics_soft_remove(&solver, rope)

	// Then the old handle no longer finds a body
	_, found := physics_soft_get(&solver, rope)
	testing.expect_value(t, removed, true)
	testing.expect_value(t, found, false)
}

@(test)
xpbd_removing_the_middle_body_keeps_the_others_valid :: proc(t: ^testing.T) {
	// Given three ropes with known particle positions
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free)
	middle := physics_soft_add_rope(&solver, {20, 0}, {40, 0}, 2, .Free)
	last := physics_soft_add_rope(&solver, {50, 0}, {80, 0}, 3, .Free)
	first_before, first_before_found := physics_soft_particle_position(&solver, first, 1)
	last_before, last_before_found := physics_soft_particle_position(&solver, last, 3)
	testing.expect_value(t, first_before_found, true)
	testing.expect_value(t, last_before_found, true)

	// When the middle body is removed
	removed := physics_soft_remove(&solver, middle)

	// Then the remaining bodies stay valid and their positions do not move
	testing.expect_value(t, removed, true)
	testing.expect_value(t, len(solver.soft_bodies), 2)
	_xpbd_test_body_ranges_are_valid(t, &solver)
	_, middle_found := physics_soft_get(&solver, middle)
	testing.expect_value(t, middle_found, false)
	first_after, first_after_found := physics_soft_particle_position(&solver, first, 1)
	last_after, last_after_found := physics_soft_particle_position(&solver, last, 3)
	testing.expect_value(t, first_after_found, true)
	testing.expect_value(t, last_after_found, true)
	testing.expect_value(t, first_after, first_before)
	testing.expect_value(t, last_after, last_before)
}

@(test)
physics_soft_remove_handles_first_middle_and_last :: proc(t: ^testing.T) {
	// Given three bodies at the start, middle, and end of the body list
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free)
	middle := physics_soft_add_blob(&solver, {20, 0}, 10, 8)
	last := physics_soft_add_point(&solver, {40, 0})

	// When each body is removed in turn
	removed_first := physics_soft_remove(&solver, first)
	removed_middle := physics_soft_remove(&solver, middle)
	removed_last := physics_soft_remove(&solver, last)

	// Then every removal succeeds and the solver is empty
	testing.expect_value(t, removed_first, true)
	testing.expect_value(t, removed_middle, true)
	testing.expect_value(t, removed_last, true)
	testing.expect_value(t, len(solver.soft_bodies), 0)
	testing.expect_value(t, len(solver.particles), 0)
	testing.expect_value(t, len(solver.constraints), 0)
	testing.expect_value(t, len(solver.edges), 0)
}

@(test)
physics_soft_remove_rejects_a_repeated_removal :: proc(t: ^testing.T) {
	// Given a removed rope body
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	rope := physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free)
	first_removed := physics_soft_remove(&solver, rope)

	// When the same handle is removed again
	second_removed := physics_soft_remove(&solver, rope)

	// Then the first removal succeeds and the repeat returns false
	testing.expect_value(t, first_removed, true)
	testing.expect_value(t, second_removed, false)
}

@(test)
physics_soft_remove_reuses_the_slot_for_a_new_body :: proc(t: ^testing.T) {
	// Given a removed point body
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	first := physics_soft_add_point(&solver, {0, 0})
	old_slot := first.index
	old_generation := first.generation
	physics_soft_remove(&solver, first)

	// When a new body is added
	second := physics_soft_add_point(&solver, {10, 0})

	// Then the slot is reused and the old handle stays stale
	testing.expect_value(t, second.index, old_slot)
	testing.expect(t, second.generation != old_generation, "slot generation did not change")
	_, old_found := physics_soft_get(&solver, first)
	_, new_found := physics_soft_get(&solver, second)
	testing.expect_value(t, old_found, false)
	testing.expect_value(t, new_found, true)
}

@(test)
physics_soft_remove_rejects_unknown_handles :: proc(t: ^testing.T) {
	// Given a solver with one live body
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	physics_soft_add_point(&solver, {0, 0})

	// When unknown handles are removed
	removed_none := physics_soft_remove(&solver, SOFT_BODY_HANDLE_NONE)
	removed_high := physics_soft_remove(&solver, Soft_Body_Handle{index = 99, generation = 1})
	removed_zero := physics_soft_remove(&solver, Soft_Body_Handle{})

	// Then each removal returns false and the live body stays
	testing.expect_value(t, removed_none, false)
	testing.expect_value(t, removed_high, false)
	testing.expect_value(t, removed_zero, false)
	testing.expect_value(t, len(solver.soft_bodies), 1)
}

@(test)
physics_soft_remove_shrinks_each_range_by_the_removed_counts :: proc(t: ^testing.T) {
	// Given a blob and a rope
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	blob := physics_soft_add_blob(&solver, {0, 0}, 20, 8)
	physics_soft_add_rope(&solver, {40, 0}, {50, 0}, 1, .Free)
	blob_body, blob_found := physics_soft_get(&solver, blob)
	testing.expect_value(t, blob_found, true)
	particle_count := blob_body.particle_count
	constraint_count := blob_body.constraint_count
	edge_count := blob_body.edge_count
	particles_before := len(solver.particles)
	constraints_before := len(solver.constraints)
	edges_before := len(solver.edges)
	bodies_before := len(solver.soft_bodies)

	// When the blob is removed
	removed := physics_soft_remove(&solver, blob)

	// Then each range shrinks by exactly the removed body's counts
	testing.expect_value(t, removed, true)
	testing.expect_value(t, len(solver.soft_bodies), bodies_before - 1)
	testing.expect_value(t, len(solver.particles), particles_before - particle_count)
	testing.expect_value(t, len(solver.constraints), constraints_before - constraint_count)
	testing.expect_value(t, len(solver.edges), edges_before - edge_count)
	_xpbd_test_body_ranges_are_valid(t, &solver)
}

@(test)
xpbd_solver_stays_finite_after_a_body_is_removed :: proc(t: ^testing.T) {
	// Given a blob, a rope, and a point body
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	solver.gravity = {0, 300}
	blob := physics_soft_add_blob(&solver, {0, 0}, 20, 8)
	physics_soft_add_rope(&solver, {-40, 0}, {40, 0}, 4, .Free)
	physics_soft_add_point(&solver, {10, 0})
	testing.expect_value(t, physics_soft_remove(&solver, blob), true)

	// When the solver steps and resolves contacts
	for _ in 0 ..< 30 {
		physics_world_step(&solver, 1.0 / 60.0)
		physics_collide_blobs(&solver, correction_factor = 0.2)
		physics_collide_edges(&solver, correction_factor = 0.2)
	}

	// Then every position and velocity stays finite
	for particle in solver.particles {
		testing.expect(t, !math.is_nan(particle.position.x))
		testing.expect(t, !math.is_nan(particle.position.y))
		testing.expect(t, !math.is_inf(particle.position.x))
		testing.expect(t, !math.is_inf(particle.position.y))
		testing.expect(t, !math.is_nan(particle.velocity.x))
		testing.expect(t, !math.is_nan(particle.velocity.y))
	}
}

@(test)
xpbd_solver_can_step_and_add_a_body_after_removing_everything :: proc(t: ^testing.T) {
	// Given three bodies
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	handles := [3]Soft_Body_Handle {
		physics_soft_add_rope(&solver, {0, 0}, {10, 0}, 1, .Free),
		physics_soft_add_blob(&solver, {20, 0}, 10, 8),
		physics_soft_add_point(&solver, {40, 0}),
	}

	// When every body is removed
	all_removed := true
	for handle in handles {
		if !physics_soft_remove(&solver, handle) {
			all_removed = false
		}
	}

	// Then the solver is empty, steps safely, and accepts a new body
	testing.expect_value(t, all_removed, true)
	testing.expect_value(t, len(solver.soft_bodies), 0)
	testing.expect_value(t, len(solver.particles), 0)
	physics_world_step(&solver, 1.0 / 60.0)
	new_body := physics_soft_add_point(&solver, {5, 5})
	_, new_found := physics_soft_get(&solver, new_body)
	testing.expect_value(t, new_found, true)
	physics_world_step(&solver, 1.0 / 60.0)
	_, position_found := physics_soft_particle_position(&solver, new_body, 0)
	testing.expect_value(t, position_found, true)
}

@(private)
_xpbd_test_total_momentum_x :: proc(solver: ^Physics_World) -> f32 {
	total: f32
	for particle in solver.particles {
		if particle.inverse_mass <= 0 {
			continue
		}
		total += particle.velocity.x / particle.inverse_mass
	}
	return total
}

@(test)
xpbd_resting_contact_settles_without_jitter :: proc(t: ^testing.T) {
	// Given a pinned floor and a free particle above it under gravity
	solver: Physics_World
	physics_world_init(&solver)
	defer physics_world_destroy(&solver)
	floor := _xpbd_solver_add_particle(&solver, {0, 10}, 0, radius = 5)
	_xpbd_solver_add_body(&solver, floor, 0)
	free := _xpbd_solver_add_particle(&solver, {0, 1}, 1, radius = 5)
	_xpbd_solver_add_body(&solver, free, 0)
	solver.gravity = {0, 500}
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 16, 8)
	defer spatial_hash_destroy(&spatial_hash)

	// When the pair runs for three seconds
	last_y := solver.particles[free].position.y
	max_step_move: f32
	for step in 0 ..< 180 {
		physics_world_step(&solver, 1.0 / 60.0)
		physics_collide_particles(
			&solver,
			&spatial_hash,
			5,
			restitution = 0.2,
			correction_factor = 0.2,
		)
		move := abs(solver.particles[free].position.y - last_y)
		if step >= 150 {
			max_step_move = max(max_step_move, move)
		}
		last_y = solver.particles[free].position.y
	}

	// Then it rests on the floor without sinking or oscillating
	distance := _xpbd_test_distance(&solver, floor, free)
	testing.expectf(t, distance > 9.9, "particle sank into the floor, distance %v", distance)
	testing.expectf(
		t,
		max_step_move < 0.05,
		"resting particle moved %v in one step",
		max_step_move,
	)
	testing.expect(t, len(solver.soft_contact_cache) == 1, "expected one cached contact")
}

@(test)
xpbd_particle_interpolation_clamps_alpha :: proc(t: ^testing.T) {
	// Given a particle that moved from {10, 20} to {30, 40}
	particle := Physics_Particle {
		step_start = {10, 20},
		position   = {30, 40},
	}

	// When alpha is below zero, inside the step, and above one
	before := physics_particle_interpolated_position(particle, -1)
	middle := physics_particle_interpolated_position(particle, 0.5)
	after := physics_particle_interpolated_position(particle, 2)

	// Then the result stays within the two positions
	testing.expect_value(t, before, Vec2{10, 20})
	testing.expect_value(t, middle, Vec2{20, 30})
	testing.expect_value(t, after, Vec2{30, 40})
}

@(test)
physics_step_runs_soft_contacts :: proc(t: ^testing.T) {
	// Given two overlapping point bodies and no manual contact call.
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}
	world.substeps = 1
	a := physics_soft_add_point(&world, {0, 0}, 1, 0, 2)
	b := physics_soft_add_point(&world, {1, 0}, 1, 0, 2)

	// When
	physics_world_step(&world, 1.0 / 60.0)

	// Then
	position_a, found_a := physics_soft_particle_position(&world, a, 0)
	position_b, found_b := physics_soft_particle_position(&world, b, 0)
	testing.expect(t, found_a && found_b)
	testing.expectf(
		t,
		vec_distance(position_a, position_b) > 3.5,
		"step separates the points: %v",
		vec_distance(position_a, position_b),
	)
}

@(test)
soft_cloth_sleeps_and_wakes_on_move :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}
	cloth := physics_soft_add_cloth(&world, {-35, -70}, 5, 4, 14, .Pinned)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}
	body, found := physics_soft_get(&world, cloth)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expect(t, body.sleeping, "the settled cloth sleeps")

	testing.expect(t, physics_soft_set_particle_position(&world, cloth, 5, {5, 0}))
	testing.expect(t, !body.sleeping, "moving a particle wakes the cloth")
}

@(test)
soft_sleeping_cloth_wakes_on_contact :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	cloth := physics_soft_add_cloth(&world, {-35, -70}, 5, 4, 14, .Free)
	box_points := []Vec2{{-60, -30}, {60, -30}, {60, 30}, {-60, 30}}
	_ = physics_rigid_add_polygon(&world, {0, 20}, box_points, 1, .Static, 0.5)

	for _ in 0 ..< 300 {
		physics_world_step(&world, 1.0 / 60.0)
	}
	body, found := physics_soft_get(&world, cloth)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expect(t, body.sleeping, "the cloth rests and sleeps")

	point := physics_soft_add_point(&world, {0, -120}, 1, 1, 4)
	physics_soft_set_velocity(&world, point, {0, 300})

	for _ in 0 ..< 120 {
		physics_world_step(&world, 1.0 / 60.0)
		if !body.sleeping {
			break
		}
	}
	testing.expect(t, !body.sleeping, "a moving particle wakes the cloth")
}

@(test)
soft_self_collision_separates_folded_rows :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}
	cloth := physics_soft_add_cloth(&world, {0, 0}, 4, 4, 10, .Free)
	body, found := physics_soft_get(&world, cloth)
	testing.expect(t, found)
	if !found {
		return
	}

	for row in 0 ..< 4 {
		for column in 0 ..< 4 {
			index := body.particle_start + row * 4 + column
			world.particles[index].position = {f32(column) * 10, f32(row)}
			world.particles[index].previous = world.particles[index].position
		}
	}

	physics_collide_edges(&world, correction_factor = 1, self_collision = true)

	row_0 := world.particles[body.particle_start].position.y
	row_1 := world.particles[body.particle_start + 4].position.y
	testing.expectf(t, row_1 - row_0 > 2.5, "folded rows separate: %v", row_1 - row_0)
	testing.expect(t, row_1 == row_1, "self collision stays finite")
}

@(test)
soft_parallel_edges_use_the_manifold :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}

	first := physics_soft_add_rope(&world, {-40, 0}, {40, 0}, 5, .Free)
	second := physics_soft_add_rope(&world, {-40, 3}, {40, 3}, 5, .Free)
	first_body, first_found := physics_soft_get(&world, first)
	second_body, second_found := physics_soft_get(&world, second)
	testing.expect(t, first_found && second_found)
	if !first_found || !second_found {
		return
	}

	before_a := world.particles[first_body.particle_start + 2].position.y
	before_b := world.particles[second_body.particle_start + 2].position.y
	physics_collide_edges(&world, correction_factor = 1)
	after_a := world.particles[first_body.particle_start + 2].position.y
	after_b := world.particles[second_body.particle_start + 2].position.y

	testing.expectf(
		t,
		abs(after_b - after_a) > abs(before_b - before_a),
		"parallel edges separate: %v -> %v",
		abs(before_b - before_a),
		abs(after_b - after_a),
	)
	testing.expect(t, after_a == after_a && after_b == after_b, "manifold stays finite")
}

@(test)
soft_blob_pair_sleeps_as_an_island :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}
	world.damping = 0.9
	world.soft_rigid_friction = 0.6

	wall_points := []Vec2{{-10, -60}, {10, -60}, {10, 60}, {-10, 60}}
	_ = physics_rigid_add_polygon(&world, {-48, 0}, wall_points, 1, .Static, 0.9)
	_ = physics_rigid_add_polygon(&world, {48, 0}, wall_points, 1, .Static, 0.9)
	first := physics_soft_add_blob(&world, {-18, 0}, 20, 12)
	second := physics_soft_add_blob(&world, {18, 0}, 20, 12)
	physics_soft_set_shape_stiffness(&world, first, 0.8)
	physics_soft_set_shape_stiffness(&world, second, 0.8)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}
	first_body, first_found := physics_soft_get(&world, first)
	second_body, second_found := physics_soft_get(&world, second)
	testing.expect(t, first_found && second_found)
	if !first_found || !second_found {
		return
	}
	testing.expect(t, first_body.sleeping && second_body.sleeping, "the pair sleeps")
	testing.expect_value(t, first_body.island_root, second_body.island_root)

	testing.expect(t, physics_soft_wake(&world, first))
	testing.expect(t, !first_body.sleeping, "the woken body is awake")
	testing.expect(t, !second_body.sleeping, "the island partner wakes")
}
