package engine

import k2 "../vendor/karl2d"

Keyboard_Key :: k2.Keyboard_Key
Keyboard_Modifier :: k2.Modifier

keyboard_key_went_down :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	keyboard_key: Keyboard_Key,
) -> bool {
	if !input_manager_is_layer_active(input_manager^, input_layer) do return false
	if !input_manager_has_peripheral_event_to_process(input_manager^, .Keyboard) do return false
	if !k2.key_went_down(keyboard_key) do return false
	input_manager_consume_peripheral_event(input_manager, .Keyboard)
	return true
}

keyboard_key_went_up :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	keyboard_key: Keyboard_Key,
) -> bool {
	if !input_manager_is_layer_active(input_manager^, input_layer) do return false
	if !input_manager_has_peripheral_event_to_process(input_manager^, .Keyboard) do return false
	if !k2.key_went_up(keyboard_key) do return false
	input_manager_consume_peripheral_event(input_manager, .Keyboard)
	return true
}

keyboard_key_is_held :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	keyboard_key: Keyboard_Key,
) -> bool {
	if !input_manager_is_layer_active(input_manager^, input_layer) do return false
	return k2.key_is_held(keyboard_key)
}

keyboard_get_held_modifiers :: proc() -> bit_set[Keyboard_Modifier] {
	return k2.get_held_modifiers()
}
