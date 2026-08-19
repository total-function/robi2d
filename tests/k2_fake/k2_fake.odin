package k2_fake

import "base:runtime"
import "core:sync"

import k2 "../../vendor/karl2d"

//==============================================================================
// TEST DOUBLE FOR KARL2D STATE
//==============================================================================

fake_window_scale: f32
fake_state: k2.State
fake_interfaces_ready := false

// The fake karl2d state is a single package-global that overwrites internal karl2d globals, so all
// tests that use it must run sequentially relative to each other.
fake_state_mutex: sync.Mutex

fake_platform: k2.Platform_Interface
fake_render_backend: k2.Render_Backend_Interface
fake_audio_backend: k2.Audio_Backend_Interface

@(private)
_init_fake_k2_interfaces :: proc() {
	fake_platform = k2.Platform_Interface {
		state_size = proc() -> int {return 0},
		init = proc(
			_: rawptr,
			_: int,
			_: int,
			_: string,
			_: k2.Init_Options,
			_: runtime.Allocator,
		) {},
		shutdown = proc() {},
		get_window_render_glue = proc() -> k2.Window_Render_Glue {return {}},
		get_events = proc(_: ^[dynamic]k2.Event) {},
		set_window_position = proc(_: int, _: int) {},
		set_screen_size = proc(_: int, _: int) {},
		get_screen_width = proc() -> int {return 1920},
		get_screen_height = proc() -> int {return 1080},
		get_window_scale = proc() -> f32 {return fake_window_scale},
		set_window_mode = proc(_: k2.Window_Mode) {},
		set_cursor_visible = proc(_: bool) {},
		is_gamepad_active = proc(_: int) -> bool {return false},
		get_gamepad_axis = proc(_: int, _: k2.Gamepad_Axis) -> f32 {return 0},
		set_gamepad_vibration = proc(_: int, _: f32, _: f32) {},
		open_url = proc(_: string) -> bool {return false},
		set_internal_state = proc(_: rawptr) {},
	}

	fake_render_backend = k2.Render_Backend_Interface {
		state_size = proc() -> int {return 0},
		init = proc(
			_: rawptr,
			_: k2.Window_Render_Glue,
			_: int,
			_: int,
			_: k2.Init_Options,
			_: runtime.Allocator,
		) {},
		shutdown = proc() {},
		clear = proc(_: k2.Render_Target_Handle, _: k2.Color) {},
		present = proc() {},
		draw = proc(
			_: k2.Shader,
			_: k2.Render_Target_Handle,
			_: []k2.Texture_Handle,
			_: Maybe(k2.Rect),
			_: k2.Blend_Mode,
			_: []u8,
		) {},
		set_internal_state = proc(_: rawptr) {},
		create_texture = proc(_: int, _: int, _: k2.Pixel_Format) -> k2.Texture_Handle {return {}},
		load_texture = proc(
			_: []u8,
			_: int,
			_: int,
			_: k2.Pixel_Format,
		) -> k2.Texture_Handle {return {}},
		update_texture = proc(_: k2.Texture_Handle, _: []u8, _: k2.Rect) -> bool {return false},
		destroy_texture = proc(_: k2.Texture_Handle) {},
		texture_needs_vertical_flip = proc(_: k2.Texture_Handle) -> bool {return false},
		create_render_texture = proc(
			_: int,
			_: int,
		) -> (
			k2.Texture_Handle,
			k2.Render_Target_Handle,
		) {return {}, {}},
		destroy_render_target = proc(_: k2.Render_Target_Handle) {},
		set_texture_filter = proc(
			_: k2.Texture_Handle,
			_: k2.Texture_Filter,
			_: k2.Texture_Filter,
			_: k2.Texture_Filter,
		) {},
		load_shader = proc(
			_: []byte,
			_: []byte,
			_: runtime.Allocator,
			_: []k2.Pixel_Format = {},
		) -> (
			k2.Shader_Handle,
			k2.Shader_Desc,
		) {return {}, {}},
		destroy_shader = proc(_: k2.Shader_Handle) {},
		resize_swapchain = proc(_: int, _: int) {},
		get_swapchain_width = proc() -> int {return 1920},
		get_swapchain_height = proc() -> int {return 1080},
		default_shader_vertex_source = proc() -> []byte {return {}},
		default_shader_fragment_source = proc() -> []byte {return {}},
	}

	fake_audio_backend = k2.Audio_Backend_Interface {
		state_size = proc() -> int {return 0},
		init = proc(_: rawptr, _: runtime.Allocator) {},
		shutdown = proc() {},
		set_internal_state = proc(_: rawptr) {},
		feed = proc(_: [][2]k2.Audio_Sample) {},
		remaining_samples = proc() -> int {return 0},
	}

	fake_interfaces_ready = true
}

setup_fake_k2 :: proc(scale: f32, mouse_position: k2.Vec2, shift_held := false) {
	if !fake_interfaces_ready {
		_init_fake_k2_interfaces()
	}
	fake_window_scale = scale
	fake_state = {}
	fake_state.platform = fake_platform
	fake_state.render_backend = fake_render_backend
	fake_state.audio_backend = fake_audio_backend
	fake_state.mouse_position = mouse_position
	fake_state.mouse_delta = {}
	fake_state.key_is_held[.Left_Shift] = shift_held
	k2.set_internal_state(&fake_state)
}