package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

// `ui_render` draws in logical pixels and calls `screen_set_scissor_rect`. The
// null platform supplies the screen size without a window. karl2d stores the
// scissor rect in its state, and the fake render backend records the queued
// vertices.

@(test)
test_integration_ui_text_width_and_height_without_loaded_fonts :: proc(t: ^testing.T) {
	//Given
	setup_fake_k2(1, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)

	//When
	width := ui.ctx.text_width(ui.ctx.font, "hello world", ui.ctx.font_size)
	height := ui.ctx.text_height(ui.ctx.font, ui.ctx.font_size)

	//Then
	testing.expect_value(t, width, 0)
	testing.expect_value(t, height, 0)
}

@(test)
test_integration_ui_render_queues_a_hud_window_with_the_fake_backend :: proc(t: ^testing.T) {
	// Given a UI frame with one HUD window and a fake shader with vertex room
	setup_fake_k2(1, {0, 0})
	fake_state.vertex_buffer_cpu = make([]u8, 4096)
	defer delete(fake_state.vertex_buffer_cpu)
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	input_manager: under_test.Input_Manager

	// When the frame is drawn
	under_test.ui_begin(ui, &input_manager)
	{
		under_test.ui_hud_window(&ui.ctx, "hud", {0, 0, 320, 200})
	}
	under_test.ui_end(ui)

	// Given a scissor left over from an earlier draw
	fake_state.current_scissor = k2.Rect{10, 10, 10, 10}

	// When the frame is rendered
	under_test.ui_render(ui)

	// Then the UI queued vertices and reset the scissor
	testing.expect(
		t,
		fake_state.current_draw_call.vertex_count > 0,
		"ui_render should queue vertices for the HUD window",
	)
	testing.expect(t, fake_state.current_scissor == nil, "ui_render should reset the scissor rect")

	// When the batch is flushed
	under_test.draw_flush()

	// Then the fake backend received the draw call
	testing.expect_value(t, fake_draw_batch_count, 1)
}

@(test)
ui_render_at_scale_two_queues_logical_vertices_and_a_physical_scissor :: proc(t: ^testing.T) {
	// Given a scale-2 window and a HUD at logical 10, 20 by 30 by 40
	setup_fake_k2(2, {0, 0})
	fake_state.vertex_buffer_cpu = make([]u8, 8192)
	defer delete(fake_state.vertex_buffer_cpu)
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	input_manager: under_test.Input_Manager

	// When the frame is drawn
	under_test.ui_begin(ui, &input_manager)
	{
		under_test.ui_hud_window(&ui.ctx, "hud", {10, 20, 30, 40})
	}
	under_test.ui_end(ui)
	under_test.ui_render(ui)

	// Then the queued vertices stay in the logical rect, not twice its size
	vertex_bytes := fake_state.vertex_buffer_cpu_used
	testing.expectf(t, vertex_bytes > 0, "ui_render should queue vertices")
	count := vertex_bytes / 20
	minimum, maximum := _screen_space_vertex_bounds(0, count)
	testing.expectf(t, minimum.x >= 8 && minimum.y >= 18, "bounds min was %v", minimum)
	testing.expectf(t, maximum.x <= 42 && maximum.y <= 62, "bounds max was %v", maximum)

	// And a logical scissor becomes physical
	defer under_test.screen_set_scissor_rect(nil)
	under_test.screen_set_scissor_rect(under_test.Rect{10, 20, 30, 40})
	physical, ok := fake_state.current_scissor.?
	testing.expect(t, ok, "the scissor should be set")
	if ok {
		testing.expect_value(t, physical, k2.Rect{20, 40, 60, 80})
	}
}

@(test)
ui_event_mouse_move_stays_logical_on_a_scaled_window :: proc(t: ^testing.T) {
	// Given a scale-2 window with one logical mouse move event
	setup_fake_k2(2, {0, 0})
	ui := new(under_test.UI)
	defer free(ui)
	under_test.ui_init(ui)
	input_manager: under_test.Input_Manager
	input_manager.events = []under_test.Event{under_test.Event_Mouse_Move{position = {150, 100}}}

	// When the UI frame starts
	under_test.ui_begin(ui, &input_manager)

	// Then the handler keeps the logical position and does not divide it again
	testing.expect_value(t, ui.ctx.mouse_pos, under_test.UI_Vec2{150, 100})
}
