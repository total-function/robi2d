#+build !js
package engine

import "core:testing"

@(test)
gamepad_vibration_strengths_fall_in_a_straight_line :: proc(t: ^testing.T) {
	// Given a vibration with different motor strengths over two seconds
	vibration: Gamepad_Vibration
	gamepad_vibration_start(&vibration, 0.8, 0.4, 2)

	// When half of the duration passes
	left, right := gamepad_vibration_update(&vibration, 1)

	// Then both strengths are halved
	testing.expect_value(t, left, f32(0.4))
	testing.expect_value(t, right, f32(0.2))
	testing.expect_value(t, gamepad_vibration_is_active(vibration), true)
}

@(test)
gamepad_vibration_stops_at_the_end :: proc(t: ^testing.T) {
	// Given a vibration over two seconds
	vibration: Gamepad_Vibration
	gamepad_vibration_start(&vibration, 1, 1, 2)

	// When the full duration passes
	left, right := gamepad_vibration_update(&vibration, 2)

	// Then the strengths are zero and the state clears
	testing.expect_value(t, left, f32(0))
	testing.expect_value(t, right, f32(0))
	testing.expect_value(t, vibration.active, false)
}

@(test)
gamepad_vibration_zero_duration_starts_nothing :: proc(t: ^testing.T) {
	// Given a vibration with a zero duration
	vibration: Gamepad_Vibration
	gamepad_vibration_start(&vibration, 1, 1, 0)

	// When
	left, right := gamepad_vibration_update(&vibration, 1)

	// Then no vibration runs and both strengths are zero
	testing.expect_value(t, vibration.active, false)
	testing.expect_value(t, left, f32(0))
	testing.expect_value(t, right, f32(0))
}

@(test)
gamepad_vibration_negative_delta_changes_nothing :: proc(t: ^testing.T) {
	// Given a fresh vibration
	vibration: Gamepad_Vibration
	gamepad_vibration_start(&vibration, 0.8, 0.4, 2)

	// When the delta time is negative
	left, right := gamepad_vibration_update(&vibration, -1)

	// Then the start strengths and the elapsed time stay the same
	testing.expect_value(t, left, f32(0.8))
	testing.expect_value(t, right, f32(0.4))
	testing.expect_value(t, vibration.elapsed, f32(0))
}
