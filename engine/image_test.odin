#+build !js
package engine

import "core:os"
import "core:testing"

@(test)
image_create_makes_an_empty_image :: proc(t: ^testing.T) {
	// Given a four by three image
	image := image_create(4, 3)
	defer image_destroy(image)

	// When the size and a pixel are read
	rect := image_get_rect(image)
	pixel := image_get_pixel(image, 0, 0)

	// Then the image has the requested size and zero pixels
	testing.expect_value(t, image.width, 4)
	testing.expect_value(t, image.height, 3)
	testing.expect_value(t, rect, Rect{0, 0, 4, 3})
	testing.expect_value(t, pixel, Color{})
}

@(test)
image_set_pixel_writes_inside_the_bounds_only :: proc(t: ^testing.T) {
	// Given a two by two image
	image := image_create(2, 2)
	defer image_destroy(image)

	// When one inside and one outside pixel are set
	image_set_pixel(image, 1, 0, COLOR_RED)
	image_set_pixel(image, 2, 0, COLOR_BLUE)

	// Then only the inside pixel changed
	testing.expect_value(t, image_get_pixel(image, 1, 0), COLOR_RED)
	testing.expect_value(t, image_get_pixel(image, 2, 0), Color{})
}

@(test)
image_fill_rect_clips_to_the_image :: proc(t: ^testing.T) {
	// Given a four by four image
	image := image_create(4, 4)
	defer image_destroy(image)

	// When a rectangle crosses the right and bottom edges
	image_fill_rect(image, Rect{2, 2, 10, 10}, COLOR_GREEN)

	// Then the inside part is filled and the rest is unchanged
	testing.expect_value(t, image_get_pixel(image, 2, 2), COLOR_GREEN)
	testing.expect_value(t, image_get_pixel(image, 3, 3), COLOR_GREEN)
	testing.expect_value(t, image_get_pixel(image, 1, 1), Color{})
}

@(test)
image_fill_sets_every_pixel :: proc(t: ^testing.T) {
	// Given a two by two image
	image := image_create(2, 2)
	defer image_destroy(image)

	// When the image is filled
	image_fill(image, COLOR_BLUE)

	// Then every pixel has the fill color
	for y in 0 ..< image.height {
		for x in 0 ..< image.width {
			testing.expect_value(t, image_get_pixel(image, x, y), COLOR_BLUE)
		}
	}
}

@(test)
image_blit_copies_the_whole_source :: proc(t: ^testing.T) {
	// Given a one pixel source and a two by two destination
	src := image_create(1, 1)
	defer image_destroy(src)
	dst := image_create(2, 2)
	defer image_destroy(dst)
	image_set_pixel(src, 0, 0, COLOR_RED)

	// When the source is blitted at the bottom-right
	image_blit(dst, {1, 1}, src)

	// Then only that pixel changed
	testing.expect_value(t, image_get_pixel(dst, 1, 1), COLOR_RED)
	testing.expect_value(t, image_get_pixel(dst, 0, 0), Color{})
}

@(test)
image_blit_rect_copies_a_source_region :: proc(t: ^testing.T) {
	// Given a two by one source with distinct pixels
	src := image_create(2, 1)
	defer image_destroy(src)
	dst := image_create(2, 1)
	defer image_destroy(dst)
	image_set_pixel(src, 0, 0, COLOR_RED)
	image_set_pixel(src, 1, 0, COLOR_GREEN)

	// When only the right source pixel is blitted
	image_blit_rect(dst, {0, 0}, src, Rect{1, 0, 1, 1})

	// Then the destination holds that pixel
	testing.expect_value(t, image_get_pixel(dst, 0, 0), COLOR_GREEN)
	testing.expect_value(t, image_get_pixel(dst, 1, 0), Color{})
}

@(test)
image_blit_fit_scales_with_point_filtering :: proc(t: ^testing.T) {
	// Given a one pixel red source
	src := image_create(1, 1)
	defer image_destroy(src)
	dst := image_create(4, 4)
	defer image_destroy(dst)
	image_set_pixel(src, 0, 0, COLOR_RED)

	// When the source is stretched over the whole destination
	image_blit_fit(dst, Rect{0, 0, 4, 4}, src, Rect{0, 0, 1, 1})

	// Then every destination pixel is red
	for y in 0 ..< dst.height {
		for x in 0 ..< dst.width {
			testing.expect_value(t, image_get_pixel(dst, x, y), COLOR_RED)
		}
	}
}

@(test)
image_save_to_bytes_writes_a_png_signature :: proc(t: ^testing.T) {
	// Given a two by two white image
	image := image_create(2, 2)
	defer image_destroy(image)
	image_fill(image, COLOR_WHITE)

	// When the image is encoded as PNG
	bytes, ok := image_save_to_bytes(image, .PNG)
	defer delete(bytes)

	// Then the encoder wrote a PNG header
	testing.expect(t, ok)
	testing.expect(t, len(bytes) > 8)
	if len(bytes) >= 4 {
		testing.expect_value(t, bytes[0], u8(0x89))
		testing.expect_value(t, bytes[1], u8('P'))
		testing.expect_value(t, bytes[2], u8('N'))
		testing.expect_value(t, bytes[3], u8('G'))
	}
}

@(test)
image_save_to_file_then_load_round_trips_pixels :: proc(t: ^testing.T) {
	// Given a two by two image with known pixels
	directory := "bin/image_test_round_trip"
	_ = os.remove_all(directory)
	defer _ = os.remove_all(directory)
	if make_err := os.make_directory_all(directory); make_err != nil && make_err != .Exist {
		testing.expectf(t, false, "cannot create %s: %v", directory, make_err)
		return
	}
	path := "bin/image_test_round_trip/frame.png"
	image := image_create(2, 2)
	defer image_destroy(image)
	image_set_pixel(image, 0, 0, COLOR_RED)
	image_set_pixel(image, 1, 0, COLOR_GREEN)
	image_set_pixel(image, 0, 1, COLOR_BLUE)
	image_set_pixel(image, 1, 1, COLOR_WHITE)

	// When the image is saved and loaded again
	testing.expect(t, image_save_to_file(image, path, .PNG))
	loaded, err := image_load_from_file(path)
	defer image_destroy(loaded)

	// Then the size and every pixel survive the round trip
	testing.expect_value(t, err.kind, Asset_Error_Kind.None)
	testing.expect_value(t, loaded.width, 2)
	testing.expect_value(t, loaded.height, 2)
	testing.expect_value(t, image_get_pixel(loaded, 0, 0), COLOR_RED)
	testing.expect_value(t, image_get_pixel(loaded, 1, 0), COLOR_GREEN)
	testing.expect_value(t, image_get_pixel(loaded, 0, 1), COLOR_BLUE)
	testing.expect_value(t, image_get_pixel(loaded, 1, 1), COLOR_WHITE)
}

@(test)
image_load_from_bytes_rejects_invalid_data :: proc(t: ^testing.T) {
	// Given bytes that are not an image
	bytes := []u8{'n', 'o', 't', ' ', 'a', 'n', ' ', 'i', 'm', 'a', 'g', 'e'}
	previous_logger := context.logger
	context.logger = _asset_test_quiet_logger_value()
	defer context.logger = previous_logger

	// When the bytes are decoded
	image, err := image_load_from_bytes(bytes)

	// Then the call reports invalid data and returns no image
	testing.expect_value(t, err.kind, Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, len(image.pixels), 0)
}
