#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
stealth_gamepad_move_vector_combines_and_normalizes :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a gamepad with the left stick pushed right
	test_input: _Example_Gamepad_Test_Input
	engine.input_script_apply(&test_input.input, {})
	defer engine.input_script_clear(&test_input.input)
	_example_gamepad_test_setup(&test_input)
	test_input.state.axes[.Left_Stick_X] = 1
	_example_gamepad_test_current = test_input.state

	// When the movement vector is read
	move := _stealth_scene_move_vector(&test_input.input)

	// Then the player moves right
	testing.expect_value(t, move.x, f32(1))
	testing.expect_value(t, move.y, f32(0))

	// Given the D-pad down button held
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Down})

	// When the movement vector is read
	move = _stealth_scene_move_vector(&test_input.input)

	// Then the player moves down
	testing.expect_value(t, move.x, f32(0))
	testing.expect_value(t, move.y, f32(1))

	// Given a stick pushed partway down and the D key held
	_example_gamepad_test_setup(&test_input)
	test_input.state.axes[.Left_Stick_Y] = 0.5
	_example_gamepad_test_current = test_input.state
	engine.input_script_apply(&test_input.input, {.D})

	// When the movement vector is read
	move = _stealth_scene_move_vector(&test_input.input)

	// Then the axes add and the result is normalized
	testing.expectf(
		t,
		abs(engine.vec_length(move) - 1) < 0.001,
		"length: %v",
		engine.vec_length(move),
	)
	testing.expect(t, move.x > 0 && move.y > 0, "both inputs must contribute")
}

@(test)
stealth_gamepad_left_shoulder_resets_room_and_camera :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a lost room and a stale camera
	scene_data: Example_Scene_Data = Stealth_Scene_Data{}
	scene := &scene_data.(Stealth_Scene_Data)
	stealth_world_init(&scene.world, context.allocator)
	defer stealth_world_destroy(&scene.world)
	_stealth_scene_restart(scene)
	scene.world.player_position = {500, 500}
	scene.world.state = .Lost
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	state.camera.mode = .Follow
	state.camera.zoom = 3
	state.camera.rotation = 1
	state.camera.target = {40, 90}

	// When the left shoulder goes down
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	state.input_manager = test_input.input
	stealth_scene_update(&scene_data, &game_data, state)

	// Then the room resets and the camera returns to its fixed view
	testing.expect_value(t, scene.world.state, Stealth_State.Playing)
	testing.expect_value(
		t,
		scene.world.player_position,
		stealth_world_tile_center(STEALTH_START_TILE),
	)
	expected_camera: engine.Camera
	_stealth_scene_update_camera(&expected_camera)
	testing.expect_value(t, state.camera.mode, engine.Camera_Mode.Static)
	testing.expect_value(t, state.camera.rotation, f32(0))
	testing.expect_value(t, state.camera.zoom, expected_camera.zoom)
	testing.expect_value(t, state.camera.target, expected_camera.target)
}
