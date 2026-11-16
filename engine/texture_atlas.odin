package engine

import "base:runtime"
import "core:encoding/json"
import "core:mem"
import "core:slice"
import "core:strings"

// TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED is the fallback frame rate in frames per second.
// The atlas descriptor uses it when fps is zero or negative.
TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED :: 8.0

// Texture_Atlas_Animation_Type selects the frame order for texture_atlas_draw_animation.
Texture_Atlas_Animation_Type :: enum {
	// Forward: play frame 0 to the last frame, then repeat.
	Forward,
	// Backward: play the last frame to frame 0, then repeat.
	Backward,
	// Ping_Pong_Forward: start forward, then reverse at each end.
	Ping_Pong_Forward,
	// Ping_Pong_Backward: start backward, then reverse at each end.
	Ping_Pong_Backward,
}

// Texture_Atlas_Tile is one named region of an atlas texture.
Texture_Atlas_Tile :: struct {
	// source is the tile rectangle in atlas texture pixels.
	source: Rect,
	// origin is the draw offset and rotation point used by texture_atlas_draw_tile.
	origin: Vec2,
}

// Texture_Atlas_Animation is a sequence of frames from one atlas texture.
Texture_Atlas_Animation :: struct {
	// sources holds one atlas rectangle per frame.
	sources:         []Rect,
	// origins holds the draw origin for each frame. It has the same length as sources.
	origins:         []Vec2,
	// animation_type selects the frame order.
	animation_type:  Texture_Atlas_Animation_Type,
	// animation_speed is the playback rate in frames per second.
	animation_speed: f32,
}

@(private)
_Texture_Atlas_File :: struct {
	tiles:      []_Texture_Atlas_File_Tile,
	animations: []_Texture_Atlas_File_Animation,
}

@(private)
_Texture_Atlas_File_Tile :: struct {
	name:   string,
	source: [4]f32,
	origin: Vec2,
}

@(private)
_Texture_Atlas_File_Animation :: struct {
	name:    string,
	sources: [][4]f32,
	origins: []Vec2,
	mode:    string,
	fps:     f32,
}

// Texture_Atlas_Tile_Entry pairs a tile with its lookup name.
// Texture_Atlas keeps tile entries sorted by name.
Texture_Atlas_Tile_Entry :: struct {
	name: string,
	tile: Texture_Atlas_Tile,
}

// Texture_Atlas_Animation_Entry pairs an animation with its lookup name.
// Texture_Atlas keeps animation entries sorted by name.
Texture_Atlas_Animation_Entry :: struct {
	name:      string,
	animation: Texture_Atlas_Animation,
}

// Texture_Atlas holds one texture plus named tiles and animations, usually from a JSON descriptor.
Texture_Atlas :: struct {
	// texture is the atlas image.
	texture:           Texture,
	// tile_entries is sorted by name for texture_atlas_get_tile.
	tile_entries:      []Texture_Atlas_Tile_Entry,
	// animation_entries is sorted by name for texture_atlas_get_animation.
	animation_entries: []Texture_Atlas_Animation_Entry,
	// allocator owns the entry names, frame arrays, and origins. texture_atlas_destroy frees them.
	allocator:         runtime.Allocator,
}

@(private)
_texture_atlas_tile_entry_order :: proc(left, right: Texture_Atlas_Tile_Entry) -> slice.Ordering {
	return slice.cmp(left.name, right.name)
}

@(private)
_texture_atlas_animation_entry_order :: proc(
	left, right: Texture_Atlas_Animation_Entry,
) -> slice.Ordering {
	return slice.cmp(left.name, right.name)
}

@(private)
_texture_atlas_tile_entry_search_order :: proc(
	entry: Texture_Atlas_Tile_Entry,
	name: string,
) -> slice.Ordering {
	return slice.cmp(entry.name, name)
}

@(private)
_texture_atlas_animation_entry_search_order :: proc(
	entry: Texture_Atlas_Animation_Entry,
	name: string,
) -> slice.Ordering {
	return slice.cmp(entry.name, name)
}

