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

	// Then the active scale is the window scale. The projection divide itself is
	// checked in projection_divides_the_window_by_the_content_scale.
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

@(private)
_screen_space_vertex_bounds :: proc(
	first: int,
	count: int,
) -> (
	minimum: k2.Vec2,
	maximum: k2.Vec2,
) {
	minimum = {math.INF_F32, math.INF_F32}
	maximum = {-math.INF_F32, -math.INF_F32}
	for index in first ..< first + count {
		position := _screen_space_vertex_position(index)
		minimum.x = min(minimum.x, position.x)
		minimum.y = min(minimum.y, position.y)
		maximum.x = max(maximum.x, position.x)
		maximum.y = max(maximum.y, position.y)
	}
	return minimum, maximum
}

@(test)
projection_divides_the_window_by_the_content_scale :: proc(t: ^testing.T) {
	// Given a camera on a scale-2 window
	setup_fake_k2(2, {0, 0})
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	under_test.camera_init(&camera, {})

	// When the camera rebuilds the projection
	under_test.camera_begin(camera)
	defer under_test.camera_end()
	projection := k2.get_projection_matrix()

	// Then the logical 640 by 360 window fills the physical target
	want_x := f32(2) / f32(640)
	want_y := f32(-2) / f32(360)
	testing.expectf(
		t,
		abs(projection[0, 0] - want_x) < 0.00001,
		"projection x scale was %v, want %v",
		projection[0, 0],
		want_x,
	)
	testing.expectf(
		t,
		abs(projection[1, 1] - want_y) < 0.00001,
		"projection y scale was %v, want %v",
		projection[1, 1],
		want_y,
	)
}

@(test)
mouse_delta_is_logical_and_camera_drag_uses_it :: proc(t: ^testing.T) {
	// Given a scale-2 window with a physical drag delta and a held left button
	setup_fake_k2(2, {0, 0})
	fake_state.mouse_delta = {40, 20}
	fake_state.mouse_button_is_held[.Left] = true
	camera := under_test.DEFAULT_CAMERA
	camera.mode = .Interactive
	camera.target = {0, 0}
	camera.zoom = 1
	camera.offset = {320, 180}
	engine_state := new(under_test.Engine_State)
	defer free(engine_state)

	// When the mouse delta is read and the camera drags
	delta := under_test.mouse_get_delta()
	under_test.camera_update(&camera, engine_state)

	// Then the delta is logical and the drag moves half the physical distance
	testing.expect_value(t, delta, under_test.Vec2{20, 10})
	testing.expect_value(t, camera.target, under_test.Vec2{-20, -10})
}

@(test)
event_positions_are_logical_on_a_scaled_window :: proc(t: ^testing.T) {
	// Given physical mouse, touch, and resize events on a scale-2 window
	setup_fake_k2(2, {0, 0})
	append(&fake_state.events, k2.Event_Mouse_Move{position = {200, 100}})
	append(&fake_state.events, k2.Event_Mouse_Teleported{position = {20, 40}})
	append(&fake_state.events, k2.Event_Touch_Went_Down{id = 4, position = {100, 60}})
	append(&fake_state.events, k2.Event_Screen_Resize{width = 1280, height = 720})
	append(
		&fake_state.events,
		k2.Event_Window_Scale_Changed{scale = 2, screen_width = 1280, screen_height = 720},
	)
	defer delete(fake_state.events)

	// When the engine reads the events
	events := under_test.event_get_events()
	testing.expect_value(t, len(events), 5)

	// Then positions and sizes are logical and karl2d's list is unchanged
	#partial switch event in events[0] {
	case under_test.Event_Mouse_Move:
		testing.expect_value(t, event.position, k2.Vec2{100, 50})
	}
	#partial switch event in events[1] {
	case under_test.Event_Mouse_Teleported:
		testing.expect_value(t, event.position, k2.Vec2{10, 20})
	}
	#partial switch event in events[2] {
	case under_test.Event_Touch_Went_Down:
		testing.expect_value(t, event.position, k2.Vec2{50, 30})
	}
	#partial switch event in events[3] {
	case under_test.Event_Screen_Resize:
		testing.expect_value(t, event.width, 640)
		testing.expect_value(t, event.height, 360)
	}
	#partial switch event in events[4] {
	case under_test.Event_Window_Scale_Changed:
		testing.expect_value(t, event.screen_width, 640)
		testing.expect_value(t, event.screen_height, 360)
	}
	#partial switch event in fake_state.events[0] {
	case k2.Event_Mouse_Move:
		testing.expect_value(t, event.position, k2.Vec2{200, 100})
	}
}

@(test)
invalid_render_texture_leaves_the_window_content_scale :: proc(t: ^testing.T) {
	// Given a scale-2 window and a zero render texture
	setup_fake_k2(2, {0, 0})
	zero: under_test.Render_Texture
	defer under_test.screen_set_scissor_rect(nil)

	// When an invalid target is bound both ways
	under_test.render_texture_set(zero)
	under_test.render_texture_set_scaled(zero, 1)

	// Then the window scale is still active
	testing.expect_value(t, k2.get_content_scale(), f32(2))
	under_test.screen_set_scissor_rect(under_test.Rect{1, 2, 3, 4})
	physical, ok := fake_state.current_scissor.?
	testing.expect(t, ok, "the scissor should be set")
	if ok {
		testing.expect_value(t, physical, k2.Rect{2, 4, 6, 8})
	}
}

@(test)
runtime_state_reset_restores_the_window_content_scale :: proc(t: ^testing.T) {
	// Given a scaled render texture bound on a scale-2 window
	setup_fake_k2(2, {0, 0})
	fake_texture_load_ok = true
	render_texture, err := under_test.render_texture_create(1280, 720)
	defer under_test.render_texture_destroy(render_texture)
	testing.expect(t, under_test.asset_error_ok(err), "the fake should create render textures")
	under_test.render_texture_set_scaled(render_texture, 1)
	testing.expect_value(t, k2.get_content_scale(), f32(1))

	// When the runtime state is restored for a hot reload
	under_test.engine_set_runtime_state(&fake_state)
	defer under_test.screen_set_scissor_rect(nil)

	// Then karl2d and the engine both return to the window scale
	testing.expect_value(t, k2.get_content_scale(), f32(2))
	under_test.screen_set_scissor_rect(under_test.Rect{1, 2, 3, 4})
	physical, ok := fake_state.current_scissor.?
	testing.expect(t, ok, "the scissor should be set")
	if ok {
		testing.expect_value(t, physical, k2.Rect{2, 4, 6, 8})
	}
}
