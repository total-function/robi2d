#+build !js
package engine

import "core:testing"

@(private)
_raycast_test_close :: proc(a, b: f32) -> bool {
	return abs(a - b) <= 0.0001
}

Raycast_Test_Tile :: enum {
	None,
	Solid,
}

@(private)
_raycast_test_is_solid :: proc(
	world_map: ^World_Map(Raycast_Test_Tile),
	position: Tile_Position,
) -> bool {
	tile, found := world_map_get(world_map, position)
	return found && tile == .Solid
}

@(test)
ray_rect_hits_the_near_face :: proc(t: ^testing.T) {
	// Given
	ray := Ray {
		origin       = {-5, 5},
		direction    = {1, 0},
		max_distance = 100,
	}
	rect := Rect{0, 0, 10, 10}

	// When
	hit := ray_rect(ray, rect)

	// Then
	testing.expect_value(t, hit.hit, true)
	testing.expect(t, _raycast_test_close(hit.distance, 5))
	testing.expect(t, _raycast_test_close(hit.point.x, 0))
	testing.expect(t, _raycast_test_close(hit.point.y, 5))
	testing.expect(t, _raycast_test_close(hit.normal.x, -1))
	testing.expect(t, _raycast_test_close(hit.normal.y, 0))
}

@(test)
ray_rect_misses_away_from_the_rect :: proc(t: ^testing.T) {
	// Given
	ray := Ray {
		origin       = {-5, 20},
		direction    = {1, 0},
		max_distance = 100,
	}
	rect := Rect{0, 0, 10, 10}

	// When
	hit := ray_rect(ray, rect)

	// Then
	testing.expect_value(t, hit.hit, false)
}

@(test)
ray_rect_respects_max_distance :: proc(t: ^testing.T) {
	// Given
	ray := Ray {
		origin       = {-5, 5},
		direction    = {1, 0},
		max_distance = 4,
	}
	rect := Rect{0, 0, 10, 10}

	// When
	hit := ray_rect(ray, rect)

	// Then
	testing.expect_value(t, hit.hit, false)
}

@(test)
ray_circle_hits_the_near_side :: proc(t: ^testing.T) {
	// Given
	ray := Ray {
		origin       = {-10, 0},
		direction    = {1, 0},
		max_distance = 100,
	}
	circle := Circle {
		center = {0, 0},
		radius = 2,
	}

	// When
	hit := ray_circle(ray, circle)

	// Then
	testing.expect_value(t, hit.hit, true)
	testing.expect(t, _raycast_test_close(hit.distance, 8))
	testing.expect(t, _raycast_test_close(hit.point.x, -2))
	testing.expect(t, _raycast_test_close(hit.normal.x, -1))
}

@(test)
ray_circle_rejects_a_zero_radius :: proc(t: ^testing.T) {
	// Given
	ray := Ray {
		origin       = {-10, 0},
		direction    = {1, 0},
		max_distance = 100,
	}
	circle := Circle {
		center = {0, 0},
		radius = 0,
	}

	// When
	hit := ray_circle(ray, circle)

	// Then
	testing.expect_value(t, hit.hit, false)
}

@(test)
ray_circle_misses_away_from_the_circle :: proc(t: ^testing.T) {
	// Given
	ray := Ray {
		origin       = {-10, 10},
		direction    = {1, 0},
		max_distance = 100,
	}
	circle := Circle {
		center = {0, 0},
		radius = 2,
	}

	// When
	hit := ray_circle(ray, circle)

	// Then
	testing.expect_value(t, hit.hit, false)
}

@(test)
ray_segment_reports_the_crossing :: proc(t: ^testing.T) {
	// Given
	ray := Ray {
		origin       = {5, -5},
		direction    = {0, 1},
		max_distance = 20,
	}
	segment := Line {
		start = {0, 0},
		end   = {10, 0},
	}

	// When
	hit := ray_segment(ray, segment)

	// Then
	testing.expect_value(t, hit.hit, true)
	testing.expect(t, _raycast_test_close(hit.distance, 5))
	testing.expect(t, _raycast_test_close(hit.point.x, 5))
	testing.expect(t, _raycast_test_close(hit.point.y, 0))
	testing.expect(t, _raycast_test_close(hit.normal.x, 0))
	testing.expect(t, _raycast_test_close(hit.normal.y, -1))
}

@(test)
ray_world_map_hits_a_solid_tile :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Raycast_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Raycast_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {2, 0}, .Solid)
	ray := Ray {
		origin       = {0, 8},
		direction    = {1, 0},
		max_distance = 100,
	}

	// When
	hit, tile_position, found := ray_world_map(&world_map, ray, _raycast_test_is_solid)

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile_position, Tile_Position{2, 0})
	testing.expect(t, _raycast_test_close(hit.distance, 32))
	testing.expect(t, _raycast_test_close(hit.normal.x, -1))
	testing.expect(t, _raycast_test_close(hit.normal.y, 0))
}

@(test)
ray_world_map_handles_negative_tiles :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Raycast_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Raycast_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {-2, 0}, .Solid)
	ray := Ray {
		origin       = {8, 8},
		direction    = {-1, 0},
		max_distance = 100,
	}

	// When
	hit, tile_position, found := ray_world_map(&world_map, ray, _raycast_test_is_solid)

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile_position, Tile_Position{-2, 0})
	testing.expect(t, _raycast_test_close(hit.distance, 24))
	testing.expect(t, _raycast_test_close(hit.normal.x, 1))
}

@(test)
ray_world_map_stops_at_max_distance :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Raycast_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Raycast_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {2, 0}, .Solid)
	ray := Ray {
		origin       = {0, 8},
		direction    = {1, 0},
		max_distance = 10,
	}

	// When
	_, _, found := ray_world_map(&world_map, ray, _raycast_test_is_solid)

	// Then
	testing.expect_value(t, found, false)
}
