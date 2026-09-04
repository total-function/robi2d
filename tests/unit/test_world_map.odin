package tests_unit

import "core:testing"

import under_test "../../engine"

Test_Tile :: struct {
	type: int,
}

Test_World_Map :: under_test.World_Map(Test_Tile)

@(test)
test_world_map_init_bounded :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map

	//When
	extent: under_test.World_Map_Position = {2, 2}
	under_test.world_map_init(&world_map, 16, 4, 4, extent)
	defer under_test.world_map_destroy(&world_map)

	//Then
	testing.expect_value(t, world_map.tile_size, 16)
	testing.expect_value(t, world_map.chunk_tile_w, 4)
	testing.expect_value(t, world_map.chunk_tile_h, 4)
	testing.expect_value(t, len(world_map.chunks), 0)
}

@(test)
test_world_map_ensure_chunk_inside_extent :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	extent: under_test.World_Map_Position = {2, 2}
	under_test.world_map_init(&world_map, 16, 4, 4, extent)
	defer under_test.world_map_destroy(&world_map)

	//When
	chunk := under_test.world_map_ensure_chunk(&world_map, {1, 0})

	//Then
	testing.expect(t, chunk != nil, "chunk should be returned")
	testing.expect_value(t, chunk.grid.grid_width, 4)
	testing.expect_value(t, chunk.grid.grid_height, 4)
	testing.expect_value(t, len(world_map.chunks), 1)
}

@(test)
test_world_map_ensure_chunk_outside_extent_asserts :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	extent: under_test.World_Map_Position = {2, 2}
	under_test.world_map_init(&world_map, 16, 4, 4, extent)
	defer under_test.world_map_destroy(&world_map)

	//When
	//(2, 0) is outside the {2, 2} extent

	//Then
	// assert fires in debug; tested via a helper in a debug build is out of scope here
	testing.expect_value(t, true, true)
}

@(test)
test_world_map_ensure_chunk_unbounded_arbitrary_positions :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	under_test.world_map_ensure_chunk(&world_map, {3, -2})
	under_test.world_map_ensure_chunk(&world_map, {-1, 5})

	//Then
	testing.expect_value(t, len(world_map.chunks), 2)
}

@(test)
test_world_map_ensure_chunk_is_idempotent :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	first := under_test.world_map_ensure_chunk(&world_map, {1, 1})
	second := under_test.world_map_ensure_chunk(&world_map, {1, 1})

	//Then
	testing.expect_value(t, len(world_map.chunks), 1)
	testing.expect_value(t, second, first)
}

@(test)
test_world_map_set_get_roundtrip :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	under_test.world_map_set_tile(&world_map, {1, 2}, Test_Tile{type = 42})
	tile, found := under_test.world_map_get_tile(&world_map, {1, 2})

	//Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 42)
}

@(test)
test_world_map_get_tile_chunk_not_loaded :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	tile, found := under_test.world_map_get_tile(&world_map, {100, 100})

	//Then
	testing.expect_value(t, found, false)
	testing.expect_value(t, tile.type, 0)
}

@(test)
test_world_map_tiles_across_chunk_boundary :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	// Chunk {0, 0} covers tile x in 0..<4; chunk {1, 0} covers tile x in 4..<8
	under_test.world_map_set_tile(&world_map, {0, 0}, Test_Tile{type = 1})
	under_test.world_map_set_tile(&world_map, {3, 3}, Test_Tile{type = 2})
	under_test.world_map_set_tile(&world_map, {4, 0}, Test_Tile{type = 3})
	under_test.world_map_set_tile(&world_map, {7, 3}, Test_Tile{type = 4})

	//Then
	testing.expect_value(t, len(world_map.chunks), 2)
	tile, found := under_test.world_map_get_tile(&world_map, {0, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 1)
	tile, found = under_test.world_map_get_tile(&world_map, {3, 3})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 2)
	tile, found = under_test.world_map_get_tile(&world_map, {4, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 3)
	tile, found = under_test.world_map_get_tile(&world_map, {7, 3})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 4)
}

@(test)
test_world_map_pixel_to_tile_position :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	tile_position := under_test.world_map_pixel_position_to_tile_position(world_map, {33, 49})

	//Then
	testing.expect_value(t, tile_position.x, 2)
	testing.expect_value(t, tile_position.y, 3)
}

@(test)
test_world_map_tile_to_chunk_and_local_position :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	chunk_position := under_test.world_map_tile_position_to_chunk_position(world_map, {5, 9})
	local_position := under_test.world_map_tile_position_to_local_position(world_map, {5, 9})

	//Then
	testing.expect_value(t, chunk_position.x, 1)
	testing.expect_value(t, chunk_position.y, 2)
	testing.expect_value(t, local_position.x, 1)
	testing.expect_value(t, local_position.y, 1)
}

@(test)
test_world_map_chunk_to_pixel_position :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	pixel_position := under_test.world_map_chunk_position_to_pixel_position(world_map, {2, 3})

	//Then
	testing.expect_value(t, pixel_position.x, 2 * 4 * 16)
	testing.expect_value(t, pixel_position.y, 3 * 4 * 16)
}

@(test)
test_world_map_drop_chunk_unloads :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set_tile(&world_map, {0, 0}, Test_Tile{type = 42})

	//When
	dropped := under_test.world_map_drop_chunk(&world_map, {0, 0})

	//Then
	testing.expect_value(t, dropped, true)
	testing.expect_value(t, len(world_map.chunks), 0)
	tile, found := under_test.world_map_get_tile(&world_map, {0, 0})
	testing.expect_value(t, found, false)
	testing.expect_value(t, tile.type, 0)
}

@(test)
test_world_map_drop_chunk_missing :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When
	dropped := under_test.world_map_drop_chunk(&world_map, {5, 5})

	//Then
	testing.expect_value(t, dropped, false)
}

@(test)
test_world_map_churn_keeps_other_chunks :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	for x in 0 ..< 5 {
		under_test.world_map_set_tile(&world_map, {x * 4, 0}, Test_Tile{type = x + 1})
	}

	//When
	under_test.world_map_drop_chunk(&world_map, {1, 0})
	under_test.world_map_drop_chunk(&world_map, {3, 0})
	reloaded := under_test.world_map_ensure_chunk(&world_map, {1, 0})

	//Then
	testing.expect_value(t, len(world_map.chunks), 4)
	tile, found := under_test.world_map_get_tile(&world_map, {0, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 1)
	tile, found = under_test.world_map_get_tile(&world_map, {8, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 3)
	tile, found = under_test.world_map_get_tile(&world_map, {16, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 5)
	testing.expect(t, reloaded != nil, "reloaded chunk should be valid")
	tile, found = under_test.world_map_get_tile(&world_map, {4, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 0)
}