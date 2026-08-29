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

Texture_Atlas_Tile_Entry :: struct {
	name: string,
	tile: Texture_Atlas_Tile,
}

Texture_Atlas_Animation_Entry :: struct {
	name:      string,
	animation: Texture_Atlas_Animation,
}

Texture_Atlas :: struct {
	texture:           Texture,
	tile_entries:      []Texture_Atlas_Tile_Entry,
	animation_entries: []Texture_Atlas_Animation_Entry,
	allocator:         runtime.Allocator,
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
	file_allocator := context.temp_allocator
	file, file_ok := _texture_atlas_parse_descriptor(descriptor_bytes, file_allocator)
	if !file_ok {
		logger_errorf("texture atlas: failed to parse descriptor")
		return false
	}
	defer _texture_atlas_file_destroy(&file, file_allocator)

	texture_atlas.allocator = allocator
	tile_entries := _texture_atlas_build_tile_entries(&file, allocator)
	animation_entries := _texture_atlas_build_animation_entries(&file, allocator)

	if len(image_bytes) == 0 {
		texture_atlas.texture = {}
	} else {
		texture_atlas.texture = texture_load_from_bytes(image_bytes)
	}
	texture_atlas.tile_entries = tile_entries
	texture_atlas.animation_entries = animation_entries
	return true
}

_texture_atlas_build_tile_entries :: proc(
	file: ^_Texture_Atlas_File,
	allocator: runtime.Allocator,
) -> []Texture_Atlas_Tile_Entry {
	tile_entries := make([]Texture_Atlas_Tile_Entry, len(file.tiles), allocator)
	i := 0
	for name, file_tile in file.tiles {
		source := Rect {
			file_tile.source[0],
			file_tile.source[1],
			file_tile.source[2],
			file_tile.source[3],
		}
		tile := Texture_Atlas_Tile {
			source = source,
			origin = file_tile.origin,
		}
		tile_entries[i] = Texture_Atlas_Tile_Entry {
			name = strings.clone(name, allocator),
			tile = tile,
		}
		i += 1
	}
	return tile_entries
}

_texture_atlas_build_animation_entries :: proc(
	file: ^_Texture_Atlas_File,
	allocator: runtime.Allocator,
) -> []Texture_Atlas_Animation_Entry {
	animation_entries_builder := make(
		[dynamic]Texture_Atlas_Animation_Entry,
		0,
		len(file.animations),
		allocator,
	)
	defer delete(animation_entries_builder)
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

		animation := Texture_Atlas_Animation {
			sources         = sources,
			origins         = origins,
			animation_type  = animation_type,
			animation_speed = animation_speed,
		}
		append(
			&animation_entries_builder,
			Texture_Atlas_Animation_Entry {
				name = strings.clone(name, allocator),
				animation = animation,
			},
		)
	}
	animation_entries := make(
		[]Texture_Atlas_Animation_Entry,
		len(animation_entries_builder),
		allocator,
	)
	copy(animation_entries, animation_entries_builder[:])
	return animation_entries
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
	for name in file.animations {
		delete(name, allocator)
	}
	delete(file.animations)
	for name in file.tiles {
		delete(name, allocator)
	}
	delete(file.tiles)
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
	for tile_entry in texture_atlas.tile_entries {
		if tile_entry.name == name {
			return tile_entry.tile, true
		}
	}
	logger_warnf("texture atlas: tile '%s' not found", name)
	return {}, false
}

texture_atlas_get_animation :: proc(
	texture_atlas: Texture_Atlas,
	name: string,
) -> (
	animation: Texture_Atlas_Animation,
	found: bool,
) {
	for animation_entry in texture_atlas.animation_entries {
		if animation_entry.name == name {
			return animation_entry.animation, true
		}
	}
	logger_warnf("texture atlas: animation '%s' not found", name)
	return {}, false
}

texture_atlas_destroy :: proc(texture_atlas: ^Texture_Atlas) {
	if texture_atlas.texture != {} {
		texture_destroy(texture_atlas.texture)
	}
	_texture_atlas_tile_entries_destroy(&texture_atlas.tile_entries, texture_atlas.allocator)
	_texture_atlas_animation_entries_destroy(
		&texture_atlas.animation_entries,
		texture_atlas.allocator,
	)
	texture_atlas.allocator = {}
}

_texture_atlas_tile_entries_destroy :: proc(
	tile_entries: ^[]Texture_Atlas_Tile_Entry,
	allocator: runtime.Allocator,
) {
	if tile_entries^ == nil do return
	for tile_entry in tile_entries^ {
		delete(tile_entry.name, allocator)
	}
	delete(tile_entries^, allocator)
	tile_entries^ = nil
}

_texture_atlas_animation_entries_destroy :: proc(
	animation_entries: ^[]Texture_Atlas_Animation_Entry,
	allocator: runtime.Allocator,
) {
	if animation_entries^ == nil do return
	for animation_entry in animation_entries^ {
		delete(animation_entry.animation.sources, allocator)
		delete(animation_entry.animation.origins, allocator)
		delete(animation_entry.name, allocator)
	}
	delete(animation_entries^, allocator)
	animation_entries^ = nil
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
