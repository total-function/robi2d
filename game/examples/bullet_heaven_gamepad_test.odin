#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
bullet_heaven_gamepad_move_combines_keyboard_and_stick :: proc(t: ^testing.T) {
	// Given keyboard right and gamepad down
	direction := bh_scene_move_direction({1, 0}, {0, 1})

	// Then the combined diagonal is normalized
	testing.expectf(
		t,
		abs(engine.vec_length(direction) - 1) < 0.001,
		"diagonal length: %v",
		direction,
	)
	testing.expectf(
		t,
		abs(direction.x - direction.y) < 0.001,
		"diagonal components: %v",
		direction,
	)

	// Given opposing keyboard and gamepad x input
	direction = bh_scene_move_direction({1, 0}, {-1, 0})

	// Then the inputs cancel
	testing.expect_value(t, direction.x, f32(0))
	testing.expect_value(t, direction.y, f32(0))

	// Given a partial gamepad stick input with no keys
	direction = bh_scene_move_direction({}, {0.5, 0})

	// Then the analog magnitude is kept
	testing.expect_value(t, direction.x, f32(0.5))
	testing.expect_value(t, direction.y, f32(0))
}

@(test)
bullet_heaven_gamepad_move_reads_dpad_and_stick :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a gamepad holding D-pad left
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Left})

	// When the scene combines keyboard and gamepad movement
	direction := bh_scene_move_direction({}, example_gamepad_move(&test_input.input))

	// Then the player moves left
	testing.expect_value(t, direction.x, f32(-1))
	testing.expect_value(t, direction.y, f32(0))

	// Given a diagonal left stick
	_example_gamepad_test_setup(&test_input)
	test_input.state.axes[engine.Gamepad_Axis.Left_Stick_X] = 0.8
	test_input.state.axes[engine.Gamepad_Axis.Left_Stick_Y] = -0.8
	_example_gamepad_test_current = test_input.state

	// When the scene combines keyboard and gamepad movement
	direction = bh_scene_move_direction({}, example_gamepad_move(&test_input.input))

	// Then the move is clamped to unit length
	testing.expectf(
		t,
		abs(engine.vec_length(direction) - 1) < 0.001,
		"stick diagonal length: %v",
		direction,
	)
}
