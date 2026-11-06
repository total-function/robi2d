#+build !js
package engine

import "core:mem"
import "core:testing"

Asset_Tile :: enum {
	None,
	Grass,
	Path,
}

Asset_World_Map :: World_Map(Asset_Tile)

asset_world_map_make :: proc(layer_count: int = 2) -> Asset_World_Map {
	world_map: Asset_World_Map
	world_map_init(
		&world_map,
		World_Map_Config(Asset_Tile) {
			tile_size = 16,
			chunk_width = 4,
			chunk_height = 4,
			layer_count = layer_count,
		},
	)
	return world_map
}

asset_tile_names := [?]World_Map_Asset_Tile_Name(Asset_Tile) {
	{name = "grass", tile = .Grass},
	{name = "path", tile = .Path},
}

asset_layer_names := [?]World_Map_Asset_Layer_Name {
	{name = "ground", layer = 0},
	{name = "overlay", layer = 1},
	{name = "beyond_layers", layer = 5},
}

asset_config :: proc(allocator := context.temp_allocator) -> World_Map_Asset_Config(Asset_Tile) {
	return {
		tile_names = asset_tile_names[:],
		layer_names = asset_layer_names[:],
		allocator = allocator,
	}
}

@(test)
world_map_asset_load_when_valid :: proc(t: ^testing.T) {
	// Given
	world_map := asset_world_map_make()
	defer world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "ground", "tile": "path", "positions": [[1, 2], [3, -1]]}, {"layer": "overlay", "tile": "grass", "positions": [[0, 0]]}]}`

	// When
	loaded := world_map_asset_load(&world_map, transmute([]u8)string(json_data), asset_config())

	// Then
	testing.expect(t, loaded)

	tile, found := world_map_get(&world_map, {1, 2}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Path)

	tile, found = world_map_get(&world_map, {3, -1}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Path)

	tile, found = world_map_get(&world_map, {0, 0}, 1)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Grass)

	mem.free_all(context.temp_allocator)
}

@(test)
world_map_asset_load_when_invalid_json :: proc(t: ^testing.T) {
	// Given
	world_map := asset_world_map_make()
	defer world_map_destroy(&world_map)
	json_data := `{"tiles": {`

	// When
	loaded := world_map_asset_load(&world_map, transmute([]u8)string(json_data), asset_config())

	// Then
	testing.expect(t, !loaded)
	testing.expect_value(t, len(world_map.chunks), 0)

	mem.free_all(context.temp_allocator)
}

@(test)
world_map_asset_load_when_unknown_tile_name :: proc(t: ^testing.T) {
	// Given
	world_map := asset_world_map_make()
	defer world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "ground", "tile": "lava", "positions": [[1, 1]]}, {"layer": "ground", "tile": "path", "positions": [[2, 2]]}]}`

	// When
	loaded := world_map_asset_load(&world_map, transmute([]u8)string(json_data), asset_config())

	// Then
	testing.expect(t, loaded)

	tile, found := world_map_get(&world_map, {1, 1}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.None)

	tile, found = world_map_get(&world_map, {2, 2}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Path)

	mem.free_all(context.temp_allocator)
}

@(test)
world_map_asset_load_when_unknown_layer_name :: proc(t: ^testing.T) {
	// Given
	world_map := asset_world_map_make()
	defer world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "sky", "tile": "path", "positions": [[5, 5]]}]}`

	// When
	loaded := world_map_asset_load(&world_map, transmute([]u8)string(json_data), asset_config())

	// Then
	testing.expect(t, loaded)
	_, found := world_map_get(&world_map, {5, 5}, 0)
	testing.expect(t, !found)
	testing.expect_value(t, len(world_map.chunks), 0)

	mem.free_all(context.temp_allocator)
}

@(test)
world_map_asset_load_when_layer_out_of_range :: proc(t: ^testing.T) {
	// Given
	world_map := asset_world_map_make(layer_count = 2)
	defer world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "beyond_layers", "tile": "path", "positions": [[5, 5]]}]}`

	// When
	loaded := world_map_asset_load(&world_map, transmute([]u8)string(json_data), asset_config())

	// Then
	testing.expect(t, loaded)
	_, found := world_map_get(&world_map, {5, 5}, 0)
	testing.expect(t, !found)
	testing.expect_value(t, len(world_map.chunks), 0)

	mem.free_all(context.temp_allocator)
}

@(test)
world_map_asset_load_skips_positions_outside_the_extent :: proc(t: ^testing.T) {
	// Given a bounded map and a file with one inside and one outside position
	world_map: Asset_World_Map
	extent: Tile_Position = {1, 1}
	world_map_init(
		&world_map,
		World_Map_Config(Asset_Tile) {
			tile_size = 16,
			chunk_width = 4,
			chunk_height = 4,
			layer_count = 2,
			extent = extent,
		},
	)
	defer world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "ground", "tile": "path", "positions": [[1, 1], [4, 0]]}]}`

	// When
	loaded := world_map_asset_load(&world_map, transmute([]u8)string(json_data), asset_config())

	// Then the inside tile is stored and the outside tile is skipped
	testing.expect(t, loaded)
	tile, found := world_map_get(&world_map, {1, 1})
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Path)
	_, found = world_map_get(&world_map, {4, 0})
	testing.expect_value(t, found, false)
	testing.expect_value(t, len(world_map.chunks), 1)
}

@(test)
world_map_asset_load_chunk_filter_paints_one_chunk :: proc(t: ^testing.T) {
	// Given a file with positions in two chunks
	world_map := asset_world_map_make()
	defer world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "ground", "tile": "path", "positions": [[1, 1], [4, 0]]}]}`
	config := asset_config()
	config.chunk_filter = Tile_Position{0, 0}

	// When only chunk 0,0 is loaded
	loaded := world_map_asset_load(&world_map, transmute([]u8)string(json_data), config)

	// Then only the position in that chunk is painted
	testing.expect(t, loaded)
	_, inside_found := world_map_get(&world_map, {1, 1})
	testing.expect(t, inside_found)
	_, outside_found := world_map_get(&world_map, {4, 0})
	testing.expect_value(t, outside_found, false)
	testing.expect_value(t, len(world_map.chunks), 1)
}
