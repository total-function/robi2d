package engine

import k2 "../vendor/karl2d"

Mouse_Button :: k2.Mouse_Button

mouse_button_went_down :: proc(button: Mouse_Button) -> bool {
	return k2.mouse_button_went_down(button)
}

mouse_button_went_up :: proc(button: Mouse_Button) -> bool {
	return k2.mouse_button_went_up(button)
}

mouse_button_is_held :: proc(button: Mouse_Button) -> bool {
	return k2.mouse_button_is_held(button)
}

mouse_get_position :: proc() -> Vec2 {
	return k2.get_mouse_position()
}

mouse_get_delta :: proc() -> Vec2 {
	return k2.get_mouse_delta()
}

mouse_get_wheel_delta :: proc() -> f32 {
	return k2.get_mouse_wheel_delta()
}