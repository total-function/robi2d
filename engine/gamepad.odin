package engine

import k2 "../vendor/karl2d"

Gamepad_Index :: k2.Gamepad_Index
Gamepad_Axis :: k2.Gamepad_Axis
Gamepad_Button :: k2.Gamepad_Button

gamepad_is_active :: proc(gamepad: Gamepad_Index) -> bool {
	return k2.is_gamepad_active(gamepad)
}

gamepad_button_went_down :: proc(gamepad: Gamepad_Index, button: Gamepad_Button) -> bool {
	return k2.gamepad_button_went_down(gamepad, button)
}

gamepad_button_went_up :: proc(gamepad: Gamepad_Index, button: Gamepad_Button) -> bool {
	return k2.gamepad_button_went_up(gamepad, button)
}

gamepad_button_is_held :: proc(gamepad: Gamepad_Index, button: Gamepad_Button) -> bool {
	return k2.gamepad_button_is_held(gamepad, button)
}

gamepad_get_axis :: proc(gamepad: Gamepad_Index, axis: Gamepad_Axis) -> f32 {
	return k2.get_gamepad_axis(gamepad, axis)
}

gamepad_set_vibration :: proc(gamepad: Gamepad_Index, left: f32, right: f32) {
	k2.set_gamepad_vibration(gamepad, left, right)
}