package engine

import k2 "../vendor/karl2d"

// A key on the keyboard. Values come from the karl2d keyboard enum.
Keyboard_Key :: k2.Keyboard_Key
// A set of keyboard keys. The karl2d enum needs 349 bits, so the set uses an
// explicit backing array.
Keyboard_Key_Set :: bit_set[Keyboard_Key;[6]u64]
// A keyboard modifier key such as Control, Alt, Shift, or Super.
Keyboard_Modifier :: k2.Modifier

// Returns true when the key went down this frame on an active layer.
// It returns false when the layer is blocked or the keyboard was consumed.
keyboard_key_went_down :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	keyboard_key: Keyboard_Key,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if !input_has_peripheral_event_to_process(input_manager^, .Keyboard) {
		return false
	}
	if input_manager.scripted_input_active {
		if keyboard_key in input_manager.scripted_keys_pressed {
			return true
		}
		if !_engine_initialized {
			return false
		}
	}
	if !k2.key_went_down(keyboard_key) {
		return false
	}
	return true
}

// Returns true when the key went up this frame on an active layer.
// It returns false when the layer is blocked or the keyboard was consumed.
keyboard_key_went_up :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	keyboard_key: Keyboard_Key,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if !input_has_peripheral_event_to_process(input_manager^, .Keyboard) {
		return false
	}
	if input_manager.scripted_input_active {
		if keyboard_key in input_manager.scripted_keys_released {
			return true
		}
		if !_engine_initialized {
			return false
		}
	}
	if !k2.key_went_up(keyboard_key) {
		return false
	}
	return true
}

// Returns true when the key is held on an active layer. Held checks ignore
// consumed peripherals.
keyboard_key_is_held :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	keyboard_key: Keyboard_Key,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if input_manager.scripted_input_active {
		if keyboard_key in input_manager.scripted_keys_held {
			return true
		}
		if !_engine_initialized {
			return false
		}
	}
	return k2.key_is_held(keyboard_key)
}

// Returns the modifier keys held right now, as reported by karl2d.
keyboard_get_held_modifiers :: proc() -> bit_set[Keyboard_Modifier] {
	return k2.get_held_modifiers()
}
