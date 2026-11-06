#+build !js
package engine

import "core:testing"

@(test)
audio_spatial_source_at_listener_is_centered_and_full_volume :: proc(t: ^testing.T) {
	// Given a listener and a source at the same position
	listener := Vec2{10, 20}
	source := Vec2{10, 20}

	// When
	placement := audio_spatial_placement(listener, source, 100)

	// Then
	testing.expect_value(t, placement.pan, f32(0))
	testing.expect_value(t, placement.attenuation, f32(1))
}

@(test)
audio_spatial_source_to_the_right_pans_right_and_fades :: proc(t: ^testing.T) {
	// Given a source halfway to the right of the listener
	listener := Vec2{0, 0}
	source := Vec2{50, 0}

	// When
	placement := audio_spatial_placement(listener, source, 100)

	// Then
	testing.expect_value(t, placement.pan, f32(0.5))
	testing.expect_value(t, placement.attenuation, f32(0.5))
}

@(test)
audio_spatial_source_to_the_left_pans_left_and_fades :: proc(t: ^testing.T) {
	// Given a source halfway to the left of the listener
	listener := Vec2{0, 0}
	source := Vec2{-50, 0}

	// When
	placement := audio_spatial_placement(listener, source, 100)

	// Then
	testing.expect_value(t, placement.pan, f32(-0.5))
	testing.expect_value(t, placement.attenuation, f32(0.5))
}

@(test)
audio_spatial_source_out_of_range_is_silent :: proc(t: ^testing.T) {
	// Given a source at twice the maximum distance
	listener := Vec2{0, 0}
	source := Vec2{200, 0}

	// When
	placement := audio_spatial_placement(listener, source, 100)

	// Then the source is silent and the pan stops at the right edge
	testing.expect_value(t, placement.attenuation, f32(0))
	testing.expect_value(t, placement.pan, f32(1))
}

@(test)
audio_spatial_zero_or_negative_max_distance_is_safe :: proc(t: ^testing.T) {
	// Given a source away from the listener
	listener := Vec2{0, 0}
	source := Vec2{50, 0}

	// When the maximum distance is zero or negative
	zero_placement := audio_spatial_placement(listener, source, 0)
	negative_placement := audio_spatial_placement(listener, source, -10)

	// Then both are silent and centered
	testing.expect_value(t, zero_placement.attenuation, f32(0))
	testing.expect_value(t, zero_placement.pan, f32(0))
	testing.expect_value(t, negative_placement.attenuation, f32(0))
	testing.expect_value(t, negative_placement.pan, f32(0))
}
