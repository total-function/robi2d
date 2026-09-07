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
	chunk_tile_width: int,
	chunk_tile_height: int,
	world_extent: Maybe(World_Map_Position),
	chunks:       [dynamic]World_Map_Chunk_Entry(Tile),
	free_chunks:  [dynamic]World_Map_Chunk(Tile),
	allocator:    runtime.Allocator,
}

_floor_div :: proc(value, divisor: int) -> int {
	quotient := value / divisor
	if value % divisor != 0 && (value < 0) != (divisor < 0) {
		quotient -= 1
	}
	return quotient
}

_floor_mod :: proc(value, divisor: int) -> int {
	remainder := value % divisor
	if remainder != 0 && (remainder < 0) != (divisor < 0) {
		remainder += divisor
	}
	return remainder
}

_world_map_chunk_entry_order :: proc(left, right: World_Map_Position) -> slice.Ordering {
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
	chunk_tile_width: int,
	chunk_tile_height: int,
	world_extent: Maybe(World_Map_Position),
	allocator: runtime.Allocator = context.allocator,
) {
	assert(tile_size > 0, "world_map_init: tile_size must be > 0")
	assert(chunk_tile_width > 0, "world_map_init: chunk_tile_width must be > 0")
	assert(chunk_tile_height > 0, "world_map_init: chunk_tile_height must be > 0")
	world_map.tile_size = tile_size
	world_map.chunk_tile_width = chunk_tile_width
	world_map.chunk_tile_height = chunk_tile_height
	world_map.world_extent = world_extent
	world_map.allocator = allocator
	world_map.chunks = make([dynamic]World_Map_Chunk_Entry(Tile), allocator)
	world_map.free_chunks = make([dynamic]World_Map_Chunk(Tile), allocator)
}

world_map_destroy :: proc(world_map: ^World_Map($Tile)) {
	for chunk_entry in world_map.chunks {
		grid_map_destroy(chunk_entry.chunk.grid)
	}
	for chunk in world_map.free_chunks {
		grid_map_destroy(chunk.grid)
	}
	delete(world_map.chunks)
	delete(world_map.free_chunks)
}

world_map_pixel_position_to_tile_position :: proc(
	world_map: World_Map($Tile),
	pixel_position: Pixel_Position,
) -> Grid_Map_Position {
	return {
		_floor_div(pixel_position.x, world_map.tile_size),
		_floor_div(pixel_position.y, world_map.tile_size),
	}
}

world_map_tile_position_to_chunk_position :: proc(
	world_map: World_Map($Tile),
	tile_position: Grid_Map_Position,
) -> World_Map_Position {
	return {
		_floor_div(tile_position.x, world_map.chunk_tile_width),
		_floor_div(tile_position.y, world_map.chunk_tile_height),
	}
}

world_map_tile_position_to_local_position :: proc(
	world_map: World_Map($Tile),
	tile_position: Grid_Map_Position,
) -> Grid_Map_Position {
	return {
		_floor_mod(tile_position.x, world_map.chunk_tile_width),
		_floor_mod(tile_position.y, world_map.chunk_tile_height),
	}
}

world_map_chunk_position_to_pixel_position :: proc(
	world_map: World_Map($Tile),
	chunk_position: World_Map_Position,
) -> Pixel_Position {
	return(
		chunk_position *
		{
				world_map.chunk_tile_width * world_map.tile_size,
				world_map.chunk_tile_height * world_map.tile_size,
			} \
	)
}

_world_map_chunk_index :: proc(
	world_map: World_Map($Tile),
	chunk_position: World_Map_Position,
) -> (
	index: int,
	found: bool,
) {
	return slice.binary_search_by(
		world_map.chunks[:],
		chunk_position,
		_world_map_chunk_entry_order_by_position,
	)
}

_world_map_assert_chunk_in_extent :: proc(
	world_map: World_Map($Tile),
	chunk_position: World_Map_Position,
) {
	extent, has_extent := world_map.world_extent.?
	if has_extent {
		assert(
			chunk_position.x >= 0 &&
				chunk_position.x < extent.x &&
				chunk_position.y >= 0 &&
				chunk_position.y < extent.y,
			"world_map_ensure_chunk: chunk position is out of the world extent",
		)
	}
}

