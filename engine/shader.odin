package engine

import k2 "../vendor/karl2d"
import sc "../vendor/karl2d/shader_compiler"
import "core:mem"

// Shader is a compiled vertex and fragment shader program.
// It holds constant values, texture bindings, and vertex input descriptions.
Shader :: k2.Shader
// Shader_Handle is the render backend's identifier for a shader.
Shader_Handle :: k2.Shader_Handle
// Shader_Constant_Location gives the offset and size of one constant in the shader data buffer.
// Look one up in Shader.constant_lookup.
Shader_Constant_Location :: k2.Shader_Constant_Location
// Shader_Input describes one vertex input: its name, register, value type, and pixel format.
Shader_Input :: k2.Shader_Input
// Shader_Input_Type is the value type of a shader input: F32, Vec2, Vec3, or Vec4.
Shader_Input_Type :: k2.Shader_Input_Type
// Shader_Input_Format pairs a vertex input name with the CPU-side pixel format.
Shader_Input_Format :: k2.Shader_Input_Format
// Shader_Builtin_Constant lists constants that the renderer fills in. It currently has
// View_Projection_Matrix.
Shader_Builtin_Constant :: k2.Shader_Builtin_Constant
// Shader_Default_Inputs names vertex input roles, including Position, UV, and Color.
Shader_Default_Inputs :: k2.Shader_Default_Inputs
// Compiled_Shader is bytecode from the shader compiler. Load it with shader_load_compiled.
Compiled_Shader :: k2.Compiled_Shader
// Shader_Include_Resolver loads an included shader file for shader_compile_from_bytes.
Shader_Include_Resolver :: k2.Compile_Shader_From_Bytes_Find_Include
// Mat4 is a four by four float matrix for matrix constants.
Mat4 :: k2.Mat4

// SHADER_NONE is the zero shader handle.
SHADER_NONE :: k2.SHADER_NONE

// shader_compile_from_file compiles vertex and fragment source files without
// loading them. Pass the same filename for both when the shaders share one
// file. The caller owns the compiled bytes and frees them with
// `delete(([]u8)(compiled), allocator)`.
// On failure it returns an empty shader and an Asset_Error from the read or
// compile step. Call shader_get_last_error for the compiler log.
@(require_results)
shader_compile_from_file :: proc(
	vertex_filename: string,
	fragment_filename: string,
	allocator := context.allocator,
) -> (
	compiled: Compiled_Shader,
	err: Asset_Error,
) {
	vertex_source, vertex_err := _asset_read_file(vertex_filename)
	if !asset_error_ok(vertex_err) {
		return nil, vertex_err
	}
	delete(vertex_source, context.temp_allocator)
	if fragment_filename != vertex_filename {
		fragment_source, fragment_err := _asset_read_file(fragment_filename)
		if !asset_error_ok(fragment_err) {
			return nil, fragment_err
		}
		delete(fragment_source, context.temp_allocator)
	}
	result, ok := k2.compile_shader_from_files(vertex_filename, fragment_filename, allocator)
	if !ok {
		return nil, Asset_Error{kind = .Invalid_Data}
	}
	return result, {}
}

// shader_compile_from_bytes compiles vertex and fragment shader source from
// memory without loading it. resolver loads `#include` files and may be nil
// when the source has no includes. The caller owns the compiled bytes and
// frees them with `delete(([]u8)(compiled), allocator)`.
// On failure it returns an empty shader and .Invalid_Data. Call
// shader_get_last_error for the compiler log.
@(require_results)
shader_compile_from_bytes :: proc(
	vertex_shader_bytes: []byte,
	fragment_shader_bytes: []byte,
	resolver: Shader_Include_Resolver = nil,
	allocator := context.allocator,
) -> (
	compiled: Compiled_Shader,
	err: Asset_Error,
) {
	result, ok := k2.compile_shader_from_bytes(
		vertex_shader_bytes,
		fragment_shader_bytes,
		allocator,
		resolver,
	)
	if !ok {
		return nil, Asset_Error{kind = .Invalid_Data}
	}
	return result, {}
}

