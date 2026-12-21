#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
physics_puzzle_gamepad_move_axis_combines_inputs_and_clamps :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a stick pushed left, D-pad left held, and the A key held
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Left})
	test_input.state.axes[.Left_Stick_X] = -1
	_example_gamepad_test_current = test_input.state
	engine.input_script_apply(&test_input.input, {.A})
	defer engine.input_script_clear(&test_input.input)

	// When the crane axis is read
	move_axis := _physics_puzzle_scene_move_axis(&test_input.input)

	// Then the combined axis is clamped to -1
	testing.expect_value(t, move_axis, f32(-1))

	// Given the D key held and the stick pushed partway right
	engine.input_script_apply(&test_input.input, {.D})
	_example_gamepad_test_setup(&test_input)
	test_input.state.axes[.Left_Stick_X] = 0.6
	_example_gamepad_test_current = test_input.state

	// When the crane axis is read
	move_axis = _physics_puzzle_scene_move_axis(&test_input.input)

	// Then the combined axis is clamped to 1
	testing.expect_value(t, move_axis, f32(1))

	// Given only D-pad left held
	engine.input_script_apply(&test_input.input, {})
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Left})

	// When the crane axis is read
	move_axis = _physics_puzzle_scene_move_axis(&test_input.input)

	// Then the crane moves left at full speed
	testing.expect_value(t, move_axis, f32(-1))
}

@(test)
physics_puzzle_gamepad_buttons_release_reset_and_camera :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a fresh physics puzzle scene and a stale camera
	scene_data: Example_Scene_Data = Physics_Puzzle_Scene_Data{}
	game_data: Example_Data
	physics_puzzle_scene_init(&scene_data, &game_data, context.allocator)
	defer physics_puzzle_scene_destroy(&scene_data, &game_data)
	scene := &scene_data.(Physics_Puzzle_Scene_Data)
	camera := engine.DEFAULT_CAMERA
	camera.mode = .Follow
	camera.zoom = 3
	camera.rotation = 1
	camera.target = {40, 90}
	test_input: _Example_Gamepad_Test_Input

	// When the camera update runs
	_physics_puzzle_scene_update_camera(&camera)

	// Then the camera returns to its fixed view
	testing.expect_value(t, camera.mode, engine.Camera_Mode.Static)
	testing.expect_value(t, camera.zoom, f32(1))
	testing.expect_value(t, camera.rotation, f32(0))
	testing.expect_value(t, camera.target, PHYSICS_PUZZLE_CAMERA_TARGET)

	// When the south face button goes down
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Down},
	)
	testing.expect(t, _physics_puzzle_scene_release_pressed(&test_input.input))
	testing.expect(t, physics_puzzle_world_release(&scene.world))
	testing.expect_value(t, scene.world.released, true)

	// When the left shoulder goes down
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	testing.expect(t, _physics_puzzle_scene_reset_pressed(&test_input.input))
	physics_puzzle_scene_reset(scene)

	// Then the puzzle resets to the start
	testing.expect_value(t, scene.world.released, false)
	testing.expect_value(t, scene.world.anchor, PHYSICS_PUZZLE_ANCHOR_START)

	// Given the keyboard Space key pressed and no gamepad buttons
	_example_gamepad_test_setup(&test_input)
	engine.input_script_apply(&test_input.input, {}, pressed = {.Space})
	defer engine.input_script_clear(&test_input.input)

	// When the release check runs
	// Then the keyboard release still works
	testing.expect(t, _physics_puzzle_scene_release_pressed(&test_input.input))
}
