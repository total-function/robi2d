package engine

import "base:runtime"

import k2 "../vendor/karl2d"

when k2.RENDER_BACKEND_NAME == "d3d11" {
	@(private = "file")
	_POST_PROCESS_VERTEX :: #load("shaders/post_process_vertex_hlsl.hlsl")
	@(private = "file")
	_POST_PROCESS_VIGNETTE_FRAGMENT :: #load("shaders/vignette_hlsl.hlsl")
	@(private = "file")
	_POST_PROCESS_COLOR_GRADE_FRAGMENT :: #load("shaders/color_grade_hlsl.hlsl")
} else when k2.RENDER_BACKEND_NAME == "webgl" {
	@(private = "file")
	_POST_PROCESS_VERTEX :: #load("shaders/post_process_vertex_webgl.glsl")
	@(private = "file")
	_POST_PROCESS_VIGNETTE_FRAGMENT :: #load("shaders/vignette_webgl_fragment.glsl")
	@(private = "file")
	_POST_PROCESS_COLOR_GRADE_FRAGMENT :: #load("shaders/color_grade_webgl_fragment.glsl")
} else {
	@(private = "file")
	_POST_PROCESS_VERTEX :: #load("shaders/post_process_vertex_gl.glsl")
	@(private = "file")
	_POST_PROCESS_VIGNETTE_FRAGMENT :: #load("shaders/vignette_gl_fragment.glsl")
	@(private = "file")
	_POST_PROCESS_COLOR_GRADE_FRAGMENT :: #load("shaders/color_grade_gl_fragment.glsl")
}

// Post_Process_Effect names a shader pair that ships with the engine.
Post_Process_Effect :: enum {
	Vignette,
	Color_Grade,
}

// Post_Process_Uniform_Proc sets the uniforms of one pass before the engine
// draws it. The pass fields are mutable, so the callback can read pass.params.
Post_Process_Uniform_Proc :: proc(pass: ^Post_Process_Pass)

// Post_Process_Pass is one full-screen shader step. The engine binds the input
// texture to the shader's `tex` input, calls `uniforms`, and draws the result
// into the other render texture.
Post_Process_Pass :: struct {
	shader:      Shader,
	enabled:     bool,
	owns_shader: bool,
	uniforms:    Post_Process_Uniform_Proc,
	params:      Vec4,
}

// Post_Process owns two render textures and a pass list. Draw the scene into
// post_process_begin and post_process_end, then call post_process_draw to run
// the passes and blit the result to the screen.
Post_Process :: struct {
	textures:    [2]Render_Texture,
	width:       int,
	height:      int,
	passes:      [dynamic]Post_Process_Pass,
	allocator:   runtime.Allocator,
	initialized: bool,
}

// post_process_init creates the ping-pong render textures. It returns false
// when the render backend cannot create them, for example the integration fake.
// Call it on a zero Post_Process, and call post_process_destroy when done.
post_process_init :: proc(
	post_process: ^Post_Process,
	width: int,
	height: int,
	allocator := context.allocator,
) -> bool {
	post_process.allocator = allocator
	post_process.passes = make([dynamic]Post_Process_Pass, allocator)

	if width <= 0 || height <= 0 {
		return false
	}

	first, first_err := render_texture_create(width, height)
	if !asset_error_ok(first_err) {
		return false
	}
	second, second_err := render_texture_create(width, height)
	if !asset_error_ok(second_err) {
		render_texture_destroy(first)
		return false
	}

	post_process.textures = {first, second}
	post_process.width = width
	post_process.height = height
	post_process.initialized = true
	return true
}

// post_process_destroy frees owned shaders, the pass list, and both render
// textures.
post_process_destroy :: proc(post_process: ^Post_Process) {
	for &pass in post_process.passes {
		if pass.owns_shader && pass.shader.handle != SHADER_NONE {
			shader_destroy(pass.shader)
		}
	}
	delete(post_process.passes)

	if post_process.initialized {
		render_texture_destroy(post_process.textures[0])
		render_texture_destroy(post_process.textures[1])
	}
	post_process^ = {}
}

// post_process_resize replaces both render textures with new ones. On failure
// it keeps the old textures and returns false, so drawing can continue.
post_process_resize :: proc(post_process: ^Post_Process, width: int, height: int) -> bool {
	if !post_process.initialized || width <= 0 || height <= 0 {
		return false
	}
	if post_process.width == width && post_process.height == height {
		return true
	}

	first, first_err := render_texture_create(width, height)
	if !asset_error_ok(first_err) {
		return false
	}
	second, second_err := render_texture_create(width, height)
	if !asset_error_ok(second_err) {
		render_texture_destroy(first)
		return false
	}

	render_texture_destroy(post_process.textures[0])
	render_texture_destroy(post_process.textures[1])
	post_process.textures = {first, second}
	post_process.width = width
	post_process.height = height
	return true
}

