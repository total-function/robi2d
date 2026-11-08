#+build !js
package engine

import "core:testing"

Path_Test_Tile :: enum {
	Open,
	Wall,
}

@(private)
_pathfinding_test_is_walkable :: proc(
	world_map: ^World_Map(Path_Test_Tile),
	position: Tile_Position,
) -> bool {
	tile, found := world_map_get(world_map, position)
	return found && tile == .Open
}

@(private)
_pathfinding_test_fill :: proc(
	world_map: ^World_Map(Path_Test_Tile),
	bounds: Path_Bounds,
	tile: Path_Test_Tile,
) {
	for y in bounds.min.y ..= bounds.max.y {
		for x in bounds.min.x ..= bounds.max.x {
			world_map_set(world_map, {x, y}, tile)
		}
	}
}

@(private)
_pathfinding_test_adjacent :: proc(path: []Tile_Position) -> bool {
	for index in 1 ..< len(path) {
		delta := path[index] - path[index - 1]
		if abs(delta.x) > 1 || abs(delta.y) > 1 || (delta.x == 0 && delta.y == 0) {
			return false
		}
	}
	return true
}

@(test)
pathfinding_finds_a_straight_path :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{0, 0}, {4, 0}}
	_pathfinding_test_fill(&world_map, bounds, .Open)

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{0, 0},
		{4, 0},
		bounds,
		_pathfinding_test_is_walkable,
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, true)
	testing.expect_value(t, len(path), 5)
	testing.expect_value(t, path[0], Tile_Position{0, 0})
	testing.expect_value(t, path[len(path) - 1], Tile_Position{4, 0})
}

@(test)
pathfinding_walks_around_a_wall :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{0, 0}, {4, 4}}
	_pathfinding_test_fill(&world_map, bounds, .Open)
	for y in 0 ..= 3 {
		world_map_set(&world_map, {2, y}, .Wall)
	}

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{0, 0},
		{4, 0},
		bounds,
		_pathfinding_test_is_walkable,
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, true)
	testing.expect(t, len(path) > 5)
	testing.expect_value(t, _pathfinding_test_adjacent(path), true)
}

@(test)
pathfinding_reports_no_path_through_a_full_wall :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{0, 0}, {4, 4}}
	_pathfinding_test_fill(&world_map, bounds, .Open)
	for y in 0 ..= 4 {
		world_map_set(&world_map, {2, y}, .Wall)
	}

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{0, 0},
		{4, 0},
		bounds,
		_pathfinding_test_is_walkable,
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, false)
}

@(test)
pathfinding_returns_the_start_when_start_equals_goal :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{0, 0}, {0, 0}}
	_pathfinding_test_fill(&world_map, bounds, .Open)

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{0, 0},
		{0, 0},
		bounds,
		_pathfinding_test_is_walkable,
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, true)
	testing.expect_value(t, len(path), 1)
	testing.expect_value(t, path[0], Tile_Position{0, 0})
}

@(test)
pathfinding_rejects_a_blocked_start :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{0, 0}, {1, 0}}
	_pathfinding_test_fill(&world_map, bounds, .Open)
	world_map_set(&world_map, {0, 0}, .Wall)

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{0, 0},
		{1, 0},
		bounds,
		_pathfinding_test_is_walkable,
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, false)
}

@(test)
pathfinding_handles_negative_coordinates :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{-2, -2}, {2, 2}}
	_pathfinding_test_fill(&world_map, bounds, .Open)

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{-2, -2},
		{2, 2},
		bounds,
		_pathfinding_test_is_walkable,
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, true)
	testing.expect_value(t, path[0], Tile_Position{-2, -2})
	testing.expect_value(t, path[len(path) - 1], Tile_Position{2, 2})
	testing.expect_value(t, _pathfinding_test_adjacent(path), true)
}

@(test)
pathfinding_does_not_cut_diagonal_corners :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{0, 0}, {1, 1}}
	_pathfinding_test_fill(&world_map, bounds, .Open)
	world_map_set(&world_map, {1, 0}, .Wall)
	world_map_set(&world_map, {0, 1}, .Wall)

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{0, 0},
		{1, 1},
		bounds,
		_pathfinding_test_is_walkable,
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, false)
}

