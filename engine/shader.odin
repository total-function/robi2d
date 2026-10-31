package engine

import k2 "../vendor/karl2d"

Shader :: k2.Shader
Shader_Handle :: k2.Shader_Handle
Shader_Constant_Location :: k2.Shader_Constant_Location
Shader_Input :: k2.Shader_Input
Shader_Input_Type :: k2.Shader_Input_Type
Shader_Builtin_Constant :: k2.Shader_Builtin_Constant
Shader_Default_Inputs :: k2.Shader_Default_Inputs

SHADER_NONE :: k2.SHADER_NONE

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

shader_destroy :: proc(shader: Shader) {
	k2.destroy_shader(shader)
}

shader_get_default :: proc() -> Shader {
	return k2.get_default_shader()
}

shader_set :: proc(shader: Maybe(Shader)) {
	k2.set_shader(shader)
}

shader_set_constant :: proc(shd: Shader, loc: Shader_Constant_Location, val: any) {
	k2.set_shader_constant(shd, loc, val)
}

shader_override_input :: proc(shader: Shader, input: int, val: any) {
	k2.override_shader_input(shader, input, val)
}
