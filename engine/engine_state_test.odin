#+build !js
package engine

import "../vendor/karl2d"
import "core:math"
import "core:testing"

// _engine_state_test_runtime keeps the fake karl2d state alive for the test
// process. The update test needs a timing state, not a window or a device.
@(private)
_engine_state_test_runtime: karl2d.State

@(test)
engine_state_update_zero_value_needs_no_device :: proc(t: ^testing.T) {
	// Given a zero-value engine state and a timing state without a window
	karl2d.set_internal_state(&_engine_state_test_runtime)
	engine_state := new(Engine_State)
	defer free(engine_state)

	// When
	engine_state_update(engine_state)

	// Then the update completes and copies the zero timing values
	testing.expect_value(t, engine_state.time.delta, f32(0))
	testing.expect_value(t, engine_state.time.elapsed, f64(0))
}

@(test)
mouse_get_world_position_uses_the_camera :: proc(t: ^testing.T) {
	// Given a rotated and zoomed camera
	karl2d.set_internal_state(&_engine_state_test_runtime)
	camera := DEFAULT_CAMERA
	camera.target = {100, 50}
	camera.zoom = 2
	camera.rotation = 0.4
	camera.offset = {640, 360}
	camera.camera_scale = 1

	// When the mouse is converted with that camera
	got := mouse_get_world_position(&camera)
	want := camera_screen_to_world(camera, mouse_get_physical_position())

	// Then the result follows the same camera transform
	testing.expect(t, math.abs(got.x - want.x) < 0.01 && math.abs(got.y - want.y) < 0.01)
}
