#+build !js
package engine

import "core:testing"

Test_Tile :: struct {
	type: int,
}

Test_World_Map :: World_Map(Test_Tile)

test_world_map_make :: proc(
	tile_size: int = 16,
	chunk_width: int = 4,
	chunk_height: int = 4,
	layer_count: int = 1,
	extent: Maybe(Tile_Position) = nil,
) -> Test_World_Map {
	world_map: Test_World_Map
	world_map_init(
		&world_map,
		World_Map_Config(Test_Tile) {
			tile_size = tile_size,
			chunk_width = chunk_width,
			chunk_height = chunk_height,
			layer_count = layer_count,
			extent = extent,
		},
	)
	return world_map
}

@(test)
world_map_init_bounded :: proc(t: ^testing.T) {
	// Given
	extent: Tile_Position = {2, 2}

	// When
	world_map := test_world_map_make(extent = extent)
	defer world_map_destroy(&world_map)

	// Then
	testing.expect_value(t, world_map.tile_size, 16)
	testing.expect_value(t, world_map.chunk_width, 4)
	testing.expect_value(t, world_map.chunk_height, 4)
	testing.expect_value(t, world_map.layer_count, 1)
	testing.expect_value(t, len(world_map.chunks), 0)
}

@(test)
world_map_ensure_chunk_inside_extent :: proc(t: ^testing.T) {
	// Given
	extent: Tile_Position = {2, 2}
	world_map := test_world_map_make(extent = extent)
	defer world_map_destroy(&world_map)

	// When
	chunk := _world_map_ensure_chunk(&world_map, {1, 0})

	// Then
	testing.expect(t, chunk != nil, "chunk should be returned")
	testing.expect_value(t, len(chunk.layers), 1)
	testing.expect_value(t, chunk.layers[0].width, 4)
	testing.expect_value(t, chunk.layers[0].height, 4)
	testing.expect_value(t, len(world_map.chunks), 1)
}

@(test)
world_map_layer_count_zero_defaults_to_one :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make(layer_count = 0)
	defer world_map_destroy(&world_map)

	// Then
	testing.expect_value(t, world_map.layer_count, 1)

	// When
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 42})
	tile, found := world_map_get(&world_map, {0, 0})

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 42)
}

@(test)
world_map_zero_allocator_uses_context_allocator :: proc(t: ^testing.T) {
	// Given: config omits allocator, so the zero value must fall back to context.allocator
	world_map: Test_World_Map
	world_map_init(
		&world_map,
		World_Map_Config(Test_Tile){tile_size = 16, chunk_width = 4, chunk_height = 4},
	)
	defer world_map_destroy(&world_map)

	// When
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 42})
	tile, found := world_map_get(&world_map, {0, 0})

	// Then
	testing.expect(t, world_map.allocator.procedure != nil, "allocator should be resolved")
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 42)
}

@(test)
world_map_ensure_chunk_unbounded_arbitrary_positions :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	_world_map_ensure_chunk(&world_map, {3, -2})
	_world_map_ensure_chunk(&world_map, {-1, 5})

	// Then
	testing.expect_value(t, len(world_map.chunks), 2)
}

@(test)
world_map_ensure_chunk_is_idempotent :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	first := _world_map_ensure_chunk(&world_map, {1, 1})
	second := _world_map_ensure_chunk(&world_map, {1, 1})

	// Then
	testing.expect_value(t, len(world_map.chunks), 1)
	testing.expect_value(t, second, first)
}

@(test)
world_map_set_get_roundtrip :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	world_map_set(&world_map, {1, 2}, Test_Tile{type = 42})
	tile, found := world_map_get(&world_map, {1, 2})

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 42)
}

@(test)
world_map_get_tile_chunk_not_loaded :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	tile, found := world_map_get(&world_map, {100, 100})

	// Then
	testing.expect_value(t, found, false)
	testing.expect_value(t, tile.type, 0)
}

