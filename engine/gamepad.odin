package engine

import k2 "../vendor/karl2d"

// A gamepad slot index. Valid values are 0 to `GAMEPAD_MAX_COUNT - 1`.
Gamepad_Index :: k2.Gamepad_Index
// A gamepad axis such as a stick or trigger. Values come from the karl2d enum.
Gamepad_Axis :: k2.Gamepad_Axis
// A gamepad button. Values come from the karl2d enum.
Gamepad_Button :: k2.Gamepad_Button

// The gamepad axis deadzone used when a caller does not pass one. Axis values
// below this magnitude read as 0.
GAMEPAD_DEFAULT_DEADZONE :: 0.2
// The number of gamepad slots the engine tracks. It matches karl2d.
GAMEPAD_MAX_COUNT :: k2.MAX_GAMEPADS

// Gamepad_Backend replaces the karl2d gamepad calls. The SDL3 package installs
// one on desktop to get hotplug and a second gamepad source. A nil callback
// falls back to karl2d.
Gamepad_Backend :: struct {
	is_connected:     proc(gamepad: Gamepad_Index) -> bool,
	has_events:       proc() -> bool,
	button_went_down: proc(gamepad: Gamepad_Index, button: Gamepad_Button) -> bool,
	button_went_up:   proc(gamepad: Gamepad_Index, button: Gamepad_Button) -> bool,
	button_is_held:   proc(gamepad: Gamepad_Index, button: Gamepad_Button) -> bool,
	get_axis:         proc(gamepad: Gamepad_Index, axis: Gamepad_Axis) -> f32,
	capture_button:   proc() -> (gamepad: Gamepad_Index, button: Gamepad_Button, found: bool),
	set_vibration:    proc(gamepad: Gamepad_Index, left: f32, right: f32),
}

// gamepad_has_events reports whether the installed backend saw a gamepad edge
// this frame. It lets a backend feed the input layer without adding events to
// the common Event type.
gamepad_has_events :: proc() -> bool {
	if _gamepad_backend.has_events == nil {
		return false
	}
	return _gamepad_backend.has_events()
}

@(private)
_gamepad_backend: Gamepad_Backend

// gamepad_set_backend installs a custom gamepad source. Pass a zero
// Gamepad_Backend to return to karl2d.
gamepad_set_backend :: proc(backend: Gamepad_Backend) {
	_gamepad_backend = backend
}

// gamepad_is_active returns true when the gamepad is connected. It uses the
// installed backend, or karl2d when no backend is installed.
gamepad_is_active :: proc(gamepad: Gamepad_Index) -> bool {
	if gamepad < 0 || gamepad >= GAMEPAD_MAX_COUNT {
		return false
	}
	if _gamepad_backend.is_connected != nil {
		return _gamepad_backend.is_connected(gamepad)
	}
	return k2.is_gamepad_active(gamepad)
}

// gamepad_button_went_down returns true when the button went down this frame on
// an active layer. It returns false when the layer is blocked or the gamepad
// events were consumed.
gamepad_button_went_down :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	gamepad_index: Gamepad_Index,
	gamepad_button: Gamepad_Button,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if !input_has_peripheral_event_to_process(input_manager^, .Gamepad) {
		return false
	}
	if _gamepad_backend.button_went_down != nil {
		return _gamepad_backend.button_went_down(gamepad_index, gamepad_button)
	}
	return k2.gamepad_button_went_down(gamepad_index, gamepad_button)
}

// gamepad_button_went_up returns true when the button went up this frame on an
// active layer. It returns false when the layer is blocked or the gamepad
// events were consumed.
gamepad_button_went_up :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	gamepad_index: Gamepad_Index,
	gamepad_button: Gamepad_Button,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if !input_has_peripheral_event_to_process(input_manager^, .Gamepad) {
		return false
	}
	if _gamepad_backend.button_went_up != nil {
		return _gamepad_backend.button_went_up(gamepad_index, gamepad_button)
	}
	return k2.gamepad_button_went_up(gamepad_index, gamepad_button)
}

// gamepad_button_is_held returns true when the button is held on an active
// layer. Held checks ignore consumed peripherals.
gamepad_button_is_held :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	gamepad_index: Gamepad_Index,
	gamepad_button: Gamepad_Button,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if _gamepad_backend.button_is_held != nil {
		return _gamepad_backend.button_is_held(gamepad_index, gamepad_button)
	}
	return k2.gamepad_button_is_held(gamepad_index, gamepad_button)
}

// gamepad_get_axis returns the axis value with the deadzone applied, or 0 when
// the layer is blocked. Stick axes range from -1 to 1 and triggers from 0 to 1.
gamepad_get_axis :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	gamepad_index: Gamepad_Index,
	gamepad_axis: Gamepad_Axis,
	deadzone: f32 = GAMEPAD_DEFAULT_DEADZONE,
) -> f32 {
	if !input_is_layer_active(input_manager^, input_layer) {
		return 0
	}
	value: f32
	if _gamepad_backend.get_axis != nil {
		value = _gamepad_backend.get_axis(gamepad_index, gamepad_axis)
	} else {
		value = k2.get_gamepad_axis(gamepad_index, gamepad_axis)
	}
	return _gamepad_apply_deadzone(value, deadzone)
}

// gamepad_set_vibration sets the strength of the left and right motors. Use a
// value from 0 to 1. The two motors can vibrate at different speeds.
gamepad_set_vibration :: proc(gamepad_index: Gamepad_Index, left: f32, right: f32) {
	if _gamepad_backend.set_vibration != nil {
		_gamepad_backend.set_vibration(gamepad_index, left, right)
		return
	}
	k2.set_gamepad_vibration(gamepad_index, left, right)
}

@(private)
_gamepad_apply_deadzone :: proc(value: f32, deadzone: f32) -> f32 {
	if abs(value) < deadzone {
		return 0
	}
	return value
}
