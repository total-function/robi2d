package tests_integration

import "core:testing"

import under_test "../../engine"

@(test)
image_load_from_screen_copies_the_fake_backbuffer :: proc(t: ^testing.T) {
	// Given a fake backend that fills a top-down pattern
	setup_fake_k2(1, {0, 0})
	fake_read_backbuffer_ok = true

	// When the screen is loaded into an image
	image, err := under_test.image_load_from_screen(context.temp_allocator)
	defer under_test.image_destroy(image, context.temp_allocator)

	// Then the image has the screen size and the first pixel from the backend
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None)
	testing.expect_value(t, image.width, under_test.screen_get_width())
	testing.expect_value(t, image.height, under_test.screen_get_height())
	testing.expect_value(
		t,
		under_test.image_get_pixel(image, 0, 0),
		under_test.Color{0, 0, 0, 255},
	)
}

@(test)
image_load_from_screen_reports_a_failed_read :: proc(t: ^testing.T) {
	// Given a fake backend that rejects the read
	setup_fake_k2(1, {0, 0})
	fake_read_backbuffer_ok = false
	previous_logger := context.logger
	context.logger = {
		procedure = _shader_test_quiet_logger,
	}
	defer context.logger = previous_logger

	// When the screen is loaded into an image
	image, err := under_test.image_load_from_screen(context.temp_allocator)

	// Then the call reports a create failure and returns no image
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Create_Failed)
	testing.expect_value(t, len(image.pixels), 0)
}

@(test)
image_load_from_render_texture_reads_flipped_rows :: proc(t: ^testing.T) {
	// Given a 2x2 fake render texture that flips its rows on readback
	setup_fake_k2(1, {0, 0})
	fake_read_render_texture_ok = true
	render_texture := under_test.Render_Texture {
		texture = register_fake_texture(2, 2, flip_y = true),
	}

	// When the render texture is read
	image, err := under_test.image_load_from_render_texture(
		render_texture,
		0,
		context.temp_allocator,
	)
	defer under_test.image_destroy(image, context.temp_allocator)

	// Then the float channels convert to RGBA and the rows flip
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None)
	testing.expect_value(t, image.width, 2)
	testing.expect_value(t, image.height, 2)
	testing.expect_value(
		t,
		under_test.image_get_pixel(image, 0, 0),
		under_test.Color{128, 0, 0, 255},
	)
	testing.expect_value(
		t,
		under_test.image_get_pixel(image, 1, 0),
		under_test.Color{128, 128, 0, 255},
	)
	testing.expect_value(
		t,
		under_test.image_get_pixel(image, 0, 1),
		under_test.Color{0, 0, 0, 255},
	)
	testing.expect_value(
		t,
		under_test.image_get_pixel(image, 1, 1),
		under_test.Color{0, 128, 0, 255},
	)
}

@(test)
image_load_from_render_texture_rejects_an_empty_handle :: proc(t: ^testing.T) {
	// Given a fake renderer and an empty render texture
	setup_fake_k2(1, {0, 0})
	render_texture: under_test.Render_Texture
	previous_logger := context.logger
	context.logger = {
		procedure = _shader_test_quiet_logger,
	}
	defer context.logger = previous_logger

	// When the render texture is read
	image, err := under_test.image_load_from_render_texture(
		render_texture,
		0,
		context.temp_allocator,
	)

	// Then the call reports a create failure and returns no image
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Create_Failed)
	testing.expect_value(t, len(image.pixels), 0)
}
