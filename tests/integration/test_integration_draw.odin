package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

// The fake proves that draw_flush reaches the backend draw call and clears the
// queued batch. It cannot prove that the GPU receives the vertices, so a real
// device check stays out of the automated suite.

@(test)
draw_flush_sends_a_queued_batch_and_empties_it :: proc(t: ^testing.T) {
	// Given a draw call waiting in the karl2d batch
	setup_fake_k2(1, {0, 0})
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	fake_state.current_draw_call.vertex_count = 6

	// When the batch is flushed
	under_test.draw_flush()

	// Then the backend drew once and the batch is empty
	testing.expect_value(t, fake_draw_batch_count, 1)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 0)
	testing.expect_value(t, len(fake_state.batch_draw_calls), 0)
}

@(test)
draw_flush_on_an_empty_batch_does_not_call_the_backend :: proc(t: ^testing.T) {
	// Given an empty karl2d batch
	setup_fake_k2(1, {0, 0})

	// When the batch is flushed
	under_test.draw_flush()

	// Then the backend was not called
	testing.expect_value(t, fake_draw_batch_count, 0)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 0)
}

@(test)
draw_get_state_counts_queued_draws_and_flush_resets_them :: proc(t: ^testing.T) {
	// Given two queued draw calls and one current draw call
	setup_fake_k2(1, {0, 0})
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	append(&fake_state.batch_draw_calls, k2.Draw_Call{vertex_count = 3})
	append(&fake_state.batch_draw_calls, k2.Draw_Call{vertex_count = 4})
	fake_state.current_draw_call.vertex_count = 5

	// When the state is read, then the batch is flushed
	before := under_test.draw_get_state()
	under_test.draw_flush()
	after := under_test.draw_get_state()

	// Then the getter counts every queued vertex and a flush clears them
	testing.expect_value(t, before.draw_count, 3)
	testing.expect_value(t, before.vertex_count, 12)
	testing.expect_value(t, after.draw_count, 0)
	testing.expect_value(t, after.vertex_count, 0)
}

@(test)
draw_get_frame_state_counts_queued_draws_before_a_flush :: proc(t: ^testing.T) {
	// Given two queued draw calls and one current draw call
	setup_fake_k2(1, {0, 0})
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	append(&fake_state.batch_draw_calls, k2.Draw_Call{vertex_count = 3})
	append(&fake_state.batch_draw_calls, k2.Draw_Call{vertex_count = 4})
	fake_state.current_draw_call.vertex_count = 5

	// When the frame state is read without a flush
	frame := under_test.draw_get_frame_state()
	queued := under_test.draw_get_state()

	// Then the frame total includes the queued batch
	testing.expect_value(t, frame.draw_count, 3)
	testing.expect_value(t, frame.vertex_count, 12)
	testing.expect_value(t, queued.draw_count, 3)
	testing.expect_value(t, queued.vertex_count, 12)
}

@(test)
draw_get_frame_state_includes_a_flushed_batch :: proc(t: ^testing.T) {
	// Given a batch that already flushed
	setup_fake_k2(1, {0, 0})
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	append(&fake_state.batch_draw_calls, k2.Draw_Call{vertex_count = 3})
	append(&fake_state.batch_draw_calls, k2.Draw_Call{vertex_count = 4})
	fake_state.current_draw_call.vertex_count = 5
	under_test.draw_flush()

	// When one new draw call is queued
	fake_state.current_draw_call.vertex_count = 2
	frame := under_test.draw_get_frame_state()
	queued := under_test.draw_get_state()

	// Then the frame total keeps the flushed batch and adds the queued one
	testing.expect_value(t, frame.draw_count, 4)
	testing.expect_value(t, frame.vertex_count, 14)
	testing.expect_value(t, queued.draw_count, 1)
	testing.expect_value(t, queued.vertex_count, 2)
}

@(test)
draw_frame_reset_clears_frame_totals_and_keeps_the_queued_batch :: proc(t: ^testing.T) {
	// Given a flushed batch and one queued draw call
	setup_fake_k2(1, {0, 0})
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	append(&fake_state.batch_draw_calls, k2.Draw_Call{vertex_count = 3})
	under_test.draw_flush()
	fake_state.current_draw_call.vertex_count = 6
	frame_before := under_test.draw_get_frame_state()
	queued_before := under_test.draw_get_state()

	// When the frame totals reset
	under_test.draw_frame_reset()
	frame_after := under_test.draw_get_frame_state()
	queued_after := under_test.draw_get_state()

	// Then the frame total holds only the queued batch and the queued state is
	// unchanged
	testing.expect_value(t, frame_before.draw_count, 2)
	testing.expect_value(t, frame_before.vertex_count, 9)
	testing.expect_value(t, frame_after.draw_count, 1)
	testing.expect_value(t, frame_after.vertex_count, 6)
	testing.expect_value(t, queued_before.draw_count, 1)
	testing.expect_value(t, queued_before.vertex_count, 6)
	testing.expect_value(t, queued_after.draw_count, 1)
	testing.expect_value(t, queued_after.vertex_count, 6)
}
