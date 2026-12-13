package tests_integration

import "core:math"
import "core:slice"
import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

// A scaled fake window proves that game drawing uses one screen space in
// logical pixels. The fake platform reports the scale from setup_fake_k2, and
// karl2d divides the projection by its active content scale.

@(private)
_screen_space_vertex_position :: proc(index: int) -> k2.Vec2 {
	offset := index * 20
	bytes := fake_state.vertex_buffer_cpu[offset:offset + 8]
	floats := slice.reinterpret([]f32, bytes)
	return {floats[0], floats[1]}
}

@(test)
screen_size_is_logical_on_a_scaled_window :: proc(t: ^testing.T) {
	// Given a 1280 by 720 physical window at scale 2
	setup_fake_k2(2, {0, 0})

	// When the engine reads the window sizes
	logical := under_test.screen_get_size()
	physical := under_test.screen_get_physical_size()
	width := under_test.screen_get_width()
	height := under_test.screen_get_height()

	// Then only the physical getters keep physical pixels
	testing.expect_value(t, logical, under_test.Vec2{640, 360})
	testing.expect_value(t, physical, under_test.Vec2{1280, 720})
	testing.expect_value(t, width, 1280)
	testing.expect_value(t, height, 720)
}

@(test)
raw_full_window_rect_covers_the_logical_window :: proc(t: ^testing.T) {
	// Given a scale-2 window with a CPU vertex buffer
	setup_fake_k2(2, {0, 0})
	fake_state.vertex_buffer_cpu = make([]u8, 4096)
	defer delete(fake_state.vertex_buffer_cpu)
	fake_state.batch_draw_calls = make([dynamic]k2.Draw_Call)
	defer delete(fake_state.batch_draw_calls)
	screen := under_test.screen_get_size()

	// When a raw rectangle covers the logical screen
	under_test.shapes_draw_rectangle({0, 0, screen.x, screen.y}, under_test.COLOR_RED)

	// Then the projection divides physical pixels by the window scale
	testing.expect_value(t, k2.get_content_scale(), f32(2))

	// And the queued vertices span the logical window, not the physical one
	vertex_count := fake_state.current_draw_call.vertex_count
	testing.expect(t, vertex_count > 0, "the rectangle should queue vertices")
	minimum := k2.Vec2{math.INF_F32, math.INF_F32}
	maximum := k2.Vec2{-math.INF_F32, -math.INF_F32}
	for index in 0 ..< vertex_count {
		position := _screen_space_vertex_position(index)
		minimum.x = min(minimum.x, position.x)
		minimum.y = min(minimum.y, position.y)
		maximum.x = max(maximum.x, position.x)
		maximum.y = max(maximum.y, position.y)
	}
	testing.expectf(t, minimum.x <= 0.001 && minimum.y <= 0.001, "min was %v", minimum)
	testing.expectf(
		t,
		maximum.x >= screen.x - 0.001 && maximum.y >= screen.y - 0.001,
		"max was %v, logical screen %v",
		maximum,
		screen,
	)
}

@(test)
camera_uses_logical_pixels_on_a_scaled_window :: proc(t: ^testing.T) {
	// Given a camera centered on a scale-2 window
	setup_fake_k2(2, {0, 0})
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	under_test.camera_init(&camera, {})

	// When a world point is converted to screen space
	screen := under_test.camera_world_to_screen(camera, {10, 20})
	world := under_test.camera_screen_to_world(camera, screen)

	// Then the result is logical pixels and round-trips
	testing.expect_value(t, camera.offset, under_test.Vec2{320, 180})
	testing.expect_value(t, screen, under_test.Vec2{330, 200})
	testing.expectf(t, abs(world.x - 10) < 0.001 && abs(world.y - 20) < 0.001, "got %v", world)
}

@(test)
mouse_position_converts_to_world_in_logical_pixels :: proc(t: ^testing.T) {
	// Given a physical mouse position on a scale-2 window
	setup_fake_k2(2, {200, 100})
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	under_test.camera_init(&camera, {})

	// When the mouse is read
	logical := under_test.mouse_get_position()
	world := under_test.mouse_get_world_position(&camera)

	// Then both use logical pixels and the same camera transform
	testing.expect_value(t, logical, under_test.Vec2{100, 50})
	testing.expect_value(t, world, under_test.Vec2{-220, -130})
}

@(test)
scissor_rect_scales_logical_coordinates_to_physical :: proc(t: ^testing.T) {
	// Given a scale-2 window
	setup_fake_k2(2, {0, 0})
	defer under_test.screen_set_scissor_rect(nil)

	// When a logical scissor is set
	under_test.screen_set_scissor_rect(under_test.Rect{1, 2, 3, 4})

	// Then karl2d receives physical pixels
	physical, ok := fake_state.current_scissor.?
	testing.expect(t, ok, "the scissor should be set")
	if ok {
		testing.expect_value(t, physical, k2.Rect{2, 4, 6, 8})
	}

	// When the scissor is cleared
	under_test.screen_set_scissor_rect(nil)

	// Then it stays off
	_, still_set := fake_state.current_scissor.?
	testing.expect(t, !still_set, "nil should clear the scissor")
}

@(test)
render_texture_defaults_to_pixel_space_and_scaled_binding_restores_logical_space :: proc(
	t: ^testing.T,
) {
	// Given a scale-2 window and a render texture
	setup_fake_k2(2, {0, 0})
	fake_texture_load_ok = true
	render_texture, err := under_test.render_texture_create(1280, 720)
	defer under_test.render_texture_destroy(render_texture)
	testing.expect(t, under_test.asset_error_ok(err), "the fake should create render textures")

	// When the render texture is bound normally
	under_test.render_texture_set(render_texture)

	// Then it stays in its own pixel space
	testing.expect_value(t, k2.get_content_scale(), f32(1))

	// When it is bound with the window scale
	under_test.render_texture_set_scaled(render_texture, 2)

	// Then it shares the logical window space
	testing.expect_value(t, k2.get_content_scale(), f32(2))

	// When the window is selected again
	under_test.render_texture_set(nil)

	// Then the auto window scale returns
	testing.expect_value(t, k2.get_content_scale(), f32(2))
}
