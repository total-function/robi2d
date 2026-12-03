package tests_integration

import "base:runtime"
import "core:os"
import "core:strings"
import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

@(private)
_shader_test_quiet_logger :: proc(
	_: rawptr,
	_: runtime.Logger_Level,
	_: string,
	_: runtime.Logger_Options,
	_ := #caller_location,
) {}

@(private)
_shader_test_include_name: string

@(private)
_shader_test_include :: proc(
	filename: string,
	allocator: runtime.Allocator,
) -> (
	data: []u8,
	ok: bool,
) {
	_shader_test_include_name = filename
	text := "uniform float included_value;\n"
	data = make([]u8, len(text), allocator)
	copy(data, text)
	return data, true
}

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
	bindpoints := make([]under_test.Texture, 2)
	defer delete(bindpoints)
	shader := under_test.Shader {
		handle = k2.Shader_Handle{idx = 1},
		texture_bindpoints = bindpoints,
	}
	texture := under_test.Texture {
		idx = 7,
		gen = 1,
	}

	// When
	under_test.shader_set_texture(shader, 1, texture)

	// Then
	testing.expect_value(t, bindpoints[0], under_test.TEXTURE_NONE)
	testing.expect_value(t, bindpoints[1], texture)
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
shader_load_compile_failure_reports_the_compiler_log :: proc(t: ^testing.T) {
	// Given a fake renderer that would accept a compiled shader and invalid source
	setup_fake_k2(1, {0, 0})
	fake_shader_load_ok = true
	previous_logger := context.logger
	context.logger = {
		procedure = _shader_test_quiet_logger,
	}
	defer context.logger = previous_logger

	// When the source fails inside karl2d's compiler
	shader, err := under_test.shader_load_from_bytes(
		_shader_test_bytes("bad"),
		_shader_test_bytes("bad"),
	)

	// Then the zero shader comes back with a compiler message from the vertex stage
	testing.expect_value(t, shader.handle, under_test.SHADER_NONE)
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Invalid_Data)
	message := under_test.shader_get_last_error()
	testing.expectf(t, strings.contains(message, "vertex"), "compiler message was %q", message)
}

@(test)
shader_layout_formats_follow_attribute_locations :: proc(t: ^testing.T) {
	// Given a vertex shader whose locations differ from declaration order
	setup_fake_k2(1, {0, 0})
	fake_shader_load_ok = true
	vertex_source := `
uniform mat4 view_projection;

layout(location = 1) in vec2 texcoord;
layout(location = 0) in vec3 position;
layout(location = 2) in vec4 color;

out vec2 frag_texcoord;
out vec4 frag_color;

void main() {
	frag_texcoord = texcoord;
	frag_color = color;
	gl_Position = view_projection * vec4(position, 1.0);
}
`

	// When the callers pass formats by location
	shader, err := under_test.shader_load_from_bytes(
		_shader_test_bytes(vertex_source),
		k2.DEFAULT_FRAGMENT_SHADER,
		[]under_test.Pixel_Format{.RGBA_8_Norm, .RG_32_Float, .RGBA_8_Norm},
	)
	if !testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None) {
		return
	}
	defer under_test.shader_destroy(shader)

	// Then each input keeps the format from its location, not its declaration slot
	position_format, texcoord_format: under_test.Pixel_Format
	for input in shader.inputs {
		switch input.name {
		case "position":
			position_format = input.format
		case "texcoord":
			texcoord_format = input.format
		}
	}
	testing.expect_value(t, position_format, under_test.Pixel_Format.RGBA_8_Norm)
	testing.expect_value(t, texcoord_format, under_test.Pixel_Format.RG_32_Float)
}

@(test)
shader_load_backend_failure_reports_the_backend_log :: proc(t: ^testing.T) {
	// Given a valid shader and a fake backend that rejects it
	setup_fake_k2(1, {0, 0})
	fake_shader_error = "fake backend rejected the shader"

	// When the compiled shader reaches the backend
	shader, err := under_test.shader_load_from_bytes(
		k2.DEFAULT_VERTEX_SHADER,
		k2.DEFAULT_FRAGMENT_SHADER,
	)

	// Then the zero shader comes back with the backend message
	testing.expect_value(t, shader.handle, under_test.SHADER_NONE)
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, under_test.shader_get_last_error(), fake_shader_error)
}

