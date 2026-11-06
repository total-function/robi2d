package engine

import "base:intrinsics"

// Dual_Grid_Draw_Options selects the layer, texture, and active tile type for a
// dual-grid draw. active_type is the tile that counts as filled.
Dual_Grid_Draw_Options :: struct($Tile: typeid) {
	layer:       int,
	texture:     Texture,
	active_type: Tile,
}

// Plain_Draw_Options selects the layer, atlas, and tile list for a plain draw.
Plain_Draw_Options :: struct($Tile: typeid) {
	layer: int,
	atlas: Texture_Atlas,
	tiles: []Texture_Atlas_Tile,
}

// Animated_Draw_Options selects the layer, atlas, and animation list for an
// animated draw.
Animated_Draw_Options :: struct($Tile: typeid) {
	layer:      int,
	atlas:      Texture_Atlas,
	animations: []Texture_Atlas_Animation,
}

// world_map_render_draw_dual_grid draws every visible tile with the 16-cell
// dual-grid mask. mask_to_txty maps a mask to an atlas cell {x, y}.
world_map_render_draw_dual_grid :: proc(
	world_map: ^World_Map($Tile),
	options: Dual_Grid_Draw_Options(Tile),
	camera: Camera,
	screen_size: Vec2,
	mask_to_txty: [16][2]int = DUAL_GRID_DEFAULT_MASK_TO_TXTY,
) {
	_world_map_assert_layer(world_map^, options.layer)

	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, world_map.tile_size)
	cache: _World_Map_Dual_Grid_Cache(Tile)
	for tile_y in tile_min.y ..= tile_max.y {
		for tile_x in tile_min.x ..= tile_max.x {
			position := Tile_Position{tile_x, tile_y}
			mask := _world_map_render_dual_grid_compute_mask(
				world_map,
				position,
				options.layer,
				options.active_type,
				&cache,
			)
			_dual_grid_draw_cell(
				options.texture,
				world_map.tile_size,
				position,
				mask,
				mask_to_txty,
			)
		}
	}
}

// world_map_render_draw_plain draws visible tiles by using the tile value as an
// index into options.tiles.
world_map_render_draw_plain :: proc(
	world_map: ^World_Map($Tile),
	options: Plain_Draw_Options(Tile),
	camera: Camera,
	screen_size: Vec2,
) where intrinsics.type_is_enum(Tile) ||
	intrinsics.type_is_integer(Tile) {
	_world_map_assert_layer(world_map^, options.layer)

	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, world_map.tile_size)
	for tile_y in tile_min.y ..= tile_max.y {
		for tile_x in tile_min.x ..= tile_max.x {
			position := Tile_Position{tile_x, tile_y}
			tile, found := world_map_get(world_map, position, options.layer)
			if !found {
				continue
			}
			tile_index := int(tile)
			if tile_index < 0 || tile_index >= len(options.tiles) {
				continue
			}
			atlas_tile := options.tiles[tile_index]
			if atlas_tile.source.w <= 0 || atlas_tile.source.h <= 0 {
				continue
			}
			texture_atlas_draw_tile(
				options.atlas,
				atlas_tile,
				{f32(position.x * world_map.tile_size), f32(position.y * world_map.tile_size)},
			)
		}
	}
}

// world_map_render_draw_animated draws visible tiles by using the tile value as
// an index into options.animations. elapsed_time is in seconds.
world_map_render_draw_animated :: proc(
	world_map: ^World_Map($Tile),
	options: Animated_Draw_Options(Tile),
	camera: Camera,
	screen_size: Vec2,
	elapsed_time: f64,
) where intrinsics.type_is_enum(Tile) ||
	intrinsics.type_is_integer(Tile) {
	_world_map_assert_layer(world_map^, options.layer)

	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, world_map.tile_size)
	for tile_y in tile_min.y ..= tile_max.y {
		for tile_x in tile_min.x ..= tile_max.x {
			position := Tile_Position{tile_x, tile_y}
			tile, found := world_map_get(world_map, position, options.layer)
			if !found {
				continue
			}
			tile_index := int(tile)
			if tile_index < 0 || tile_index >= len(options.animations) {
				continue
			}
			animation := options.animations[tile_index]
			if len(animation.sources) == 0 {
				continue
			}
			texture_atlas_draw_animation(
				options.atlas,
				animation,
				{f32(position.x * world_map.tile_size), f32(position.y * world_map.tile_size)},
				elapsed_time,
			)
		}
	}
}

