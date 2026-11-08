package engine

import "base:runtime"
import "core:math"
import "core:slice"

// Tile_Position is a tile coordinate as {x, y}. Negative values are valid.
Tile_Position :: [2]int
// Pixel_Position is an integer pixel coordinate as {x, y}.
Pixel_Position :: [2]int

// World_Map_Config describes a new world map. tile_size is in pixels and chunk
// sizes are in tiles.
World_Map_Config :: struct($Tile: typeid) {
	tile_size:    int,
	layer_count:  int, // 0 means 1
	// chunk_width and chunk_height are in tiles.
	chunk_width:  int,
	chunk_height: int,
	// extent is the world size in chunks. Empty means unbounded.
	extent:       Maybe(Tile_Position),
	allocator:    runtime.Allocator, // zero value means context.allocator
}

// World_Map_Chunk holds one tile layer array for a chunk.
World_Map_Chunk :: struct($Tile: typeid) {
	layers: [dynamic]_Tile_Layer(Tile),
}

// World_Map_Chunk_Entry pairs a chunk with its chunk coordinate.
World_Map_Chunk_Entry :: struct($Tile: typeid) {
	position: Tile_Position,
	chunk:    World_Map_Chunk(Tile),
}

// World_Map is a chunked tile map. tile_size is in pixels and chunk sizes are in
// tiles. on_chunk_load fills a chunk when it streams in, and on_chunk_unload
// saves it before the chunk is recycled.
World_Map :: struct($Tile: typeid) {
	tile_size:         int,
	chunk_width:       int,
	chunk_height:      int,
	layer_count:       int,
	// world_extent is the world size in chunks. Empty means unbounded.
	world_extent:      Maybe(Tile_Position),
	// chunks holds the loaded chunks, sorted by position.
	chunks:            [dynamic]World_Map_Chunk_Entry(Tile),
	// free_chunks holds dropped chunks that can be reused.
	free_chunks:       [dynamic]World_Map_Chunk(Tile),
	allocator:         runtime.Allocator,
	// on_chunk_load runs after a chunk is allocated, including a chunk reused
	// from the free list. A reused chunk is cleared before the call, so a
	// streamed map can fill every tile it needs. With no callback, a dropped
	// chunk is still cleared when it comes back.
	on_chunk_load:     proc(user_data: rawptr, position: Tile_Position),
	// chunk_load_data is the erased game pointer passed to on_chunk_load. The
	// caller owns it and keeps it valid while the map streams.
	chunk_load_data:   rawptr,
	// on_chunk_unload runs before a dropped chunk is cleared and recycled. The
	// chunk is still in the map, so the callback reads its current tiles. Use it
	// to save edits or remove the chunk's entities. The chunk can be reused for
	// another position after the call.
	on_chunk_unload:   proc(user_data: rawptr, position: Tile_Position),
	// chunk_unload_data is the erased game pointer passed to on_chunk_unload. The
	// caller owns it and keeps it valid while the map streams.
	chunk_unload_data: rawptr,
}

@(private)
_Tile_Layer :: struct($Tile: typeid) {
	width:  int,
	height: int,
	cells:  [dynamic]Tile,
}

@(private)
_world_map_tile_layer_init :: proc(
	layer: ^_Tile_Layer($Tile),
	width: int,
	height: int,
	allocator: runtime.Allocator,
) {
	layer.width = width
	layer.height = height
	layer.cells = make([dynamic]Tile, allocator)
	resize(&layer.cells, width * height)
}

@(private)
_world_map_tile_layer_destroy :: proc(layer: _Tile_Layer($Tile)) {
	delete(layer.cells)
}

@(private)
_world_map_tile_layer_index :: proc(layer: _Tile_Layer($Tile), position: Tile_Position) -> int {
	assert(
		position.x >= 0 &&
		position.x < layer.width &&
		position.y >= 0 &&
		position.y < layer.height,
		"_world_map_tile_layer_index: position out of bounds for layer",
	)
	return position.y * layer.width + position.x
}

@(private)
_world_map_tile_layer_set :: proc(
	layer: ^_Tile_Layer($Tile),
	position: Tile_Position,
	tile: Tile,
) {
	layer.cells[_world_map_tile_layer_index(layer^, position)] = tile
}

@(private)
_world_map_tile_layer_get :: proc(layer: _Tile_Layer($Tile), position: Tile_Position) -> Tile {
	return layer.cells[_world_map_tile_layer_index(layer, position)]
}

