#+build !js
package engine

import "core:testing"

@(test)
shader_get_last_error_before_any_load_is_empty :: proc(t: ^testing.T) {
	// Given no shader load has run in this process
	// When the last error is read
	// Then it is empty
	testing.expect_value(t, shader_get_last_error(), "")
}

@(test)
shader_get_constant_location_finds_a_named_constant :: proc(t: ^testing.T) {
	// Given a shader with a tint constant
	lookup := make(map[string]Shader_Constant_Location)
	defer delete(lookup)
	lookup["tint"] = {
		offset = 4,
		size   = 16,
	}
	shader := Shader {
		constant_lookup = lookup,
	}

	// When
	location, found := shader_get_constant_location(shader, "tint")

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, location, Shader_Constant_Location{offset = 4, size = 16})
}

@(test)
shader_get_constant_location_when_name_is_missing :: proc(t: ^testing.T) {
	// Given an empty lookup
	shader: Shader

	// When
	_, found := shader_get_constant_location(shader, "missing")

	// Then
	testing.expect_value(t, found, false)
}

@(test)
shader_get_texture_bindpoint_finds_a_named_texture :: proc(t: ^testing.T) {
	// Given a shader with a scene texture
	lookup := make(map[string]int)
	defer delete(lookup)
	lookup["scene"] = 2
	shader := Shader {
		texture_lookup = lookup,
	}

	// When
	bindpoint, found := shader_get_texture_bindpoint(shader, "scene")

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, bindpoint, 2)
}

@(test)
shader_get_texture_bindpoint_when_name_is_missing :: proc(t: ^testing.T) {
	// Given an empty lookup
	shader: Shader

	// When
	_, found := shader_get_texture_bindpoint(shader, "missing")

	// Then
	testing.expect_value(t, found, false)
}

@(test)
shader_color_value_normalizes_channels_from_zero_to_one :: proc(t: ^testing.T) {
	// Given a color with partial green
	color := Color{0, 128, 255, 255}

	// When
	value := _shader_color_value(color)

	// Then
	testing.expect_value(t, value[0], f32(0))
	testing.expectf(t, abs(value[1] - 128.0 / 255.0) < 0.0001, "green was %v", value[1])
	testing.expect_value(t, value[2], f32(1))
	testing.expect_value(t, value[3], f32(1))
}
