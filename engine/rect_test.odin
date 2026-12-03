#+build !js
package engine

import "core:testing"

@(test)
rect_from_min_max_builds_positive_rect :: proc(t: ^testing.T) {
	// Given two opposite corners
	min_corner := Vec2{10, 20}
	max_corner := Vec2{30, 40}

	// When
	rect := rect_from_min_max(min_corner, max_corner)

	// Then
	testing.expect_value(t, rect, Rect{10, 20, 20, 20})
}

@(test)
rect_from_min_max_with_reversed_corners_normalizes :: proc(t: ^testing.T) {
	// Given corners in the opposite order
	corner_a := Vec2{30, 40}
	corner_b := Vec2{10, 20}

	// When
	rect := rect_from_min_max(corner_a, corner_b)

	// Then
	testing.expect_value(t, rect, Rect{10, 20, 20, 20})
}

@(test)
rect_from_center_size_places_the_center :: proc(t: ^testing.T) {
	// Given
	center := Vec2{0, 0}
	size := Vec2{10, 20}

	// When
	rect := rect_from_center_size(center, size)

	// Then
	testing.expect_value(t, rect, Rect{-5, -10, 10, 20})
}

@(test)
rect_from_center_size_with_zero_size_is_a_point :: proc(t: ^testing.T) {
	// Given
	center := Vec2{4, 6}
	size := Vec2{0, 0}

	// When
	rect := rect_from_center_size(center, size)

	// Then
	testing.expect_value(t, rect, Rect{4, 6, 0, 0})
}

@(test)
rect_union_of_overlapping_rects_is_the_bounding_box :: proc(t: ^testing.T) {
	// Given
	a := Rect{0, 0, 10, 10}
	b := Rect{5, 5, 10, 10}

	// When
	combined := rect_union(a, b)

	// Then
	testing.expect_value(t, combined, Rect{0, 0, 15, 15})
}

@(test)
rect_union_of_disjoint_rects_spans_the_gap :: proc(t: ^testing.T) {
	// Given
	a := Rect{-10, -10, 5, 5}
	b := Rect{10, 20, 5, 5}

	// When
	combined := rect_union(a, b)

	// Then
	testing.expect_value(t, combined, Rect{-10, -10, 25, 35})
}

@(test)
rect_union_with_negative_size_normalizes_it :: proc(t: ^testing.T) {
	// Given a rect with a negative size and negative position
	negative := Rect{0, 0, -10, -10}
	positive := Rect{20, 20, 5, 5}

	// When
	combined := rect_union(negative, positive)

	// Then
	testing.expect_value(t, combined, Rect{-10, -10, 35, 35})
}

@(test)
rect_contains_rect_when_inner_is_inside :: proc(t: ^testing.T) {
	// Given
	outer := Rect{0, 0, 100, 100}
	inner := Rect{10, 10, 20, 20}

	// When/Then
	testing.expect_value(t, rect_contains_rect(outer, inner), true)
}

@(test)
rect_contains_rect_when_inner_crosses_the_edge :: proc(t: ^testing.T) {
	// Given
	outer := Rect{0, 0, 100, 100}
	inner := Rect{90, 10, 20, 20}

	// When/Then
	testing.expect_value(t, rect_contains_rect(outer, inner), false)
}

@(test)
rect_contains_rect_when_edges_touch :: proc(t: ^testing.T) {
	// Given an inner rect flush with the outer edge
	outer := Rect{0, 0, 100, 100}
	inner := Rect{0, 0, 100, 100}

	// When/Then
	testing.expect_value(t, rect_contains_rect(outer, inner), true)
}

@(test)
rect_contains_rect_with_negative_coordinates :: proc(t: ^testing.T) {
	// Given
	outer := Rect{-50, -50, 100, 100}
	inner := Rect{-40, -40, 20, 20}

	// When/Then
	testing.expect_value(t, rect_contains_rect(outer, inner), true)
}

@(test)
rect_expanded_to_contain_point_when_point_is_outside :: proc(t: ^testing.T) {
	// Given
	rect := Rect{0, 0, 10, 10}
	point := Vec2{20, 5}

	// When
	expanded := rect_expanded_to_contain_point(rect, point)

	// Then
	testing.expect_value(t, expanded, Rect{0, 0, 20, 10})
}

@(test)
rect_expanded_to_contain_point_when_point_is_inside :: proc(t: ^testing.T) {
	// Given a point inside the rect
	rect := Rect{0, 0, 10, 10}
	point := Vec2{5, 5}

	// When
	expanded := rect_expanded_to_contain_point(rect, point)

	// Then
	testing.expect_value(t, expanded, rect)
}

@(test)
rect_split_vertically_returns_left_and_right :: proc(t: ^testing.T) {
	// Given
	rect := Rect{0, 0, 100, 40}

	// When
	left, right := rect_split(rect, 0.25, .Vertical)

	// Then
	testing.expect_value(t, left, Rect{0, 0, 25, 40})
	testing.expect_value(t, right, Rect{25, 0, 75, 40})
}

@(test)
rect_split_horizontally_returns_top_and_bottom :: proc(t: ^testing.T) {
	// Given
	rect := Rect{0, 0, 40, 100}

	// When
	top, bottom := rect_split(rect, 0.75, .Horizontal)

	// Then
	testing.expect_value(t, top, Rect{0, 0, 40, 75})
	testing.expect_value(t, bottom, Rect{0, 75, 40, 25})
}

@(test)
rect_split_clamps_ratio_above_one :: proc(t: ^testing.T) {
	// Given a ratio past the end
	rect := Rect{0, 0, 100, 40}

	// When
	first, second := rect_split(rect, 1.5, .Vertical)

	// Then
	testing.expect_value(t, first, Rect{0, 0, 100, 40})
	testing.expect_value(t, second, Rect{100, 0, 0, 40})
}

@(test)
rect_split_with_negative_size_normalizes_the_parts :: proc(t: ^testing.T) {
	// Given a rect with a negative width
	rect := Rect{100, 0, -100, 40}

	// When
	first, second := rect_split(rect, 0.5, .Vertical)

	// Then
	testing.expect_value(t, first, Rect{0, 0, 50, 40})
	testing.expect_value(t, second, Rect{50, 0, 50, 40})
}

@(test)
rect_left_middle_point_sits_on_the_left_edge :: proc(t: ^testing.T) {
	// Given a rectangle at 10, 20
	rect := Rect{10, 20, 40, 30}

	// When
	point := rect_left_middle_point(rect)

	// Then
	testing.expect_value(t, point, Vec2{10, 35})
}

@(test)
rect_right_middle_point_sits_on_the_right_edge :: proc(t: ^testing.T) {
	// Given a rectangle at 10, 20
	rect := Rect{10, 20, 40, 30}

	// When
	point := rect_right_middle_point(rect)

	// Then
	testing.expect_value(t, point, Vec2{50, 35})
}
