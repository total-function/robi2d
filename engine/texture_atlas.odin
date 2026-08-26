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

Texture_Atlas_Section :: union {
	Texture_Atlas_Section_Static,
	Texture_Atlas_Section_Animated,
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

Texture_Atlas_Descriptor :: struct {
	tile_size:  [2]int,
	tiles:      map[string]Texture_Atlas_Tile_Descriptor,
	animations: map[string]Texture_Atlas_Animation_Descriptor,
}

Texture_Atlas_Tile_Descriptor :: struct {
	column: int,
	row:    int,
	width:  int,
	height: int,
	rect:   [4]int,
	origin: Vec2,
}

Texture_Atlas_Animation_Descriptor :: struct {
	frames:       [][2]int,
	row:          int,
	start_column: int,
	end_column:   int,
	fps:          f32,
	mode:         string,
	origin:       Vec2,
}

Texture_Atlas :: struct {
	texture:  Texture,
	sections: map[string]Texture_Atlas_Section,
}

texture_atlas_load :: proc(texture_atlas: ^Texture_Atlas, image_bytes: []u8) {
	texture_atlas.texture = texture_load_from_bytes(image_bytes)
}

texture_atlas_load_descriptor :: proc(
	texture_atlas: ^Texture_Atlas,
	image_bytes: []u8,
	descriptor_bytes: []u8,
	allocator: runtime.Allocator = context.allocator,
) -> bool {
	descriptor, descriptor_ok := texture_atlas_parse_descriptor(descriptor_bytes, allocator)
	if !descriptor_ok {
		logger_errorf("texture atlas: failed to parse descriptor")
		return false
	}

	sections := _texture_atlas_build_sections(&descriptor, allocator)
	_texture_atlas_descriptor_destroy(&descriptor, allocator)

	texture_atlas.texture = texture_load_from_bytes(image_bytes)
	texture_atlas.sections = sections
	return true
}

texture_atlas_parse_descriptor :: proc(
	descriptor_bytes: []u8,
	allocator: runtime.Allocator = context.allocator,
) -> (
	descriptor: Texture_Atlas_Descriptor,
	ok: bool,
) {
	unmarshal_error := json.unmarshal(descriptor_bytes, &descriptor, allocator = allocator)
	if unmarshal_error != nil {
		return descriptor, false
	}
	return descriptor, true
}

_texture_atlas_descriptor_destroy :: proc(
	descriptor: ^Texture_Atlas_Descriptor,
	allocator: runtime.Allocator = context.allocator,
) {
	for _, animation_descriptor in descriptor.animations {
		delete(animation_descriptor.frames, allocator)
		if len(animation_descriptor.mode) > 0 {
			delete(animation_descriptor.mode, allocator)
		}
	}
	_texture_atlas_map_free_keys(descriptor.animations, allocator)
	delete(descriptor.animations)
	_texture_atlas_map_free_keys(descriptor.tiles, allocator)
	delete(descriptor.tiles)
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

_texture_atlas_build_sections :: proc(
	descriptor: ^Texture_Atlas_Descriptor,
	allocator: runtime.Allocator = context.allocator,
) -> (
	sections: map[string]Texture_Atlas_Section,
) {
	tile_width := f32(descriptor.tile_size[0])
	tile_height := f32(descriptor.tile_size[1])

	sections = make(
		map[string]Texture_Atlas_Section,
		len(descriptor.tiles) + len(descriptor.animations),
		allocator,
	)

	for name, tile_descriptor in descriptor.tiles {
		source: Rect
		if tile_descriptor.rect[2] > 0 && tile_descriptor.rect[3] > 0 {
			source = {
				f32(tile_descriptor.rect[0]),
				f32(tile_descriptor.rect[1]),
				f32(tile_descriptor.rect[2]),
				f32(tile_descriptor.rect[3]),
			}
		} else {
			if tile_width <= 0 || tile_height <= 0 {
				logger_warnf(
					"texture atlas: tile '%s' uses grid coordinates but tile_size is invalid",
					name,
				)
				continue
			}
			source = {
				f32(tile_descriptor.column) * tile_width,
				f32(tile_descriptor.row) * tile_height,
				f32(max(tile_descriptor.width, 1)) * tile_width,
				f32(max(tile_descriptor.height, 1)) * tile_height,
			}
		}
		sections[strings.clone(name, allocator)] = Texture_Atlas_Section_Static {
			source = source,
			origin = tile_descriptor.origin,
		}
	}

	for name, animation_descriptor in descriptor.animations {
		animation_type: Texture_Atlas_Animation_Type
		if len(animation_descriptor.mode) == 0 {
			animation_type = .Forward
		} else if parsed_animation_type, parsed_ok := _texture_atlas_animation_type_from_string(
			animation_descriptor.mode,
		); parsed_ok {
			animation_type = parsed_animation_type
		} else {
			logger_warnf(
				"texture atlas: animation '%s' has unknown mode '%s'",
				name,
				animation_descriptor.mode,
			)
			continue
		}

		animation_speed := animation_descriptor.fps
		if animation_speed <= 0 do animation_speed = TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED

		if len(animation_descriptor.frames) == 0 &&
		   animation_descriptor.start_column > animation_descriptor.end_column {
			logger_warnf("texture atlas: animation '%s' has no frames", name)
			continue
		}
		if tile_width <= 0 || tile_height <= 0 {
			logger_warnf(
				"texture atlas: animation '%s' uses grid coordinates but tile_size is invalid",
				name,
			)
			continue
		}

		frames := animation_descriptor.frames
		frames_range_owned := false
		if len(frames) == 0 {
			range_frame_count := animation_descriptor.end_column - animation_descriptor.start_column + 1
			frames = make([][2]int, range_frame_count, allocator)
			frames_range_owned = true
			for frame_index in 0 ..< range_frame_count {
				frames[frame_index] = {
					animation_descriptor.start_column + frame_index,
					animation_descriptor.row,
				}
			}
		}

		frame_count := len(frames)
		sources := make([]Rect, frame_count, allocator)
		origins := make([]Vec2, frame_count, allocator)
		for frame, frame_index in frames {
			sources[frame_index] = {
				f32(frame[0]) * tile_width,
				f32(frame[1]) * tile_height,
				tile_width,
				tile_height,
			}
			origins[frame_index] = animation_descriptor.origin
		}
		if frames_range_owned do delete(frames, allocator)

		sections[strings.clone(name, allocator)] = Texture_Atlas_Section_Animated {
			sources         = sources,
			origins         = origins,
			animation_type  = animation_type,
			animation_speed = animation_speed,
		}
	}

	return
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

texture_atlas_get :: proc(
	texture_atlas: Texture_Atlas,
	name: string,
) -> (
	section: Texture_Atlas_Section,
	found: bool,
) {
	section, found = texture_atlas.sections[name]
	if !found {
		logger_warnf("texture atlas: section '%s' not found", name)
	}
	return section, found
}

texture_atlas_destroy :: proc(
	texture_atlas: ^Texture_Atlas,
	allocator: runtime.Allocator = context.allocator,
) {
	texture_destroy(texture_atlas.texture)
	_texture_atlas_sections_destroy(&texture_atlas.sections, allocator)
}

_texture_atlas_sections_destroy :: proc(
	sections: ^map[string]Texture_Atlas_Section,
	allocator: runtime.Allocator = context.allocator,
) {
	if sections^ == nil {
		return
	}
	for _, section in sections^ {
		switch animated_section in section {
		case Texture_Atlas_Section_Animated:
			delete(animated_section.sources, allocator)
			delete(animated_section.origins, allocator)
		case Texture_Atlas_Section_Static:
		}
	}
	_texture_atlas_map_free_keys(sections^, allocator)
	delete(sections^)
	sections^ = nil
}

texture_atlas_draw_rect :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section: Texture_Atlas_Section,
	position: Vec2,
	elapsed_time: f64 = 0,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	switch _ in texture_atlas_section {
	case Texture_Atlas_Section_Static:
		texture_atlas_draw_rect_static(
			texture_atlas,
			texture_atlas_section.(Texture_Atlas_Section_Static),
			position,
			rotation,
			tint,
		)
	case Texture_Atlas_Section_Animated:
		texture_atlas_draw_rect_animated(
			texture_atlas,
			texture_atlas_section.(Texture_Atlas_Section_Animated),
			position,
			elapsed_time,
			rotation,
			tint,
		)
	}
}

texture_atlas_draw_fit :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section: Texture_Atlas_Section,
	destination: Rect,
	elapsed_time: f64 = 0,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	switch _ in texture_atlas_section {
	case Texture_Atlas_Section_Static:
		texture_atlas_draw_fit_static(
			texture_atlas,
			texture_atlas_section.(Texture_Atlas_Section_Static),
			destination,
			rotation,
			tint,
		)
	case Texture_Atlas_Section_Animated:
		texture_atlas_draw_fit_animated(
			texture_atlas,
			texture_atlas_section.(Texture_Atlas_Section_Animated),
			destination,
			elapsed_time,
			rotation,
			tint,
		)
	}
}

texture_atlas_draw_rect_static :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section_static: Texture_Atlas_Section_Static,
	position: Vec2,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_rect(
		texture_atlas.texture,
		texture_atlas_section_static.source,
		position,
		texture_atlas_section_static.origin,
		rotation,
		tint,
	)
}

