package engine

import k2 "../vendor/karl2d"

// Image is RGBA8 pixel data in RAM. It is not a GPU texture. Load one with
// `image_load_from_file`, or create one with `image_create`.
Image :: k2.Image

// Image_File_Format selects the encoding for `image_save_to_file` and
// `image_save_to_bytes`.
Image_File_Format :: k2.Image_File_Format

// image_load_from_file decodes an image file into RAM. The caller owns the
// result and frees it with `image_destroy`. It returns a read error or
// .Invalid_Data when decoding fails.
@(require_results)
image_load_from_file :: proc(
	filename: string,
	allocator := context.allocator,
) -> (
	image: Image,
	err: Asset_Error,
) {
	data, read_err := _asset_read_file(filename)
	if !asset_error_ok(read_err) {
		return {}, read_err
	}
	defer delete(data, context.temp_allocator)
	return image_load_from_bytes(data, allocator)
}

// image_load_from_bytes decodes encoded image bytes into RAM. The caller owns
// the result and frees it with `image_destroy`. The input bytes are not kept.
// It returns .Invalid_Data when decoding fails.
@(require_results)
image_load_from_bytes :: proc(
	bytes: []u8,
	allocator := context.allocator,
) -> (
	image: Image,
	err: Asset_Error,
) {
	loaded, ok := k2.load_image_from_bytes(bytes, allocator)
	if !ok {
		return {}, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
}

// image_load_from_screen copies the current backbuffer into RAM. Call it after
// drawing and before `screen_present`. The caller owns the result and frees it
// with `image_destroy`. It returns .Create_Failed when the backend cannot read
// pixels, for example the nil backend.
@(require_results)
image_load_from_screen :: proc(
	allocator := context.allocator,
) -> (
	image: Image,
	err: Asset_Error,
) {
	loaded, ok := k2.load_image_from_screen(allocator)
	if !ok {
		return {}, Asset_Error{kind = .Create_Failed}
	}
	return loaded, {}
}

// image_load_from_render_texture copies a render texture into RAM. `mip_level`
// selects the level to read. The caller owns the result and frees it with
// `image_destroy`. It returns .Create_Failed when the texture is invalid or the
// backend cannot read it.
@(require_results)
image_load_from_render_texture :: proc(
	render_texture: Render_Texture,
	mip_level := 0,
	allocator := context.allocator,
) -> (
	image: Image,
	err: Asset_Error,
) {
	loaded, ok := k2.load_image_from_render_texture(render_texture, allocator, mip_level)
	if !ok {
		return {}, Asset_Error{kind = .Create_Failed}
	}
	return loaded, {}
}

// image_create allocates an empty image of width by height pixels. The pixels
// start at zero. The caller owns the result and frees it with `image_destroy`.
image_create :: proc(width: int, height: int, allocator := context.allocator) -> Image {
	return k2.create_image(width, height, allocator)
}

// image_destroy frees the pixel buffer of an image created by this module.
// Destroy one image once, with the allocator used to create it.
image_destroy :: proc(image: Image, allocator := context.allocator) {
	k2.destroy_image(image, allocator)
}

// image_get_pixel returns the color at x and y. A point outside the image
// returns the zero color.
image_get_pixel :: proc(image: Image, x: int, y: int) -> Color {
	return k2.image_get_pixel(image, x, y)
}

// image_set_pixel writes color at x and y. A point outside the image is
// ignored.
image_set_pixel :: proc(image: Image, x: int, y: int, color: Color) {
	k2.image_set_pixel(image, x, y, color)
}

// image_fill sets every pixel to color.
image_fill :: proc(image: Image, color: Color) {
	k2.image_fill(image, color)
}

// image_fill_rect sets the pixels inside rect to color. The image clips the
// rectangle to its own bounds.
image_fill_rect :: proc(image: Image, rect: Rect, color: Color) {
	k2.image_fill_rect(image, rect, color)
}

// image_get_rect returns the full image rectangle at {0, 0}.
image_get_rect :: proc(image: Image) -> Rect {
	return k2.get_image_rect(image)
}

// image_blit copies the whole of src into dst at dst_pos. The image clips the
// copy to both bounds.
image_blit :: proc(dst: Image, dst_pos: Vec2, src: Image) {
	k2.image_blit(dst, dst_pos, src)
}

// image_blit_rect copies src_rect from src into dst at dst_pos. The image
// clips the copy to both bounds.
image_blit_rect :: proc(dst: Image, dst_pos: Vec2, src: Image, src_rect: Rect) {
	k2.image_blit_rect(dst, dst_pos, src, src_rect)
}

// image_blit_fit copies src_rect from src into dst_rect. It scales the source
// with point filtering when the sizes differ. The image clips the copy to both
// bounds.
image_blit_fit :: proc(dst: Image, dst_rect: Rect, src: Image, src_rect: Rect) {
	k2.image_blit_fit(dst, dst_rect, src, src_rect)
}

// image_save_to_file encodes image as format and writes it to filename. The
// format decides the file contents; the filename extension does not. It
// returns false when encoding or the file write fails.
@(require_results)
image_save_to_file :: proc(
	image: Image,
	filename: string,
	format: Image_File_Format,
	temp_allocator := context.temp_allocator,
) -> bool {
	return k2.save_image_to_file(image, filename, format, temp_allocator)
}

// image_save_to_bytes encodes image as format. The caller owns the returned
// bytes and frees them with `delete(bytes, allocator)`. It returns ok = false
// when encoding fails.
@(require_results)
image_save_to_bytes :: proc(
	image: Image,
	format: Image_File_Format,
	allocator := context.allocator,
	temp_allocator := context.temp_allocator,
) -> (
	bytes: []u8,
	ok: bool,
) {
	return k2.save_image_to_bytes(image, format, allocator, temp_allocator)
}