@(test)
world_map_tiles_across_chunk_boundary :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	// Chunk {0, 0} covers tile x in 0..<4; chunk {1, 0} covers tile x in 4..<8
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 1})
	world_map_set(&world_map, {3, 3}, Test_Tile{type = 2})
	world_map_set(&world_map, {4, 0}, Test_Tile{type = 3})
	world_map_set(&world_map, {7, 3}, Test_Tile{type = 4})

	// Then
	testing.expect_value(t, len(world_map.chunks), 2)
	tile, found := world_map_get(&world_map, {0, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 1)
	tile, found = world_map_get(&world_map, {3, 3})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 2)
	tile, found = world_map_get(&world_map, {4, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 3)
	tile, found = world_map_get(&world_map, {7, 3})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 4)
}

@(test)
world_map_pixel_to_tile_position :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	tile_position := world_map_pixel_to_tile(world_map, {33, 49})

	// Then
	testing.expect_value(t, tile_position.x, 2)
	testing.expect_value(t, tile_position.y, 3)
}

@(test)
world_map_tile_to_pixel_position :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	pixel := world_map_tile_to_pixel(world_map, {2, 3})
	negative := world_map_tile_to_pixel(world_map, {-1, -2})
	rect := world_map_tile_rect(world_map, {2, 3})

	// Then
	testing.expect_value(t, pixel.x, 32)
	testing.expect_value(t, pixel.y, 48)
	testing.expect_value(t, negative.x, -16)
	testing.expect_value(t, negative.y, -32)
	testing.expect_value(t, rect, Rect{32, 48, 16, 16})
}

@(test)
world_map_tile_to_chunk_and_local_position :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	chunk_position := world_map_tile_to_chunk(world_map, {5, 9})
	local_position := _world_map_tile_to_local(world_map, {5, 9})

	// Then
	testing.expect_value(t, chunk_position.x, 1)
	testing.expect_value(t, chunk_position.y, 2)
	testing.expect_value(t, local_position.x, 1)
	testing.expect_value(t, local_position.y, 1)
}

@(test)
world_map_negative_positions_floor :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	tile_position := world_map_pixel_to_tile(world_map, {-17, -16})
	chunk_position := world_map_tile_to_chunk(world_map, {-1, -1})
	local_position := _world_map_tile_to_local(world_map, {-1, -1})

	// Then: floor division, not truncation toward zero
	testing.expect_value(t, tile_position.x, -2)
	testing.expect_value(t, tile_position.y, -1)
	testing.expect_value(t, chunk_position.x, -1)
	testing.expect_value(t, chunk_position.y, -1)
	testing.expect_value(t, local_position.x, 3)
	testing.expect_value(t, local_position.y, 3)
}

@(test)
world_map_drop_chunk_unloads :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 42})

	// When
	dropped := _world_map_drop_chunk(&world_map, {0, 0})

	// Then
	testing.expect_value(t, dropped, true)
	testing.expect_value(t, len(world_map.chunks), 0)
	tile, found := world_map_get(&world_map, {0, 0})
	testing.expect_value(t, found, false)
	testing.expect_value(t, tile.type, 0)
}

@(test)
world_map_drop_chunk_missing :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When
	dropped := _world_map_drop_chunk(&world_map, {5, 5})

	// Then
	testing.expect_value(t, dropped, false)
}

@(test)
world_map_churn_keeps_other_chunks :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	for x in 0 ..< 5 {
		world_map_set(&world_map, {x * 4, 0}, Test_Tile{type = x + 1})
	}

	// When
	_world_map_drop_chunk(&world_map, {1, 0})
	_world_map_drop_chunk(&world_map, {3, 0})
	reloaded := _world_map_ensure_chunk(&world_map, {1, 0})

	// Then
	testing.expect_value(t, len(world_map.chunks), 4)
	tile, found := world_map_get(&world_map, {0, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 1)
	tile, found = world_map_get(&world_map, {8, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 3)
	tile, found = world_map_get(&world_map, {16, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 5)
	testing.expect(t, reloaded != nil, "reloaded chunk should be valid")
	tile, found = world_map_get(&world_map, {4, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 0)
}

@(test)
world_map_drop_recycles_to_free_list :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 42})

	// When
	_world_map_drop_chunk(&world_map, {0, 0})

	// Then: chunk retired to the free list, active chunks empty
	testing.expect_value(t, len(world_map.chunks), 0)
	testing.expect_value(t, len(world_map.free_chunks), 1)
}