texture_atlas_draw_fit_static :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section_static: Texture_Atlas_Section_Static,
	destination: Rect,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_fit(
		texture_atlas.texture,
		texture_atlas_section_static.source,
		destination,
		texture_atlas_section_static.origin,
		rotation,
		tint,
	)
}

texture_atlas_draw_rect_animated :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section_animated: Texture_Atlas_Section_Animated,
	position: Vec2,
	elapsed_time: f64,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	animation_index := texture_atlas_get_animation_index(
		texture_atlas_section_animated,
		elapsed_time,
	)

	texture_draw_rect(
		texture_atlas.texture,
		texture_atlas_section_animated.sources[animation_index],
		position,
		texture_atlas_section_animated.origins[animation_index],
		rotation,
		tint,
	)
}

texture_atlas_draw_fit_animated :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section_animated: Texture_Atlas_Section_Animated,
	destination: Rect,
	elapsed_time: f64,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	animation_index := texture_atlas_get_animation_index(
		texture_atlas_section_animated,
		elapsed_time,
	)

	texture_draw_fit(
		texture_atlas.texture,
		texture_atlas_section_animated.sources[animation_index],
		destination,
		texture_atlas_section_animated.origins[animation_index],
		rotation,
		tint,
	)
}

texture_atlas_get_animation_index :: proc(
	texture_atlas_section_animated: Texture_Atlas_Section_Animated,
	elapsed_time: f64,
) -> int {
	frame_count := len(texture_atlas_section_animated.sources)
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
