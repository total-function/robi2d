package sources

import k2 "../karl2d"

TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "../assets/urizen_onebit_tileset__v2d0.png"

Texture_Atlas_Animation_Type :: enum {
	Forward,
	Reverse,
	Ping_Pong,
	Ping_Pong_Reverse,
}

Texture_Atlas_Section :: struct {
	source:            Rect,
	origin:            Vec2,
	is_animation:      bool,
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
