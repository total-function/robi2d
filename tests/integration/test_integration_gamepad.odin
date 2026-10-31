package tests_integration

import "core:testing"

import under_test "../../engine"

@(private)
_gamepad_test_connected :: proc(gamepad: under_test.Gamepad_Index) -> bool {
	return gamepad == 1
}

@(private)
_gamepad_test_has_events :: proc() -> bool {
	return true
}

@(private)
_gamepad_test_button_down :: proc(
	gamepad: under_test.Gamepad_Index,
	button: under_test.Gamepad_Button,
) -> bool {
	return gamepad == 0 && button == .Right_Face_Down
}

@(private)
_gamepad_test_button_up :: proc(
	gamepad: under_test.Gamepad_Index,
	button: under_test.Gamepad_Button,
) -> bool {
	return gamepad == 0 && button == .Right_Face_Up
}

@(private)
_gamepad_test_button_held :: proc(
	gamepad: under_test.Gamepad_Index,
	button: under_test.Gamepad_Button,
) -> bool {
	return gamepad == 0 && button == .Left_Shoulder
}

@(private)
_gamepad_test_axis :: proc(
	gamepad: under_test.Gamepad_Index,
	axis: under_test.Gamepad_Axis,
) -> f32 {
	if gamepad == 0 && axis == .Left_Stick_X {
		return 0.5
	}
	return 0
}

@(private)
_gamepad_test_capture :: proc() -> (
	gamepad: under_test.Gamepad_Index,
	button: under_test.Gamepad_Button,
	found: bool,
) {
	return 2, .Middle_Face_Right, true
}

@(private)
_gamepad_test_vibration: f32

@(private)
_gamepad_test_set_vibration :: proc(
	gamepad: under_test.Gamepad_Index,
	left: f32,
	right: f32,
) {
	_gamepad_test_vibration = left + right
}

@(private)
_gamepad_test_install_backend :: proc() {
	under_test.gamepad_set_backend(
		under_test.Gamepad_Backend {
			is_connected = _gamepad_test_connected,
			has_events = _gamepad_test_has_events,
			button_went_down = _gamepad_test_button_down,
			button_went_up = _gamepad_test_button_up,
			button_is_held = _gamepad_test_button_held,
			get_axis = _gamepad_test_axis,
			capture_button = _gamepad_test_capture,
			set_vibration = _gamepad_test_set_vibration,
		},
	)
}

@(test)
gamepad_backend_reports_connection_and_count :: proc(t: ^testing.T) {
	// Given a backend with one connected gamepad
	_gamepad_test_install_backend()
	defer under_test.gamepad_set_backend({})

	// When/Then
	testing.expect_value(t, under_test.input_gamepad_connected(1), true)
	testing.expect_value(t, under_test.input_gamepad_connected(0), false)
	testing.expect_value(t, under_test.input_gamepad_count(), 1)
}

@(test)
gamepad_backend_answers_button_axis_and_vibration_queries :: proc(t: ^testing.T) {
	// Given a backend and a manager that saw a gamepad event
	_gamepad_test_install_backend()
	defer under_test.gamepad_set_backend({})
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Gamepad}

	// When/Then
	testing.expect(
		t,
		under_test.gamepad_button_went_down(
			&input_manager,
			.Gameplay,
			0,
			.Right_Face_Down,
		),
	)
	testing.expect(
		t,
		under_test.gamepad_button_went_up(&input_manager, .Gameplay, 0, .Right_Face_Up),
	)
	testing.expect(
		t,
		under_test.gamepad_button_is_held(&input_manager, .Gameplay, 0, .Left_Shoulder),
	)
	testing.expect_value(
		t,
		under_test.gamepad_get_axis(&input_manager, .Gameplay, 0, .Left_Stick_X),
		f32(0.5),
	)
	under_test.gamepad_set_vibration(0, 0.25, 0.5)
	testing.expect_value(t, _gamepad_test_vibration, f32(0.75))
}

@(test)
gamepad_backend_feeds_capture_and_event_flag :: proc(t: ^testing.T) {
	// Given a backend with a captured button
	_gamepad_test_install_backend()
	defer under_test.gamepad_set_backend({})
	input_manager: under_test.Input_Manager

	// When
	binding, captured := under_test.input_capture_binding(&input_manager)

	// Then the gamepad backend supplies the button without a karl2d event
	testing.expect_value(t, captured, true)
	testing.expect_value(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad),
		false,
	)
	#partial switch gamepad_binding in binding {
	case under_test.Input_Gamepad_Button_Binding:
		testing.expect_value(t, gamepad_binding.gamepad, 2)
		testing.expect_value(t, gamepad_binding.button, under_test.Gamepad_Button.Middle_Face_Right)
	case:
		testing.expect(t, false, "expected a gamepad button binding")
	}

	testing.expect_value(t, under_test.gamepad_has_events(), true)
}