// shader_load_compiled uploads compiled bytecode to the render backend.
// layout_formats describes the CPU-side format of vertex inputs.
// On failure it returns a zero Shader and .Invalid_Data. An empty compiled
// shader also returns .Invalid_Data and sets the error. Call
// shader_get_last_error for the backend log. A successful load clears that log.
@(require_results)
shader_load_compiled :: proc(
	compiled: Compiled_Shader,
	layout_formats: []Pixel_Format = {},
) -> (
	shader: Shader,
	err: Asset_Error,
) {
	loaded, ok := k2.load_shader(compiled, _shader_input_formats(compiled, layout_formats))
	if !ok {
		return {}, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
}

// shader_load_precompiled_from_file reads a `.k2shader` file and uploads it to
// the render backend. layout_formats describes the CPU-side format of vertex
// inputs. On failure it returns a zero Shader and an Asset_Error from the read
// or load step.
//
// A karl2d tag change needs a shader rebuild, because the file format is tied
// to the compiler version.
@(require_results)
shader_load_precompiled_from_file :: proc(
	filename: string,
	layout_formats: []Pixel_Format = {},
) -> (
	shader: Shader,
	err: Asset_Error,
) {
	data, read_err := _asset_read_file(filename)
	if !asset_error_ok(read_err) {
		return {}, read_err
	}
	defer delete(data, context.temp_allocator)
	return shader_load_compiled(Compiled_Shader(data), layout_formats)
}

// shader_load_from_file compiles vertex and fragment source files and loads
// them. Pass the same filename for both when the shaders share one file.
// layout_formats describes the CPU-side format of vertex inputs.
// On failure it returns a zero Shader and an Asset_Error from the read or
// compile step.
@(require_results)
shader_load_from_file :: proc(
	vertex_filename: string,
	fragment_filename: string,
	layout_formats: []Pixel_Format = {},
) -> (
	shader: Shader,
	err: Asset_Error,
) {
	compiled, compile_err := shader_compile_from_file(
		vertex_filename,
		fragment_filename,
		context.temp_allocator,
	)
	if !asset_error_ok(compile_err) {
		return {}, compile_err
	}
	return shader_load_compiled(compiled, layout_formats)
}

// shader_load_from_bytes compiles vertex and fragment shader source from memory
// and loads it. layout_formats describes the CPU-side format of vertex inputs.
// On failure it returns a zero Shader and .Invalid_Data. Call
// shader_get_last_error for the compiler or linker log. A successful load
// clears that log.
@(require_results)
shader_load_from_bytes :: proc(
	vertex_shader_bytes: []byte,
	fragment_shader_bytes: []byte,
	layout_formats: []Pixel_Format = {},
) -> (
	shader: Shader,
	err: Asset_Error,
) {
	compiled, compile_err := shader_compile_from_bytes(
		vertex_shader_bytes,
		fragment_shader_bytes,
		nil,
		context.temp_allocator,
	)
	if !asset_error_ok(compile_err) {
		return {}, compile_err
	}
	return shader_load_compiled(compiled, layout_formats)
}

// _shader_input_formats pairs each positional format with the vertex input at
// that attribute location. karl2d matches formats by name, so the engine keeps
// its positional API and builds the names here.
@(private)
_shader_input_formats :: proc(
	compiled: k2.Compiled_Shader,
	layout_formats: []Pixel_Format,
) -> []k2.Shader_Input_Format {
	if len(layout_formats) == 0 {
		return nil
	}
	info, info_ok := sc.compiled_shader_info(compiled)
	if !info_ok {
		return nil
	}
	formats := make(
		[dynamic]k2.Shader_Input_Format,
		0,
		len(layout_formats),
		context.temp_allocator,
	)
	for format, location in layout_formats {
		for index in 0 ..< info.num_inputs {
			input := sc.compiled_shader_input(info, index)
			if input.location == location {
				append(&formats, k2.Shader_Input_Format{name = input.name, format = format})
				break
			}
		}
	}
	return formats[:]
}

// shader_get_last_error returns the compiler or linker log from the most recent
// failed shader load. It returns an empty string when the last load succeeded.
// The text stays valid until the next shader load, so copy it if you keep it.
shader_get_last_error :: proc() -> string {
	return k2.get_last_shader_error()
}

// shader_destroy frees the shader and its CPU-side buffers.
shader_destroy :: proc(shader: Shader) {
	k2.destroy_shader(shader)
}

// shader_get_default returns the shader that the renderer uses by default.
shader_get_default :: proc() -> Shader {
	return k2.get_default_shader()
}

// shader_set uses shader for later draws. Pass nil to use the default shader again.
// An invalid shader is ignored and the current shader stays active.
shader_set :: proc(shader: Maybe(Shader)) {
	k2.set_shader(shader)
}

// shader_set_constant copies a typed value into a shader constant.
// Get the location from Shader.constant_lookup. Supported types are f32, Vec2,
// Vec3, Vec4, Color, and i32. Any other type fails at compile time with a
// #assert, so a wrong type cannot write garbage into the constant buffer.
// If the value size does not match the location size, it logs an error and
// leaves the constant unchanged.
shader_set_constant :: proc(shader: Shader, location: Shader_Constant_Location, value: $T) {
	when T == f32 {
		k2.set_shader_constant(shader, location, value)
	} else when T == Vec2 {
		k2.set_shader_constant(shader, location, value)
	} else when T == Vec3 {
		k2.set_shader_constant(shader, location, value)
	} else when T == Vec4 {
		k2.set_shader_constant(shader, location, value)
	} else when T == Color {
		k2.set_shader_constant(shader, location, _shader_color_value(value))
	} else when T == i32 {
		k2.set_shader_constant(shader, location, value)
	} else {
		#assert(false, "shader_set_constant: unsupported constant type")
	}
}

// shader_override_input sets an override value for one shader input.
// input is the input index. val must be smaller than 256 bytes.
// An out-of-range input logs an error and changes nothing.
shader_override_input :: proc(shader: Shader, input: int, val: any) {
	k2.override_shader_input(shader, input, val)
}

// shader_get_constant_location looks up a named uniform. It returns false when
// the shader has no constant with that name.
shader_get_constant_location :: proc(
	shader: Shader,
	name: string,
) -> (
	location: Shader_Constant_Location,
	found: bool,
) {
	location, found = shader.constant_lookup[name]
	return location, found
}

// shader_get_texture_bindpoint looks up a named texture input. It returns false
// when the shader has no texture with that name.
shader_get_texture_bindpoint :: proc(
	shader: Shader,
	name: string,
) -> (
	bindpoint: int,
	found: bool,
) {
	bindpoint, found = shader.texture_lookup[name]
	return bindpoint, found
}

// shader_set_texture binds a texture to an input. Look up the bindpoint with
// shader_get_texture_bindpoint.
shader_set_texture :: proc(shader: Shader, bindpoint: int, texture: Texture) {
	k2.set_shader_texture(shader, bindpoint, texture)
}

// shader_set_float writes a float uniform.
shader_set_float :: proc(shader: Shader, location: Shader_Constant_Location, value: f32) {
	k2.set_shader_constant(shader, location, value)
}

// shader_set_vec2 writes a two-component float uniform.
shader_set_vec2 :: proc(shader: Shader, location: Shader_Constant_Location, value: Vec2) {
	k2.set_shader_constant(shader, location, value)
}

// shader_set_vec3 writes a three-component float uniform.
shader_set_vec3 :: proc(shader: Shader, location: Shader_Constant_Location, value: Vec3) {
	k2.set_shader_constant(shader, location, value)
}

// shader_set_vec4 writes a four-component float uniform.
shader_set_vec4 :: proc(shader: Shader, location: Shader_Constant_Location, value: Vec4) {
	k2.set_shader_constant(shader, location, value)
}

// shader_set_mat4 writes a four by four matrix uniform. The matrix is copied in
// column-major order, which matches the karl2d Mat4 layout.
shader_set_mat4 :: proc(shader: Shader, location: Shader_Constant_Location, value: Mat4) {
	k2.set_shader_constant(shader, location, value)
}

// shader_set_float_array writes a float array uniform. `values` must hold at
// least `location.array_len` entries. Each entry uses the array stride that the
// shader compiler reports, so padded std140 arrays land correctly. It flushes
// queued draws when needed, so later draws see the new values.
shader_set_float_array :: proc(shader: Shader, location: Shader_Constant_Location, values: []f32) {
	_shader_set_array_bytes(shader, location, mem.slice_to_bytes(values), size_of(f32))
}

// shader_set_mat4_array writes a four by four matrix array uniform. `values`
// must hold at least `location.array_len` matrices. Each matrix uses the array
// stride that the shader compiler reports. It flushes queued draws when needed,
// so later draws see the new values.
shader_set_mat4_array :: proc(shader: Shader, location: Shader_Constant_Location, values: []Mat4) {
	_shader_set_array_bytes(shader, location, mem.slice_to_bytes(values), size_of(Mat4))
}

// _shader_set_array_bytes copies array elements into the shader constant buffer
// at the reported stride. It flushes queued draws so the new values apply to
// later draws, not to draws already queued.
@(private)
_shader_set_array_bytes :: proc(
	shader: Shader,
	location: Shader_Constant_Location,
	bytes: []u8,
	element_size: int,
) {
	if shader.handle == SHADER_NONE {
		logger_error("shader: invalid shader handle")
		return
	}
	if location.offset < 0 ||
	   location.size <= 0 ||
	   location.offset + location.size > len(shader.constants_data) {
		logger_error("shader: constant is out of bounds")
		return
	}
	element_count := max(location.array_len, 1)
	if len(bytes) < element_count * element_size {
		logger_errorf(
			"shader: expected %d array elements, got %d bytes",
			element_count,
			len(bytes),
		)
		return
	}
	stride := location.array_stride > 0 ? location.array_stride : element_size
	for element in 0 ..< element_count {
		dst := location.offset + element * stride
		if dst + element_size > len(shader.constants_data) {
			logger_error("shader: constant array is out of bounds")
			return
		}
		source := bytes[element * element_size:][:element_size]
		mem.copy(&shader.constants_data[dst], raw_data(source), element_size)
	}
	if k2.get_batch_state().vertex_count > 0 {
		k2.draw_current_batch()
	}
}

// shader_set_int writes a signed 32-bit integer uniform.
shader_set_int :: proc(shader: Shader, location: Shader_Constant_Location, value: i32) {
	k2.set_shader_constant(shader, location, value)
}

// shader_set_color writes a color as a vec4 uniform with channels from 0 to 1.
shader_set_color :: proc(shader: Shader, location: Shader_Constant_Location, value: Color) {
	k2.set_shader_constant(shader, location, _shader_color_value(value))
}

@(private)
_shader_color_value :: proc(value: Color) -> Vec4 {
	return {f32(value[0]) / 255, f32(value[1]) / 255, f32(value[2]) / 255, f32(value[3]) / 255}
}
