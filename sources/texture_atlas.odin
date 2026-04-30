package sources

import k2 "../karl2d"

TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "../assets/urizen_onebit_tileset__v2d0.png"

Texture_Atlas_Animation_Type :: enum {
	Forward,
	Backward,
	Ping_Pong_Forward,
	Ping_Pong_Backward,
}

Texture_Atlas_Section :: struct {
	source:            Rect,
	origin:            Vec2,
	animation_type:    Texture_Atlas_Animation_Type,
	animation_speed:   f32,
	animation_sources: []Rect,
}

Texture_Atlas :: struct {
	texture: Texture,
}

texture_atlas_load :: proc(atlas: ^Texture_Atlas) {
	atlas.texture = k2.load_texture_from_bytes(#load(TEXTURE_ATLAS_RELATIVE_FILE_PATH))
}

texture_atlas_draw_section :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section: Texture_Atlas_Section,
	position: Vec2,
	rotation: f32 = 0,
	tint: Color = k2.WHITE,
) {
	k2.draw_texture_section(
		texture_atlas.texture,
		texture_atlas_section.source,
		position,
		texture_atlas_section.origin,
		rotation,
		tint,
	)
}

texture_atlas_draw_fit :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section: Texture_Atlas_Section,
	destination: Rect,
	rotation: f32 = 0,
	tint: Color = k2.WHITE,
) {
	k2.draw_texture_fit(
		texture_atlas.texture,
		texture_atlas_section.source,
		destination,
		texture_atlas_section.origin,
		rotation,
		tint,
	)
}

texture_atlas_draw_section_animated :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section: Texture_Atlas_Section,
	position: Vec2,
	elapsed_time: f32,
	rotation: f32 = 0,
	tint: Color = k2.WHITE,
) {
	source := texture_atlas_section.source
	if len(texture_atlas_section.animation_sources) > 0 {
		source = texture_atlas_get_animation_frame(texture_atlas_section, elapsed_time)
	}
	k2.draw_texture_section(
		texture_atlas.texture,
		source,
		position,
		texture_atlas_section.origin,
		rotation,
		tint,
	)
}

texture_atlas_draw_fit_animated :: proc(
	texture_atlas: Texture_Atlas,
	texture_atlas_section: Texture_Atlas_Section,
	destination: Rect,
	elapsed_time: f32,
	rotation: f32 = 0,
	tint: Color = k2.WHITE,
) {
	source := texture_atlas_section.source
	if len(texture_atlas_section.animation_sources) > 0 {
		source = texture_atlas_get_animation_frame(texture_atlas_section, elapsed_time)
	}
	k2.draw_texture_fit(
		texture_atlas.texture,
		source,
		destination,
		texture_atlas_section.origin,
		rotation,
		tint,
	)
}

texture_atlas_get_animation_frame :: proc(
	section: Texture_Atlas_Section,
	elapsed_time: f32,
) -> Rect {
	if len(section.animation_sources) == 0 {
		return section.source
	}
	frame_count := len(section.animation_sources)
	elapsed_frames := elapsed_time * section.animation_speed
	current_frame_index := int(elapsed_frames) % frame_count
	switch section.animation_type {
	case .Forward:
		return section.animation_sources[current_frame_index]
	case .Backward:
		last_frame_index := frame_count - 1
		frame_index := last_frame_index - current_frame_index
		return section.animation_sources[frame_index]
	case .Ping_Pong_Forward:
		animation_type_index := int(elapsed_frames) / frame_count
		if animation_type_index % 2 == 0 { 	//Forward
			return section.animation_sources[current_frame_index]
		} else { 	//Backward
			last_frame_index := frame_count - 1
			frame_index := last_frame_index - current_frame_index
			return section.animation_sources[frame_index]
		}
	case .Ping_Pong_Backward:
		animation_type_index := int(elapsed_frames) / frame_count
		if animation_type_index % 2 == 0 { 	//Backward
			last_frame_index := frame_count - 1
			frame_index := last_frame_index - current_frame_index
			return section.animation_sources[frame_index]
		} else { 	//Forward
			return section.animation_sources[current_frame_index]
		}
	}
	return section.source
}
