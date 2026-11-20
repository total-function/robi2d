package engine

import k2 "../vendor/karl2d"

// Texture is an image stored on the GPU. Load one with texture_load_from_file or
// texture_load_from_bytes.
Texture :: k2.Texture
// Texture_Filter selects how a texture is sampled when scaled. Point is sharp, Linear is smooth.
Texture_Filter :: k2.Texture_Filter
// Texture_Wrap selects how a texture is sampled outside its bounds.
Texture_Wrap :: k2.Texture_Wrap
// Texture_Wrap_Border_Color selects the color drawn when Texture_Wrap is .Border.
Texture_Wrap_Border_Color :: k2.Texture_Wrap_Border_Color
// Texture_Sampler holds the filter and wrap settings for a texture.
Texture_Sampler :: k2.Texture_Sampler
// Texture_Load_Options controls how texture loading decodes pixels and generates mipmaps.
Texture_Load_Options :: k2.Load_Texture_Options

// TEXTURE_NONE is the zero texture handle. Drawing it does nothing.
TEXTURE_NONE :: k2.TEXTURE_NONE
// TEXTURE_MAX_MIP_LEVELS is the maximum number of mip levels a texture can have.
TEXTURE_MAX_MIP_LEVELS :: k2.MAX_MIP_LEVELS

// texture_create allocates an empty texture with the given size, pixel format, and mip level count.
// mip_levels must be between 1 and texture_get_max_mip_levels(width, height).
// On failure it returns TEXTURE_NONE and an Asset_Error with kind .Create_Failed.
@(require_results)
texture_create :: proc(
	width: int,
	height: int,
	format: Pixel_Format,
	mip_levels := 1,
) -> (
	texture: Texture,
	err: Asset_Error,
) {
	created, ok := k2.create_texture(width, height, format, mip_levels)
	if !ok {
		return TEXTURE_NONE, Asset_Error{kind = .Create_Failed}
	}
	return created, {}
}

// texture_load_from_file reads a file, decodes the image, and uploads it to the GPU.
// It returns a file read error or .Invalid_Data when decoding or upload fails.
// options can enable premultiplied alpha and mipmap generation.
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
		return TEXTURE_NONE, read_err
	}
	defer delete(data, context.temp_allocator)
	return texture_load_from_bytes(data, options)
}

// texture_load_from_bytes decodes image bytes and uploads the image to the GPU.
// It returns .Invalid_Data when decoding or upload fails.
// options can enable premultiplied alpha and mipmap generation.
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
		return TEXTURE_NONE, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
}

// texture_load_from_bytes_raw uploads raw pixels with no decoding. format describes the byte
// layout. options can enable premultiplied alpha and mipmap generation. A failure means the render
// backend or options rejected the upload. It returns .Create_Failed.
@(require_results)
texture_load_from_bytes_raw :: proc(
	bytes: []u8,
	width: int,
	height: int,
	format: Pixel_Format,
	options: Texture_Load_Options = {},
) -> (
	texture: Texture,
	err: Asset_Error,
) {
	loaded, ok := k2.load_texture_from_bytes_raw(bytes, width, height, format, options)
	if !ok {
		return TEXTURE_NONE, Asset_Error{kind = .Create_Failed}
	}
	return loaded, {}
}

// texture_is_valid returns true when texture is alive and can be drawn.
// TEXTURE_NONE and destroyed textures return false.
texture_is_valid :: proc(texture: Texture) -> bool {
	return k2.is_texture_valid(texture)
}

// texture_get_rect returns the full texture rectangle at {0, 0} with the texture size.
// It returns a zero rectangle for an invalid texture.
texture_get_rect :: proc(texture: Texture) -> Rect {
	return k2.get_texture_rect(texture)
}

// texture_get_width returns the texture width in pixels, or 0 for an invalid texture.
texture_get_width :: proc(texture: Texture) -> int {
	return k2.get_texture_width(texture)
}

// texture_get_height returns the texture height in pixels, or 0 for an invalid texture.
texture_get_height :: proc(texture: Texture) -> int {
	return k2.get_texture_height(texture)
}

// texture_get_size returns the texture width and height in pixels as a Vec2, or {0, 0} for an
// invalid texture.
texture_get_size :: proc(texture: Texture) -> Vec2 {
	return k2.get_texture_size(texture)
}

// texture_update replaces the pixels inside rect with bytes. pitch is the byte stride between rows,
// where 0 means tightly packed rows. mip_level selects which mip level to update.
// It returns false when the backend or arguments reject the update.
texture_update :: proc(
	texture: Texture,
	bytes: []u8,
	rect: Rect,
	pitch := 0,
	mip_level := 0,
) -> bool {
	return k2.update_texture(texture, bytes, rect, pitch, mip_level)
}

// texture_generate_mipmap builds the mipmap chain for a texture created with at least 2 mip levels.
// It returns false when the texture has no extra mip levels or the backend rejects the call.
texture_generate_mipmap :: proc(texture: Texture) -> bool {
	return k2.generate_mipmap(texture)
}

// texture_get_mip_level_width returns the width in pixels of mip_level for a texture whose level 0
// width is level_0_width.
texture_get_mip_level_width :: proc(level_0_width: int, mip_level: int) -> int {
	return k2.get_mip_level_width(level_0_width, mip_level)
}

// texture_get_mip_level_height returns the height in pixels of mip_level for a texture whose
// level 0 height is level_0_height.
texture_get_mip_level_height :: proc(level_0_height: int, mip_level: int) -> int {
	return k2.get_mip_level_height(level_0_height, mip_level)
}

// texture_get_max_mip_levels returns the number of mip levels in a full chain for width and height.
texture_get_max_mip_levels :: proc(width: int, height: int) -> int {
	return k2.get_max_mip_levels(width, height)
}

// texture_get_mip_levels returns how many mip levels texture was created with, or 0 for an invalid
// texture.
texture_get_mip_levels :: proc(texture: Texture) -> int {
	return k2.get_texture_mip_levels(texture)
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
// It keeps existing wrap settings on the texture.
texture_set_filter_ex :: proc(
	texture: Texture,
	scale_down_filter: Texture_Filter,
	scale_up_filter: Texture_Filter,
	mip_filter: Texture_Filter,
) {
	sampler := k2.get_texture_sampler(texture)
	sampler.scale_down_filter = scale_down_filter
	sampler.scale_up_filter = scale_up_filter
	sampler.mip_filter = mip_filter
	k2.set_texture_sampler(texture, sampler)
}

// texture_set_wrap sets the wrap mode on both axes of the texture.
texture_set_wrap :: proc(texture: Texture, wrap: Texture_Wrap) {
	k2.set_texture_wrap(texture, wrap)
}

// texture_set_sampler sets the full sampler for texture. Pass nil to reset the texture to the
// default texture sampler.
texture_set_sampler :: proc(texture: Texture, sampler: Maybe(Texture_Sampler)) {
	k2.set_texture_sampler(texture, sampler)
}

// texture_get_sampler returns the effective sampler that texture uses when drawn.
texture_get_sampler :: proc(texture: Texture) -> Texture_Sampler {
	return k2.get_texture_sampler(texture)
}

// texture_set_default_sampler sets the fallback sampler used by textures without overrides.
texture_set_default_sampler :: proc(sampler: Texture_Sampler) {
	k2.set_default_texture_sampler(sampler)
}

// texture_get_default_sampler returns the fallback sampler used by textures without overrides.
texture_get_default_sampler :: proc() -> Texture_Sampler {
	return k2.get_default_texture_sampler()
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
