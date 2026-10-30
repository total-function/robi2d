package tests_unit

import "core:mem"
import "core:testing"

import under_test "../../engine"

Asset_Tile :: enum {
	None,
	Grass,
	Path,
}

Asset_World_Map :: under_test.World_Map(Asset_Tile)

asset_world_map_make :: proc(layer_count: int = 2) -> Asset_World_Map {
	world_map: Asset_World_Map
	under_test.world_map_init(
		&world_map,
		under_test.World_Map_Config(Asset_Tile) {
			tile_size = 16,
			chunk_width = 4,
			chunk_height = 4,
			layer_count = layer_count,
		},
	)
	return world_map
}

asset_tile_names := [?]under_test.World_Map_Asset_Tile_Name(Asset_Tile) {
	{name = "grass", tile = .Grass},
	{name = "path", tile = .Path},
}

asset_layer_names := [?]under_test.World_Map_Asset_Layer_Name {
	{name = "ground", layer = 0},
	{name = "overlay", layer = 1},
	{name = "beyond_layers", layer = 5},
}

asset_config :: proc(
	allocator := context.temp_allocator,
) -> under_test.World_Map_Asset_Config(Asset_Tile) {
	return {
		tile_names = asset_tile_names[:],
		layer_names = asset_layer_names[:],
		allocator = allocator,
	}
}

@(test)
test_world_map_asset_load_when_valid :: proc(t: ^testing.T) {
	//Given
	world_map := asset_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "ground", "tile": "path", "positions": [[1, 2], [3, -1]]}, {"layer": "overlay", "tile": "grass", "positions": [[0, 0]]}]}`

	//When
	loaded := under_test.world_map_asset_load(
		&world_map,
		transmute([]u8)string(json_data),
		asset_config(),
	)

	//Then
	testing.expect(t, loaded)

	tile, found := under_test.world_map_get(&world_map, {1, 2}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Path)

	tile, found = under_test.world_map_get(&world_map, {3, -1}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Path)

	tile, found = under_test.world_map_get(&world_map, {0, 0}, 1)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Grass)

	mem.free_all(context.temp_allocator)
}

@(test)
test_world_map_asset_load_when_invalid_json :: proc(t: ^testing.T) {
	//Given
	world_map := asset_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	json_data := `{"tiles": {`

	//When
	loaded := under_test.world_map_asset_load(
		&world_map,
		transmute([]u8)string(json_data),
		asset_config(),
	)

	//Then
	testing.expect(t, !loaded)
	testing.expect_value(t, len(world_map.chunks), 0)

	mem.free_all(context.temp_allocator)
}

@(test)
test_world_map_asset_load_when_unknown_tile_name :: proc(t: ^testing.T) {
	//Given
	world_map := asset_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "ground", "tile": "lava", "positions": [[1, 1]]}, {"layer": "ground", "tile": "path", "positions": [[2, 2]]}]}`

	//When
	loaded := under_test.world_map_asset_load(
		&world_map,
		transmute([]u8)string(json_data),
		asset_config(),
	)

	//Then
	testing.expect(t, loaded)

	tile, found := under_test.world_map_get(&world_map, {1, 1}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.None)

	tile, found = under_test.world_map_get(&world_map, {2, 2}, 0)
	testing.expect(t, found)
	testing.expect_value(t, tile, Asset_Tile.Path)

	mem.free_all(context.temp_allocator)
}

@(test)
test_world_map_asset_load_when_unknown_layer_name :: proc(t: ^testing.T) {
	//Given
	world_map := asset_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "sky", "tile": "path", "positions": [[5, 5]]}]}`

	//When
	loaded := under_test.world_map_asset_load(
		&world_map,
		transmute([]u8)string(json_data),
		asset_config(),
	)

	//Then
	testing.expect(t, loaded)
	_, found := under_test.world_map_get(&world_map, {5, 5}, 0)
	testing.expect(t, !found)
	testing.expect_value(t, len(world_map.chunks), 0)

	mem.free_all(context.temp_allocator)
}

@(test)
test_world_map_asset_load_when_layer_out_of_range :: proc(t: ^testing.T) {
	//Given
	world_map := asset_world_map_make(layer_count = 2)
	defer under_test.world_map_destroy(&world_map)
	json_data := `{"tiles": [{"layer": "beyond_layers", "tile": "path", "positions": [[5, 5]]}]}`

	//When
	loaded := under_test.world_map_asset_load(
		&world_map,
		transmute([]u8)string(json_data),
		asset_config(),
	)

	//Then
	testing.expect(t, loaded)
	_, found := under_test.world_map_get(&world_map, {5, 5}, 0)
	testing.expect(t, !found)
	testing.expect_value(t, len(world_map.chunks), 0)

	mem.free_all(context.temp_allocator)
}
