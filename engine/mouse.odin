package engine

import k2 "../vendor/karl2d"

// A mouse button. Values come from the karl2d mouse enum.
Mouse_Button :: k2.Mouse_Button

// Returns true when the button went down this frame on an active layer.
// It returns false when the layer is blocked or the mouse was consumed.
mouse_button_went_down :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	mouse_button: Mouse_Button,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if !input_has_peripheral_event_to_process(input_manager^, .Mouse) {
		return false
	}
	if !k2.mouse_button_went_down(mouse_button) {
		return false
	}
	return true
}

// Returns true when the button went up this frame on an active layer.
// It returns false when the layer is blocked or the mouse was consumed.
mouse_button_went_up :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	mouse_button: Mouse_Button,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	if !input_has_peripheral_event_to_process(input_manager^, .Mouse) {
		return false
	}
	if !k2.mouse_button_went_up(mouse_button) {
		return false
	}
	return true
}

// Returns true when the button is held on an active layer. Held checks ignore
// consumed peripherals.
mouse_button_is_held :: proc(
	input_manager: ^Input_Manager,
	input_layer: Input_Layer,
	mouse_button: Mouse_Button,
) -> bool {
	if !input_is_layer_active(input_manager^, input_layer) {
		return false
	}
	return k2.mouse_button_is_held(mouse_button)
}

// Returns the cursor position in physical pixels.
mouse_get_physical_position :: proc() -> Vec2 {
	return k2.get_mouse_position()
}

// Returns the cursor position in logical pixels. It divides the physical
// position by the window scale. This is the same space as screen_get_size and
// camera_screen_to_world on the window.
mouse_get_position :: proc() -> Vec2 {
	return mouse_get_physical_position() / window_get_scale()
}

// Returns the cursor position converted to world space through `camera`.
// It reads the mouse when called, so call it after the camera is final.
mouse_get_world_position :: proc(camera: ^Camera) -> Vec2 {
	return camera_screen_to_world(camera^, mouse_get_position())
}

// Returns the mouse movement since the previous frame in logical pixels. It
// divides the physical delta by the window scale, the same space as
// mouse_get_position.
mouse_get_delta :: proc() -> Vec2 {
	scale := window_get_scale()
	if scale <= 0 {
		return k2.get_mouse_delta()
	}
	return k2.get_mouse_delta() / scale
}

// Returns the vertical wheel movement for this frame. Positive means up.
// It returns 0 when the layer is blocked or the mouse was consumed.
mouse_get_wheel_delta :: proc(input_manager: ^Input_Manager, input_layer: Input_Layer) -> f32 {
	if !input_is_layer_active(input_manager^, input_layer) {
		return 0
	}
	if !input_has_peripheral_event_to_process(input_manager^, .Mouse) {
		return 0
	}
	return k2.get_mouse_wheel_delta()
}