@(test)
world_map_ensure_reuses_free_chunk_and_clears_data :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 42})
	_world_map_drop_chunk(&world_map, {0, 0})

	// When: re-ensure the same chunk position
	chunk := _world_map_ensure_chunk(&world_map, {0, 0})

	// Then: recycled from the free list, stale data cleared
	testing.expect_value(t, len(world_map.free_chunks), 0)
	testing.expect_value(t, len(world_map.chunks), 1)
	testing.expect(t, chunk != nil, "recycled chunk should be valid")
	tile, found := world_map_get(&world_map, {0, 0})
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 0)
}

@(test)
world_map_reuses_free_chunk_with_all_layers :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make(layer_count = 2)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 1}, 0)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 2}, 1)
	_world_map_drop_chunk(&world_map, {0, 0})

	// When
	chunk := _world_map_ensure_chunk(&world_map, {0, 0})

	// Then: recycled chunk keeps every layer, all cleared
	testing.expect_value(t, len(chunk.layers), 2)
	layer_0, _ := world_map_get(&world_map, {0, 0}, 0)
	layer_1, _ := world_map_get(&world_map, {0, 0}, 1)
	testing.expect_value(t, layer_0.type, 0)
	testing.expect_value(t, layer_1.type, 0)
}

@(test)
world_map_layers_are_independent :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make(layer_count = 2)
	defer world_map_destroy(&world_map)

	// When: only layer 0 gets a tile
	world_map_set(&world_map, {1, 2}, Test_Tile{type = 42}, 0)

	// Then: layer 1 stays empty
	tile, found := world_map_get(&world_map, {1, 2}, 1)
	testing.expect_value(t, found, true)
	testing.expect_value(t, tile.type, 0)

	// When: layer 1 gets its own tile at the same position
	world_map_set(&world_map, {1, 2}, Test_Tile{type = 7}, 1)

	// Then: layers hold distinct values
	layer_0, _ := world_map_get(&world_map, {1, 2}, 0)
	layer_1, _ := world_map_get(&world_map, {1, 2}, 1)
	testing.expect_value(t, layer_0.type, 42)
	testing.expect_value(t, layer_1.type, 7)
}

@(test)
world_map_layers_share_chunks :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make(layer_count = 3)
	defer world_map_destroy(&world_map)

	// When: tiles on different layers in the same cell
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 1}, 0)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 2}, 2)

	// Then: one chunk owns every layer
	testing.expect_value(t, len(world_map.chunks), 1)
	testing.expect_value(t, len(world_map.chunks[0].chunk.layers), 3)
}

@(test)
world_map_update_loads_all_layers :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make(layer_count = 3)
	defer world_map_destroy(&world_map)
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{1280, 720}

	// When
	world_map_update(&world_map, camera, screen_size, 0)

	// Then
	testing.expect(t, len(world_map.chunks) > 0, "visible chunks should be loaded")
	for entry in world_map.chunks {
		testing.expect_value(t, len(entry.chunk.layers), 3)
		for layer in entry.chunk.layers {
			testing.expect_value(t, layer.width, 4)
			testing.expect_value(t, layer.height, 4)
		}
	}
}

@(test)
world_map_update_centered_camera :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{1280, 720}

	// When: default load_ring=1 covers the dual-grid 1-tile overread
	world_map_update(&world_map, camera, screen_size)

	// Then: visible tiles x in -40..40, y in -23..22
	// chunks x in -10..10 (21), y in -6..5 (12), plus ring 1 -> 23x14
	testing.expect_value(t, len(world_map.chunks), 23 * 14)
}

@(test)
world_map_update_explicit_ring_zero :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{1280, 720}

	// When
	world_map_update(&world_map, camera, screen_size, 0)

	// Then
	testing.expect_value(t, len(world_map.chunks), 21 * 12)
}

