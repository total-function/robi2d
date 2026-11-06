#+build !js
package engine

import "core:testing"

@(test)
ease_in_cubic_at_midpoint_is_one_eighth :: proc(t: ^testing.T) {
	// Given
	progress := f32(0.5)

	// When
	eased := ease_in_cubic(progress)

	// Then
	testing.expect_value(t, eased, f32(0.125))
}

@(test)
ease_in_cubic_at_bounds_is_unchanged :: proc(t: ^testing.T) {
	// Given/When/Then
	testing.expect_value(t, ease_in_cubic(0), f32(0))
	testing.expect_value(t, ease_in_cubic(1), f32(1))
}

@(test)
ease_out_cubic_at_midpoint_is_seven_eighths :: proc(t: ^testing.T) {
	// Given
	progress := f32(0.5)

	// When
	eased := ease_out_cubic(progress)

	// Then
	testing.expect_value(t, eased, f32(0.875))
}

@(test)
ease_out_cubic_at_bounds_is_unchanged :: proc(t: ^testing.T) {
	// Given/When/Then
	testing.expect_value(t, ease_out_cubic(0), f32(0))
	testing.expect_value(t, ease_out_cubic(1), f32(1))
}

@(test)
ease_in_out_cubic_at_midpoint_is_half :: proc(t: ^testing.T) {
	// Given
	progress := f32(0.5)

	// When
	eased := ease_in_out_cubic(progress)

	// Then
	testing.expect_value(t, eased, f32(0.5))
}

@(test)
ease_in_out_cubic_at_bounds_is_unchanged :: proc(t: ^testing.T) {
	// Given/When/Then
	testing.expect_value(t, ease_in_out_cubic(0), f32(0))
	testing.expect_value(t, ease_in_out_cubic(1), f32(1))
}

@(test)
ease_out_back_overshoots_before_the_end :: proc(t: ^testing.T) {
	// Given a progress past the middle
	progress := f32(0.8)

	// When
	eased := ease_out_back(progress)

	// Then
	testing.expect(t, eased > 1, "eased value should overshoot 1")
}

@(test)
ease_out_back_at_bounds_is_unchanged :: proc(t: ^testing.T) {
	// Given/When/Then
	testing.expectf(t, abs(ease_out_back(0)) < 0.0001, "start was %v", ease_out_back(0))
	testing.expectf(t, abs(ease_out_back(1) - 1) < 0.0001, "end was %v", ease_out_back(1))
}
