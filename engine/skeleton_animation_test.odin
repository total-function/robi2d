#+build !js
package engine

import "core:math"
import "core:testing"

// _skeleton_test_angle_delta wraps the difference between two angles to
// `(-PI, PI]`, independent of the sampler under test.
@(private)
_skeleton_test_angle_delta :: proc(actual: f32, expected: f32) -> f32 {
	turn: f32 = 2 * math.PI
	difference := actual - expected
	return difference - turn * math.round_f32(difference / turn)
}

@(test)
skeleton_animation_rotation_takes_the_short_path :: proc(t: ^testing.T) {
	// Given keys at 350 and 10 degrees
	keys := []Skeleton_Rotate_Key {
		{time = 0, value = _skeleton_animation_degrees_to_radians(350)},
		{time = 1, value = _skeleton_animation_degrees_to_radians(10)},
	}

	// When the midpoint is sampled
	rotation := _skeleton_animation_sample_rotation(keys, 0.5)

	// Then it is the same angle as 0 or 360 degrees, not the long way through 180
	testing.expectf(
		t,
		abs(_skeleton_test_angle_delta(rotation, 0)) < 1e-5,
		"midpoint %f radians is not the same angle as 0",
		rotation,
	)
}

@(test)
skeleton_animation_rotation_takes_the_short_path_backward :: proc(t: ^testing.T) {
	// Given keys at 10 and 350 degrees
	keys := []Skeleton_Rotate_Key {
		{time = 0, value = _skeleton_animation_degrees_to_radians(10)},
		{time = 1, value = _skeleton_animation_degrees_to_radians(350)},
	}

	// When the midpoint is sampled
	rotation := _skeleton_animation_sample_rotation(keys, 0.5)

	// Then it goes the short way to 0 degrees
	testing.expectf(
		t,
		abs(_skeleton_test_angle_delta(rotation, 0)) < 1e-5,
		"midpoint %f radians is not the same angle as 0",
		rotation,
	)
}

@(test)
skeleton_animation_rotation_holds_the_end_keys :: proc(t: ^testing.T) {
	// Given keys between 0.25 and 0.75 seconds
	keys := []Skeleton_Rotate_Key{{time = 0.25, value = 0.5}, {time = 0.75, value = 1.5}}

	// When times before and after the keys are sampled
	before := _skeleton_animation_sample_rotation(keys, 0)
	first := _skeleton_animation_sample_rotation(keys, 0.25)
	after := _skeleton_animation_sample_rotation(keys, 2)

	// Then the first and last values hold
	testing.expect_value(t, before, 0.5)
	testing.expect_value(t, first, 0.5)
	testing.expect_value(t, after, 1.5)
}

@(test)
skeleton_animation_translate_interpolates_linearly :: proc(t: ^testing.T) {
	// Given a translate key pair
	keys := []Skeleton_Vec2_Key{{time = 0, value = {0, 0}}, {time = 1, value = {10, 20}}}

	// When the midpoint is sampled
	midpoint := _skeleton_animation_sample_translate(keys, 0.5)

	// Then each component is halfway
	testing.expect_value(t, midpoint, Vec2{5, 10})

	// When a time before the keys is sampled
	// Then the first value holds
	testing.expect_value(t, _skeleton_animation_sample_translate(keys, -1), Vec2{0, 0})
}

@(test)
skeleton_animation_scale_interpolates_linearly :: proc(t: ^testing.T) {
	// Given a scale key pair
	keys := []Skeleton_Vec2_Key{{time = 0, value = {1, 1}}, {time = 1, value = {3, 5}}}

	// When the midpoint is sampled
	// Then each component is halfway
	testing.expect_value(t, _skeleton_animation_sample_scale(keys, 0.5), Vec2{2, 3})

	// When a time after the keys is sampled
	// Then the last value holds
	testing.expect_value(t, _skeleton_animation_sample_scale(keys, 2), Vec2{3, 5})
}

@(test)
skeleton_animation_missing_channels_are_identity :: proc(t: ^testing.T) {
	// Given no keys at all
	// When each channel is sampled
	// Then rotate and translate add nothing and scale multiplies by one
	testing.expect_value(t, _skeleton_animation_sample_rotation(nil, 0.5), 0)
	testing.expect_value(t, _skeleton_animation_sample_translate(nil, 0.5), Vec2{})
	testing.expect_value(t, _skeleton_animation_sample_scale(nil, 0.5), Vec2{1, 1})
}