// post_process_add_pass appends a pass and returns its index. Call it after
// post_process_init.
post_process_add_pass :: proc(post_process: ^Post_Process, pass: Post_Process_Pass) -> int {
	append(&post_process.passes, pass)
	return len(post_process.passes) - 1
}

// post_process_begin selects the first render texture and clears it. It does
// nothing when init failed, so the scene draws to the screen unchanged.
post_process_begin :: proc(post_process: ^Post_Process, clear_color: Color) {
	if !post_process.initialized {
		return
	}
	render_texture_set(post_process.textures[0])
	screen_clear(clear_color)
}

// post_process_end returns drawing to the screen. Call it after the scene draw
// and before post_process_draw.
post_process_end :: proc(post_process: ^Post_Process) {
	if !post_process.initialized {
		return
	}
	render_texture_set(nil)
}

// post_process_draw runs the enabled passes through the two textures, then
// draws the final texture to the screen. It does nothing when init failed.
post_process_draw :: proc(post_process: ^Post_Process) {
	if !post_process.initialized {
		return
	}

	camera_end()
	shader_set(nil)
	source_index := 0
	target_index := 1

	for &pass in post_process.passes {
		if !pass.enabled || pass.shader.handle == SHADER_NONE {
			continue
		}

		render_texture_set(post_process.textures[target_index])
		screen_clear(COLOR_TRANSPARENT)
		shader_set(pass.shader)
		if pass.uniforms != nil {
			pass.uniforms(&pass)
		}

		source := post_process.textures[source_index].texture
		destination := Rect{0, 0, f32(post_process.width), f32(post_process.height)}
		texture_draw_fit(source, texture_get_rect(source), destination)

		shader_set(nil)
		render_texture_set(nil)
		source_index, target_index = target_index, source_index
	}

	final := post_process.textures[source_index].texture
	destination := Rect{0, 0, f32(post_process.width), f32(post_process.height)}
	texture_draw_fit(final, texture_get_rect(final), destination)
}

// post_process_vignette_pass loads the built-in vignette shader. `intensity`
// runs from 0 (off) to 1 (dark corners).
@(require_results)
post_process_vignette_pass :: proc(
	intensity: f32 = 0.5,
) -> (
	pass: Post_Process_Pass,
	err: Asset_Error,
) {
	shader, shader_err := _post_process_load_shader(.Vignette)
	if !asset_error_ok(shader_err) {
		return {}, shader_err
	}
	return {
		shader = shader,
		enabled = true,
		owns_shader = true,
		uniforms = _post_process_builtin_uniforms,
		params = {clamp(intensity, 0, 1), 0, 0, 0},
	}, {}
}

// post_process_color_grade_pass loads the built-in color grade shader.
// `brightness` is added to each channel and `saturation` scales the distance
// from gray.
@(require_results)
post_process_color_grade_pass :: proc(
	brightness: f32 = 0,
	saturation: f32 = 1,
) -> (
	pass: Post_Process_Pass,
	err: Asset_Error,
) {
	shader, shader_err := _post_process_load_shader(.Color_Grade)
	if !asset_error_ok(shader_err) {
		return {}, shader_err
	}
	return {
		shader = shader,
		enabled = true,
		owns_shader = true,
		uniforms = _post_process_builtin_uniforms,
		params = {brightness, max(saturation, 0), 0, 0},
	}, {}
}

@(private)
@(require_results)
_post_process_load_shader :: proc(effect: Post_Process_Effect) -> (Shader, Asset_Error) {
	fragment: []u8
	switch effect {
	case .Vignette:
		fragment = _POST_PROCESS_VIGNETTE_FRAGMENT
	case .Color_Grade:
		fragment = _POST_PROCESS_COLOR_GRADE_FRAGMENT
	}
	return shader_load_from_bytes(_POST_PROCESS_VERTEX, fragment)
}

@(private)
_post_process_builtin_uniforms :: proc(pass: ^Post_Process_Pass) {
	location, found := shader_get_constant_location(pass.shader, "params0")
	if found {
		shader_set_constant(pass.shader, location, pass.params)
	}
}