@(private)
_world_map_tile_layer_reset :: proc(layer: ^_Tile_Layer($Tile), width: int, height: int) {
	layer.width = width
	layer.height = height
	resize(&layer.cells, width * height)
	for &cell in layer.cells {
		cell = Tile{}
	}
}

@(private)
_world_map_floor_div :: proc(value, divisor: int) -> int {
	quotient := value / divisor
	if value % divisor != 0 && (value < 0) != (divisor < 0) {
		quotient -= 1
	}
	return quotient
}

@(private)
_world_map_floor_mod :: proc(value, divisor: int) -> int {
	remainder := value % divisor
	if remainder != 0 && (remainder < 0) != (divisor < 0) {
		remainder += divisor
	}
	return remainder
}

@(private)
_world_map_chunk_entry_order :: proc(left, right: Tile_Position) -> slice.Ordering {
	if left.y < right.y {
		return .Less
	}
	if left.y > right.y {
		return .Greater
	}
	if left.x < right.x {
		return .Less
	}
	if left.x > right.x {
		return .Greater
	}
	return .Equal
}

@(private)
_world_map_chunk_entry_order_by_position :: proc(
	entry: World_Map_Chunk_Entry($Tile),
	position: Tile_Position,
) -> slice.Ordering {
	return _world_map_chunk_entry_order(entry.position, position)
}

@(private)
_world_map_assert_layer :: proc(world_map: World_Map($Tile), layer: int) {
	assert(
		layer >= 0 && layer < world_map.layer_count,
		"_world_map_assert_layer: layer is out of range",
	)
}

// world_map_init sets the map config and allocates empty chunk lists from
// config.allocator. Call world_map_destroy when done.
world_map_init :: proc(world_map: ^World_Map($Tile), config: World_Map_Config(Tile)) {
	layer_count := config.layer_count
	if layer_count <= 0 {
		layer_count = 1
	}
	allocator := config.allocator
	if allocator.procedure == nil {
		allocator = context.allocator
	}

	assert(config.tile_size > 0, "world_map_init: tile_size must be > 0")
	assert(config.chunk_width > 0, "world_map_init: chunk_width must be > 0")
	assert(config.chunk_height > 0, "world_map_init: chunk_height must be > 0")
	if extent, has_extent := config.extent.?; has_extent {
		assert(extent.x > 0 && extent.y > 0, "world_map_init: extent must be > 0 in both axes")
	}
	world_map.tile_size = config.tile_size
	world_map.chunk_width = config.chunk_width
	world_map.chunk_height = config.chunk_height
	world_map.layer_count = layer_count
	world_map.world_extent = config.extent
	world_map.allocator = allocator
	world_map.chunks = make([dynamic]World_Map_Chunk_Entry(Tile), allocator)
	world_map.free_chunks = make([dynamic]World_Map_Chunk(Tile), allocator)
}

// world_map_destroy frees every loaded and recycled chunk, then the chunk lists.
world_map_destroy :: proc(world_map: ^World_Map($Tile)) {
	for chunk_entry in world_map.chunks {
		_world_map_chunk_destroy(chunk_entry.chunk)
	}
	for chunk in world_map.free_chunks {
		_world_map_chunk_destroy(chunk)
	}
	delete(world_map.chunks)
	delete(world_map.free_chunks)
}

@(private)
_world_map_chunk_destroy :: proc(chunk: World_Map_Chunk($Tile)) {
	for layer in chunk.layers {
		_world_map_tile_layer_destroy(layer)
	}
	delete(chunk.layers)
}

// world_map_pixel_to_tile converts an integer pixel position to a tile position.
world_map_pixel_to_tile :: proc(
	world_map: World_Map($Tile),
	pixel_position: Pixel_Position,
) -> Tile_Position {
	return {
		_world_map_floor_div(pixel_position.x, world_map.tile_size),
		_world_map_floor_div(pixel_position.y, world_map.tile_size),
	}
}

// world_map_pixel_vec_to_tile converts a float pixel position to a tile
// position. It floors before the conversion, so a negative position maps to the
// tile that contains it, not the tile toward zero.
world_map_pixel_vec_to_tile :: proc(
	world_map: World_Map($Tile),
	pixel_position: Vec2,
) -> Tile_Position {
	return world_map_pixel_to_tile(
		world_map,
		Pixel_Position {
			int(math.floor_f32(pixel_position.x)),
			int(math.floor_f32(pixel_position.y)),
		},
	)
}

