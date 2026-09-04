package engine

import "base:runtime"
import "core:slice"

World_Map_Position :: [2]int

World_Map_Chunk :: struct($Tile: typeid) {
	grid: Grid_Map(Tile),
}

World_Map_Chunk_Entry :: struct($Tile: typeid) {
	position: World_Map_Position,
	chunk:    World_Map_Chunk(Tile),
}

World_Map :: struct($Tile: typeid) {
	tile_size:    int,
	chunk_tile_w: int,
	chunk_tile_h: int,
	world_extent: Maybe(World_Map_Position),
	chunks:       [dynamic]World_Map_Chunk_Entry(Tile),
	allocator:    runtime.Allocator,
}

_world_map_chunk_entry_order :: proc(
	left, right: World_Map_Position,
) -> slice.Ordering {
	if left.y < right.y do return .Less
	if left.y > right.y do return .Greater
	if left.x < right.x do return .Less
	if left.x > right.x do return .Greater
	return .Equal
}

_world_map_chunk_entry_order_by_position :: proc(
	entry: World_Map_Chunk_Entry($Tile),
	position: World_Map_Position,
) -> slice.Ordering {
	return _world_map_chunk_entry_order(entry.position, position)
}

world_map_init :: proc(
	world_map: ^World_Map($Tile),
	tile_size: int,
	chunk_tile_w: int,
	chunk_tile_h: int,
	world_extent: Maybe(World_Map_Position),
	allocator: runtime.Allocator = context.allocator,
) {
	world_map.tile_size = tile_size
	world_map.chunk_tile_w = chunk_tile_w
	world_map.chunk_tile_h = chunk_tile_h
	world_map.world_extent = world_extent
	world_map.allocator = allocator
	world_map.chunks = make([dynamic]World_Map_Chunk_Entry(Tile), allocator)
}

world_map_destroy :: proc(world_map: ^World_Map($Tile)) {
	for chunk_entry in world_map.chunks {
		grid_map_destroy(chunk_entry.chunk.grid)
	}
	delete(world_map.chunks)
}

world_map_pixel_position_to_tile_position :: proc(
	world_map: World_Map($Tile),
	pixel_position: Pixel_Position,
) -> Grid_Map_Position {
	return pixel_position / world_map.tile_size
}

world_map_tile_position_to_chunk_position :: proc(
	world_map: World_Map($Tile),
	tile_position: Grid_Map_Position,
) -> World_Map_Position {
	return tile_position / {world_map.chunk_tile_w, world_map.chunk_tile_h}
}

world_map_tile_position_to_local_position :: proc(
	world_map: World_Map($Tile),
	tile_position: Grid_Map_Position,
) -> Grid_Map_Position {
	return tile_position % {world_map.chunk_tile_w, world_map.chunk_tile_h}
}

world_map_chunk_position_to_pixel_position :: proc(
	world_map: World_Map($Tile),
	chunk_position: World_Map_Position,
) -> Pixel_Position {
	return chunk_position * {world_map.chunk_tile_w * world_map.tile_size, world_map.chunk_tile_h * world_map.tile_size}
}

_world_map_chunk_index :: proc(
	world_map: World_Map($Tile),
	chunk_position: World_Map_Position,
) -> (index: int, found: bool) {
	return slice.binary_search_by(
		world_map.chunks[:],
		chunk_position,
		_world_map_chunk_entry_order_by_position,
	)
}

world_map_ensure_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: World_Map_Position,
) -> ^World_Map_Chunk(Tile) {
	if world_map.world_extent != nil {
		extent := world_map.world_extent.?
		assert(
			chunk_position.x >= 0 &&
				chunk_position.x < extent.x &&
				chunk_position.y >= 0 &&
				chunk_position.y < extent.y,
			"world_map_ensure_chunk: chunk position is out of the world extent",
		)
	}

	index, chunk_found := _world_map_chunk_index(world_map^, chunk_position)
	if chunk_found {
		return &world_map.chunks[index].chunk
	}

	chunk := World_Map_Chunk(Tile) {
		grid = Grid_Map(Tile) {
			grid_width  = world_map.chunk_tile_w,
			grid_height = world_map.chunk_tile_h,
			cell_size   = world_map.tile_size,
		},
	}
	grid_map_init(&chunk.grid, world_map.allocator)

	entry := World_Map_Chunk_Entry(Tile) {
		position = chunk_position,
		chunk    = chunk,
	}
	append(&world_map.chunks, World_Map_Chunk_Entry(Tile){})
	i := len(world_map.chunks) - 1
	for i > index {
		world_map.chunks[i] = world_map.chunks[i - 1]
		i -= 1
	}
	world_map.chunks[index] = entry

	return &world_map.chunks[index].chunk
}

world_map_drop_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: World_Map_Position,
) -> bool {
	index, found := _world_map_chunk_index(world_map^, chunk_position)
	if !found {
		return false
	}

	grid_map_destroy(world_map.chunks[index].chunk.grid)
	ordered_remove(&world_map.chunks, index)
	return true
}

world_map_get_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: World_Map_Position,
) -> (
	chunk: ^World_Map_Chunk(Tile),
	found: bool,
) {
	index, chunk_found := _world_map_chunk_index(world_map^, chunk_position)
	if !chunk_found {
		return nil, false
	}
	return &world_map.chunks[index].chunk, true
}

world_map_set_tile :: proc(
	world_map: ^World_Map($Tile),
	tile_position: Grid_Map_Position,
	tile: Tile,
) {
	chunk_position := world_map_tile_position_to_chunk_position(world_map^, tile_position)
	local_position := world_map_tile_position_to_local_position(world_map^, tile_position)
	chunk := world_map_ensure_chunk(world_map, chunk_position)
	grid_map_add(&chunk.grid, tile, local_position)
}

world_map_get_tile :: proc(
	world_map: ^World_Map($Tile),
	tile_position: Grid_Map_Position,
) -> (
	tile: Tile,
	found: bool,
) {
	chunk_position := world_map_tile_position_to_chunk_position(world_map^, tile_position)
	local_position := world_map_tile_position_to_local_position(world_map^, tile_position)
	chunk, chunk_found := world_map_get_chunk(world_map, chunk_position)
	if !chunk_found {
		return {}, false
	}
	return grid_map_get(chunk.grid, local_position), true
}