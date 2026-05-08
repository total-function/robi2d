package engine

import k2 "../vendor/karl2d"

Texture :: k2.Texture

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

Texture_Atlas :: struct {
	texture: Texture,
}

texture_atlas_load :: proc(texture_atlas: ^Texture_Atlas, bytes: []u8) {
	texture_atlas.texture = k2.load_texture_from_bytes(bytes)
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
	k2.draw_texture_rect(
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
	k2.draw_texture_fit(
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

	k2.draw_texture_rect(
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

	k2.draw_texture_fit(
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
