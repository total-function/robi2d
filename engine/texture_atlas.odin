package engine

import "base:runtime"
import "core:encoding/json"
import "core:strings"

TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED :: 8.0

Texture_Atlas_Animation_Type :: enum {
	Forward,
	Backward,
	Ping_Pong_Forward,
	Ping_Pong_Backward,
}

Texture_Atlas_Tile :: struct {
	source: Rect,
	origin: Vec2,
}

Texture_Atlas_Animation :: struct {
	sources:         []Rect,
	origins:         []Vec2,
	animation_type:  Texture_Atlas_Animation_Type,
	animation_speed: f32,
}

_Texture_Atlas_File :: struct {
	tiles:      map[string]_Texture_Atlas_File_Tile,
	animations: map[string]_Texture_Atlas_File_Animation,
}

_Texture_Atlas_File_Tile :: struct {
	source: [4]f32,
	origin: Vec2,
}

_Texture_Atlas_File_Animation :: struct {
	sources: [][4]f32,
	origins: []Vec2,
	mode:    string,
	fps:     f32,
}

Texture_Atlas :: struct {
	texture:    Texture,
	tiles:      map[string]Texture_Atlas_Tile,
	animations: map[string]Texture_Atlas_Animation,
	allocator:  runtime.Allocator,
}

texture_atlas_init :: proc(texture_atlas: ^Texture_Atlas, image_bytes: []u8) {
	if len(image_bytes) == 0 {
		texture_atlas.texture = {}
		return
	}
	texture_atlas.texture = texture_load_from_bytes(image_bytes)
}

texture_atlas_init_with_descriptor :: proc(
	texture_atlas: ^Texture_Atlas,
	image_bytes: []u8,
	descriptor_bytes: []u8,
	allocator: runtime.Allocator = context.allocator,
) -> bool {
	file, file_ok := _texture_atlas_parse_descriptor(descriptor_bytes, allocator)
	if !file_ok {
		logger_errorf("texture atlas: failed to parse descriptor")
		return false
	}
	defer _texture_atlas_file_destroy(&file, allocator)

	texture_atlas.allocator = allocator
	tiles := _texture_atlas_build_tiles(&file, allocator)
	animations := _texture_atlas_build_animations(&file, allocator)

	if len(image_bytes) == 0 {
		texture_atlas.texture = {}
	} else {
		texture_atlas.texture = texture_load_from_bytes(image_bytes)
	}
	texture_atlas.tiles = tiles
	texture_atlas.animations = animations
	return true
}

_texture_atlas_build_tiles :: proc(
	file: ^_Texture_Atlas_File,
	allocator: runtime.Allocator,
) -> map[string]Texture_Atlas_Tile {
	tiles := make(map[string]Texture_Atlas_Tile, len(file.tiles), allocator)
	for name, file_tile in file.tiles {
		source := Rect {
			file_tile.source[0],
			file_tile.source[1],
			file_tile.source[2],
			file_tile.source[3],
		}
		tiles[strings.clone(name, allocator)] = Texture_Atlas_Tile {
			source = source,
			origin = file_tile.origin,
		}
	}
	return tiles
}

_texture_atlas_build_animations :: proc(
	file: ^_Texture_Atlas_File,
	allocator: runtime.Allocator,
) -> map[string]Texture_Atlas_Animation {
	animations := make(map[string]Texture_Atlas_Animation, len(file.animations), allocator)
	for name, file_animation in file.animations {
		animation_type: Texture_Atlas_Animation_Type
		if len(file_animation.mode) == 0 {
			animation_type = .Forward
		} else if parsed_animation_type, ok := _texture_atlas_animation_type_from_string(
			file_animation.mode,
		); ok {
			animation_type = parsed_animation_type
		} else {
			logger_warnf(
				"texture atlas: animation '%s' has unknown mode '%s'",
				name,
				file_animation.mode,
			)
			continue
		}
		animation_speed := file_animation.fps
		if animation_speed <= 0 do animation_speed = TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED

		if len(file_animation.sources) == 0 {
			logger_warnf("texture atlas: animation '%s' has no frames", name)
			continue
		}

		sources := make([]Rect, len(file_animation.sources), allocator)
		for rect_arr, i in file_animation.sources {
			sources[i] = Rect{rect_arr[0], rect_arr[1], rect_arr[2], rect_arr[3]}
		}

		origins := _texture_atlas_make_origins(sources, file_animation.origins, allocator)
		if origins == nil {
			logger_warnf("texture atlas: animation '%s' origins count mismatch", name)
			delete(sources, allocator)
			continue
		}

		animations[strings.clone(name, allocator)] = Texture_Atlas_Animation {
			sources         = sources,
			origins         = origins,
			animation_type  = animation_type,
			animation_speed = animation_speed,
		}
	}
	return animations
}

_texture_atlas_make_origins :: proc(
	sources: []Rect,
	file_origins: []Vec2,
	allocator: runtime.Allocator,
) -> []Vec2 {
	if len(file_origins) == 0 {
		return make([]Vec2, len(sources), allocator)
	} else if len(file_origins) == len(sources) {
		origins := make([]Vec2, len(sources), allocator)
		copy(origins, file_origins)
		return origins
	} else if len(file_origins) == 1 {
		origins := make([]Vec2, len(sources), allocator)
		for i in 0 ..< len(sources) {
			origins[i] = file_origins[0]
		}
		return origins
	}
	return nil
}

_texture_atlas_parse_descriptor :: proc(
	descriptor_bytes: []u8,
	allocator: runtime.Allocator = context.allocator,
) -> (
	file: _Texture_Atlas_File,
	ok: bool,
) {
	unmarshal_error := json.unmarshal(descriptor_bytes, &file, allocator = allocator)
	if unmarshal_error != nil {
		return file, false
	}
	return file, true
}