// texture_atlas_init loads only the atlas image. It does not read a descriptor, so tile_entries and
// animation_entries stay as they are. If image_bytes is empty, it sets texture to zero.
// A load failure logs a warning and leaves a zero texture. A texture already in the atlas is
// destroyed first, so calling init twice does not leak the first texture.
texture_atlas_init :: proc(texture_atlas: ^Texture_Atlas, image_bytes: []u8) {
	if texture_atlas.texture != {} {
		texture_destroy(texture_atlas.texture)
		texture_atlas.texture = {}
	}
	if len(image_bytes) == 0 {
		return
	}
	texture, texture_err := texture_load_from_bytes(image_bytes)
	if !asset_error_ok(texture_err) {
		message_buf: [256]u8
		logger_warnf("texture atlas: %s", asset_error_format(texture_err, message_buf[:]))
	}
	texture_atlas.texture = texture
}

// texture_atlas_init_with_descriptor loads an atlas image and its JSON descriptor.
// The descriptor has a tiles array and an animations array. Each tile has name, source [x, y, w, h],
// and origin. Each animation has name, sources, origins, mode, and fps.
// It returns false when the descriptor cannot be parsed. An image load failure still returns true
// and leaves a zero texture. Invalid animations are skipped with a warning.
// Call it on a zero Texture_Atlas: it does not free entries from a previous load.
// Call texture_atlas_destroy when done.
texture_atlas_init_with_descriptor :: proc(
	texture_atlas: ^Texture_Atlas,
	image_bytes: []u8,
	descriptor_bytes: []u8,
	allocator: runtime.Allocator = context.allocator,
) -> bool {
	file_arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&file_arena)
	defer mem.dynamic_arena_destroy(&file_arena)
	file_allocator := mem.dynamic_arena_allocator(&file_arena)

	file, file_ok := _texture_atlas_parse_descriptor(descriptor_bytes, file_allocator)
	if !file_ok {
		logger_warnf("texture atlas: failed to parse descriptor")
		return false
	}

	texture_atlas.allocator = allocator
	tile_entries := _texture_atlas_build_tile_entries(&file, allocator)
	animation_entries := _texture_atlas_build_animation_entries(&file, allocator)
	texture_atlas_init(texture_atlas, image_bytes)
	texture_atlas.tile_entries = tile_entries
	texture_atlas.animation_entries = animation_entries
	return true
}

@(private)
_texture_atlas_build_tile_entries :: proc(
	file: ^_Texture_Atlas_File,
	allocator: runtime.Allocator,
) -> []Texture_Atlas_Tile_Entry {
	tile_entries := make([]Texture_Atlas_Tile_Entry, len(file.tiles), allocator)
	for file_tile, i in file.tiles {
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
			name = strings.clone(file_tile.name, allocator),
			tile = tile,
		}
	}
	slice.sort_by_cmp(tile_entries, _texture_atlas_tile_entry_order)
	return tile_entries
}

@(private)
_texture_atlas_build_animation_entries :: proc(
	file: ^_Texture_Atlas_File,
	allocator: runtime.Allocator,
) -> []Texture_Atlas_Animation_Entry {
	animation_entries := make(
		[dynamic]Texture_Atlas_Animation_Entry,
		0,
		len(file.animations),
		allocator,
	)
	for file_animation in file.animations {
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
				file_animation.name,
				file_animation.mode,
			)
			continue
		}
		animation_speed := file_animation.fps
		if animation_speed <= 0 {
			animation_speed = TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED
		}

		if len(file_animation.sources) == 0 {
			logger_warnf("texture atlas: animation '%s' has no frames", file_animation.name)
			continue
		}

		sources := make([]Rect, len(file_animation.sources), allocator)
		for rect_arr, i in file_animation.sources {
			sources[i] = Rect{rect_arr[0], rect_arr[1], rect_arr[2], rect_arr[3]}
		}

		origins := _texture_atlas_make_origins(sources, file_animation.origins, allocator)
		if origins == nil {
			logger_warnf(
				"texture atlas: animation '%s' origins count mismatch",
				file_animation.name,
			)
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
			&animation_entries,
			Texture_Atlas_Animation_Entry {
				name = strings.clone(file_animation.name, allocator),
				animation = animation,
			},
		)
	}
	slice.sort_by_cmp(animation_entries[:], _texture_atlas_animation_entry_order)
	return animation_entries[:]
}

@(private)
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

@(private)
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

@(private)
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

