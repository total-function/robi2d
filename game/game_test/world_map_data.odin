package game_test

import "../../engine"
import "base:runtime"

WORLD_MAP_ASSET_RELATIVE_FILE_PATH :: "assets/world_initial.json"

world_initial_tile_names := [?]engine.World_Map_Asset_Tile_Name(World_Tile) {
	{name = "path", tile = .Path},
	{name = "tree", tile = .Tree},
	{name = "rock", tile = .Rock},
	{name = "water", tile = .Water},
}

world_initial_layer_names := [?]engine.World_Map_Asset_Layer_Name {
	{name = "terrain", layer = int(World_Layer.Terrain)},
	{name = "decoration", layer = int(World_Layer.Decoration)},
	{name = "overlay", layer = int(World_Layer.Overlay)},
}

world_initial_map_load :: proc(
	world_map: ^engine.World_Map(World_Tile),
	allocator: runtime.Allocator,
) -> bool {
	return engine.world_map_asset_load(
		world_map,
		#load(WORLD_MAP_ASSET_RELATIVE_FILE_PATH),
		engine.World_Map_Asset_Config(World_Tile) {
			tile_names = world_initial_tile_names[:],
			layer_names = world_initial_layer_names[:],
			allocator = allocator,
		},
	)
}
