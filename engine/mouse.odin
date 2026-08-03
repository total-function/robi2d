package engine

import k2 "../vendor/karl2d"

Mouse_Button :: k2.Mouse_Button

mouse_button_went_down :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	mouse_button: Mouse_Button,
) -> bool {
	if !input_manager_is_layer_active(input_manager^, input_layer) do return false
	if !input_manager_has_peripheral_event_to_process(input_manager^, .Mouse) do return false
	if !k2.mouse_button_went_down(mouse_button) do return false
	return true
}

mouse_button_went_up :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	mouse_button: Mouse_Button,
) -> bool {
	if !input_manager_is_layer_active(input_manager^, input_layer) do return false
	if !input_manager_has_peripheral_event_to_process(input_manager^, .Mouse) do return false
	if !k2.mouse_button_went_up(mouse_button) do return false
	return true
}

mouse_button_is_held :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	mouse_button: Mouse_Button,
) -> bool {
	if !input_manager_is_layer_active(input_manager^, input_layer) do return false
	return k2.mouse_button_is_held(mouse_button)
}

mouse_get_physical_position :: proc() -> Vec2 {
	return k2.get_mouse_position()
}

mouse_get_position :: proc() -> Vec2 {
	return mouse_get_physical_position() / window_get_scale()
}

mouse_position_to_logical :: proc(position: Vec2) -> Vec2 {
	return position / window_get_scale()
}

mouse_get_delta :: proc() -> Vec2 {
	return k2.get_mouse_delta()
}

mouse_get_wheel_delta :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
) -> f32 {
	if !input_manager_is_layer_active(input_manager^, input_layer) do return 0
	if !input_manager_has_peripheral_event_to_process(input_manager^, .Mouse) do return 0
	return k2.get_mouse_wheel_delta()
}
