package tests_integration

import "base:runtime"
import hm "core:container/handle_map"
import "core:slice"

import under_test "../../engine"
import k2 "../../vendor/karl2d"
import sc "../../vendor/karl2d/shader_compiler"

fake_window_scale: f32
fake_state: k2.State
fake_render_backend_state: k2.Render_Backend_State
fake_audio_backend_state: k2.Audio_Backend_State
fake_platform_state: k2.Platform_State_Type
fake_interfaces_ready := false
// fake_draw_batch_count counts backend draw calls. karl2d makes one after
// draw_current_batch sends a non-empty batch.
fake_draw_batch_count: int
// fake_shader_load_ok makes the fake shader loader succeed. When false it copies
// fake_shader_error into the backend state, so a test can read it through the
// engine getter.
fake_shader_load_ok: bool
fake_shader_error: string
// fake_read_backbuffer_ok makes the fake readback succeed and fill a top-down
// pattern where red is the column and green is the row.
fake_read_backbuffer_ok: bool
// fake_read_render_texture_ok makes the fake render texture read succeed. It
// fills red from the row and green from the column, with full alpha.
fake_read_render_texture_ok: bool
// fake_texture_load_ok makes the fake texture creation and update procs succeed.
fake_texture_load_ok: bool
fake_next_handle_idx: u32

// The fake karl2d state is a single package-global that overwrites the internal karl2d state.
// This package always runs single-threaded (Makefile pins ODIN_TEST_THREADS=1 for
// tests/integration), so no mutex guards it. The load-bearing invariant is: every test that
// touches the fake must call setup_fake_k2 first, resetting the global before use.
//
// The platform backend is the null platform, selected by `-define:KARL2D_PLATFORM=null`.
// It supplies real window and screen procedures with no display server. karl2d stores the
// backend in the package constant `pf`, but it reads the state from `State.pf_state`, so
// `setup_fake_k2` points `pf_state` at `fake_platform_state`. Tests can then call procs such
// as `get_screen_width` and `set_window_mode` without a window. Set the size and mode on
// `fake_platform_state` before the call.
fake_render_backend: k2.Render_Backend_Interface
fake_audio_backend: k2.Audio_Backend_Interface

// _fake_vertex_template backs the fake default shader. Its size matches the
// default layout: Vec2 position, Vec2 texcoord, and RGBA8 color.
@(private)
_fake_vertex_template: [20]u8

// _fake_default_shader returns a shader with the default vertex layout. The
// fake skips k2.init, so it supplies the shader that drawing needs.
@(private)
_fake_default_shader :: proc() -> k2.Shader {
	offsets: [k2.Shader_Default_Inputs]int
	offsets[.Position] = 0
	offsets[.UV] = 8
	offsets[.Color] = 16
	return {
		handle = k2.Shader_Handle{idx = 100},
		vertex_template = _fake_vertex_template[:],
		default_input_offsets = offsets,
		vertex_size = 20,
	}
}

@(private)
_fake_next_backend_texture :: proc() -> k2.Render_Backend_Texture {
	handle := k2.Render_Backend_Texture {
		idx = fake_next_handle_idx,
		gen = 1,
	}
	fake_next_handle_idx += 1
	return handle
}

