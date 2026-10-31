package engine

import k2 "../vendor/karl2d"

Texture :: k2.Texture
Texture_Filter :: k2.Texture_Filter
Texture_Load_Options :: k2.Load_Texture_Options
Texture_Load_Option :: k2.Load_Texture_Option

TEXTURE_NONE :: k2.TEXTURE_NONE

texture_create :: proc(
	width: int,
	height: int,
	format: Pixel_Format,
) -> (
	texture: Texture,
	err: Asset_Error,
) {
	created, ok := k2.create_texture(width, height, format)
	if !ok {
		return {}, Asset_Error{kind = .Create_Failed}
	}
	return created, {}
}

texture_load_from_file :: proc(
	filename: string,
	options: Texture_Load_Options = {},
) -> (
	texture: Texture,
	err: Asset_Error,
) {
	data, read_err := _asset_read_file(filename)
	if !asset_error_ok(read_err) {
		return {}, read_err
	}
	defer delete(data, context.temp_allocator)
	return texture_load_from_bytes(data, options)
}

texture_load_from_bytes :: proc(
	bytes: []u8,
	options: Texture_Load_Options = {},
) -> (
	texture: Texture,
	err: Asset_Error,
) {
	loaded, ok := k2.load_texture_from_bytes(bytes, options)
	if !ok {
		return {}, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
}

// Raw bytes skip decoding, so a failure here means the render backend rejected
// the upload.
texture_load_from_bytes_raw :: proc(
	bytes: []u8,
	width: int,
	height: int,
	format: k2.Pixel_Format,
) -> (
	texture: Texture,
	err: Asset_Error,
) {
	loaded, ok := k2.load_texture_from_bytes_raw(bytes, width, height, format)
	if !ok {
		return {}, Asset_Error{kind = .Create_Failed}
	}
	return loaded, {}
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