// world_map_tile_to_pixel converts a tile position to the top-left pixel of
// that tile. Negative tiles map to negative pixels.
world_map_tile_to_pixel :: proc(
	world_map: World_Map($Tile),
	tile_position: Tile_Position,
) -> Pixel_Position {
	return {tile_position.x * world_map.tile_size, tile_position.y * world_map.tile_size}
}

// world_map_tile_to_pixel_vec is the float form of world_map_tile_to_pixel.
world_map_tile_to_pixel_vec :: proc(
	world_map: World_Map($Tile),
	tile_position: Tile_Position,
) -> Vec2 {
	pixel := world_map_tile_to_pixel(world_map, tile_position)
	return {f32(pixel.x), f32(pixel.y)}
}

// world_map_tile_rect returns the pixel rectangle covered by one tile.
world_map_tile_rect :: proc(world_map: World_Map($Tile), tile_position: Tile_Position) -> Rect {
	pixel := world_map_tile_to_pixel(world_map, tile_position)
	return {f32(pixel.x), f32(pixel.y), f32(world_map.tile_size), f32(world_map.tile_size)}
}

// world_map_tile_to_chunk returns the chunk that holds a tile position. Negative
// tiles use floor division.
world_map_tile_to_chunk :: proc(
	world_map: World_Map($Tile),
	tile_position: Tile_Position,
) -> Tile_Position {
	return {
		_world_map_floor_div(tile_position.x, world_map.chunk_width),
		_world_map_floor_div(tile_position.y, world_map.chunk_height),
	}
}

@(private)
_world_map_tile_to_local :: proc(
	world_map: World_Map($Tile),
	tile_position: Tile_Position,
) -> Tile_Position {
	return {
		_world_map_floor_mod(tile_position.x, world_map.chunk_width),
		_world_map_floor_mod(tile_position.y, world_map.chunk_height),
	}
}

@(private)
_world_map_chunk_index :: proc(
	world_map: World_Map($Tile),
	chunk_position: Tile_Position,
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

@(private)
_world_map_assert_chunk_in_extent :: proc(
	world_map: World_Map($Tile),
	chunk_position: Tile_Position,
) {
	extent, has_extent := world_map.world_extent.?
	if has_extent {
		assert(
			chunk_position.x >= 0 &&
			chunk_position.x < extent.x &&
			chunk_position.y >= 0 &&
			chunk_position.y < extent.y,
			"_world_map_ensure_chunk: chunk position is out of the world extent",
		)
	}
}

@(private)
_world_map_allocate_chunk :: proc(world_map: ^World_Map($Tile)) -> World_Map_Chunk(Tile) {
	if len(world_map.free_chunks) > 0 {
		chunk := pop(&world_map.free_chunks)
		for &layer in chunk.layers {
			_world_map_tile_layer_reset(&layer, world_map.chunk_width, world_map.chunk_height)
		}
		return chunk
	}
	chunk := World_Map_Chunk(Tile) {
		layers = make([dynamic]_Tile_Layer(Tile), world_map.layer_count, world_map.allocator),
	}
	for &layer in chunk.layers {
		_world_map_tile_layer_init(
			&layer,
			world_map.chunk_width,
			world_map.chunk_height,
			world_map.allocator,
		)
	}
	return chunk
}

@(private)
_world_map_insert_chunk_sorted :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: Tile_Position,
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

@(private)
_world_map_ensure_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: Tile_Position,
) -> ^World_Map_Chunk(Tile) {
	_world_map_assert_chunk_in_extent(world_map^, chunk_position)

	index, chunk_found := _world_map_chunk_index(world_map^, chunk_position)
	if chunk_found {
		return &world_map.chunks[index].chunk
	}
	chunk := _world_map_allocate_chunk(world_map)
	result := _world_map_insert_chunk_sorted(world_map, chunk_position, chunk, index)
	if world_map.on_chunk_load != nil {
		world_map.on_chunk_load(world_map.chunk_load_data, chunk_position)
	}
	return result
}

@(private)
_world_map_drop_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: Tile_Position,
) -> bool {
	index, found := _world_map_chunk_index(world_map^, chunk_position)
	if !found {
		return false
	}

	// The chunk is still loaded during the hook, so the game can read every
	// tile it is about to lose.
	if world_map.on_chunk_unload != nil {
		world_map.on_chunk_unload(world_map.chunk_unload_data, chunk_position)
	}

	append(&world_map.free_chunks, world_map.chunks[index].chunk)
	ordered_remove(&world_map.chunks, index)
	return true
}

