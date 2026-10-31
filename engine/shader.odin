package engine

import k2 "../vendor/karl2d"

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
// Shader_Builtin_Constant lists constants that the renderer fills in. It currently has
// View_Projection_Matrix.
Shader_Builtin_Constant :: k2.Shader_Builtin_Constant
// Shader_Default_Inputs names vertex input roles, including Position, UV, and Color.
Shader_Default_Inputs :: k2.Shader_Default_Inputs

// SHADER_NONE is the zero shader handle.
SHADER_NONE :: k2.SHADER_NONE

// shader_load_from_file reads vertex and fragment source files and compiles them.
// Pass the same filename for both when the shaders share one file.
// layout_formats describes the CPU-side format of vertex inputs.
// On failure it returns a zero Shader and an Asset_Error from the read or compile step.
shader_load_from_file :: proc(
	vertex_filename: string,
	fragment_filename: string,
	layout_formats: []Pixel_Format = {},
) -> (
	shader: Shader,
	err: Asset_Error,
) {
	vertex_source, vertex_err := _asset_read_file(vertex_filename)
	if !asset_error_ok(vertex_err) {
		return {}, vertex_err
	}
	defer delete(vertex_source, context.temp_allocator)

	fragment_source := vertex_source
	if fragment_filename != vertex_filename {
		fragment_read, fragment_err := _asset_read_file(fragment_filename)
		if !asset_error_ok(fragment_err) {
			return {}, fragment_err
		}
		defer delete(fragment_read, context.temp_allocator)
		fragment_source = fragment_read
	}
	return shader_load_from_bytes(vertex_source, fragment_source, layout_formats)
}

// shader_load_from_bytes compiles vertex and fragment shader source from memory.
// layout_formats describes the CPU-side format of vertex inputs.
// On failure it returns a zero Shader and .Invalid_Data.
shader_load_from_bytes :: proc(
	vertex_shader_bytes: []byte,
	fragment_shader_bytes: []byte,
	layout_formats: []Pixel_Format = {},
) -> (
	shader: Shader,
	err: Asset_Error,
) {
	loaded, ok := k2.load_shader_from_bytes(
		vertex_shader_bytes,
		fragment_shader_bytes,
		layout_formats,
	)
	if !ok {
		return {}, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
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

// shader_set_constant copies val into a shader constant.
// Get loc from Shader.constant_lookup. If the value size does not match loc.size, it logs an error
// and leaves the constant unchanged.
shader_set_constant :: proc(shd: Shader, loc: Shader_Constant_Location, val: any) {
	k2.set_shader_constant(shd, loc, val)
}

// shader_override_input sets an override value for one shader input.
// input is the input index. val must be smaller than 256 bytes.
// An out-of-range input logs an error and changes nothing.
shader_override_input :: proc(shader: Shader, input: int, val: any) {
	k2.override_shader_input(shader, input, val)
}
