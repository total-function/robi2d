package tests_integration

import "base:runtime"
import "core:testing"

import under_test "../../engine"

@(private)
_texture_test_quiet_logger :: proc(
	_: rawptr,
	_: runtime.Logger_Level,
	_: string,
	_: runtime.Logger_Options,
	_ := #caller_location,
) {}

@(test)
texture_create_and_getters_report_size_and_mip_levels :: proc(t: ^testing.T) {
	// Given a fake renderer that accepts texture creation
	setup_fake_k2(1, {0, 0})
	fake_texture_load_ok = true

	// When a 32x16 texture with 3 mip levels is created
	texture, err := under_test.texture_create(32, 16, .RGBA_8_Norm, 3)
	defer under_test.texture_destroy(texture)

	// Then the texture is valid and the getters report its dimensions and mip levels
	testing.expect(t, under_test.asset_error_ok(err), "expected texture_create to succeed")
	testing.expect(t, under_test.texture_is_valid(texture), "expected created texture to be valid")
	testing.expect_value(t, under_test.texture_get_width(texture), 32)
	testing.expect_value(t, under_test.texture_get_height(texture), 16)
	testing.expect_value(t, under_test.texture_get_size(texture), under_test.Vec2{32, 16})
	testing.expect_value(t, under_test.texture_get_rect(texture), under_test.Rect{0, 0, 32, 16})
	testing.expect_value(t, under_test.texture_get_mip_levels(texture), 3)
}

@(test)
texture_destroy_invalidates_the_handle :: proc(t: ^testing.T) {
	// Given a created texture
	setup_fake_k2(1, {0, 0})
	fake_texture_load_ok = true
	texture, err := under_test.texture_create(16, 16, .RGBA_8_Norm)
	testing.expect(t, under_test.asset_error_ok(err), "expected texture_create to succeed")
	testing.expect(t, under_test.texture_is_valid(texture), "expected texture to be valid")

	// When the texture is destroyed
	under_test.texture_destroy(texture)

	// Then texture_is_valid reports false
	testing.expect(
		t,
		!under_test.texture_is_valid(texture),
		"expected destroyed texture to be invalid",
	)
	testing.expect(
		t,
		!under_test.texture_is_valid(under_test.TEXTURE_NONE),
		"expected TEXTURE_NONE to be invalid",
	)
}

@(test)
texture_mip_level_helpers_compute_chain_dimensions :: proc(t: ^testing.T) {
	// Given a 32x16 base size
	// When mip dimensions and maximum levels are queried
	max_levels := under_test.texture_get_max_mip_levels(32, 16)
	level_2_width := under_test.texture_get_mip_level_width(32, 2)
	level_2_height := under_test.texture_get_mip_level_height(16, 2)
	clamped_height := under_test.texture_get_mip_level_height(16, 8)

	// Then the chain stops at 1x1 and each step halves the size
	testing.expect_value(t, max_levels, 6)
	testing.expect_value(t, level_2_width, 8)
	testing.expect_value(t, level_2_height, 4)
	testing.expect_value(t, clamped_height, 1)
}