@(private)
_world_map_chunk_in_extent :: proc(
	world_map: World_Map($Tile),
	chunk_position: Tile_Position,
) -> bool {
	extent, has_extent := world_map.world_extent.?
	if !has_extent {
		return true
	}
	return(
		chunk_position.x >= 0 &&
		chunk_position.x < extent.x &&
		chunk_position.y >= 0 &&
		chunk_position.y < extent.y \
	)
}

@(private)
_world_map_get_chunk :: proc(
	world_map: ^World_Map($Tile),
	chunk_position: Tile_Position,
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

// world_map_set stores a tile in a layer. It returns false when the position is
// outside a bounded map's extent, and no chunk is allocated.
world_map_set :: proc(
	world_map: ^World_Map($Tile),
	tile_position: Tile_Position,
	tile: Tile,
	layer: int = 0,
) -> bool {
	_world_map_assert_layer(world_map^, layer)
	chunk_position := world_map_tile_to_chunk(world_map^, tile_position)
	if !_world_map_chunk_in_extent(world_map^, chunk_position) {
		return false
	}
	local_position := _world_map_tile_to_local(world_map^, tile_position)
	chunk := _world_map_ensure_chunk(world_map, chunk_position)
	_world_map_tile_layer_set(&chunk.layers[layer], local_position, tile)
	return true
}

// world_map_get returns a tile and whether its chunk is loaded. A position
// outside a bounded map's extent returns false without a lookup.
world_map_get :: proc(
	world_map: ^World_Map($Tile),
	tile_position: Tile_Position,
	layer: int = 0,
) -> (
	tile: Tile,
	found: bool,
) {
	_world_map_assert_layer(world_map^, layer)
	chunk_position := world_map_tile_to_chunk(world_map^, tile_position)
	if !_world_map_chunk_in_extent(world_map^, chunk_position) {
		return {}, false
	}
	local_position := _world_map_tile_to_local(world_map^, tile_position)
	chunk, chunk_found := _world_map_get_chunk(world_map, chunk_position)
	if !chunk_found {
		return {}, false
	}
	return _world_map_tile_layer_get(chunk.layers[layer], local_position), true
}

@(private)
_world_map_load_visible :: proc(
	world_map: ^World_Map($Tile),
	camera: Camera,
	screen_size: Vec2,
	load_ring: int,
) {
	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, world_map.tile_size)
	chunk_min := world_map_tile_to_chunk(world_map^, tile_min)
	chunk_max := world_map_tile_to_chunk(world_map^, tile_max)

	for chunk_y in chunk_min.y - load_ring ..= chunk_max.y + load_ring {
		for chunk_x in chunk_min.x - load_ring ..= chunk_max.x + load_ring {
			chunk_position := Tile_Position{chunk_x, chunk_y}
			if !_world_map_chunk_in_extent(world_map^, chunk_position) {
				continue
			}
			_world_map_ensure_chunk(world_map, chunk_position)
		}
	}
}

@(private)
_world_map_drop_far_chunks :: proc(
	world_map: ^World_Map($Tile),
	camera: Camera,
	screen_size: Vec2,
	unload_ring: int,
) {
	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, world_map.tile_size)
	chunk_min := world_map_tile_to_chunk(world_map^, tile_min)
	chunk_max := world_map_tile_to_chunk(world_map^, tile_max)

	chunk_list_index := 0
	for chunk_list_index < len(world_map.chunks) {
		position := world_map.chunks[chunk_list_index].position
		if position.x < chunk_min.x - unload_ring ||
		   position.x > chunk_max.x + unload_ring ||
		   position.y < chunk_min.y - unload_ring ||
		   position.y > chunk_max.y + unload_ring {
			_world_map_drop_chunk(world_map, position)
		} else {
			chunk_list_index += 1
		}
	}
}

// world_map_update loads chunks in the camera view plus load_ring and drops
// chunks beyond unload_ring. Rings are measured in chunks.
world_map_update :: proc(
	world_map: ^World_Map($Tile),
	camera: Camera,
	screen_size: Vec2,
	load_ring: int = 1,
	unload_ring: int = 2,
) {
	assert(unload_ring >= load_ring, "world_map_update: unload_ring must be >= load_ring")
	_world_map_load_visible(world_map, camera, screen_size, load_ring)
	_world_map_drop_far_chunks(world_map, camera, screen_size, unload_ring)
}
