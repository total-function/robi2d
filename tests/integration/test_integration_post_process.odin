package tests_integration

import "base:runtime"
import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

@(private)
_post_process_test_quiet_logger :: proc(
	_: rawptr,
	_: runtime.Logger_Level,
	_: string,
	_: runtime.Logger_Options,
	_ := #caller_location,
) {}

@(private)
disabled_pass_uniform_count: int

@(private)
disabled_pass_uniform :: proc(_: ^under_test.Post_Process_Pass) {
	disabled_pass_uniform_count += 1
}

@(test)
post_process_init_when_render_textures_unavailable_returns_false :: proc(t: ^testing.T) {
	// Given the integration fake cannot create render textures
	setup_fake_k2(1, {0, 0})
	previous_logger := context.logger
	context.logger = {
		procedure = _post_process_test_quiet_logger,
	}
	defer context.logger = previous_logger
	post_process: under_test.Post_Process
	defer under_test.post_process_destroy(&post_process)

	// When
	initialized := under_test.post_process_init(&post_process, 320, 200)

	// Then init fails, and the off path stays safe
	testing.expect_value(t, initialized, false)
	testing.expect_value(t, post_process.initialized, false)
	under_test.post_process_begin(&post_process, under_test.COLOR_BLACK)
	under_test.post_process_end(&post_process)
	under_test.post_process_draw(&post_process)
}

@(test)
post_process_builtin_pass_reports_a_shader_load_failure :: proc(t: ^testing.T) {
	// Given the integration fake rejects shader loads
	setup_fake_k2(1, {0, 0})

	// When
	_, err := under_test.post_process_vignette_pass(0.5)

	// Then the load failure travels as Invalid_Data
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.Invalid_Data)
}

@(test)
post_process_draw_skips_a_disabled_pass :: proc(t: ^testing.T) {
	// Given a post process with a disabled pass whose callback counts calls
	setup_fake_k2(1, {0, 0})
	disabled_pass_uniform_count = 0
	post_process: under_test.Post_Process
	post_process.passes = make([dynamic]under_test.Post_Process_Pass)
	defer delete(post_process.passes)
	post_process.initialized = true
	under_test.post_process_add_pass(
		&post_process,
		{enabled = false, uniforms = disabled_pass_uniform},
	)

	// When drawing with no real textures
	under_test.post_process_draw(&post_process)

	// Then the disabled pass did not run
	testing.expect_value(t, disabled_pass_uniform_count, 0)
}

@(test)
post_process_draw_uses_logical_content_sizes_on_a_scaled_window :: proc(t: ^testing.T) {
	// Given a scale-2 window and a 1000 by 500 post-process target
	setup_fake_k2(2, {0, 0})
	fake_texture_load_ok = true
	fake_state.vertex_buffer_cpu = make([]u8, 8192)
	defer delete(fake_state.vertex_buffer_cpu)
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	post_process: under_test.Post_Process
	defer under_test.post_process_destroy(&post_process)
	initialized := under_test.post_process_init(&post_process, 1000, 500)
	testing.expect(t, initialized, "the fake should create the post-process textures")
	under_test.post_process_add_pass(
		&post_process,
		{shader = fake_state.default_shader, enabled = true},
	)

	// When the scene target is bound and the passes draw
	under_test.post_process_begin(&post_process, under_test.COLOR_BLACK)
	testing.expect_value(t, k2.get_content_scale(), f32(2))
	under_test.post_process_end(&post_process)
	under_test.post_process_draw(&post_process)

	// Then the pass quad uses width / scale and the final blit uses the logical screen
	vertex_bytes := fake_state.vertex_buffer_cpu_used
	testing.expectf(t, vertex_bytes >= 12 * 20, "queued %d vertex bytes", vertex_bytes)
	pass_min, pass_max := _screen_space_vertex_bounds(0, 6)
	final_min, final_max := _screen_space_vertex_bounds(6, 6)
	testing.expectf(t, pass_min.x <= 0.001 && pass_min.y <= 0.001, "pass min was %v", pass_min)
	testing.expectf(
		t,
		abs(pass_max.x - 500) < 0.001 && abs(pass_max.y - 250) < 0.001,
		"pass max was %v, want 500 by 250",
		pass_max,
	)
	testing.expectf(t, final_min.x <= 0.001 && final_min.y <= 0.001, "final min was %v", final_min)
	testing.expectf(
		t,
		abs(final_max.x - 640) < 0.001 && abs(final_max.y - 360) < 0.001,
		"final max was %v, want 640 by 360",
		final_max,
	)
}
