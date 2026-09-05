package engine

import "core:math"

Dual_Grid_Tileset :: struct {
	texture:      Texture,
	tile_size:    int,
	mask_to_txty: [16][2]int,
}

dual_grid_tileset_make :: proc(texture: Texture, tile_size: int) -> Dual_Grid_Tileset {
	return Dual_Grid_Tileset {
		texture      = texture,
		tile_size    = tile_size,
		mask_to_txty = DUAL_GRID_MASK_TO_TXTY,
	}
}

// Maps a 4-bit neighbor mask to a {tx, ty} coordinate within the 4x4 tileset.
// The bits mean:
// Bit 1 (mask 1): Top-left neighbor is the active type
// Bit 2 (mask 2): Top-right neighbor is the active type
// Bit 4 (mask 4): Bottom-right neighbor is the active type
// Bit 8 (mask 8): Bottom-left neighbor is the active type
DUAL_GRID_MASK_TO_TXTY :: [16][2]int {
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

_visible_tile_range :: proc(
	camera: Camera,
	screen_size: Vec2,
	tile_size: int,
) -> (
	tile_min: Grid_Map_Position,
	tile_max: Grid_Map_Position,
) {
	visible_size := screen_size / camera.zoom
	half_w := visible_size.x / 2 + camera.visibility_padding
	half_h := visible_size.y / 2 + camera.visibility_padding

	// Expand to the axis-aligned bounding box of the rotated view. The
	// camera rotates the world by camera.rotation around its target, so an
	// axis-aligned range would miss tiles in the rotated corners (visible
	// as empty chunks). This is conservative: at 45 degrees it covers ~41%
	// more tiles than strictly visible.
	cos_r := abs(math.cos_f32(camera.rotation))
	sin_r := abs(math.sin_f32(camera.rotation))
	rot_half_w := half_w * cos_r + half_h * sin_r
	rot_half_h := half_w * sin_r + half_h * cos_r

	left := camera.target.x - rot_half_w
	top := camera.target.y - rot_half_h
	right := camera.target.x + rot_half_w
	bottom := camera.target.y + rot_half_h

	tile_min.x = int(math.floor_f32(left / f32(tile_size)))
	tile_min.y = int(math.floor_f32(top / f32(tile_size)))
	tile_max.x = int(math.floor_f32(right / f32(tile_size)))
	tile_max.y = int(math.floor_f32(bottom / f32(tile_size)))
	return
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

_dual_grid_draw_cell :: proc(
	tileset: Dual_Grid_Tileset,
	position: Grid_Map_Position,
	mask: int,
	background_color: Maybe(Color),
) {
	tile_size := f32(tileset.tile_size)
	cell_pos := Vec2 {
		f32(position.x) * tile_size - tile_size / 2,
		f32(position.y) * tile_size - tile_size / 2,
	}
	cell_size := Vec2 {tile_size, tile_size}

	// NOTE: passing a background here interleaves shape-texture and
	// tileset-texture draws, flushing the GPU batch twice per cell.
	// The draw_tiles procs below draw one covering rect instead —
	// only pass a background here for single-cell debug draws.
	if background_color != nil {
		shapes_draw_rectangle(rect_create(cell_pos, cell_size), background_color.?)
	}

	txty := tileset.mask_to_txty[mask]
	source := rect_create(
		Vec2 {f32(txty[0]) * tile_size, f32(txty[1]) * tile_size},
		cell_size,
	)
	texture_draw_rect(tileset.texture, source, cell_pos)
}

// One batched grass rect covering the whole visible range, instead of one
// rect per cell (which would flush the batch on every tile).
_dual_grid_draw_background :: proc(
	tile_min, tile_max: Grid_Map_Position,
	tile_size: int,
	background_color: Color,
) {
	size := f32(tile_size)
	origin := Vec2{f32(tile_min.x) * size - size / 2, f32(tile_min.y) * size - size / 2}
	extent := Vec2 {
		f32(tile_max.x - tile_min.x + 1) * size,
		f32(tile_max.y - tile_min.y + 1) * size,
	}
	shapes_draw_rectangle(rect_create(origin, extent), background_color)
}

dual_grid_draw_tiles :: proc(
	grid_map: ^Grid_Map($Cell),
	tileset: Dual_Grid_Tileset,
	camera: Camera,
	screen_size: Vec2,
	active_type: Cell,
	background_color: Maybe(Color) = nil,
) {
	tile_min, tile_max := _visible_tile_range(camera, screen_size, tileset.tile_size)
	if background, ok := background_color.?; ok {
		_dual_grid_draw_background(tile_min, tile_max, tileset.tile_size, background)
	}
	for y in tile_min.y ..= tile_max.y {
		for x in tile_min.x ..= tile_max.x {
			position := Grid_Map_Position {x, y}
			mask := _dual_grid_compute_mask(grid_map, position, active_type)
			_dual_grid_draw_cell(tileset, position, mask, nil)
		}
	}
}

world_map_dual_grid_draw_tiles :: proc(
	world_map: ^World_Map($Tile),
	tileset: Dual_Grid_Tileset,
	camera: Camera,
	screen_size: Vec2,
	active_type: Tile,
	background_color: Maybe(Color) = nil,
) {
	assert(
		world_map.tile_size == tileset.tile_size,
		"world_map_dual_grid_draw_tiles: world_map tile_size and tileset tile_size must match",
	)

	tile_min, tile_max := _visible_tile_range(camera, screen_size, tileset.tile_size)
	if background, ok := background_color.?; ok {
		_dual_grid_draw_background(tile_min, tile_max, tileset.tile_size, background)
	}

	// Small MRU cache of chunk pointers. Display cells iterate in scanline
	// order and each mask samples 4 adjacent tiles, so consecutive lookups
	// almost always hit the same 2-4 chunks. Without this every corner does
	// a binary search over all loaded chunks (~14k searches/frame at 720p).
	chunk_w := world_map.chunk_tile_w
	chunk_h := world_map.chunk_tile_h
	cache_pos: [4]World_Map_Position
	cache_chunk: [4]^World_Map_Chunk(Tile)
	cache_count := 0
	cache_next := 0

	for y in tile_min.y ..= tile_max.y {
		for x in tile_min.x ..= tile_max.x {
			mask := 0
			// Unrolled corners: TL=1, TR=2, BR=4, BL=8.
			samples := [4]Grid_Map_Position {
				{x - 1, y - 1},
				{x, y - 1},
				{x, y},
				{x - 1, y},
			}
			for i in 0 ..< 4 {
				s := samples[i]
				cp := World_Map_Position {
					_floor_div(s.x, chunk_w),
					_floor_div(s.y, chunk_h),
				}
				lp := Grid_Map_Position {
					_floor_mod(s.x, chunk_w),
					_floor_mod(s.y, chunk_h),
				}
				chunk: ^World_Map_Chunk(Tile)
				hit := -1
				for k in 0 ..< cache_count {
					if cache_pos[k] == cp {
						hit = k
						break
					}
				}
				if hit >= 0 {
					chunk = cache_chunk[hit]
				} else {
					found: bool
					chunk, found = world_map_get_chunk(world_map, cp)
					if !found do continue
					if cache_count < 4 {
						cache_pos[cache_count] = cp
						cache_chunk[cache_count] = chunk
						cache_count += 1
					} else {
						cache_pos[cache_next] = cp
						cache_chunk[cache_next] = chunk
						cache_next = (cache_next + 1) % 4
					}
				}
				// Direct cell access: local pos from floor_mod is always in bounds.
				if chunk.grid.cell_array[lp.y * chunk.grid.grid_width + lp.x] ==
				   active_type {
					mask |= (1 << uint(i))
				}
			}
			_dual_grid_draw_cell(tileset, {x, y}, mask, nil)
		}
	}
}