@(test)
shader_load_success_clears_the_last_error :: proc(t: ^testing.T) {
	// Given a failed backend load that left a message in the backend state
	setup_fake_k2(1, {0, 0})
	fake_shader_error = "old backend error"
	_, err := under_test.shader_load_from_bytes(
		k2.DEFAULT_VERTEX_SHADER,
		k2.DEFAULT_FRAGMENT_SHADER,
	)
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, under_test.shader_get_last_error(), fake_shader_error)

	// When a good shader loads
	fake_shader_load_ok = true
	shader, ok_err := under_test.shader_load_from_bytes(
		k2.DEFAULT_VERTEX_SHADER,
		k2.DEFAULT_FRAGMENT_SHADER,
	)

	// Then the load succeeds and the old message is gone
	testing.expect_value(t, ok_err.kind, under_test.Asset_Error_Kind.None)
	testing.expect_value(t, under_test.shader_get_last_error(), "")
	under_test.shader_destroy(shader)
}

@(test)
shader_compile_from_bytes_returns_bytecode :: proc(t: ^testing.T) {
	// Given a fake renderer with a GLSL target
	setup_fake_k2(1, {0, 0})

	// When the default shaders compile without loading
	compiled, err := under_test.shader_compile_from_bytes(
		k2.DEFAULT_VERTEX_SHADER,
		k2.DEFAULT_FRAGMENT_SHADER,
		nil,
		context.allocator,
	)
	defer delete(([]u8)(compiled), context.allocator)

	// Then the compiler produced bytecode and no error
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None)
	testing.expect(t, len(compiled) > 0, "expected compiled shader bytes")
}

@(test)
shader_load_compiled_uploads_the_bytecode :: proc(t: ^testing.T) {
	// Given compiled default shaders and a backend that accepts them
	setup_fake_k2(1, {0, 0})
	fake_shader_load_ok = true
	compiled, compile_err := under_test.shader_compile_from_bytes(
		k2.DEFAULT_VERTEX_SHADER,
		k2.DEFAULT_FRAGMENT_SHADER,
		nil,
		context.allocator,
	)
	defer delete(([]u8)(compiled), context.allocator)
	if !testing.expect_value(t, compile_err.kind, under_test.Asset_Error_Kind.None) {
		return
	}

	// When the bytecode is loaded
	shader, err := under_test.shader_load_compiled(compiled)
	defer under_test.shader_destroy(shader)

	// Then the backend returned a live shader
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None)
	testing.expect(t, shader.handle != under_test.SHADER_NONE, "expected a shader handle")
}

@(test)
shader_compile_from_bytes_resolves_includes :: proc(t: ^testing.T) {
	// Given vertex source with an include and a resolver for that file
	setup_fake_k2(1, {0, 0})
	fake_shader_load_ok = true
	_shader_test_include_name = ""
	vertex_source := `
#include "common.glsl"
uniform mat4 view_projection;
in vec3 position;
in vec2 texcoord;
in vec4 color;
out vec2 frag_texcoord;
out vec4 frag_color;
void main() {
	frag_texcoord = texcoord;
	frag_color = color * included_value;
	gl_Position = view_projection * vec4(position, 1.0);
}
`

	// When the source compiles through the resolver
	compiled, err := under_test.shader_compile_from_bytes(
		_shader_test_bytes(vertex_source),
		k2.DEFAULT_FRAGMENT_SHADER,
		_shader_test_include,
		context.allocator,
	)
	defer delete(([]u8)(compiled), context.allocator)

	// Then the include was requested and the shader loads
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None)
	testing.expect_value(t, _shader_test_include_name, "common.glsl")
	shader, load_err := under_test.shader_load_compiled(compiled)
	defer under_test.shader_destroy(shader)
	testing.expect_value(t, load_err.kind, under_test.Asset_Error_Kind.None)
}

