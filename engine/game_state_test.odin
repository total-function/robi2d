package engine

import "core:math"
import "core:testing"

@(test)
game_state_update_mouse_uses_the_current_camera :: proc(t: ^testing.T) {
	// Given a rotated and zoomed camera that points at a world position
	camera := DEFAULT_CAMERA
	camera.target = {100, 50}
	camera.zoom = 2
	camera.rotation = 0.4
	camera.offset = {640, 360}
	camera.camera_scale = 1
	world_position := Vec2{140, 70}
	screen_position := camera_world_to_screen(camera, world_position)
	game_state := new(Game_State)
	defer free(game_state)
	game_state.camera = camera
	game_state.mouse_screen_position = screen_position

	// When
	game_state_update_mouse(game_state)

	// Then the conversion inverts the same camera transform
	testing.expect(
		t,
		math.abs(game_state.mouse_world_position.x - world_position.x) < 0.01 &&
		math.abs(game_state.mouse_world_position.y - world_position.y) < 0.01,
	)
}
