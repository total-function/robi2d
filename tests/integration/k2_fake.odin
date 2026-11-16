package tests_integration

import "base:runtime"

import k2 "../../vendor/karl2d"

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
		read_backbuffer = proc(_: ^k2.Render_Backend_State, _: []k2.Color) -> bool {
			return false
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
		) -> (
			k2.Texture_Handle,
			bool,
		) {return {}, false},
		load_texture = proc(
			_: ^k2.Render_Backend_State,
			_: []u8,
			_: int,
			_: int,
			_: k2.Pixel_Format,
		) -> (
			k2.Texture_Handle,
			bool,
		) {return {}, false},
		update_texture = proc(
			_: ^k2.Render_Backend_State,
			_: k2.Texture_Handle,
			_: []u8,
			_: k2.Rect,
			_: int,
		) -> bool {return false},
		destroy_texture = proc(_: ^k2.Render_Backend_State, _: k2.Texture_Handle) {},
		texture_needs_vertical_flip = proc(
			_: ^k2.Render_Backend_State,
			_: k2.Texture_Handle,
		) -> bool {return false},
		create_render_texture = proc(
			_: ^k2.Render_Backend_State,
			_: int,
			_: int,
		) -> (
			k2.Texture_Handle,
			k2.Render_Target_Handle,
			bool,
		) {return {}, {}, false},
		destroy_render_target = proc(_: ^k2.Render_Backend_State, _: k2.Render_Target_Handle) {},
		set_texture_filter = proc(
			_: ^k2.Render_Backend_State,
			_: k2.Texture_Handle,
			_: k2.Texture_Filter,
			_: k2.Texture_Filter,
			_: k2.Texture_Filter,
		) {},
		load_shader = proc(
			state: ^k2.Render_Backend_State,
			_: []byte,
			_: []byte,
			_: runtime.Allocator,
			_: []k2.Pixel_Format = {},
		) -> (
			k2.Shader_Handle,
			k2.Shader_Desc,
			bool,
		) {
			if fake_shader_load_ok {
				return {idx = 1}, {}, true
			}
			message := fake_shader_error
			if message == "" {
				message = "fake shader error"
			}
			state.last_shader_error_length = copy(state.last_shader_error_buffer[:], message)
			return {}, {}, false
		},
		destroy_shader = proc(_: ^k2.Render_Backend_State, _: k2.Shader_Handle) {},
		resize_swapchain = proc(_: ^k2.Render_Backend_State, _: int, _: int) {},
		get_swapchain_width = proc(_: ^k2.Render_Backend_State) -> int {return 1920},
		get_swapchain_height = proc(_: ^k2.Render_Backend_State) -> int {return 1080},
		default_shader_vertex_source = proc() -> []byte {return {}},
		default_shader_fragment_source = proc() -> []byte {return {}},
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
	}

	fake_interfaces_ready = true
}

setup_fake_k2 :: proc(scale: f32, mouse_position: k2.Vec2, shift_held := false) {
	if !fake_interfaces_ready {
		_init_fake_k2_interfaces()
	}
	fake_window_scale = scale
	fake_draw_batch_count = 0
	fake_shader_load_ok = false
	fake_shader_error = ""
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
	k2.set_internal_state(&fake_state)
}
