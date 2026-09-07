package engine

Dual_Grid_Tileset :: struct {
	texture:      Texture,
	tile_size:    int,
	mask_to_txty: [16][2]int,
}

dual_grid_tileset_make :: proc(
	texture: Texture,
	tile_size: int,
	mask_to_txty: [16][2]int = DUAL_GRID_DEFAULT_MASK_TO_TXTY,
) -> Dual_Grid_Tileset {
	return Dual_Grid_Tileset{texture = texture, tile_size = tile_size, mask_to_txty = mask_to_txty}
}

// Maps a 4-bit neighbor mask to a {tx, ty} coordinate within the 4x4 tileset.
// The bits mean:
// Bit 1 (mask 1): Top-left neighbor is the active type
// Bit 2 (mask 2): Top-right neighbor is the active type
// Bit 4 (mask 4): Bottom-right neighbor is the active type
// Bit 8 (mask 8): Bottom-left neighbor is the active type
DUAL_GRID_DEFAULT_MASK_TO_TXTY :: [16][2]int {
	{0, 3}, // 0000
	{3, 3}, // 0001
	{0, 2}, // 0010
	{1, 2}, // 0011
	{1, 3}, // 0100
	{0, 1}, // 0101
	{1, 0}, // 0110
	{2, 2}, // 0111
	{0, 0}, // 1000
	{3, 2}, // 1001
	{2, 3}, // 1010
	{3, 1}, // 1011
	{3, 0}, // 1100
	{2, 0}, // 1101
	{1, 1}, // 1110
	{2, 1}, // 1111
}

_dual_grid_cell_is_active :: proc(
	grid_map: ^Grid_Map($Cell),
	position: Grid_Map_Position,
	active_type: Cell,
) -> bool {
	if position.x < 0 ||
	   position.y < 0 ||
	   position.x >= grid_map.grid_width ||
	   position.y >= grid_map.grid_height {
		return false
	}
	return grid_map_get(grid_map^, position) == active_type
}

_dual_grid_compute_mask :: proc(
	grid_map: ^Grid_Map($Cell),
	position: Grid_Map_Position,
	active_type: Cell,
) -> int {
	mask := 0
	if _dual_grid_cell_is_active(grid_map, {position.x - 1, position.y - 1}, active_type) do mask |= 1
	if _dual_grid_cell_is_active(grid_map, {position.x, position.y - 1}, active_type) do mask |= 2
	if _dual_grid_cell_is_active(grid_map, {position.x, position.y}, active_type) do mask |= 4
	if _dual_grid_cell_is_active(grid_map, {position.x - 1, position.y}, active_type) do mask |= 8
	return mask
}

_world_map_dual_grid_cell_is_active :: proc(
	world_map: ^World_Map($Tile),
	position: Grid_Map_Position,
	active_type: Tile,
) -> bool {
	tile, found := world_map_get_tile(world_map, position)
	if !found do return false
	return tile == active_type
}

_world_map_dual_grid_compute_mask :: proc(
	world_map: ^World_Map($Tile),
	position: Grid_Map_Position,
	active_type: Tile,
) -> int {
	mask := 0
	if _world_map_dual_grid_cell_is_active(world_map, {position.x - 1, position.y - 1}, active_type) do mask |= 1
	if _world_map_dual_grid_cell_is_active(world_map, {position.x, position.y - 1}, active_type) do mask |= 2
	if _world_map_dual_grid_cell_is_active(world_map, {position.x, position.y}, active_type) do mask |= 4
	if _world_map_dual_grid_cell_is_active(world_map, {position.x - 1, position.y}, active_type) do mask |= 8
	return mask
}

_dual_grid_draw_cell :: proc(tileset: Dual_Grid_Tileset, position: Grid_Map_Position, mask: int) {
	tile_pixels := f32(tileset.tile_size)
	cell_position := Vec2 {
		f32(position.x) * tile_pixels - tile_pixels / 2,
		f32(position.y) * tile_pixels - tile_pixels / 2,
	}
	cell_dimensions := Vec2{tile_pixels, tile_pixels}

	tileset_coords := tileset.mask_to_txty[mask]
	source := rect_create(
		Vec2{f32(tileset_coords[0]) * tile_pixels, f32(tileset_coords[1]) * tile_pixels},
		cell_dimensions,
	)
	texture_draw_rect(tileset.texture, source, cell_position)
}

