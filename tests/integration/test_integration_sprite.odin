package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

@(test)
sprite_draw_queues_vertices_and_flushes_with_the_fake :: proc(t: ^testing.T) {
	// Given the fake renderer has a shader and room for vertices
	setup_fake_k2(1, {0, 0})
	fake_state.current_shader = k2.Shader {
		vertex_size = 16,
	}
	fake_state.vertex_buffer_cpu = make([]u8, 4096)
	defer delete(fake_state.vertex_buffer_cpu)
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	sprite := under_test.Sprite {
		texture = under_test.Texture{handle = k2.Texture_Handle{idx = 1}, width = 8, height = 8},
		source = {0, 0, 8, 8},
	}

	// When the sprite is drawn
	under_test.sprite_draw(sprite, {10, 20}, 2)

	// Then six vertices were queued
	testing.expect_value(t, fake_state.vertex_buffer_cpu_used, 16 * 6)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 6)

	// When the batch is flushed
	under_test.draw_flush()

	// Then the backend received one draw call and the batch is empty
	testing.expect_value(t, fake_draw_batch_count, 1)
	testing.expect_value(t, fake_state.current_draw_call.vertex_count, 0)
	testing.expect_value(t, fake_state.vertex_buffer_cpu_used, 0)
}
