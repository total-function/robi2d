package engine

import "core:testing"

@(test)
animation_inverse_lerp_midpoint_is_half :: proc(t: ^testing.T) {
	// Given a value halfway between the bounds
	value := f32(5)

	// When
	fraction := animation_inverse_lerp(0, 10, value)

	// Then
	testing.expect_value(t, fraction, f32(0.5))
}

@(test)
animation_inverse_lerp_with_equal_bounds_is_zero :: proc(t: ^testing.T) {
	// Given equal bounds
	value := f32(7)

	// When
	fraction := animation_inverse_lerp(7, 7, value)

	// Then
	testing.expect_value(t, fraction, f32(0))
}

@(test)
animation_inverse_lerp_outside_the_bounds_is_not_clamped :: proc(t: ^testing.T) {
	// Given a value below the range
	value := f32(-5)

	// When
	fraction := animation_inverse_lerp(0, 10, value)

	// Then
	testing.expect_value(t, fraction, f32(-0.5))
}

@(test)
animation_remap_maps_the_middle_to_the_middle :: proc(t: ^testing.T) {
	// Given a value in the middle of the input range
	value := f32(5)

	// When
	remapped := animation_remap(value, 0, 10, 100, 200)

	// Then
	testing.expect_value(t, remapped, f32(150))
}

@(test)
animation_remap_with_empty_input_range_returns_out_min :: proc(t: ^testing.T) {
	// Given an empty input range
	value := f32(5)

	// When
	remapped := animation_remap(value, 5, 5, 20, 40)

	// Then
	testing.expect_value(t, remapped, f32(20))
}

@(test)
animation_remap_with_reversed_input_range_still_maps :: proc(t: ^testing.T) {
	// Given a value in a descending input range
	value := f32(5)

	// When
	remapped := animation_remap(value, 10, 0, 0, 100)

	// Then
	testing.expect_value(t, remapped, f32(50))
}

@(test)
animation_smoothstep_midpoint_is_half :: proc(t: ^testing.T) {
	// Given a value halfway between the edges
	value := f32(5)

	// When
	smooth := animation_smoothstep(0, 10, value)

	// Then
	testing.expect_value(t, smooth, f32(0.5))
}

@(test)
animation_smoothstep_clamps_outside_the_edges :: proc(t: ^testing.T) {
	// Given values outside the edges
	// When/Then
	testing.expect_value(t, animation_smoothstep(0, 10, -5), f32(0))
	testing.expect_value(t, animation_smoothstep(0, 10, 15), f32(1))
}

@(test)
animation_smoothstep_with_equal_edges_steps_at_the_edge :: proc(t: ^testing.T) {
	// Given equal edges
	// When/Then
	testing.expect_value(t, animation_smoothstep(5, 5, 4), f32(0))
	testing.expect_value(t, animation_smoothstep(5, 5, 5), f32(1))
}