@(private)
_pathfinding_flow_test_map :: proc(bounds: Path_Bounds) -> World_Map(Path_Test_Tile) {
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	_pathfinding_test_fill(&world_map, bounds, .Open)
	return world_map
}

// _pathfinding_flow_test_follow walks a field from start until it reaches a
// goal or runs out of steps. It returns the step count and whether a goal was
// reached.
@(private)
_pathfinding_flow_test_follow :: proc(
	field: Path_Flow_Field,
	start: Tile_Position,
	max_steps := 64,
) -> (
	steps: int,
	reached: bool,
) {
	current := start
	for steps < max_steps {
		direction, found := pathfinding_flow_field_direction(field, current)
		if !found {
			return steps, false
		}
		if direction == current {
			return steps, true
		}
		current = direction
		steps += 1
	}
	return steps, false
}

@(test)
pathfinding_flow_field_routes_through_a_maze :: proc(t: ^testing.T) {
	// Given a small map with one gap in a vertical wall
	bounds := Path_Bounds{{0, 0}, {4, 4}}
	world_map := _pathfinding_flow_test_map(bounds)
	defer world_map_destroy(&world_map)
	for y in 0 ..= 3 {
		world_map_set(&world_map, {2, y}, .Wall)
	}

	// When a field is built toward the far side of the wall
	field := pathfinding_flow_field_build(
		&world_map,
		[]Tile_Position{{4, 0}},
		bounds,
		_pathfinding_test_is_walkable,
	)
	defer pathfinding_flow_field_destroy(&field)

	// Then the walk from the start reaches the goal through the gap
	steps, reached := _pathfinding_flow_test_follow(field, {0, 0})
	testing.expect(t, reached, "the flow field must reach the goal")
	testing.expectf(t, steps >= 7, "the route must use the gap: %d steps", steps)

	// And every step is adjacent and closer to the goal
	current := Tile_Position{0, 0}
	previous_distance, _ := pathfinding_flow_field_distance(field, current)
	for _ in 0 ..< steps {
		direction, found := pathfinding_flow_field_direction(field, current)
		testing.expect(t, found)
		delta := direction - current
		testing.expect_value(t, abs(delta.x) + abs(delta.y), 1)
		distance, _ := pathfinding_flow_field_distance(field, direction)
		testing.expect_value(t, distance, previous_distance - 1)
		previous_distance = distance
		current = direction
	}
	testing.expect_value(t, current, Tile_Position{4, 0})
}

@(test)
pathfinding_flow_field_uses_the_nearest_of_multiple_goals :: proc(t: ^testing.T) {
	// Given a one-row map with two goals
	bounds := Path_Bounds{{0, 0}, {6, 0}}
	world_map := _pathfinding_flow_test_map(bounds)
	defer world_map_destroy(&world_map)

	// When a field is built from both goals
	field := pathfinding_flow_field_build(
		&world_map,
		[]Tile_Position{{0, 0}, {6, 0}},
		bounds,
		_pathfinding_test_is_walkable,
	)
	defer pathfinding_flow_field_destroy(&field)

	// Then each half points at its nearest goal
	left, left_found := pathfinding_flow_field_direction(field, {1, 0})
	right, right_found := pathfinding_flow_field_direction(field, {5, 0})
	testing.expect(t, left_found && right_found)
	testing.expect_value(t, left, Tile_Position{0, 0})
	testing.expect_value(t, right, Tile_Position{6, 0})

	left_distance, _ := pathfinding_flow_field_distance(field, {1, 0})
	right_distance, _ := pathfinding_flow_field_distance(field, {5, 0})
	testing.expect_value(t, left_distance, 1)
	testing.expect_value(t, right_distance, 1)
}