@(test)
world_map_update_respects_extent :: proc(t: ^testing.T) {
	// Given: bounded 2x2 chunks, camera centered at origin sees negatives
	extent: Tile_Position = {2, 2}
	world_map := test_world_map_make(extent = extent)
	defer world_map_destroy(&world_map)
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{1280, 720}

	// When: must not assert or create out-of-extent chunks
	world_map_update(&world_map, camera, screen_size)

	// Then: only chunks inside 0..<2 x 0..<2 exist
	testing.expect(t, len(world_map.chunks) <= 4, "bounded load must not exceed extent")
	for entry in world_map.chunks {
		testing.expect(t, entry.position.x >= 0 && entry.position.x < 2, "chunk x in extent")
		testing.expect(t, entry.position.y >= 0 && entry.position.y < 2, "chunk y in extent")
	}
}

@(test)
world_map_update_drops_old_region :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{1280, 720}
	world_map_update(&world_map, camera, screen_size)

	// When: pan far to the right with a wider view (zoom 0.5)
	camera.target = {10000, 0}
	camera.zoom = 0.5
	world_map_update(&world_map, camera, screen_size, 1, 1)

	// Then: old chunks dropped, new visible region kept
	_, old_found := _world_map_get_chunk(&world_map, {0, 0})
	testing.expect_value(t, old_found, false)
	// visible tiles x in 545..705, y in -45..45
	// chunks x in 136..176 (41), y in -12..11 (24), plus ring 1 -> 43x26
	testing.expect_value(t, len(world_map.chunks), 43 * 26)
}

@(test)
world_map_update_respects_unload_ring :: proc(t: ^testing.T) {
	// Given
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{1280, 720}
	world_map_update(&world_map, camera, screen_size)
	// ensure one chunk just outside the visible x range (-10..10)
	_world_map_ensure_chunk(&world_map, {-11, 0})

	// When: unload ring 1 keeps chunk at -11 (>= chunk_min.x - 1)
	world_map_update(&world_map, camera, screen_size, 1, 1)

	// Then
	_, found := _world_map_get_chunk(&world_map, {-11, 0})
	testing.expect_value(t, found, true)

	// When: unload ring 0 drops it
	_world_map_drop_far_chunks(&world_map, camera, screen_size, 0)

	// Then
	_, found = _world_map_get_chunk(&world_map, {-11, 0})
	testing.expect_value(t, found, false)
}

@(private)
World_Map_Load_Test :: struct {
	world_map: ^Test_World_Map,
	calls:     int,
	position:  Tile_Position,
}

@(private)
_world_map_load_test_callback :: proc(user_data: rawptr, position: Tile_Position) {
	state := (^World_Map_Load_Test)(user_data)
	state.calls += 1
	state.position = position
	world_map_set(state.world_map, {position.x * 4 + 1, position.y * 4 + 1}, Test_Tile{type = 99})
}

@(test)
world_map_set_outside_extent_is_rejected :: proc(t: ^testing.T) {
	// Given a map that allows only the chunk at 0,0
	extent: Tile_Position = {1, 1}
	world_map := test_world_map_make(extent = extent)
	defer world_map_destroy(&world_map)

	// When a tile in chunk 1,0 is written
	stored := world_map_set(&world_map, {4, 0}, Test_Tile{type = 42})

	// Then it is rejected without allocating a chunk
	testing.expect(t, !stored, "expected the out-of-extent write to be rejected")
	testing.expect_value(t, len(world_map.chunks), 0)
	_, found := world_map_get(&world_map, {4, 0})
	testing.expect_value(t, found, false)
}

@(test)
world_map_pixel_vec_to_tile_floors_negative_positions :: proc(t: ^testing.T) {
	// Given a map with 16 px tiles
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)

	// When the float position is just left of zero
	tile := world_map_pixel_vec_to_tile(world_map, {-1.5, -0.5})

	// Then it maps to tile -1, not tile 0
	testing.expect_value(t, tile, Tile_Position{-1, -1})
}

@(test)
world_map_chunk_callback_fills_a_new_chunk :: proc(t: ^testing.T) {
	// Given a map with a load callback
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	state := World_Map_Load_Test {
		world_map = &world_map,
	}
	world_map.on_chunk_load = _world_map_load_test_callback
	world_map.chunk_load_data = &state

	// When a chunk is created by the first set
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 1})

	// Then the callback ran once and filled its own tile
	testing.expect_value(t, state.calls, 1)
	testing.expect_value(t, state.position, Tile_Position{0, 0})
	callback_tile, callback_found := world_map_get(&world_map, {1, 1})
	testing.expect_value(t, callback_found, true)
	testing.expect_value(t, callback_tile.type, 99)
}