@(private)
_World_Map_Dual_Grid_Cache :: struct($Tile: typeid) {
	world_map:     ^World_Map(Tile),
	layer:         int,
	positions:     [4]Tile_Position,
	layers:        [4]^_Tile_Layer(Tile),
	count:         int,
	replace_index: int,
}

@(private)
_world_map_render_dual_grid_cache_get :: proc(
	world_map: ^World_Map($Tile),
	layer: int,
	cache: ^_World_Map_Dual_Grid_Cache(Tile),
	chunk_position: Tile_Position,
) -> (
	chunk_layer: ^_Tile_Layer(Tile),
	found: bool,
) {
	if cache.world_map != world_map || cache.layer != layer {
		cache.world_map = world_map
		cache.layer = layer
		cache.count = 0
		cache.replace_index = 0
	}
	for cache_index in 0 ..< cache.count {
		if cache.positions[cache_index] == chunk_position {
			return cache.layers[cache_index], true
		}
	}
	chunk, chunk_found := _world_map_get_chunk(world_map, chunk_position)
	if !chunk_found {
		return nil, false
	}
	chunk_layer = &chunk.layers[layer]
	if cache.count < 4 {
		cache.positions[cache.count] = chunk_position
		cache.layers[cache.count] = chunk_layer
		cache.count += 1
	} else {
		cache.positions[cache.replace_index] = chunk_position
		cache.layers[cache.replace_index] = chunk_layer
		cache.replace_index = (cache.replace_index + 1) % 4
	}
	return chunk_layer, true
}

@(private)
_world_map_render_dual_grid_compute_mask :: proc(
	world_map: ^World_Map($Tile),
	position: Tile_Position,
	layer: int,
	active_type: Tile,
	cache: ^_World_Map_Dual_Grid_Cache(Tile),
) -> int {
	corner_samples := [4]Tile_Position {
		{position.x - 1, position.y - 1},
		{position.x, position.y - 1},
		{position.x, position.y},
		{position.x - 1, position.y},
	}
	mask := 0
	for corner_index in 0 ..< 4 {
		sample_position := corner_samples[corner_index]
		chunk_position := world_map_tile_to_chunk(world_map^, sample_position)
		local_position := _world_map_tile_to_local(world_map^, sample_position)
		chunk_layer, layer_found := _world_map_render_dual_grid_cache_get(
			world_map,
			layer,
			cache,
			chunk_position,
		)
		if !layer_found {
			continue
		}
		if _world_map_tile_layer_get(chunk_layer^, local_position) == active_type {
			mask |= (1 << uint(corner_index))
		}
	}
	return mask
}

// world_map_render_draw_chunk_borders outlines every loaded chunk in world
// pixels. Use it to inspect streaming: a chunk that is not loaded has no box.
world_map_render_draw_chunk_borders :: proc(world_map: World_Map($Tile), color: Color) {
	chunk_pixel_width := f32(world_map.chunk_width * world_map.tile_size)
	chunk_pixel_height := f32(world_map.chunk_height * world_map.tile_size)
	for entry in world_map.chunks {
		origin := Vec2 {
			f32(entry.position.x) * chunk_pixel_width,
			f32(entry.position.y) * chunk_pixel_height,
		}
		shapes_draw_rectangle_outline(
			rect_create(origin, {chunk_pixel_width, chunk_pixel_height}),
			1,
			color,
		)
	}
}
