#+build !js
package engine

import "core:testing"

@(test)
input_script_held_key_is_held :: proc(t: ^testing.T) {
	// Given a script that holds W
	input_manager: Input_Manager
	input_script_apply(&input_manager, {.W})

	// Then W reads as held and an unlisted key does not
	testing.expect(t, keyboard_key_is_held(&input_manager, .Gameplay, .W))
	testing.expect(t, !keyboard_key_is_held(&input_manager, .Gameplay, .A))
}

@(test)
input_script_pressed_key_went_down :: proc(t: ^testing.T) {
	// Given a script press on W
	input_manager: Input_Manager
	input_script_apply(&input_manager, {}, pressed = {.W})

	// Then W went down this frame and marks the keyboard as active
	testing.expect(t, keyboard_key_went_down(&input_manager, .Gameplay, .W))
	testing.expect(t, input_has_peripheral_event_to_process(input_manager, .Keyboard))
}

@(test)
input_script_released_key_went_up :: proc(t: ^testing.T) {
	// Given a script release on W
	input_manager: Input_Manager
	input_script_apply(&input_manager, {}, released = {.W})

	// Then W went up this frame
	testing.expect(t, keyboard_key_went_up(&input_manager, .Gameplay, .W))
}

@(test)
input_script_respects_blocked_layers :: proc(t: ^testing.T) {
	// Given a script that holds W and a blocked gameplay layer
	input_manager: Input_Manager
	input_script_apply(&input_manager, {.W})
	input_block_layers(&input_manager, {.Gameplay})

	// Then the held script key is ignored on that layer
	testing.expect(t, !keyboard_key_is_held(&input_manager, .Gameplay, .W))
}

@(test)
input_script_clear_stops_the_override :: proc(t: ^testing.T) {
	// Given an active script
	input_manager: Input_Manager
	input_script_apply(&input_manager, {.W})

	// When the script clears
	input_script_clear(&input_manager)

	// Then the scripted held state is gone
	testing.expect(t, !input_manager.scripted_input_active)
	testing.expect(t, !keyboard_key_is_held(&input_manager, .Gameplay, .W))
}
