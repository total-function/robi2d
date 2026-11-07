package engine

import k2 "../vendor/karl2d"

// Texture is an image stored on the GPU. Load one with texture_load_from_file or
// texture_load_from_bytes.
Texture :: k2.Texture
// Texture_Filter selects how a texture is sampled when scaled. Point is sharp, Linear is smooth.
Texture_Filter :: k2.Texture_Filter
// Texture_Load_Options is a set of Texture_Load_Option flags.
Texture_Load_Options :: k2.Load_Texture_Options
// Texture_Load_Option controls how texture loading decodes pixels.
// Premultiply_Alpha multiplies alpha into the RGB channels.
Texture_Load_Option :: k2.Load_Texture_Option

// TEXTURE_NONE is the zero texture handle. Drawing it does nothing.
TEXTURE_NONE :: k2.TEXTURE_NONE

// texture_create allocates an empty texture with the given size and pixel format.
// On failure it returns a zero Texture and an Asset_Error with kind .Create_Failed.
@(require_results)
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

// texture_load_from_file reads a file, decodes the image, and uploads it to the GPU.
// It returns a file read error or .Invalid_Data when decoding or upload fails.
// options can enable premultiplied alpha.
//
// See docs/recipes/asset_load.md for the error check shape.
@(require_results)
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

// texture_load_from_bytes decodes image bytes and uploads the image to the GPU.
// It returns .Invalid_Data when decoding or upload fails.
// options can enable premultiplied alpha.
@(require_results)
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

// texture_load_from_bytes_raw uploads raw pixels with no decoding. format describes the byte
// layout. A failure means the render backend rejected the upload. It returns .Create_Failed.
@(require_results)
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

// texture_get_rect returns the full texture rectangle at {0, 0} with the texture size.
texture_get_rect :: proc(texture: Texture) -> Rect {
	return k2.get_texture_rect(texture)
}

// texture_update replaces the pixels inside rect with bytes. Rows must be tightly packed.
// It returns false when the backend rejects the update.
texture_update :: proc(texture: Texture, bytes: []u8, rect: Rect) -> bool {
	return k2.update_texture(texture, bytes, rect)
}

// texture_destroy frees the GPU memory used by the texture.
texture_destroy :: proc(texture: Texture) {
	k2.destroy_texture(texture)
}

// texture_set_filter sets one filter for scaling down, scaling up, and mipmaps.
texture_set_filter :: proc(texture: Texture, filter: Texture_Filter) {
	k2.set_texture_filter(texture, filter)
}

// texture_set_filter_ex sets separate filters for scaling down, scaling up, and mipmap sampling.
texture_set_filter_ex :: proc(
	texture: Texture,
	scale_down_filter: Texture_Filter,
	scale_up_filter: Texture_Filter,
	mip_filter: Texture_Filter,
) {
	k2.set_texture_filter_ex(texture, scale_down_filter, scale_up_filter, mip_filter)
}

// texture_draw draws the whole texture at position. origin shifts the position and is the rotation
// point. rotation is in radians. tint multiplies the texture colors. COLOR_WHITE leaves them
// unchanged. A zero texture draws nothing.
//
// See docs/recipes/sprite.md for the atlas draw shape.
texture_draw :: proc(
	texture: Texture,
	position: Vec2,
	origin: Vec2 = {},
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_with_options(
		texture,
		position,
		{origin = origin, rotation = rotation, tint = tint},
	)
}

// texture_draw_with_options draws the whole texture at position. The options
// carry the origin, rotation, and tint. An unset tint means COLOR_WHITE.
texture_draw_with_options :: proc(texture: Texture, position: Vec2, options: Draw_Options) {
	k2.draw_texture(
		texture,
		position,
		options.origin,
		options.rotation,
		_draw_options_tint(options),
	)
}

// texture_draw_rect draws the source pixel rectangle at position without scaling.
// origin shifts the position and is the rotation point. A negative source width or height flips the
// texture. tint multiplies the texture colors.
texture_draw_rect :: proc(
	texture: Texture,
	source: Rect,
	position: Vec2,
	origin: Vec2 = {},
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_rect_with_options(
		texture,
		source,
		position,
		{origin = origin, rotation = rotation, tint = tint},
	)
}

// texture_draw_rect_with_options draws a source rectangle at position. The
// options carry the origin, rotation, and tint. An unset tint means COLOR_WHITE.
texture_draw_rect_with_options :: proc(
	texture: Texture,
	source: Rect,
	position: Vec2,
	options: Draw_Options,
) {
	k2.draw_texture_rect(
		texture,
		source,
		position,
		options.origin,
		options.rotation,
		_draw_options_tint(options),
	)
}

// texture_draw_fit draws the source pixel rectangle into destination and stretches it to fit.
// origin shifts the destination and is the rotation point. A negative source width or height flips
// the texture. tint multiplies the texture colors.
texture_draw_fit :: proc(
	texture: Texture,
	source: Rect,
	destination: Rect,
	origin: Vec2 = {},
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	texture_draw_fit_with_options(
		texture,
		source,
		destination,
		{origin = origin, rotation = rotation, tint = tint},
	)
}

// texture_draw_fit_with_options draws a source rectangle into destination. The
// options carry the origin, rotation, and tint. An unset tint means COLOR_WHITE.
texture_draw_fit_with_options :: proc(
	texture: Texture,
	source: Rect,
	destination: Rect,
	options: Draw_Options,
) {
	k2.draw_texture_fit(
		texture,
		source,
		destination,
		options.origin,
		options.rotation,
		_draw_options_tint(options),
	)
}
