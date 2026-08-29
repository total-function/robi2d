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

Texture_Atlas_Section_Static :: struct {
	source: Rect,
	origin: Vec2,
}

Texture_Atlas_Section_Animated :: struct {
	sources:         []Rect,
	origins:         []Vec2,
	animation_type:  Texture_Atlas_Animation_Type,
	animation_speed: f32,
}

// File representation — directly mirrors JSON with pixel rects.
// Tiles use single source, animations use per-frame sources/origins.
Texture_Atlas_File :: struct {
	tiles:      map[string]Texture_Atlas_File_Tile,
	animations: map[string]Texture_Atlas_File_Animation,
}

Texture_Atlas_File_Tile :: struct {
	source: [4]f32,
	origin: Vec2,
}

Texture_Atlas_File_Animation :: struct {
	sources: [][4]f32,
	origins: []Vec2,
	mode:    string,
	fps:     f32,
}

Texture_Atlas :: struct {
	texture:    Texture,
	tiles:      map[string]Texture_Atlas_Section_Static,
	animations: map[string]Texture_Atlas_Section_Animated,
}

texture_atlas_load :: proc(texture_atlas: ^Texture_Atlas, image_bytes: []u8) {
	if len(image_bytes) == 0 {
		texture_atlas.texture = {}
		return
	}
	texture_atlas.texture = texture_load_from_bytes(image_bytes)
}

texture_atlas_load_descriptor :: proc(
	texture_atlas: ^Texture_Atlas,
	image_bytes: []u8,
	descriptor_bytes: []u8,
	allocator: runtime.Allocator = context.allocator,
) -> bool {
	file, file_ok := texture_atlas_parse_descriptor(descriptor_bytes, allocator)
	if !file_ok {
		logger_errorf("texture atlas: failed to parse descriptor")
		return false
	}
	defer _texture_atlas_file_destroy(&file, allocator)

	tiles := make(map[string]Texture_Atlas_Section_Static, len(file.tiles), allocator)
	for name, file_tile in file.tiles {
		source := Rect {
			file_tile.source[0],
			file_tile.source[1],
			file_tile.source[2],
			file_tile.source[3],
		}
		tiles[strings.clone(name, allocator)] = Texture_Atlas_Section_Static {
			source = source,
			origin = file_tile.origin,
		}
	}

	animations := make(map[string]Texture_Atlas_Section_Animated, len(file.animations), allocator)
	for name, file_anim in file.animations {
		animation_type: Texture_Atlas_Animation_Type
		if len(file_anim.mode) == 0 {
			animation_type = .Forward
		} else if parsed, ok := _texture_atlas_animation_type_from_string(file_anim.mode); ok {
			animation_type = parsed
		} else {
			logger_warnf(
				"texture atlas: animation '%s' has unknown mode '%s'",
				name,
				file_anim.mode,
			)
			continue
		}
		animation_speed := file_anim.fps
		if animation_speed <= 0 do animation_speed = TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED

		if len(file_anim.sources) == 0 {
			logger_warnf("texture atlas: animation '%s' has no frames", name)
			continue
		}

		sources := make([]Rect, len(file_anim.sources), allocator)
		for rect_arr, i in file_anim.sources {
			sources[i] = Rect{rect_arr[0], rect_arr[1], rect_arr[2], rect_arr[3]}
		}

		origins: []Vec2
		if len(file_anim.origins) == 0 {
			origins = make([]Vec2, len(sources), allocator)
		} else if len(file_anim.origins) == len(sources) {
			origins = make([]Vec2, len(sources), allocator)
			copy(origins, file_anim.origins)
		} else if len(file_anim.origins) == 1 {
			origins = make([]Vec2, len(sources), allocator)
			for i in 0 ..< len(sources) {
				origins[i] = file_anim.origins[0]
			}
		} else {
			logger_warnf("texture atlas: animation '%s' origins count mismatch", name)
			delete(sources, allocator)
			continue
		}

		animations[strings.clone(name, allocator)] = Texture_Atlas_Section_Animated {
			sources         = sources,
			origins         = origins,
			animation_type  = animation_type,
			animation_speed = animation_speed,
		}
	}

	if len(image_bytes) == 0 {
		texture_atlas.texture = {}
	} else {
		texture_atlas.texture = texture_load_from_bytes(image_bytes)
	}
	texture_atlas.tiles = tiles
	texture_atlas.animations = animations
	return true
}

texture_atlas_parse_descriptor :: proc(
	descriptor_bytes: []u8,
	allocator: runtime.Allocator = context.allocator,
) -> (
	file: Texture_Atlas_File,
	ok: bool,
) {
	unmarshal_error := json.unmarshal(descriptor_bytes, &file, allocator = allocator)
	if unmarshal_error != nil {
		return file, false
	}
	return file, true
}