_texture_atlas_file_destroy :: proc(
	file: ^_Texture_Atlas_File,
	allocator: runtime.Allocator = context.allocator,
) {
	for _, file_animation in file.animations {
		delete(file_animation.sources, allocator)
		delete(file_animation.origins, allocator)
		if len(file_animation.mode) > 0 {
			delete(file_animation.mode, allocator)
		}
	}
	_texture_atlas_map_free_keys(file.animations, allocator)
	delete(file.animations)
	_texture_atlas_map_free_keys(file.tiles, allocator)
	delete(file.tiles)
}

_texture_atlas_map_free_keys :: proc(
	m: map[string]$V,
	allocator: runtime.Allocator = context.allocator,
) {
	names := make([dynamic]string, 0, len(m), context.temp_allocator)
	defer delete(names)
	for name in m {
		append(&names, name)
	}
	for name in names {
		delete(name, allocator)
	}
}

_texture_atlas_animation_type_from_string :: proc(
	value: string,
) -> (
	animation_type: Texture_Atlas_Animation_Type,
	ok: bool,
) {
	switch value {
	case "forward":
		return .Forward, true
	case "backward":
		return .Backward, true
	case "ping_pong_forward":
		return .Ping_Pong_Forward, true
	case "ping_pong_backward":
		return .Ping_Pong_Backward, true
	}
	return .Forward, false
}

texture_atlas_get_tile :: proc(
	texture_atlas: Texture_Atlas,
	name: string,
) -> (
	tile: Texture_Atlas_Tile,
	found: bool,
) {
	tile, found = texture_atlas.tiles[name]
	if !found {
		logger_warnf("texture atlas: tile '%s' not found", name)
	}
	return tile, found
}

texture_atlas_get_animation :: proc(
	texture_atlas: Texture_Atlas,
	name: string,
) -> (
	animation: Texture_Atlas_Animation,
	found: bool,
) {
	animation, found = texture_atlas.animations[name]
	if !found {
		logger_warnf("texture atlas: animation '%s' not found", name)
	}
	return animation, found
}

texture_atlas_destroy :: proc(texture_atlas: ^Texture_Atlas) {
	if texture_atlas.texture != {} {
		texture_destroy(texture_atlas.texture)
	}
	_texture_atlas_tiles_destroy(&texture_atlas.tiles, texture_atlas.allocator)
	_texture_atlas_animations_destroy(&texture_atlas.animations, texture_atlas.allocator)
	texture_atlas.allocator = {}
}

_texture_atlas_tiles_destroy :: proc(
	tiles: ^map[string]Texture_Atlas_Tile,
	allocator: runtime.Allocator,
) {
	if tiles^ == nil do return
	_texture_atlas_map_free_keys(tiles^, allocator)
	delete(tiles^)
	tiles^ = nil
}

_texture_atlas_animations_destroy :: proc(
	animations: ^map[string]Texture_Atlas_Animation,
	allocator: runtime.Allocator,
) {
	if animations^ == nil do return
	for _, animation in animations^ {
		delete(animation.sources, allocator)
		delete(animation.origins, allocator)
	}
	_texture_atlas_map_free_keys(animations^, allocator)
	delete(animations^)
	animations^ = nil
}

texture_atlas_draw_tile :: proc(
	texture_atlas: Texture_Atlas,
	tile: Texture_Atlas_Tile,
	position: Vec2,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_rect(texture_atlas.texture, tile.source, position, tile.origin, rotation, tint)
}

texture_atlas_draw_tile_fit :: proc(
	texture_atlas: Texture_Atlas,
	tile: Texture_Atlas_Tile,
	destination: Rect,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_fit(texture_atlas.texture, tile.source, destination, tile.origin, rotation, tint)
}

texture_atlas_draw_animation :: proc(
	texture_atlas: Texture_Atlas,
	animation: Texture_Atlas_Animation,
	position: Vec2,
	elapsed_time: f64,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	animation_index := texture_atlas_get_animation_index(animation, elapsed_time)
	texture_draw_rect(
		texture_atlas.texture,
		animation.sources[animation_index],
		position,
		animation.origins[animation_index],
		rotation,
		tint,
	)
}

texture_atlas_draw_animation_fit :: proc(
	texture_atlas: Texture_Atlas,
	animation: Texture_Atlas_Animation,
	destination: Rect,
	elapsed_time: f64,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	animation_index := texture_atlas_get_animation_index(animation, elapsed_time)
	texture_draw_fit(
		texture_atlas.texture,
		animation.sources[animation_index],
		destination,
		animation.origins[animation_index],
		rotation,
		tint,
	)
}

texture_atlas_get_animation_index :: proc(
	animation: Texture_Atlas_Animation,
	elapsed_time: f64,
) -> int {
	frame_count := len(animation.sources)
	if frame_count == 0 do return 0
	elapsed_frames := elapsed_time * f64(animation.animation_speed)
	current_frame_index := int(elapsed_frames) % frame_count

	switch animation.animation_type {
	case .Forward:
		return current_frame_index
	case .Backward:
		last_frame_index := frame_count - 1
		return last_frame_index - current_frame_index
	case .Ping_Pong_Forward:
		animation_type_index := int(elapsed_frames) / frame_count
		if animation_type_index % 2 == 0 { 	// Forward
			return current_frame_index
		} else { 	// Backward
			last_frame_index := frame_count - 1
			return last_frame_index - current_frame_index
		}
	case .Ping_Pong_Backward:
		animation_type_index := int(elapsed_frames) / frame_count
		if animation_type_index % 2 == 0 { 	// Backward
			last_frame_index := frame_count - 1
			return last_frame_index - current_frame_index
		} else { 	// Forward
			return current_frame_index
		}
	}

	return 0
}
