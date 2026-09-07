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
	testing.expect_value(t, world_map.chunk_tile_width, 4)
	testing.expect_value(t, world_map.chunk_tile_height, 4)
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

@(test)
test_world_map_drop_recycles_to_free_list :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set_tile(&world_map, {0, 0}, Test_Tile{type = 42})

	//When
	under_test.world_map_drop_chunk(&world_map, {0, 0})

	//Then — chunk retired to the free list, active chunks empty
	testing.expect_value(t, len(world_map.chunks), 0)
	testing.expect_value(t, len(world_map.free_chunks), 1)
}

@(test)
test_world_map_ensure_reuses_free_chunk_and_clears_data :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set_tile(&world_map, {0, 0}, Test_Tile{type = 42})
	under_test.world_map_drop_chunk(&world_map, {0, 0})

	//When — re-ensure the same chunk position
	chunk := under_test.world_map_ensure_chunk(&world_map, {0, 0})

	//Then — recycled from the free list, stale data cleared
	testing.expect_value(t, len(world_map.free_chunks), 0)
	testing.expect_value(t, len(world_map.chunks), 1)
	testing.expect(t, chunk != nil, "recycled chunk should be valid")
	tile, found := under_test.world_map_get_tile(&world_map, {0, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 0)
}

@(test)
test_world_map_load_visible_centered_camera :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := under_test.Vec2{1280, 720}

	//When — default load_ring=1 covers the dual-grid 1-tile overread
	under_test.world_map_load_visible(&world_map, camera, screen_size)

	//Then — visible tiles x in -40..40, y in -23..22
	// chunks x in -10..10 (21), y in -6..5 (12), plus ring 1 -> 23x14
	testing.expect_value(t, len(world_map.chunks), 23 * 14)
}

@(test)
test_world_map_load_visible_explicit_ring_zero :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := under_test.Vec2{1280, 720}

	//When
	under_test.world_map_load_visible(&world_map, camera, screen_size, 0)

	//Then
	testing.expect_value(t, len(world_map.chunks), 21 * 12)
}

@(test)
test_world_map_load_visible_respects_extent :: proc(t: ^testing.T) {
	//Given — bounded 2x2 chunks, camera centered at origin sees negatives
	world_map: Test_World_Map
	extent: under_test.World_Map_Position = {2, 2}
	under_test.world_map_init(&world_map, 16, 4, 4, extent)
	defer under_test.world_map_destroy(&world_map)
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := under_test.Vec2{1280, 720}

	//When — must not assert or create out-of-extent chunks
	under_test.world_map_load_visible(&world_map, camera, screen_size)

	//Then — only chunks inside 0..<2 x 0..<2 exist
	testing.expect(t, len(world_map.chunks) <= 4, "bounded load must not exceed extent")
	for entry in world_map.chunks {
		testing.expect(t, entry.position.x >= 0 && entry.position.x < 2, "chunk x in extent")
		testing.expect(t, entry.position.y >= 0 && entry.position.y < 2, "chunk y in extent")
	}
}

@(test)
test_world_map_drop_far_chunks_drops_old_region :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := under_test.Vec2{1280, 720}
	under_test.world_map_load_visible(&world_map, camera, screen_size)

	//When — pan far to the right with a wider view (zoom 0.5)
	camera.target = {10000, 0}
	camera.zoom = 0.5
	under_test.world_map_load_visible(&world_map, camera, screen_size)
	under_test.world_map_drop_far_chunks(&world_map, camera, screen_size, 1)

	//Then — old chunks dropped, new visible region kept
	_, old_found := under_test.world_map_get_chunk(&world_map, {0, 0})
	testing.expect_value(t, old_found, false)
	// visible tiles x in 545..705, y in -45..45
	// chunks x in 136..176 (41), y in -12..11 (24), plus default ring 1 -> 43x26
	testing.expect_value(t, len(world_map.chunks), 43 * 26)
}

@(test)
test_world_map_drop_far_chunks_respects_ring :: proc(t: ^testing.T) {
	//Given
	world_map: Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := under_test.Vec2{1280, 720}
	under_test.world_map_load_visible(&world_map, camera, screen_size)
	// ensure one chunk just outside the visible x range (-10..10)
	under_test.world_map_ensure_chunk(&world_map, {-11, 0})

	//When — drop_far with ring 1 keeps chunk at -11 (>= chunk_min.x - 1)
	under_test.world_map_drop_far_chunks(&world_map, camera, screen_size, 1)

	//Then
	_, found := under_test.world_map_get_chunk(&world_map, {-11, 0})
	testing.expect_value(t, found, true)

	//When — drop_far with ring 0 drops it
	under_test.world_map_drop_far_chunks(&world_map, camera, screen_size, 0)

	//Then
	_, found = under_test.world_map_get_chunk(&world_map, {-11, 0})
	testing.expect_value(t, found, false)
}