dual_grid_draw_tiles :: proc(
	grid_map: ^Grid_Map($Cell),
	tileset: Dual_Grid_Tileset,
	camera: Camera,
	screen_size: Vec2,
	active_type: Cell,
) {
	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, tileset.tile_size)
	for tile_y in tile_min.y ..= tile_max.y {
		for tile_x in tile_min.x ..= tile_max.x {
			position := Grid_Map_Position{tile_x, tile_y}
			mask := _dual_grid_compute_mask(grid_map, position, active_type)
			_dual_grid_draw_cell(tileset, position, mask)
		}
	}
}

World_Map_Chunk_Cache :: struct($Tile: typeid) {
	positions:     [4]World_Map_Position,
	chunks:        [4]^World_Map_Chunk(Tile),
	count:         int,
	replace_index: int,
}

world_map_chunk_cache_get :: proc(
	world_map: ^World_Map($Tile),
	cache: ^World_Map_Chunk_Cache(Tile),
	chunk_position: World_Map_Position,
) -> (
	chunk: ^World_Map_Chunk(Tile),
	found: bool,
) {
	for cache_index in 0 ..< cache.count {
		if cache.positions[cache_index] == chunk_position {
			return cache.chunks[cache_index], true
		}
	}
	chunk, found = world_map_get_chunk(world_map, chunk_position)
	if !found do return nil, false
	if cache.count < 4 {
		cache.positions[cache.count] = chunk_position
		cache.chunks[cache.count] = chunk
		cache.count += 1
	} else {
		cache.positions[cache.replace_index] = chunk_position
		cache.chunks[cache.replace_index] = chunk
		cache.replace_index = (cache.replace_index + 1) % 4
	}
	return chunk, true
}

_world_map_dual_grid_compute_mask_cached :: proc(
	world_map: ^World_Map($Tile),
	position: Grid_Map_Position,
	active_type: Tile,
	cache: ^World_Map_Chunk_Cache(Tile),
) -> int {
	chunk_tile_width := world_map.chunk_tile_width
	chunk_tile_height := world_map.chunk_tile_height
	corner_samples := [4]Grid_Map_Position {
		{position.x - 1, position.y - 1},
		{position.x, position.y - 1},
		{position.x, position.y},
		{position.x - 1, position.y},
	}
	mask := 0
	for corner_index in 0 ..< 4 {
		sample_position := corner_samples[corner_index]
		chunk_position := World_Map_Position {
			_floor_div(sample_position.x, chunk_tile_width),
			_floor_div(sample_position.y, chunk_tile_height),
		}
		local_position := Grid_Map_Position {
			_floor_mod(sample_position.x, chunk_tile_width),
			_floor_mod(sample_position.y, chunk_tile_height),
		}
		chunk, chunk_found := world_map_chunk_cache_get(world_map, cache, chunk_position)
		if !chunk_found do continue
		if chunk.grid.cell_array[local_position.y * chunk.grid.grid_width + local_position.x] ==
		   active_type {
			mask |= (1 << uint(corner_index))
		}
	}
	return mask
}

world_map_dual_grid_draw_tiles :: proc(
	world_map: ^World_Map($Tile),
	tileset: Dual_Grid_Tileset,
	camera: Camera,
	screen_size: Vec2,
	active_type: Tile,
) {
	assert(
		world_map.tile_size == tileset.tile_size,
		"world_map_dual_grid_draw_tiles: world_map tile_size and tileset tile_size must match",
	)

	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, tileset.tile_size)
	cache: World_Map_Chunk_Cache(Tile)
	for tile_y in tile_min.y ..= tile_max.y {
		for tile_x in tile_min.x ..= tile_max.x {
			position := Grid_Map_Position{tile_x, tile_y}
			mask := _world_map_dual_grid_compute_mask_cached(
				world_map,
				position,
				active_type,
				&cache,
			)
			_dual_grid_draw_cell(tileset, position, mask)
		}
	}
}
