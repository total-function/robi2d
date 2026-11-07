package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

@(private)
_shader_with_storage :: proc(storage: []u8) -> under_test.Shader {
	return {handle = k2.Shader_Handle{idx = 1}, constants_data = storage}
}

// _shader_test_bytes views a string literal as shader source bytes. The loader
// only reads the bytes.
@(private)
_shader_test_bytes :: proc(text: string) -> []byte {
	return ([^]byte)(raw_data(text))[:len(text)]
}

@(test)
shader_set_float_writes_four_bytes :: proc(t: ^testing.T) {
	// Given a fake renderer and a shader data buffer
	setup_fake_k2(1, {0, 0})
	storage: [4]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_float(shader, {offset = 0, size = 4}, 1.5)

	// Then
	value := ([^]f32)(raw_data(shader.constants_data))[0]
	testing.expect_value(t, value, f32(1.5))
}

@(test)
shader_set_vec4_writes_four_floats :: proc(t: ^testing.T) {
	// Given
	setup_fake_k2(1, {0, 0})
	storage: [16]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_vec4(shader, {offset = 0, size = 16}, {2, 3, 4, 5})

	// Then
	values := ([^]f32)(raw_data(shader.constants_data))
	testing.expect_value(t, values[0], f32(2))
	testing.expect_value(t, values[1], f32(3))
	testing.expect_value(t, values[2], f32(4))
	testing.expect_value(t, values[3], f32(5))
}

@(test)
shader_set_int_writes_four_bytes :: proc(t: ^testing.T) {
	// Given
	setup_fake_k2(1, {0, 0})
	storage: [4]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_int(shader, {offset = 0, size = 4}, -7)

	// Then
	value := ([^]i32)(raw_data(shader.constants_data))[0]
	testing.expect_value(t, value, i32(-7))
}

@(test)
shader_set_color_writes_normalized_channels :: proc(t: ^testing.T) {
	// Given
	setup_fake_k2(1, {0, 0})
	storage: [16]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_color(shader, {offset = 0, size = 16}, {0, 128, 255, 255})

	// Then
	values := ([^]f32)(raw_data(shader.constants_data))
	testing.expect_value(t, values[0], f32(0))
	testing.expectf(t, abs(values[1] - 128.0 / 255.0) < 0.0001, "green was %v", values[1])
	testing.expect_value(t, values[2], f32(1))
	testing.expect_value(t, values[3], f32(1))
}

@(test)
shader_set_texture_writes_the_handle_at_the_bindpoint :: proc(t: ^testing.T) {
	// Given
	setup_fake_k2(1, {0, 0})
	bindpoints := make([]k2.Texture_Handle, 2)
	defer delete(bindpoints)
	shader := under_test.Shader {
		handle = k2.Shader_Handle{idx = 1},
		texture_bindpoints = bindpoints,
	}
	texture := under_test.Texture {
		handle = k2.Texture_Handle{idx = 7},
	}

	// When
	under_test.shader_set_texture(shader, 1, texture)

	// Then
	testing.expect_value(t, bindpoints[0], k2.Texture_Handle{})
	testing.expect_value(t, bindpoints[1], k2.Texture_Handle{idx = 7})
}

// shader_set_constant is a generic proc. An unsupported type hits a compile-time
// #assert, so a wrong-type case cannot be a passing test. The tests below pin
// every supported type instead.

@(test)
shader_set_constant_writes_f32 :: proc(t: ^testing.T) {
	// Given a fake renderer and a four-byte constant
	setup_fake_k2(1, {0, 0})
	storage: [4]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_constant(shader, {offset = 0, size = 4}, f32(1.5))

	// Then
	value := ([^]f32)(raw_data(shader.constants_data))[0]
	testing.expect_value(t, value, f32(1.5))
}

@(test)
shader_set_constant_writes_vec2 :: proc(t: ^testing.T) {
	// Given a fake renderer and an eight-byte constant
	setup_fake_k2(1, {0, 0})
	storage: [8]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_constant(shader, {offset = 0, size = 8}, under_test.Vec2{2, 3})

	// Then
	values := ([^]f32)(raw_data(shader.constants_data))
	testing.expect_value(t, values[0], f32(2))
	testing.expect_value(t, values[1], f32(3))
}

