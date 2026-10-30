package engine

import "base:runtime"
import "core:encoding/json"

World_Map_Asset_Tile_Name :: struct($Tile: typeid) {
	name: string,
	tile: Tile,
}

World_Map_Asset_Layer_Name :: struct {
	name:  string,
	layer: int,
}

World_Map_Asset_Config :: struct($Tile: typeid) {
	// Translates the JSON `tile` names into the map's tile type. Empty means every tile name is
	// unknown, so no tile is painted.
	tile_names:  []World_Map_Asset_Tile_Name(Tile),
	// Translates the JSON `layer` names into layer indices. Empty means every layer name is
	// unknown, so no tile is painted.
	layer_names: []World_Map_Asset_Layer_Name,
	allocator:   runtime.Allocator, // zero value means context.allocator
}

@(private)
_World_Map_Asset_File :: struct {
	tiles: []_World_Map_Asset_File_Group,
}

@(private)
_World_Map_Asset_File_Group :: struct {
	layer:     string,
	tile:      string,
	positions: [][2]int,
}

// Paints the world map from a JSON asset. Each group in the file names a layer and a tile, then
// lists the tile positions to set. `config.tile_names` and `config.layer_names` translate those
// names into the map's tile type and layer indices.
//
// Positions are `[x, y]` tile coordinates. Unknown names and out of range layer indices are
// skipped with a warning, so one bad group cannot discard the rest of the file.
world_map_asset_load :: proc(
	world_map: ^World_Map($Tile),
	bytes: []u8,
	config: World_Map_Asset_Config(Tile),
) -> bool {
	allocator := config.allocator
	if allocator.procedure == nil {
		allocator = context.allocator
	}

	file: _World_Map_Asset_File
	if unmarshal_error := json.unmarshal(bytes, &file, allocator = allocator);
	   unmarshal_error != nil {
		logger_warnf("world map asset: failed to parse: %v", unmarshal_error)
		return false
	}

	for group in file.tiles {
		tile, tile_found := _world_map_asset_tile_from_name(config.tile_names, group.tile)
		if !tile_found {
			logger_warnf("world map asset: tile '%s' is not in tile_names", group.tile)
			continue
		}

		layer, layer_found := _world_map_asset_layer_from_name(config.layer_names, group.layer)
		if !layer_found {
			logger_warnf("world map asset: layer '%s' is not in layer_names", group.layer)
			continue
		}

		if layer < 0 || layer >= world_map.layer_count {
			logger_warnf(
				"world map asset: layer '%s' index %d is outside the map's %d layers",
				group.layer,
				layer,
				world_map.layer_count,
			)
			continue
		}

		for position in group.positions {
			world_map_set(world_map, position, tile, layer)
		}
	}

	return true
}

@(private)
_world_map_asset_tile_from_name :: proc(
	tile_names: []World_Map_Asset_Tile_Name($Tile),
	name: string,
) -> (
	tile: Tile,
	found: bool,
) {
	for entry in tile_names {
		if entry.name == name {
			return entry.tile, true
		}
	}
	return {}, false
}

@(private)
_world_map_asset_layer_from_name :: proc(
	layer_names: []World_Map_Asset_Layer_Name,
	name: string,
) -> (
	layer: int,
	found: bool,
) {
	for entry in layer_names {
		if entry.name == name {
			return entry.layer, true
		}
	}
	return 0, false
}
