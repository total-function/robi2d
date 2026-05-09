package engine

import k2 "../vendor/karl2d"

Shader :: k2.Shader
Shader_Handle :: k2.Shader_Handle
Shader_Constant_Location :: k2.Shader_Constant_Location
Shader_Input :: k2.Shader_Input
Shader_Input_Type :: k2.Shader_Input_Type
Shader_Builtin_Constant :: k2.Shader_Builtin_Constant
Shader_Default_Inputs :: k2.Shader_Default_Inputs
Shader_Pixel_Format :: k2.Pixel_Format

SHADER_NONE :: k2.SHADER_NONE

shader_load_from_file :: proc(
	vertex_filename: string,
	fragment_filename: string,
	layout_formats: []Shader_Pixel_Format = {},
) -> Shader {
	return k2.load_shader_from_file(vertex_filename, fragment_filename, layout_formats)
}

shader_load_from_bytes :: proc(
	vertex_shader_bytes: []byte,
	fragment_shader_bytes: []byte,
	layout_formats: []Shader_Pixel_Format = {},
) -> Shader {
	return k2.load_shader_from_bytes(vertex_shader_bytes, fragment_shader_bytes, layout_formats)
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