@(test)
shader_set_constant_writes_vec3 :: proc(t: ^testing.T) {
	// Given a fake renderer and a twelve-byte constant
	setup_fake_k2(1, {0, 0})
	storage: [12]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_constant(shader, {offset = 0, size = 12}, under_test.Vec3{2, 3, 4})

	// Then
	values := ([^]f32)(raw_data(shader.constants_data))
	testing.expect_value(t, values[0], f32(2))
	testing.expect_value(t, values[1], f32(3))
	testing.expect_value(t, values[2], f32(4))
}

@(test)
shader_set_constant_writes_vec4 :: proc(t: ^testing.T) {
	// Given a fake renderer and a sixteen-byte constant
	setup_fake_k2(1, {0, 0})
	storage: [16]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_constant(shader, {offset = 0, size = 16}, under_test.Vec4{2, 3, 4, 5})

	// Then
	values := ([^]f32)(raw_data(shader.constants_data))
	testing.expect_value(t, values[0], f32(2))
	testing.expect_value(t, values[1], f32(3))
	testing.expect_value(t, values[2], f32(4))
	testing.expect_value(t, values[3], f32(5))
}

@(test)
shader_set_constant_writes_color_as_normalized_channels :: proc(t: ^testing.T) {
	// Given a fake renderer and a color constant
	setup_fake_k2(1, {0, 0})
	storage: [16]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_constant(
		shader,
		{offset = 0, size = 16},
		under_test.Color{0, 128, 255, 255},
	)

	// Then the color is written as a vec4 with channels from 0 to 1
	values := ([^]f32)(raw_data(shader.constants_data))
	testing.expect_value(t, values[0], f32(0))
	testing.expectf(t, abs(values[1] - 128.0 / 255.0) < 0.0001, "green was %v", values[1])
	testing.expect_value(t, values[2], f32(1))
	testing.expect_value(t, values[3], f32(1))
}

@(test)
shader_set_constant_writes_i32 :: proc(t: ^testing.T) {
	// Given a fake renderer and a four-byte integer constant
	setup_fake_k2(1, {0, 0})
	storage: [4]u8
	shader := _shader_with_storage(storage[:])

	// When
	under_test.shader_set_constant(shader, {offset = 0, size = 4}, i32(-7))

	// Then
	value := ([^]i32)(raw_data(shader.constants_data))[0]
	testing.expect_value(t, value, i32(-7))
}

@(test)
shader_load_failure_reports_the_compiler_log :: proc(t: ^testing.T) {
	// Given a fake backend that fails with a compiler message
	setup_fake_k2(1, {0, 0})
	fake_shader_error = "0:1: syntax error: unexpected token"

	// When
	shader, err := under_test.shader_load_from_bytes(
		_shader_test_bytes("bad"),
		_shader_test_bytes("bad"),
	)

	// Then the zero shader comes back with the compiler log
	testing.expect_value(t, shader.handle, under_test.SHADER_NONE)
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, under_test.shader_get_last_error(), fake_shader_error)
}

@(test)
shader_load_success_clears_the_last_error :: proc(t: ^testing.T) {
	// Given a failed load that left a message in the backend state
	setup_fake_k2(1, {0, 0})
	fake_shader_error = "old compiler error"
	_, err := under_test.shader_load_from_bytes(
		_shader_test_bytes("bad"),
		_shader_test_bytes("bad"),
	)
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, under_test.shader_get_last_error(), fake_shader_error)

	// When a good shader loads
	fake_shader_load_ok = true
	shader, ok_err := under_test.shader_load_from_bytes(
		_shader_test_bytes("good"),
		_shader_test_bytes("good"),
	)

	// Then the load succeeds and the old message is gone
	testing.expect_value(t, ok_err.kind, under_test.Asset_Error_Kind.None)
	testing.expect_value(t, under_test.shader_get_last_error(), "")
	under_test.shader_destroy(shader)
}