@(private)
_init_fake_k2_interfaces :: proc() {
	fake_render_backend = k2.Render_Backend_Interface {
		state_type = k2.Render_Backend_State,
		init = proc(
			_: ^k2.Render_Backend_State,
			_: ^k2.Window_Render_Glue,
			_: int,
			_: int,
			_: k2.Init_Options,
			_: runtime.Allocator,
		) {},
		shutdown = proc(_: ^k2.Render_Backend_State) {},
		clear = proc(_: ^k2.Render_Backend_State, _: k2.Render_Target_Handle, _: k2.Color) {},
		present = proc(_: ^k2.Render_Backend_State) {},
		read_backbuffer = proc(_: ^k2.Render_Backend_State, pixels: []u8) -> bool {
			if !fake_read_backbuffer_ok {
				return false
			}
			colors := slice.reinterpret([]k2.Color, pixels)
			width := fake_platform_state.width
			for _, index in colors {
				colors[index] = k2.Color{u8(index % width), u8(index / width), 0, 255}
			}
			return true
		},
		read_render_texture = proc(
			_: ^k2.Render_Backend_State,
			_: k2.Render_Backend_Texture,
			_: int,
			width: int,
			height: int,
			floats: []f32,
		) -> bool {
			if !fake_read_render_texture_ok {
				return false
			}
			for y in 0 ..< height {
				for x in 0 ..< width {
					index := (y * width + x) * 4
					if index + 3 >= len(floats) {
						return false
					}
					floats[index + 0] = f32(y) / f32(height)
					floats[index + 1] = f32(x) / f32(width)
					floats[index + 2] = 0
					floats[index + 3] = 1
				}
			}
			return true
		},
		set_vsync = proc(_: ^k2.Render_Backend_State, _: bool) {},
		draw = proc(_: ^k2.Render_Backend_State, _: []u8, _: []k2.Draw_Call) {
			fake_draw_batch_count += 1
		},
		create_texture = proc(
			_: ^k2.Render_Backend_State,
			_: int,
			_: int,
			_: k2.Pixel_Format,
			_: int,
		) -> (
			k2.Render_Backend_Texture,
			bool,
		) {
			if !fake_texture_load_ok {
				return {}, false
			}
			return _fake_next_backend_texture(), true
		},
		load_texture = proc(
			_: ^k2.Render_Backend_State,
			_: [][]u8,
			_: int,
			_: int,
			_: k2.Pixel_Format,
		) -> (
			k2.Render_Backend_Texture,
			bool,
		) {
			if !fake_texture_load_ok {
				return {}, false
			}
			return _fake_next_backend_texture(), true
		},
		update_texture = proc(
			_: ^k2.Render_Backend_State,
			_: k2.Render_Backend_Texture,
			_: []u8,
			_: k2.Rect,
			_: int,
			_: int,
		) -> bool {
			return fake_texture_load_ok
		},
		generate_mipmap = proc(_: ^k2.Render_Backend_State, _: k2.Render_Backend_Texture) -> bool {
			return fake_texture_load_ok
		},
		destroy_texture = proc(_: ^k2.Render_Backend_State, _: k2.Render_Backend_Texture) {},
		flip_render_textures = false,
		create_render_texture = proc(
			_: ^k2.Render_Backend_State,
			_: int,
			_: int,
			_: int,
		) -> (
			k2.Render_Backend_Texture,
			k2.Render_Target_Handle,
			bool,
		) {
			if !fake_texture_load_ok {
				return {}, {}, false
			}
			target := k2.Render_Target_Handle {
				idx = fake_next_handle_idx,
				gen = 1,
			}
			fake_next_handle_idx += 1
			return _fake_next_backend_texture(), target, true
		},
		destroy_render_target = proc(_: ^k2.Render_Backend_State, _: k2.Render_Target_Handle) {},
		shader_format = .GLSL_330,
		load_shader = proc(
			state: ^k2.Render_Backend_State,
			_: sc.Compiled_Shader_Info,
			_: []k2.Shader_Input,
		) -> (
			k2.Shader_Handle,
			bool,
		) {
			if fake_shader_load_ok {
				return {idx = 1}, true
			}
			message := fake_shader_error
			if message == "" {
				message = "fake shader error"
			}
			state.last_shader_error_length = copy(state.last_shader_error_buffer[:], message)
			return {}, false
		},
		destroy_shader = proc(_: ^k2.Render_Backend_State, _: k2.Shader_Handle) {},
		resize_swapchain = proc(_: ^k2.Render_Backend_State, _: int, _: int) {},
		get_depth_clip_range = proc() -> (min: f32, max: f32) {return 0, 1},
	}

	fake_audio_backend = k2.Audio_Backend_Interface {
		state_type = k2.Audio_Backend_State,
		init = proc(_: ^k2.Audio_Backend_State) -> bool {return true},
		shutdown = proc(_: ^k2.Audio_Backend_State) {},
		mix_chunk_size = 0,
		has_mixer_thread = false,
		push_samples = proc(_: ^k2.Audio_Backend_State, _: [][2]k2.Audio_Sample) {},
		pushed_samples_remaining = proc(_: ^k2.Audio_Backend_State) -> int {return 0},
		suspend = proc(_: ^k2.Audio_Backend_State) {},
		resume = proc(_: ^k2.Audio_Backend_State) {},
	}

	fake_interfaces_ready = true
}

// register_fake_texture inserts a texture object into fake_state.textures so
// karl2d drawing and query procedures treat it as a valid texture.
register_fake_texture :: proc(
	width: int,
	height: int,
	format: k2.Pixel_Format = .RGBA_8_Norm,
	mip_levels := 1,
	flip_y := false,
) -> k2.Texture {
	handle, err := hm.add(
		&fake_state.textures,
		k2.Texture_Object {
			rb_texture = _fake_next_backend_texture(),
			width = width,
			height = height,
			format = format,
			mip_levels = mip_levels,
			flip_y = flip_y,
		},
	)
	assert(err == nil, "register_fake_texture: failed to add texture to handle map")
	return handle
}

setup_fake_k2 :: proc(scale: f32, mouse_position: k2.Vec2, shift_held := false) {
	if !fake_interfaces_ready {
		_init_fake_k2_interfaces()
	}
	fake_window_scale = scale
	fake_draw_batch_count = 0
	fake_shader_load_ok = false
	fake_shader_error = ""
	fake_read_backbuffer_ok = false
	fake_read_render_texture_ok = false
	fake_texture_load_ok = false
	fake_next_handle_idx = 1
	fake_render_backend_state = {}
	fake_platform_state = {}
	fake_platform_state.width = 1280
	fake_platform_state.height = 720
	fake_platform_state.window_mode = .Windowed
	fake_state = {}
	fake_state.allocator = context.allocator
	fake_state.frame_allocator = context.temp_allocator
	fake_state.pf_state = &fake_platform_state
	fake_state.rb = fake_render_backend
	fake_state.rb_state = &fake_render_backend_state
	fake_state.ab = fake_audio_backend
	fake_state.ab_state = &fake_audio_backend_state
	fake_state.mouse_position = mouse_position
	fake_state.mouse_delta = {}
	fake_state.key_is_held[.Left_Shift] = shift_held
	fake_state.default_shader = _fake_default_shader()
	fake_state.current_shader = {}
	hm.dynamic_init(&fake_state.textures, context.temp_allocator)
	fake_state.shape_drawing_texture = register_fake_texture(16, 16)
	under_test.engine_set_runtime_state(&fake_state)
	k2.set_shader(fake_state.default_shader)
}
