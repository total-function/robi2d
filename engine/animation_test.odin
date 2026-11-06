#+build !js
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

@(test)
animation_scale_tween_reaches_end_value :: proc(t: ^testing.T) {
	// Given a scale animation from 1 to 3 over two seconds
	animation: Animation(Vec2)
	animation_set_go_to(&animation, Vec2{1, 1}, Vec2{3, 5}, 2, .Linear)
	current := Vec2{1, 1}

	// When half the duration elapses
	animation_update(&animation, &current, 1)

	// Then the scale is halfway and inside the start and end values
	testing.expect_value(t, current, Vec2{2, 3})

	// When the rest of the duration elapses
	animation_update(&animation, &current, 1)

	// Then the scale reaches the end value
	testing.expect_value(t, current, Vec2{3, 5})
}

@(test)
animation_rotation_tween_reaches_end_value :: proc(t: ^testing.T) {
	// Given a rotation animation from 0 to 1.5 over two seconds
	animation: Animation(f32)
	animation_set_go_to(&animation, 0, 1.5, 2, .Linear)
	current := f32(0)

	// When half the duration elapses
	animation_update(&animation, &current, 1)

	// Then the rotation is halfway and inside the start and end values
	testing.expect_value(t, current, f32(0.75))

	// When the rest of the duration elapses
	animation_update(&animation, &current, 1)

	// Then the rotation reaches the end value
	testing.expect_value(t, current, f32(1.5))
}

@(test)
animation_follow_large_delta_stops_at_end :: proc(t: ^testing.T) {
	// Given a follow animation that would overshoot with speed * delta > 1
	animation: Animation(f32)
	animation_set_follow(&animation, 2, 5)
	current := f32(1)

	// When one second passes
	animation_update(&animation, &current, 1)

	// Then the value stops at the end instead of diverging
	testing.expect_value(t, current, f32(2))
}

@(test)
animation_follow_small_delta_moves_partway :: proc(t: ^testing.T) {
	// Given a follow animation with a normal frame time
	animation: Animation(f32)
	animation_set_follow(&animation, 2, 5)
	current := f32(1)

	// When 0.1 seconds pass
	animation_update(&animation, &current, 0.1)

	// Then the value covers half the remaining distance
	testing.expect_value(t, current, f32(1.5))
}

@(test)
animation_color_follow_large_delta_stops_at_end :: proc(t: ^testing.T) {
	// Given a color follow animation with a long frame
	animation: Animation(Color)
	animation_set_follow(&animation, Color{100, 200, 50, 200}, 5)
	current := Color{0, 0, 0, 0}

	// When one second passes
	animation_color_update(&animation, &current, 1)

	// Then the color stops at the end value
	testing.expect_value(t, current, Color{100, 200, 50, 200})
}

@(test)
animation_color_tween_reaches_end_value :: proc(t: ^testing.T) {
	// Given a color animation from black to a full color over two seconds
	animation: Animation(Color)
	animation_set_go_to(&animation, Color{0, 0, 0, 0}, Color{100, 200, 50, 200}, 2, .Linear)
	current := Color{0, 0, 0, 0}

	// When half the duration elapses
	animation_color_update(&animation, &current, 1)

	// Then every channel is halfway and inside the start and end values
	testing.expect_value(t, current, Color{50, 100, 25, 100})

	// When the rest of the duration elapses
	animation_color_update(&animation, &current, 1)

	// Then the color reaches the end value
	testing.expect_value(t, current, Color{100, 200, 50, 200})
}
