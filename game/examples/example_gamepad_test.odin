#+build !js
package game

import "../../engine"
import "core:sync"
import "core:testing"

@(private)
_Example_Gamepad_Test_Pad :: struct {
	connected:  bool,
	has_events: bool,
	went_down:  [engine.Gamepad_Button]bool,
	went_up:    [engine.Gamepad_Button]bool,
	held:       [engine.Gamepad_Button]bool,
	axes:       [engine.Gamepad_Axis]f32,
}

@(private)
_Example_Gamepad_Test_Input :: struct {
	input: engine.Input_Manager,
	state: _Example_Gamepad_Test_Pad,
}

@(private)
_example_gamepad_test_is_connected :: proc(gamepad: engine.Gamepad_Index) -> bool {
	return gamepad == 0 && _example_gamepad_test_current.connected
}

@(private)
_example_gamepad_test_has_events :: proc() -> bool {
	return _example_gamepad_test_current.has_events
}

@(private)
_example_gamepad_test_button_went_down :: proc(
	gamepad: engine.Gamepad_Index,
	button: engine.Gamepad_Button,
) -> bool {
	return gamepad == 0 && _example_gamepad_test_current.went_down[button]
}

@(private)
_example_gamepad_test_button_went_up :: proc(
	gamepad: engine.Gamepad_Index,
	button: engine.Gamepad_Button,
) -> bool {
	return gamepad == 0 && _example_gamepad_test_current.went_up[button]
}

@(private)
_example_gamepad_test_button_is_held :: proc(
	gamepad: engine.Gamepad_Index,
	button: engine.Gamepad_Button,
) -> bool {
	return gamepad == 0 && _example_gamepad_test_current.held[button]
}

@(private)
_example_gamepad_test_get_axis :: proc(
	gamepad: engine.Gamepad_Index,
	axis: engine.Gamepad_Axis,
) -> f32 {
	if gamepad != 0 {
		return 0
	}
	return _example_gamepad_test_current.axes[axis]
}

@(private, thread_local)
_example_gamepad_test_current: _Example_Gamepad_Test_Pad

@(private)
_example_gamepad_test_mutex: sync.Mutex

@(private)
_example_gamepad_test_lock :: proc() {
	sync.mutex_lock(&_example_gamepad_test_mutex)
}

@(private)
_example_gamepad_test_unlock :: proc() {
	engine.gamepad_set_backend({})
	sync.mutex_unlock(&_example_gamepad_test_mutex)
}

@(private)
_example_gamepad_test_install :: proc() {
	engine.gamepad_set_backend(
		{
			is_connected = _example_gamepad_test_is_connected,
			has_events = _example_gamepad_test_has_events,
			button_went_down = _example_gamepad_test_button_went_down,
			button_went_up = _example_gamepad_test_button_went_up,
			button_is_held = _example_gamepad_test_button_is_held,
			get_axis = _example_gamepad_test_get_axis,
		},
	)
}

@(private)
_example_gamepad_test_setup :: proc(
	test_input: ^_Example_Gamepad_Test_Input,
	buttons_held: []engine.Gamepad_Button = nil,
	buttons_down: []engine.Gamepad_Button = nil,
	buttons_up: []engine.Gamepad_Button = nil,
) {
	_example_gamepad_test_install()
	test_input.state = {
		connected  = true,
		has_events = true,
	}
	for button in buttons_held {
		test_input.state.held[button] = true
	}
	for button in buttons_down {
		test_input.state.went_down[button] = true
	}
	for button in buttons_up {
		test_input.state.went_up[button] = true
	}
	_example_gamepad_test_current = test_input.state
	test_input.input.peripheral_events_to_process = {.Gamepad}
}

@(test)
example_gamepad_move_reads_stick_and_dpad_and_clamps_diagonals :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a gamepad with diagonal stick input
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input)
	test_input.state.axes[.Left_Stick_X] = 0.8
	test_input.state.axes[.Left_Stick_Y] = -0.8
	_example_gamepad_test_current = test_input.state

	// When the move vector is read
	move := example_gamepad_move(&test_input.input)

	// Then it is normalized so diagonal movement is not faster
	testing.expectf(t, abs(engine.vec_length(move) - 1) < 0.001, "length: %v", move)

	// Given only the D-pad right button is held
	_example_gamepad_test_setup(
		&test_input,
		buttons_held = {engine.Gamepad_Button.Left_Face_Right},
	)

	// When the move vector is read
	move = example_gamepad_move(&test_input.input)

	// Then it returns one step on x
	testing.expect_value(t, move.x, f32(1))
	testing.expect_value(t, move.y, f32(0))
}

@(test)
example_gamepad_nav_presses_edges_and_repeats_held_directions :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a held D-pad direction
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Down})
	nav: Example_Gamepad_Nav

	// When nav updates for the first time
	dx, dy := example_gamepad_nav_update(&nav, &test_input.input, 1.0 / 60.0)
	// Then it returns one step immediately
	testing.expect_value(t, dx, i32(0))
	testing.expect_value(t, dy, i32(1))

	// When the direction stays held before the repeat delay
	dx, dy = example_gamepad_nav_update(&nav, &test_input.input, 0.1)
	// Then it does not repeat yet
	testing.expect_value(t, dx, i32(0))
	testing.expect_value(t, dy, i32(0))

	// When the repeat delay passes
	dx, dy = example_gamepad_nav_update(&nav, &test_input.input, EXAMPLE_GAMEPAD_REPEAT_DELAY)
	// Then it repeats once
	testing.expect_value(t, dx, i32(0))
	testing.expect_value(t, dy, i32(1))

	// When the direction is released
	_example_gamepad_test_setup(&test_input)
	dx, dy = example_gamepad_nav_update(&nav, &test_input.input, 1.0 / 60.0)
	// Then nav resets and no step is returned
	testing.expect_value(t, dx, i32(0))
	testing.expect_value(t, dy, i32(0))
	testing.expect_value(t, nav.dy, i32(0))
}

@(test)
example_gamepad_buttons_use_gameplay_layer_and_edge_events :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a fresh gamepad button press
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Down},
	)

	// When the button edge is read
	pressed := example_gamepad_button_went_down(
		&test_input.input,
		engine.Gamepad_Button.Right_Face_Down,
	)
	// Then it reports the press
	testing.expect(t, pressed, "expected the button press")

	// When the Gameplay layer is blocked
	engine.input_block_layers(&test_input.input, {.Gameplay})
	// Then edge and axis reads stop
	pressed = example_gamepad_button_went_down(
		&test_input.input,
		engine.Gamepad_Button.Right_Face_Down,
	)
	testing.expect(t, !pressed, "expected a blocked layer to ignore input")
	testing.expect_value(
		t,
		example_gamepad_axis(&test_input.input, engine.Gamepad_Axis.Left_Stick_X),
		f32(0),
	)
}
