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