@(test)
world_map_chunk_callback_clears_a_reused_chunk :: proc(t: ^testing.T) {
	// Given a chunk filled through the callback, then dropped
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	state := World_Map_Load_Test {
		world_map = &world_map,
	}
	world_map.on_chunk_load = _world_map_load_test_callback
	world_map.chunk_load_data = &state
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 7})
	_world_map_drop_chunk(&world_map, {0, 0})

	// When the chunk is reused
	_world_map_ensure_chunk(&world_map, {0, 0})

	// Then the old tile is gone and the callback filled the chunk again
	testing.expect_value(t, state.calls, 2)
	old_tile, _ := world_map_get(&world_map, {0, 0})
	testing.expect_value(t, old_tile.type, 0)
	callback_tile, _ := world_map_get(&world_map, {1, 1})
	testing.expect_value(t, callback_tile.type, 99)
}

@(private)
World_Map_Unload_Test :: struct {
	world_map: ^Test_World_Map,
	calls:     int,
	position:  Tile_Position,
	layer_0:   Test_Tile,
	layer_1:   Test_Tile,
	found:     bool,
}

@(private)
_world_map_unload_test_callback :: proc(user_data: rawptr, position: Tile_Position) {
	state := (^World_Map_Unload_Test)(user_data)
	state.calls += 1
	state.position = position
	local := Tile_Position{position.x * 4, position.y * 4}
	state.layer_0, state.found = world_map_get(state.world_map, local, 0)
	state.layer_1, _ = world_map_get(state.world_map, local, 1)
}

@(test)
world_map_chunk_unload_callback_fires_for_a_dropped_chunk :: proc(t: ^testing.T) {
	// Given a two-layer map with a tile in the chunk
	world_map := test_world_map_make(layer_count = 2)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 42}, 0)
	state := World_Map_Unload_Test {
		world_map = &world_map,
	}
	world_map.on_chunk_unload = _world_map_unload_test_callback
	world_map.chunk_unload_data = &state

	// When the chunk is dropped
	dropped := _world_map_drop_chunk(&world_map, {0, 0})

	// Then the callback ran once and saw the tile before it was cleared
	testing.expect_value(t, dropped, true)
	testing.expect_value(t, state.calls, 1)
	testing.expect_value(t, state.position, Tile_Position{0, 0})
	testing.expect_value(t, state.found, true)
	testing.expect_value(t, state.layer_0.type, 42)
}

@(test)
world_map_chunk_unload_callback_skips_a_kept_chunk :: proc(t: ^testing.T) {
	// Given a map with a chunk in view and an unload callback
	world_map := test_world_map_make(layer_count = 2)
	defer world_map_destroy(&world_map)
	state := World_Map_Unload_Test {
		world_map = &world_map,
	}
	world_map.on_chunk_unload = _world_map_unload_test_callback
	world_map.chunk_unload_data = &state
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{160, 160}

	// When the streaming update keeps the visible chunk
	world_map_update(&world_map, camera, screen_size, 1, 2)

	// Then the unload callback did not run
	testing.expect_value(t, state.calls, 0)
	_, found := _world_map_get_chunk(&world_map, {0, 0})
	testing.expect_value(t, found, true)
}

@(test)
world_map_chunk_unload_callback_reads_every_layer :: proc(t: ^testing.T) {
	// Given a two-layer chunk with a different tile in each layer
	world_map := test_world_map_make(layer_count = 2)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 7}, 0)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 9}, 1)
	state := World_Map_Unload_Test {
		world_map = &world_map,
	}
	world_map.on_chunk_unload = _world_map_unload_test_callback
	world_map.chunk_unload_data = &state

	// When the chunk is dropped
	_world_map_drop_chunk(&world_map, {0, 0})

	// Then the callback read both layers
	testing.expect_value(t, state.calls, 1)
	testing.expect_value(t, state.layer_0.type, 7)
	testing.expect_value(t, state.layer_1.type, 9)
}
