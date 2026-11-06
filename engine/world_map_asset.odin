package engine

import "base:runtime"
import "core:encoding/json"
import "core:mem"

// World_Map_Asset_Tile_Name maps a JSON tile name to a tile value.
World_Map_Asset_Tile_Name :: struct($Tile: typeid) {
	name: string,
	tile: Tile,
}

// World_Map_Asset_Layer_Name maps a JSON layer name to a layer index.
World_Map_Asset_Layer_Name :: struct {
	name:  string,
	layer: int,
}

// World_Map_Asset_Config translates names and limits the load. See
// world_map_asset_load.
World_Map_Asset_Config :: struct($Tile: typeid) {
	// Translates the JSON `tile` names into the map's tile type. Empty means every tile name is
	// unknown, so no tile is painted.
	tile_names:   []World_Map_Asset_Tile_Name(Tile),
	// Translates the JSON `layer` names into layer indices. Empty means every layer name is
	// unknown, so no tile is painted.
	layer_names:  []World_Map_Asset_Layer_Name,
	// chunk_filter limits the load to one chunk. The zero value paints every
	// position. Use it from `World_Map.on_chunk_load` to refill a streamed chunk.
	chunk_filter: Maybe(Tile_Position),
	allocator:    runtime.Allocator, // zero value means context.allocator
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
// Positions are `[x, y]` tile coordinates. Unknown names, out of range layer
// indices, and positions outside a bounded map's extent are skipped with a
// warning, so one bad group cannot discard the rest of the file. Set
// `config.chunk_filter` to paint only the positions that belong to one chunk.
world_map_asset_load :: proc(
	world_map: ^World_Map($Tile),
	bytes: []u8,
	config: World_Map_Asset_Config(Tile),
) -> bool {
	allocator := config.allocator
	if allocator.procedure == nil {
		allocator = context.allocator
	}

	// Parse into an arena, so the strings and position slices are freed when the
	// load returns instead of leaking into the caller's allocator.
	parse_arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&parse_arena, allocator, allocator)
	defer mem.dynamic_arena_destroy(&parse_arena)

	file: _World_Map_Asset_File
	if unmarshal_error := json.unmarshal(
		bytes,
		&file,
		allocator = mem.dynamic_arena_allocator(&parse_arena),
	); unmarshal_error != nil {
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

		skipped_positions := 0
		for position in group.positions {
			if chunk_filter, has_filter := config.chunk_filter.?; has_filter {
				if world_map_tile_to_chunk(world_map^, position) != chunk_filter {
					continue
				}
			}
			if !world_map_set(world_map, position, tile, layer) {
				skipped_positions += 1
			}
		}
		if skipped_positions > 0 {
			logger_warnf(
				"world map asset: skipped %d position(s) outside the map extent",
				skipped_positions,
			)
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
