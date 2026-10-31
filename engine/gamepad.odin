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

// Returns true when a gamepad is connected in that slot.
gamepad_is_active :: proc(gamepad: Gamepad_Index) -> bool {
	return k2.is_gamepad_active(gamepad)
}

// Returns true when the button went down this frame on an active layer.
// It returns false when the layer is blocked or the gamepad was consumed.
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
	if !k2.gamepad_button_went_down(gamepad_index, gamepad_button) {
		return false
	}
	return true
}

// Returns true when the button went up this frame on an active layer.
// It returns false when the layer is blocked or the gamepad was consumed.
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
	if !k2.gamepad_button_went_up(gamepad_index, gamepad_button) {
		return false
	}
	return true
}

// Returns true when the button is held on an active layer. Held checks ignore
// consumed peripherals.
gamepad_button_is_held :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	gamepad_index: Gamepad_Index,
	gamepad_button: Gamepad_Button,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	return k2.gamepad_button_is_held(gamepad_index, gamepad_button)
}

// Returns the axis value with the deadzone applied, or 0 when the layer is
// blocked. Stick axes range from -1 to 1 and triggers from 0 to 1.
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
	return _gamepad_apply_deadzone(k2.get_gamepad_axis(gamepad_index, gamepad_axis), deadzone)
}

// Sets the strength of the left and right motors. Use a value from 0 to 1.
// The two motors can vibrate at different speeds.
gamepad_set_vibration :: proc(gamepad_index: Gamepad_Index, left: f32, right: f32) {
	k2.set_gamepad_vibration(gamepad_index, left, right)
}

@(private)
_gamepad_apply_deadzone :: proc(value: f32, deadzone: f32) -> f32 {
	if abs(value) < deadzone {
		return 0
	}
	return value
}