@(test)
shader_load_precompiled_from_file_reads_a_k2shader :: proc(t: ^testing.T) {
	// Given compiled default shaders written to a file
	setup_fake_k2(1, {0, 0})
	fake_shader_load_ok = true
	compiled, compile_err := under_test.shader_compile_from_bytes(
		k2.DEFAULT_VERTEX_SHADER,
		k2.DEFAULT_FRAGMENT_SHADER,
		nil,
		context.allocator,
	)
	defer delete(([]u8)(compiled), context.allocator)
	if !testing.expect_value(t, compile_err.kind, under_test.Asset_Error_Kind.None) {
		return
	}
	path := "bin/shader_test_precompiled.k2shader"
	testing.expect_value(t, os.write_entire_file(path, ([]u8)(compiled)), os.Error(nil))
	defer _ = os.remove(path)

	// When the file is loaded from disk
	shader, err := under_test.shader_load_precompiled_from_file(path)
	defer under_test.shader_destroy(shader)

	// Then the backend returned a live shader
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None)
	testing.expect(t, shader.handle != under_test.SHADER_NONE, "expected a shader handle")
}

@(test)
shader_set_mat4_writes_the_matrix_bytes :: proc(t: ^testing.T) {
	// Given a shader data buffer and a distinct matrix
	setup_fake_k2(1, {0, 0})
	storage: [64]u8
	shader := _shader_with_storage(storage[:])
	value: under_test.Mat4
	value[0, 0] = 1
	value[1, 1] = 2
	value[2, 2] = 3
	value[3, 3] = 4

	// When the matrix is written
	under_test.shader_set_mat4(shader, {offset = 0, size = 64, rows = 4, columns = 4}, value)

	// Then the constant buffer holds the exact matrix bytes
	expected := ([^]u8)(&value)[:size_of(under_test.Mat4)]
	for index in 0 ..< size_of(under_test.Mat4) {
		testing.expectf(
			t,
			shader.constants_data[index] == expected[index],
			"matrix byte %d differs",
			index,
		)
	}
}

@(test)
shader_set_float_array_writes_each_stride :: proc(t: ^testing.T) {
	// Given a padded four-float array constant
	setup_fake_k2(1, {0, 0})
	storage: [64]u8
	shader := _shader_with_storage(storage[:])
	values := []f32{1.5, 2.5, 3.5, 4.5}
	location := under_test.Shader_Constant_Location {
		offset       = 0,
		size         = 64,
		rows         = 1,
		columns      = 1,
		array_len    = 4,
		array_stride = 16,
	}

	// When the array is written
	under_test.shader_set_float_array(shader, location, values)

	// Then each float lands at its std140 stride
	floats := ([^]f32)(raw_data(shader.constants_data))
	testing.expect_value(t, floats[0], f32(1.5))
	testing.expect_value(t, floats[4], f32(2.5))
	testing.expect_value(t, floats[8], f32(3.5))
	testing.expect_value(t, floats[12], f32(4.5))
}

@(test)
shader_set_mat4_array_writes_each_matrix :: proc(t: ^testing.T) {
	// Given two distinct matrices in one array constant
	setup_fake_k2(1, {0, 0})
	storage: [128]u8
	shader := _shader_with_storage(storage[:])
	values: [2]under_test.Mat4
	values[0][0, 0] = 5
	values[1][1, 1] = 6
	location := under_test.Shader_Constant_Location {
		offset       = 0,
		size         = 128,
		rows         = 4,
		columns      = 4,
		array_len    = 2,
		array_stride = 64,
	}

	// When the matrix array is written
	under_test.shader_set_mat4_array(shader, location, values[:])

	// Then each matrix lands at its stride
	for element in 0 ..< 2 {
		expected := ([^]u8)(&values[element])[:size_of(under_test.Mat4)]
		for index in 0 ..< size_of(under_test.Mat4) {
			dst := element * size_of(under_test.Mat4) + index
			testing.expectf(
				t,
				shader.constants_data[dst] == expected[index],
				"matrix %d byte %d differs",
				element,
				index,
			)
		}
	}
}