_world_map_allocate_chunk :: proc(world_map: ^World_Map($Tile)) -> World_Map_Chunk(Tile) {
	if len(world_map.free_chunks) > 0 {
		chunk := pop(&world_map.free_chunks)
		chunk.grid.grid_width = world_map.chunk_tile_width
		chunk.grid.grid_height = world_map.chunk_tile_height
		chunk.grid.cell_size = world_map.tile_size
		resize(&chunk.grid.cell_array, world_map.chunk_tile_width * world_map.chunk_tile_height)
		for &cell in chunk.grid.cell_array {
			cell = Tile{}
		}
		return chunk
	}
	chunk := World_Map_Chunk(Tile) {
		grid = Grid_Map(Tile) {
			grid_width = world_map.chunk_tile_width,
			grid_height = world_map.chunk_tile_height,
			cell_size = world_map.tile_size,
		},
	}
	grid_map_init(&chunk.grid, world_map.allocator)
	return chunk
}

_world_map_insert_chunk_sorted :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: World_Map_Position,
	chunk: World_Map_Chunk(Tile),
	index: int,
) -> ^World_Map_Chunk(Tile) {
	entry := World_Map_Chunk_Entry(Tile) {
		position = chunk_position,
		chunk    = chunk,
	}
	append(&world_map.chunks, World_Map_Chunk_Entry(Tile){})
	insert_index := len(world_map.chunks) - 1
	for insert_index > index {
		world_map.chunks[insert_index] = world_map.chunks[insert_index - 1]
		insert_index -= 1
	}
	world_map.chunks[index] = entry
	return &world_map.chunks[index].chunk
}

world_map_ensure_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: World_Map_Position,
) -> ^World_Map_Chunk(Tile) {
	_world_map_assert_chunk_in_extent(world_map^, chunk_position)

	index, chunk_found := _world_map_chunk_index(world_map^, chunk_position)
	if chunk_found {
		return &world_map.chunks[index].chunk
	}
	chunk := _world_map_allocate_chunk(world_map)
	return _world_map_insert_chunk_sorted(world_map, chunk_position, chunk, index)
}

world_map_drop_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: World_Map_Position,
) -> bool {
	index, found := _world_map_chunk_index(world_map^, chunk_position)
	if !found {
		return false
	}

	// Retired chunks keep their cell_array for reuse by ensure_chunk.
	append(&world_map.free_chunks, world_map.chunks[index].chunk)
	ordered_remove(&world_map.chunks, index)
	return true
}

_world_map_chunk_in_extent :: proc(
	world_map: World_Map($Tile),
	chunk_position: World_Map_Position,
) -> bool {
	extent, has_extent := world_map.world_extent.?
	if !has_extent do return true
	return(
		chunk_position.x >= 0 &&
		chunk_position.x < extent.x &&
		chunk_position.y >= 0 &&
		chunk_position.y < extent.y \
	)
}

world_map_load_visible :: proc(
	world_map: ^World_Map($Tile),
	camera: Camera,
	screen_size: Vec2,
	load_ring: int = 1,
) {
	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, world_map.tile_size)
	chunk_min := world_map_tile_position_to_chunk_position(world_map^, tile_min)
	chunk_max := world_map_tile_position_to_chunk_position(world_map^, tile_max)

	for chunk_y in chunk_min.y - load_ring ..= chunk_max.y + load_ring {
		for chunk_x in chunk_min.x - load_ring ..= chunk_max.x + load_ring {
			chunk_position := World_Map_Position{chunk_x, chunk_y}
			if !_world_map_chunk_in_extent(world_map^, chunk_position) do continue
			world_map_ensure_chunk(world_map, chunk_position)
		}
	}
}

world_map_drop_far_chunks :: proc(
	world_map: ^World_Map($Tile),
	camera: Camera,
	screen_size: Vec2,
	unload_ring: int = 2,
) {
	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, world_map.tile_size)
	chunk_min := world_map_tile_position_to_chunk_position(world_map^, tile_min)
	chunk_max := world_map_tile_position_to_chunk_position(world_map^, tile_max)

	chunk_list_index := 0
	for chunk_list_index < len(world_map.chunks) {
		position := world_map.chunks[chunk_list_index].position
		if position.x < chunk_min.x - unload_ring ||
		   position.x > chunk_max.x + unload_ring ||
		   position.y < chunk_min.y - unload_ring ||
		   position.y > chunk_max.y + unload_ring {
			world_map_drop_chunk(world_map, position)
		} else {
			chunk_list_index += 1
		}
	}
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
