package engine

import k2 "../vendor/karl2d"

Gamepad_Index :: k2.Gamepad_Index
Gamepad_Axis :: k2.Gamepad_Axis
Gamepad_Button :: k2.Gamepad_Button

GAMEPAD_DEFAULT_DEADZONE :: 0.2
GAMEPAD_MAX_COUNT :: k2.MAX_GAMEPADS

gamepad_is_active :: proc(gamepad: Gamepad_Index) -> bool {
	return k2.is_gamepad_active(gamepad)
}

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
