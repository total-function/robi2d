#+build !js
package engine

import "core:math"
import "core:testing"

@(test)
vec_length_of_3_4_vector_is_5 :: proc(t: ^testing.T) {
	// Given a 3-4-5 triangle
	vector := Vec2{3, 4}

	// When
	length := vec_length(vector)

	// Then
	testing.expect_value(t, length, f32(5))
}

@(test)
vec_length_of_zero_vector_is_zero :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{0, 0}

	// When
	length := vec_length(vector)

	// Then
	testing.expect_value(t, length, f32(0))
}

@(test)
vec_length_squared_of_3_4_vector_is_25 :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{3, 4}

	// When
	length_squared := vec_length_squared(vector)

	// Then
	testing.expect_value(t, length_squared, f32(25))
}

@(test)
vec_length_squared_of_zero_vector_is_zero :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{0, 0}

	// When
	length_squared := vec_length_squared(vector)

	// Then
	testing.expect_value(t, length_squared, f32(0))
}

@(test)
vec_distance_between_offset_points_is_5 :: proc(t: ^testing.T) {
	// Given two points 3 by 4 apart
	a := Vec2{1, 1}
	b := Vec2{4, 5}

	// When
	distance := vec_distance(a, b)

	// Then
	testing.expect_value(t, distance, f32(5))
}

@(test)
vec_distance_between_same_point_is_zero :: proc(t: ^testing.T) {
	// Given
	point := Vec2{7, -2}

	// When
	distance := vec_distance(point, point)

	// Then
	testing.expect_value(t, distance, f32(0))
}

@(test)
vec_dot_of_known_vectors_is_11 :: proc(t: ^testing.T) {
	// Given
	a := Vec2{1, 2}
	b := Vec2{3, 4}

	// When
	dot := vec_dot(a, b)

	// Then
	testing.expect_value(t, dot, f32(11))
}

@(test)
vec_dot_of_perpendicular_vectors_is_zero :: proc(t: ^testing.T) {
	// Given
	a := Vec2{1, 0}
	b := Vec2{0, 1}

	// When
	dot := vec_dot(a, b)

	// Then
	testing.expect_value(t, dot, f32(0))
}

@(test)
vec_normalize_of_3_4_vector_is_unit_length :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{3, 4}

	// When
	normalized := vec_normalize(vector)

	// Then
	testing.expectf(
		t,
		abs(vec_length(normalized) - 1) < 0.0001,
		"length was %v",
		vec_length(normalized),
	)
	testing.expectf(t, abs(normalized.x - 0.6) < 0.0001, "x was %v", normalized.x)
	testing.expectf(t, abs(normalized.y - 0.8) < 0.0001, "y was %v", normalized.y)
}

@(test)
vec_normalize_of_zero_vector_is_zero :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{0, 0}

	// When
	normalized := vec_normalize(vector)

	// Then
	testing.expect_value(t, normalized, Vec2{0, 0})
}

@(test)
vec_lerp_midpoint_is_halfway :: proc(t: ^testing.T) {
	// Given
	a := Vec2{0, 0}
	b := Vec2{10, 20}

	// When
	midpoint := vec_lerp(a, b, 0.5)

	// Then
	testing.expect_value(t, midpoint, Vec2{5, 10})
}

@(test)
vec_lerp_at_bounds_returns_inputs :: proc(t: ^testing.T) {
	// Given
	a := Vec2{1, 2}
	b := Vec2{3, 4}

	// When/Then
	testing.expect_value(t, vec_lerp(a, b, 0), a)
	testing.expect_value(t, vec_lerp(a, b, 1), b)
}

@(test)
vec_reflect_off_floor_flips_vertical_part :: proc(t: ^testing.T) {
	// Given a vector moving down and a floor normal pointing up
	vector := Vec2{1, -1}
	normal := Vec2{0, 1}

	// When
	reflected := vec_reflect(vector, normal)

	// Then
	testing.expect_value(t, reflected, Vec2{1, 1})
}

@(test)
vec_reflect_along_normal_returns_opposite :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{0, 5}
	normal := Vec2{0, 1}

	// When
	reflected := vec_reflect(vector, normal)

	// Then
	testing.expect_value(t, reflected, Vec2{0, -5})
}

@(test)
vec_angle_of_right_vector_is_zero :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{1, 0}

	// When
	angle := vec_angle(vector)

	// Then
	testing.expect_value(t, angle, f32(0))
}

@(test)
vec_angle_of_zero_vector_is_zero :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{0, 0}

	// When
	angle := vec_angle(vector)

	// Then
	testing.expect_value(t, angle, f32(0))
}

@(test)
vec_angle_of_up_vector_is_half_pi :: proc(t: ^testing.T) {
	// Given
	vector := Vec2{0, 1}

	// When
	angle := vec_angle(vector)

	// Then
	testing.expectf(t, abs(angle - math.PI / 2) < 0.0001, "angle was %v", angle)
}

@(test)
vec_from_angle_of_zero_is_right_vector :: proc(t: ^testing.T) {
	// Given
	angle := f32(0)

	// When
	vector := vec_from_angle(angle)

	// Then
	testing.expect_value(t, vector, Vec2{1, 0})
}

@(test)
vec_from_angle_of_half_pi_is_up_vector :: proc(t: ^testing.T) {
	// Given
	angle := f32(math.PI / 2)

	// When
	vector := vec_from_angle(angle)

	// Then
	testing.expectf(t, abs(vector.x) < 0.0001, "x was %v", vector.x)
	testing.expectf(t, abs(vector.y - 1) < 0.0001, "y was %v", vector.y)
}

@(test)
vec_angle_and_from_angle_round_trip :: proc(t: ^testing.T) {
	// Given an angle from the negative half plane
	angle := f32(-2.5)

	// When
	recovered := vec_angle(vec_from_angle(angle))

	// Then
	testing.expectf(t, abs(recovered - angle) < 0.0001, "angle was %v", recovered)
}

@(test)
vec_integer_types_store_tile_and_size_values :: proc(t: ^testing.T) {
	// Given/When
	cell := Vec2i{-3, 7}
	size := Vec2u{640, 480}

	// Then
	testing.expect_value(t, cell, Vec2i{-3, 7})
	testing.expect_value(t, size, Vec2u{640, 480})
}
