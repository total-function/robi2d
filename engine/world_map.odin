package engine

import "base:intrinsics"

World_Map_Position :: [2]int

World_Map_Chunk :: struct($Tile: typeid) where intrinsics.type_is_struct(Tile) {
	chunk_width:  int,
	chunk_height: int,
	tile_size:    int, // tile_size == tile_width == tile_height
	tile_array:   []Tile,
}

World_Map :: struct($Tile: typeid) {
	width:    int,
	height:   int,
	grid_map: map[World_Map_Position]World_Map_Chunk(Tile),
}