_texture_atlas_file_destroy :: proc(
	file: ^Texture_Atlas_File,
	allocator: runtime.Allocator = context.allocator,
) {
	for _, anim in file.animations {
		delete(anim.sources, allocator)
		delete(anim.origins, allocator)
		if len(anim.mode) > 0 {
			delete(anim.mode, allocator)
		}
	}
	_texture_atlas_map_free_keys(file.animations, allocator)
	delete(file.animations)
	_texture_atlas_map_free_keys(file.tiles, allocator)
	delete(file.tiles)
}

// delete(map) does not free string key character data, only the map storage.
_texture_atlas_map_free_keys :: proc(
	m: map[string]$V,
	allocator: runtime.Allocator = context.allocator,
) {
	names := make([dynamic]string, 0, len(m), allocator)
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
	tile: Texture_Atlas_Section_Static,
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
	animation: Texture_Atlas_Section_Animated,
	found: bool,
) {
	animation, found = texture_atlas.animations[name]
	if !found {
		logger_warnf("texture atlas: animation '%s' not found", name)
	}
	return animation, found
}

texture_atlas_destroy :: proc(
	texture_atlas: ^Texture_Atlas,
	allocator: runtime.Allocator = context.allocator,
) {
	if texture_atlas.texture != {} {
		texture_destroy(texture_atlas.texture)
	}
	_texture_atlas_tiles_destroy(&texture_atlas.tiles, allocator)
	_texture_atlas_animations_destroy(&texture_atlas.animations, allocator)
}

_texture_atlas_tiles_destroy :: proc(
	tiles: ^map[string]Texture_Atlas_Section_Static,
	allocator: runtime.Allocator = context.allocator,
) {
	if tiles^ == nil do return
	_texture_atlas_map_free_keys(tiles^, allocator)
	delete(tiles^)
	tiles^ = nil
}

_texture_atlas_animations_destroy :: proc(
	animations: ^map[string]Texture_Atlas_Section_Animated,
	allocator: runtime.Allocator = context.allocator,
) {
	if animations^ == nil do return
	for _, anim in animations^ {
		delete(anim.sources, allocator)
		delete(anim.origins, allocator)
	}
	_texture_atlas_map_free_keys(animations^, allocator)
	delete(animations^)
	animations^ = nil
}

texture_atlas_draw_tile :: proc(
	texture_atlas: Texture_Atlas,
	tile: Texture_Atlas_Section_Static,
	position: Vec2,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_rect(texture_atlas.texture, tile.source, position, tile.origin, rotation, tint)
}

texture_atlas_draw_tile_fit :: proc(
	texture_atlas: Texture_Atlas,
	tile: Texture_Atlas_Section_Static,
	destination: Rect,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_fit(texture_atlas.texture, tile.source, destination, tile.origin, rotation, tint)
}

texture_atlas_draw_animation :: proc(
	texture_atlas: Texture_Atlas,
	animation: Texture_Atlas_Section_Animated,
	position: Vec2,
	elapsed_time: f64,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	idx := texture_atlas_get_animation_index(animation, elapsed_time)
	texture_draw_rect(
		texture_atlas.texture,
		animation.sources[idx],
		position,
		animation.origins[idx],
		rotation,
		tint,
	)
}

texture_atlas_draw_animation_fit :: proc(
	texture_atlas: Texture_Atlas,
	animation: Texture_Atlas_Section_Animated,
	destination: Rect,
	elapsed_time: f64,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	idx := texture_atlas_get_animation_index(animation, elapsed_time)
	texture_draw_fit(
		texture_atlas.texture,
		animation.sources[idx],
		destination,
		animation.origins[idx],
		rotation,
		tint,
	)
}

texture_atlas_get_animation_index :: proc(
	texture_atlas_section_animated: Texture_Atlas_Section_Animated,
	elapsed_time: f64,
) -> int {
	frame_count := len(texture_atlas_section_animated.sources)
	if frame_count == 0 do return 0
	elapsed_frames := elapsed_time * f64(texture_atlas_section_animated.animation_speed)
	current_frame_index := int(elapsed_frames) % frame_count
	switch texture_atlas_section_animated.animation_type {
	case .Forward:
		return current_frame_index
	case .Backward:
		last_frame_index := frame_count - 1
		return last_frame_index - current_frame_index
	case .Ping_Pong_Forward:
		animation_type_index := int(elapsed_frames) / frame_count
		if animation_type_index % 2 == 0 { 	//Forward
			return current_frame_index
		} else { 	//Backward
			last_frame_index := frame_count - 1
			return last_frame_index - current_frame_index
		}
	case .Ping_Pong_Backward:
		animation_type_index := int(elapsed_frames) / frame_count
		if animation_type_index % 2 == 0 { 	//Backward
			last_frame_index := frame_count - 1
			return last_frame_index - current_frame_index
		} else { 	//Forward
			return current_frame_index
		}
	}
	return 0
}
