package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

// The fake proves that skeleton_draw reaches the backend batch. It cannot prove
// what the GPU rasterizes, so a real device check stays out of the automated
// suite.

@(private)
_SKELETON_DRAW_TEST_DOCUMENT ::
	`{"version": 1, "name": "hero", "atlas": "shared/atlas.png", ` +
	`"bones": [{"name":"root","parent":-1,"offset":[0,0],"rotation":0,"scale":[1,1],"length":0}], ` +
	`"slots": [` +
	`{"part":"body","bone":0,"offset":[0,0],"rotation":0,"scale":[1,1],"z":0,"tile":{"source":[2,2,36,48],"origin":[18,24]}},` +
	`{"part":"head","bone":0,"offset":[0,0],"rotation":0,"scale":[1,1],"z":1,"tile":{"source":[40,2,20,20],"origin":[10,10]}}` +
	`], "animations": []}`

@(private)
_skeleton_draw_test_prepare :: proc() {
	setup_fake_k2(1, {0, 0})
	fake_state.current_shader = k2.Shader {
		vertex_size = 16,
	}
	fake_state.vertex_buffer_cpu = make([]u8, 4096)
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
}

@(private)
_skeleton_draw_test_cleanup :: proc() {
	delete(fake_state.vertex_buffer_cpu)
	delete(fake_state.batch_draw_calls)
	fake_state.vertex_buffer_cpu = nil
	fake_state.batch_draw_calls = nil
	fake_state.vertex_buffer_cpu_used = 0
}

@(private)
_skeleton_draw_test_load :: proc(t: ^testing.T) -> under_test.Skeleton {
	skeleton, err := under_test.skeleton_load_from_bytes(
		transmute([]byte)(string(_SKELETON_DRAW_TEST_DOCUMENT)),
	)
	testing.expectf(t, err == .None, "load failed: %s", under_test.skeleton_error_string(err))
	return skeleton
}

@(test)
skeleton_draw_queues_every_slot_in_one_batch :: proc(t: ^testing.T) {
	// Given the fake renderer has a shader and room for vertices
	_skeleton_draw_test_prepare()
	defer _skeleton_draw_test_cleanup()
	skeleton := _skeleton_draw_test_load(t)
	defer under_test.skeleton_destroy(&skeleton)
	texture := under_test.Texture {
		handle = k2.Texture_Handle{idx = 1},
		width = 64,
		height = 64,
	}

	// When the skeleton is drawn with a non-zero texture
	under_test.skeleton_draw(&skeleton, texture, {10, 20})

	// Then both slots queued six vertices each in the same draw call
	testing.expect_value(t, fake_state.vertex_buffer_cpu_used, 16 * 12)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 12)

	// When the batch flushes
	under_test.draw_flush()

	// Then the backend received one draw batch and the batch is empty
	testing.expect_value(t, fake_draw_batch_count, 1)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 0)
	testing.expect_value(t, fake_state.vertex_buffer_cpu_used, 0)
}

@(test)
skeleton_draw_skips_a_zero_size_slot :: proc(t: ^testing.T) {
	// Given a loaded skeleton whose second slot has a zero-width tile
	_skeleton_draw_test_prepare()
	defer _skeleton_draw_test_cleanup()
	skeleton := _skeleton_draw_test_load(t)
	defer under_test.skeleton_destroy(&skeleton)
	skeleton.slots[1].tile.source.w = 0
	texture := under_test.Texture {
		handle = k2.Texture_Handle{idx = 1},
		width = 64,
		height = 64,
	}

	// When the skeleton is drawn
	under_test.skeleton_draw(&skeleton, texture)

	// Then only the first slot queued vertices
	testing.expect_value(t, fake_state.vertex_buffer_cpu_used, 16 * 6)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 6)
}

@(test)
skeleton_draw_with_zero_texture_queues_nothing :: proc(t: ^testing.T) {
	// Given a loaded skeleton and the fake renderer
	_skeleton_draw_test_prepare()
	defer _skeleton_draw_test_cleanup()
	skeleton := _skeleton_draw_test_load(t)
	defer under_test.skeleton_destroy(&skeleton)

	// When it is drawn with a zero texture
	under_test.skeleton_draw(&skeleton, {})

	// Then no vertices are queued
	testing.expect_value(t, fake_state.vertex_buffer_cpu_used, 0)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 0)
}