@(test)
texture_sampler_and_wrap_update_and_reset_to_default :: proc(t: ^testing.T) {
	// Given a created texture and a custom default sampler
	setup_fake_k2(1, {0, 0})
	fake_texture_load_ok = true
	default_sampler := under_test.Texture_Sampler {
		scale_down_filter = .Linear,
		scale_up_filter   = .Linear,
		mip_filter        = .Point,
		wrap_x            = .Clamp,
		wrap_y            = .Clamp,
		wrap_border_color = .Black,
	}
	under_test.texture_set_default_sampler(default_sampler)
	texture, err := under_test.texture_create(16, 16, .RGBA_8_Norm)
	defer under_test.texture_destroy(texture)
	testing.expect(t, under_test.asset_error_ok(err), "expected texture_create to succeed")

	// When filter and wrap overrides are applied
	under_test.texture_set_wrap(texture, .Repeat)
	under_test.texture_set_filter_ex(texture, .Point, .Linear, .Linear)
	overridden := under_test.texture_get_sampler(texture)

	// Then the texture sampler reflects both the filter and wrap settings
	testing.expect_value(t, under_test.texture_get_default_sampler(), default_sampler)
	testing.expect_value(t, overridden.scale_down_filter, under_test.Texture_Filter.Point)
	testing.expect_value(t, overridden.scale_up_filter, under_test.Texture_Filter.Linear)
	testing.expect_value(t, overridden.mip_filter, under_test.Texture_Filter.Linear)
	testing.expect_value(t, overridden.wrap_x, under_test.Texture_Wrap.Repeat)
	testing.expect_value(t, overridden.wrap_y, under_test.Texture_Wrap.Repeat)

	// When the texture sampler is reset to nil
	under_test.texture_set_sampler(texture, nil)

	// Then the texture falls back to the default sampler
	testing.expect_value(t, under_test.texture_get_sampler(texture), default_sampler)
}

@(test)
texture_update_and_generate_mipmap_reach_the_backend :: proc(t: ^testing.T) {
	// Given a 4x4 texture with 2 mip levels
	setup_fake_k2(1, {0, 0})
	fake_texture_load_ok = true
	texture, err := under_test.texture_create(4, 4, .RGBA_8_Norm, 2)
	defer under_test.texture_destroy(texture)
	testing.expect(t, under_test.asset_error_ok(err), "expected texture_create to succeed")
	pixels: [2 * 2 * 4]u8

	// When mip level 1 is updated and mipmaps are regenerated
	updated := under_test.texture_update(texture, pixels[:], {0, 0, 2, 2}, 0, 1)
	generated := under_test.texture_generate_mipmap(texture)

	// Then both calls succeed
	testing.expect(t, updated, "expected mip level 1 update to succeed")
	testing.expect(t, generated, "expected mipmap generation to succeed")
}

@(test)
texture_load_from_bytes_raw_applies_options :: proc(t: ^testing.T) {
	// Given raw 4x4 RGBA pixels and mipmap generation options
	setup_fake_k2(1, {0, 0})
	fake_texture_load_ok = true
	pixels := [4 * 4 * 4]u8{}
	pixels[0] = 200
	pixels[1] = 100
	pixels[2] = 50
	pixels[3] = 128

	// When the raw texture loads with premultiplied alpha and full mipmaps
	texture, err := under_test.texture_load_from_bytes_raw(
		pixels[:],
		4,
		4,
		.RGBA_8_Norm,
		{premultiply_alpha = true, generate_mipmap = true},
	)
	defer under_test.texture_destroy(texture)

	// Then the texture is created with the full 3-level mip chain
	testing.expect(t, under_test.asset_error_ok(err), "expected raw load to succeed")
	testing.expect_value(t, under_test.texture_get_mip_levels(texture), 3)
}

@(test)
render_texture_create_supports_mip_levels :: proc(t: ^testing.T) {
	// Given a fake backend that accepts render textures
	setup_fake_k2(1, {0, 0})
	fake_texture_load_ok = true
	previous_logger := context.logger
	context.logger = {
		procedure = _texture_test_quiet_logger,
	}
	defer context.logger = previous_logger

	// When a render texture is created with 2 mip levels, and another with an invalid count
	render_texture, err := under_test.render_texture_create(16, 16, 2)
	defer under_test.render_texture_destroy(render_texture)
	_, bad_err := under_test.render_texture_create(16, 16, 0)

	// Then the valid render texture has 2 mip levels and the invalid count fails
	testing.expect(t, under_test.asset_error_ok(err), "expected render_texture_create to succeed")
	testing.expect_value(t, under_test.texture_get_mip_levels(render_texture.texture), 2)
	testing.expect_value(t, bad_err.kind, under_test.Asset_Error_Kind.Create_Failed)
}
