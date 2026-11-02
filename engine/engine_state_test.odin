package engine

import "core:math"
import "core:testing"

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
