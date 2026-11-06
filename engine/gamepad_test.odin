#+build !js
package engine

import "core:testing"

@(test)
gamepad_apply_deadzone_below_the_threshold_is_zero :: proc(t: ^testing.T) {
	// Given a small axis value
	value := f32(0.1)

	// When
	result := _gamepad_apply_deadzone(value, 0.2)

	// Then
	testing.expect_value(t, result, f32(0))
}

@(test)
gamepad_apply_deadzone_above_the_threshold_keeps_the_value :: proc(t: ^testing.T) {
	// Given an axis value past the deadzone
	value := f32(-0.75)

	// When
	result := _gamepad_apply_deadzone(value, 0.2)

	// Then
	testing.expect_value(t, result, f32(-0.75))
}
