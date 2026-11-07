package engine

// input_script_apply replaces the keyboard state for one frame. `held` keys stay
// down until the next call. `pressed` and `released` keys report one event for
// this frame. Scripted input adds to the real keyboard state, so a run with a
// real keyboard can mix both. Modifiers are not scripted.
//
// Call it after `input_begin` and before the game reads input.
input_script_apply :: proc(
	input_manager: ^Input_Manager,
	held: Keyboard_Key_Set,
	pressed: Keyboard_Key_Set = {},
	released: Keyboard_Key_Set = {},
) {
	input_manager.scripted_input_active = true
	input_manager.scripted_keys_held = held
	input_manager.scripted_keys_pressed = pressed
	input_manager.scripted_keys_released = released
	if card(pressed) > 0 || card(released) > 0 {
		input_manager.peripheral_events_to_process += {.Keyboard}
	}
}

// input_script_clear removes the scripted keyboard override. Real input is read
// again on the next frame.
input_script_clear :: proc(input_manager: ^Input_Manager) {
	input_manager.scripted_input_active = false
	input_manager.scripted_keys_held = {}
	input_manager.scripted_keys_pressed = {}
	input_manager.scripted_keys_released = {}
}