// texture_atlas_get_tile looks up a tile by name. It returns a zero tile and false when the name is
// missing, and logs a warning.
texture_atlas_get_tile :: proc(
	texture_atlas: Texture_Atlas,
	name: string,
) -> (
	tile: Texture_Atlas_Tile,
	found: bool,
) {
	index, ok := slice.binary_search_by(
		texture_atlas.tile_entries,
		name,
		_texture_atlas_tile_entry_search_order,
	)
	if ok {
		return texture_atlas.tile_entries[index].tile, true
	}
	logger_warnf("texture atlas: tile '%s' not found", name)
	return {}, false
}

// texture_atlas_get_animation looks up an animation by name. It returns a zero animation and false
// when the name is missing, and logs a warning.
texture_atlas_get_animation :: proc(
	texture_atlas: Texture_Atlas,
	name: string,
) -> (
	animation: Texture_Atlas_Animation,
	found: bool,
) {
	index, ok := slice.binary_search_by(
		texture_atlas.animation_entries,
		name,
		_texture_atlas_animation_entry_search_order,
	)
	if ok {
		return texture_atlas.animation_entries[index].animation, true
	}
	logger_warnf("texture atlas: animation '%s' not found", name)
	return {}, false
}

// texture_atlas_destroy frees the GPU texture, entry names, and frame arrays.
// It clears the texture and entry slices, so a second destroy is safe.
texture_atlas_destroy :: proc(texture_atlas: ^Texture_Atlas) {
	if texture_atlas.texture != {} {
		texture_destroy(texture_atlas.texture)
		texture_atlas.texture = {}
	}
	_texture_atlas_tile_entries_destroy(&texture_atlas.tile_entries, texture_atlas.allocator)
	_texture_atlas_animation_entries_destroy(
		&texture_atlas.animation_entries,
		texture_atlas.allocator,
	)
	texture_atlas.allocator = {}
}

@(private)
_texture_atlas_tile_entries_destroy :: proc(
	tile_entries: ^[]Texture_Atlas_Tile_Entry,
	allocator: runtime.Allocator,
) {
	if tile_entries^ == nil {
		return
	}
	for tile_entry in tile_entries^ {
		delete(tile_entry.name, allocator)
	}
	delete(tile_entries^, allocator)
	tile_entries^ = nil
}

@(private)
_texture_atlas_animation_entries_destroy :: proc(
	animation_entries: ^[]Texture_Atlas_Animation_Entry,
	allocator: runtime.Allocator,
) {
	if animation_entries^ == nil {
		return
	}
	for animation_entry in animation_entries^ {
		delete(animation_entry.animation.sources, allocator)
		delete(animation_entry.animation.origins, allocator)
		delete(animation_entry.name, allocator)
	}
	delete(animation_entries^, allocator)
	animation_entries^ = nil
}

// texture_atlas_draw_tile draws one tile at position. tile.origin is the draw offset and rotation
// point. rotation is in radians, and tint multiplies the colors.
//
// Example:
//
//	texture_atlas_draw_tile(atlas, tile, {100, 50})
//
// See docs/recipes/sprite.md for the full draw shape.
texture_atlas_draw_tile :: proc(
	texture_atlas: Texture_Atlas,
	tile: Texture_Atlas_Tile,
	position: Vec2,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_rect(texture_atlas.texture, tile.source, position, tile.origin, rotation, tint)
}

// texture_atlas_draw_tile_fit draws one tile stretched into destination. tile.origin is the draw
// offset and rotation point. rotation is in radians, and tint multiplies the colors.
texture_atlas_draw_tile_fit :: proc(
	texture_atlas: Texture_Atlas,
	tile: Texture_Atlas_Tile,
	destination: Rect,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_fit(texture_atlas.texture, tile.source, destination, tile.origin, rotation, tint)
}

// texture_atlas_draw_animation draws the frame for elapsed_time at position.
// elapsed_time is in seconds. The animation must have at least one frame.
// rotation is in radians, and tint multiplies the colors.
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

// texture_atlas_draw_animation_fit draws the frame for elapsed_time stretched into destination.
// elapsed_time is in seconds. The animation must have at least one frame.
// rotation is in radians, and tint multiplies the colors.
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

// texture_atlas_get_animation_index returns the frame index for elapsed_time in seconds.
// It multiplies elapsed_time by animation_speed and wraps the frame count. It returns 0 when there
// are no frames. The animation type sets the frame order.
texture_atlas_get_animation_index :: proc(
	animation: Texture_Atlas_Animation,
	elapsed_time: f64,
) -> int {
	frame_count := len(animation.sources)
	if frame_count == 0 {
		return 0
	}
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