@(test)
pathfinding_flow_field_marks_unreachable_tiles :: proc(t: ^testing.T) {
	// Given a full wall that splits the map
	bounds := Path_Bounds{{0, 0}, {4, 4}}
	world_map := _pathfinding_flow_test_map(bounds)
	defer world_map_destroy(&world_map)
	for y in 0 ..= 4 {
		world_map_set(&world_map, {2, y}, .Wall)
	}

	// When the field is built on the right side
	field := pathfinding_flow_field_build(
		&world_map,
		[]Tile_Position{{4, 2}},
		bounds,
		_pathfinding_test_is_walkable,
	)
	defer pathfinding_flow_field_destroy(&field)

	// Then the left side has no direction and a distance of -1
	_, found := pathfinding_flow_field_direction(field, {1, 2})
	distance, distance_found := pathfinding_flow_field_distance(field, {1, 2})
	testing.expect(t, !found, "the left side must be unreachable")
	testing.expect(t, !distance_found, "the left distance must be missing")
	unreachable_index := (2 - field.origin.y) * field.width + (1 - field.origin.x)
	testing.expect_value(t, field.distance[unreachable_index], -1)

	// And the goal itself is reachable and points at itself
	goal_direction, goal_found := pathfinding_flow_field_direction(field, {4, 2})
	goal_distance, _ := pathfinding_flow_field_distance(field, {4, 2})
	testing.expect(t, goal_found)
	testing.expect_value(t, goal_direction, Tile_Position{4, 2})
	testing.expect_value(t, goal_distance, 0)
	testing.expect_value(t, distance, 0)
}

@(test)
pathfinding_flow_field_skips_a_wall_goal_and_wall_tiles :: proc(t: ^testing.T) {
	// Given a wall tile and a goal behind it
	bounds := Path_Bounds{{0, 0}, {2, 2}}
	world_map := _pathfinding_flow_test_map(bounds)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {1, 1}, .Wall)

	// When a field is built with the wall as a goal
	field := pathfinding_flow_field_build(
		&world_map,
		[]Tile_Position{{1, 1}, {0, 0}},
		bounds,
		_pathfinding_test_is_walkable,
	)
	defer pathfinding_flow_field_destroy(&field)

	// Then the wall tile and an unreachable tile report no direction
	wall_direction, wall_found := pathfinding_flow_field_direction(field, {1, 1})
	testing.expect(t, !wall_found, "a wall must not be a goal")
	testing.expect_value(t, wall_direction, Tile_Position{0, 0})

	// And the open goal is used instead
	direction, found := pathfinding_flow_field_direction(field, {2, 2})
	testing.expect(t, found)
	testing.expect_value(t, direction, Tile_Position{2, 1})
}

@(test)
pathfinding_flow_field_handles_negative_coordinates :: proc(t: ^testing.T) {
	// Given a field around the origin
	bounds := Path_Bounds{{-2, -2}, {2, 2}}
	world_map := _pathfinding_flow_test_map(bounds)
	defer world_map_destroy(&world_map)

	// When a field is built toward one corner
	field := pathfinding_flow_field_build(
		&world_map,
		[]Tile_Position{{2, 2}},
		bounds,
		_pathfinding_test_is_walkable,
	)
	defer pathfinding_flow_field_destroy(&field)

	// Then a negative tile resolves through the field toward the goal
	direction, found := pathfinding_flow_field_direction(field, {-2, -2})
	distance, distance_found := pathfinding_flow_field_distance(field, {-2, -2})
	testing.expect(t, found && distance_found)
	testing.expect_value(t, distance, 8)
	testing.expect_value(t, abs(direction.x + 2) + abs(direction.y + 2), 1)
}

@(test)
pathfinding_respects_the_node_limit :: proc(t: ^testing.T) {
	// Given
	world_map: World_Map(Path_Test_Tile)
	world_map_init(
		&world_map,
		World_Map_Config(Path_Test_Tile) {
			tile_size = 16,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
		},
	)
	defer world_map_destroy(&world_map)
	bounds := Path_Bounds{{0, 0}, {4, 4}}
	_pathfinding_test_fill(&world_map, bounds, .Open)

	// When
	path, found := pathfinding_find_path(
		&world_map,
		{0, 0},
		{4, 4},
		bounds,
		_pathfinding_test_is_walkable,
		{allow_diagonal = true, max_nodes = 2},
	)

	// Then
	defer delete(path)
	testing.expect_value(t, found, false)
}
