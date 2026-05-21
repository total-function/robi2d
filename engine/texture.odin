package engine

import k2 "../vendor/karl2d"

Texture :: k2.Texture
Texture_Filter :: k2.Texture_Filter
Texture_Load_Options :: k2.Load_Texture_Options
Texture_Load_Option :: k2.Load_Texture_Option

TEXTURE_NONE :: k2.TEXTURE_NONE

texture_create :: proc(width: int, height: int, format: Pixel_Format) -> Texture {
	return k2.create_texture(width, height, format)
}

texture_load_from_file :: proc(
	filename: string,
	options: Texture_Load_Options = {},
) -> Texture {
	return k2.load_texture_from_file(filename, options)
}

texture_load_from_bytes :: proc(
	bytes: []u8,
	options: Texture_Load_Options = {},
) -> Texture {
	return k2.load_texture_from_bytes(bytes, options)
}

texture_load_from_bytes_raw :: proc(
	bytes: []u8,
	width: int,
	height: int,
	format: k2.Pixel_Format,
) -> Texture {
	return k2.load_texture_from_bytes_raw(bytes, width, height, format)
}

texture_get_rect :: proc(texture: Texture) -> Rect {
	return k2.get_texture_rect(texture)
}

texture_update :: proc(texture: Texture, bytes: []u8, rect: Rect) -> bool {
	return k2.update_texture(texture, bytes, rect)
}

texture_destroy :: proc(texture: Texture) {
	k2.destroy_texture(texture)
}

texture_set_filter :: proc(texture: Texture, filter: Texture_Filter) {
	k2.set_texture_filter(texture, filter)
}

texture_set_filter_ex :: proc(
	texture: Texture,
	scale_down_filter: Texture_Filter,
	scale_up_filter: Texture_Filter,
	mip_filter: Texture_Filter,
) {
	k2.set_texture_filter_ex(texture, scale_down_filter, scale_up_filter, mip_filter)
}

texture_draw :: proc(
	texture: Texture,
	position: Vec2,
	origin: Vec2 = {},
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	k2.draw_texture(texture, position, origin, rotation, tint)
}

texture_draw_rect :: proc(
	texture: Texture,
	source: Rect,
	position: Vec2,
	origin: Vec2 = {},
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	k2.draw_texture_rect(texture, source, position, origin, rotation, tint)
}

texture_draw_fit :: proc(
	texture: Texture,
	source: Rect,
	destination: Rect,
	origin: Vec2 = {},
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	k2.draw_texture_fit(texture, source, destination, origin, rotation, tint)
}
