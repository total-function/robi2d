#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
colony_scene_gamepad_action_maps_buttons :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a gamepad with no button pressed
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input)
	// When the action is read
	// Then it is None
	testing.expect_value(
		t,
		_colony_scene_gamepad_action(&test_input.input),
		Colony_Gamepad_Action.None,
	)

	// Given LB is pressed
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	// When the action is read
	// Then it resets
	testing.expect_value(
		t,
		_colony_scene_gamepad_action(&test_input.input),
		Colony_Gamepad_Action.Reset,
	)

	// Given X is pressed
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Left},
	)
	// When the action is read
	// Then it saves
	testing.expect_value(
		t,
		_colony_scene_gamepad_action(&test_input.input),
		Colony_Gamepad_Action.Save,
	)

	// Given B is pressed
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Right},
	)
	// When the action is read
	// Then it loads
	testing.expect_value(
		t,
		_colony_scene_gamepad_action(&test_input.input),
		Colony_Gamepad_Action.Load,
	)
}

@(test)
colony_scene_gamepad_reset_restores_the_starting_colony :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a colony that has moved away from its starting state
	scene_data: Example_Scene_Data = Colony_Scene_Data{}
	game_data: Example_Data
	colony_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Colony_Scene_Data)
	scene.world.day = 4
	scene.world.food = 1
	scene.world.loose_wood = 0
	scene.world.build_complete = true
	scene.last_jobs[0] = .Farm
	scene.message = "later"

	// When LB is pressed
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	_colony_scene_handle_input(scene, &game_data, &test_input.input)

	// Then the colony returns to its starting state
	testing.expect_value(t, scene.world.day, 1)
	testing.expect_value(t, scene.world.food, COLONY_START_FOOD)
	testing.expect_value(t, scene.world.loose_wood, 4)
	testing.expect_value(t, scene.world.build_complete, false)
	testing.expect_value(t, scene.last_jobs[0], Colony_Job.Idle)
	testing.expect_value(t, scene.message, "Colony reset.")
}
