#+build !js
package engine

import "core:testing"

@(private)
_collision_test_close :: proc(a, b: f32) -> bool {
	return abs(a - b) <= 0.0001
}

@(test)
collision_circle_circle_reports_overlap :: proc(t: ^testing.T) {
	// Given
	circle_a := Circle {
		center = {0, 0},
		radius = 2,
	}
	circle_b := Circle {
		center = {3, 0},
		radius = 2,
	}

	// When
	contact, hit := collision_circle_circle(circle_a, circle_b)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(contact.depth, 1))
	testing.expect(t, _collision_test_close(contact.normal.x, -1))
	testing.expect(t, _collision_test_close(contact.normal.y, 0))
}

@(test)
collision_circle_circle_rejects_separated_circles :: proc(t: ^testing.T) {
	// Given
	circle_a := Circle {
		center = {0, 0},
		radius = 2,
	}
	circle_b := Circle {
		center = {5, 0},
		radius = 2,
	}

	// When
	_, hit := collision_circle_circle(circle_a, circle_b)

	// Then
	testing.expect_value(t, hit, false)
}

@(test)
collision_circle_rect_reports_side_contact :: proc(t: ^testing.T) {
	// Given
	circle := Circle {
		center = {0, 5},
		radius = 2,
	}
	rect := Rect{1, 0, 10, 10}

	// When
	contact, hit := collision_circle_rect(circle, rect)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(contact.depth, 1))
	testing.expect(t, _collision_test_close(contact.normal.x, -1))
	testing.expect(t, _collision_test_close(contact.normal.y, 0))
	testing.expect(t, _collision_test_close(contact.point.x, 1))
	testing.expect(t, _collision_test_close(contact.point.y, 5))
}

@(test)
collision_circle_rect_pushes_a_center_inside_the_rect :: proc(t: ^testing.T) {
	// Given
	circle := Circle {
		center = {5, 5},
		radius = 1,
	}
	rect := Rect{0, 0, 10, 10}

	// When
	contact, hit := collision_circle_rect(circle, rect)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(contact.depth, 6))
	testing.expect(t, _collision_test_close(contact.normal.x, -1))
	testing.expect(t, _collision_test_close(contact.normal.y, 0))
}

@(test)
collision_circle_rect_rejects_separated_shapes :: proc(t: ^testing.T) {
	// Given
	circle := Circle {
		center = {20, 20},
		radius = 1,
	}
	rect := Rect{0, 0, 10, 10}

	// When
	_, hit := collision_circle_rect(circle, rect)

	// Then
	testing.expect_value(t, hit, false)
}

@(test)
collision_rect_rect_reports_the_smallest_axis :: proc(t: ^testing.T) {
	// Given
	rect_a := Rect{0, 0, 10, 10}
	rect_b := Rect{8, 0, 10, 10}

	// When
	contact, hit := collision_rect_rect(rect_a, rect_b)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(contact.depth, 2))
	testing.expect(t, _collision_test_close(contact.normal.x, -1))
	testing.expect(t, _collision_test_close(contact.normal.y, 0))
}

@(test)
collision_rect_rect_rejects_touching_edges :: proc(t: ^testing.T) {
	// Given
	rect_a := Rect{0, 0, 10, 10}
	rect_b := Rect{10, 0, 10, 10}

	// When
	_, hit := collision_rect_rect(rect_a, rect_b)

	// Then
	testing.expect_value(t, hit, false)
}

@(test)
collision_point_tests_include_edges :: proc(t: ^testing.T) {
	// Given
	circle := Circle {
		center = {0, 0},
		radius = 2,
	}
	rect := Rect{0, 0, 10, 10}

	// When
	circle_hit := collision_point_circle({2, 0}, circle)
	rect_hit := collision_point_rect({10, 10}, rect)
	rect_miss := collision_point_rect({11, 5}, rect)

	// Then
	testing.expect_value(t, circle_hit, true)
	testing.expect_value(t, rect_hit, true)
	testing.expect_value(t, rect_miss, false)
}

@(test)
collision_line_line_reports_crossing_point :: proc(t: ^testing.T) {
	// Given
	line_a := Line {
		start = {0, 0},
		end   = {10, 10},
	}
	line_b := Line {
		start = {0, 10},
		end   = {10, 0},
	}

	// When
	intersection, hit := collision_line_line(line_a, line_b)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(intersection.point.x, 5))
	testing.expect(t, _collision_test_close(intersection.point.y, 5))
	testing.expect(t, _collision_test_close(intersection.t, 0.5))
	testing.expect(t, _collision_test_close(intersection.u, 0.5))
}

@(test)
collision_line_line_rejects_parallel_lines :: proc(t: ^testing.T) {
	// Given
	line_a := Line {
		start = {0, 0},
		end   = {10, 0},
	}
	line_b := Line {
		start = {0, 5},
		end   = {10, 5},
	}

	// When
	_, hit := collision_line_line(line_a, line_b)

	// Then
	testing.expect_value(t, hit, false)
}

@(test)
collision_line_rect_reports_entry_contact :: proc(t: ^testing.T) {
	// Given
	line := Line {
		start = {-5, 5},
		end   = {15, 5},
	}
	rect := Rect{0, 0, 10, 10}

	// When
	contact, hit := collision_line_rect(line, rect)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(contact.point.x, 0))
	testing.expect(t, _collision_test_close(contact.point.y, 5))
	testing.expect(t, _collision_test_close(contact.normal.x, -1))
	testing.expect(t, _collision_test_close(contact.t, 0.25))
}

@(test)
collision_line_rect_reports_the_start_when_inside :: proc(t: ^testing.T) {
	// Given
	line := Line {
		start = {5, 5},
		end   = {15, 5},
	}
	rect := Rect{0, 0, 10, 10}

	// When
	contact, hit := collision_line_rect(line, rect)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(contact.point.x, 5))
	testing.expect(t, _collision_test_close(contact.point.y, 5))
	testing.expect_value(t, contact.t, f32(0))
}

@(test)
collision_polygon_polygon_reports_overlap :: proc(t: ^testing.T) {
	// Given
	points_a := [4]Vec2{{0, 0}, {10, 0}, {10, 10}, {0, 10}}
	points_b := [4]Vec2{{8, 0}, {18, 0}, {18, 10}, {8, 10}}

	// When
	contact, hit := collision_polygon_polygon(Polygon{points_a[:]}, Polygon{points_b[:]})

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, _collision_test_close(contact.depth, 2))
	testing.expect(t, _collision_test_close(contact.normal.x, -1))
	testing.expect(t, _collision_test_close(contact.normal.y, 0))
}

@(test)
collision_polygon_polygon_rejects_separated_shapes :: proc(t: ^testing.T) {
	// Given
	points_a := [4]Vec2{{0, 0}, {10, 0}, {10, 10}, {0, 10}}
	points_b := [4]Vec2{{20, 0}, {30, 0}, {30, 10}, {20, 10}}

	// When
	_, hit := collision_polygon_polygon(Polygon{points_a[:]}, Polygon{points_b[:]})

	// Then
	testing.expect_value(t, hit, false)
}

@(test)
collision_polygon_rect_reports_overlap :: proc(t: ^testing.T) {
	// Given
	points := [4]Vec2{{-5, -5}, {5, -5}, {5, 5}, {-5, 5}}
	rect := Rect{0, 0, 10, 10}

	// When
	contact, hit := collision_polygon_rect(Polygon{points[:]}, rect)

	// Then
	testing.expect_value(t, hit, true)
	testing.expect(t, contact.depth > 0)
	testing.expect(t, contact.depth <= 10)
}
