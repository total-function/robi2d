package engine

import "../vendor/karl2d"
import "core:math"
import "core:testing"

// _engine_state_test_runtime keeps the fake karl2d state alive for the test
// process. The update test needs a timing state, not a window or a device.
@(private)
_engine_state_test_runtime: karl2d.State

@(test)
engine_state_user_data_round_trips :: proc(t: ^testing.T) {
	// Given caller-owned data and a zero-value engine state
	caller_data := 42
	engine_state := new(Engine_State)
	defer free(engine_state)

	// When the game stores its pointer
	engine_state.user_data = &caller_data

	// Then the same pointer and value come back
	returned := (^int)(engine_state.user_data)
	testing.expect(t, returned == &caller_data, "user_data should keep the caller pointer")
	testing.expect_value(t, returned^, 42)
}

@(test)
engine_state_update_zero_value_needs_no_device :: proc(t: ^testing.T) {
	// Given a zero-value engine state and a timing state without a window
	karl2d.set_internal_state(&_engine_state_test_runtime)
	engine_state := new(Engine_State)
	defer free(engine_state)

	// When
	engine_state_update(engine_state)

	// Then the update completes and copies the zero timing and mouse values
	testing.expect_value(t, engine_state.delta_time, f32(0))
	testing.expect_value(t, engine_state.elapsed_time, f64(0))
	testing.expect_value(t, engine_state.mouse_screen_position, Vec2{})
	testing.expect_value(t, engine_state.mouse_world_position, Vec2{})
}

@(test)
engine_state_update_mouse_uses_the_current_camera :: proc(t: ^testing.T) {
	// Given a rotated and zoomed camera that points at a world position
	camera := DEFAULT_CAMERA
	camera.target = {100, 50}
	camera.zoom = 2
	camera.rotation = 0.4
	camera.offset = {640, 360}
	camera.camera_scale = 1
	world_position := Vec2{140, 70}
	screen_position := camera_world_to_screen(camera, world_position)
	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.camera = camera
	engine_state.mouse_screen_position = screen_position

	// When
	engine_state_update_mouse(engine_state)

	// Then the conversion inverts the same camera transform
	testing.expect(
		t,
		math.abs(engine_state.mouse_world_position.x - world_position.x) < 0.01 &&
		math.abs(engine_state.mouse_world_position.y - world_position.y) < 0.01,
	)
}
