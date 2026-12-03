#+build !js
package engine

import "core:math"
import "core:testing"

@(test)
shapes_rounded_rect_points_with_zero_radius_returns_four_corners :: proc(t: ^testing.T) {
	// Given a rounded rect with no rounding
	rect := Rect{0, 0, 100, 50}

	// When
	points := shapes_rounded_rect_points(rect, 0, 4, context.allocator)
	defer delete(points, context.allocator)

	// Then
	testing.expect_value(t, len(points), 4)
	testing.expect_value(t, points[0], Vec2{0, 0})
	testing.expect_value(t, points[1], Vec2{100, 0})
	testing.expect_value(t, points[2], Vec2{100, 50})
	testing.expect_value(t, points[3], Vec2{0, 50})
}

@(test)
shapes_rounded_rect_points_counts_corner_segments :: proc(t: ^testing.T) {
	// Given two segments per corner
	rect := Rect{0, 0, 100, 50}

	// When
	points := shapes_rounded_rect_points(rect, 5, 2, context.allocator)
	defer delete(points, context.allocator)

	// Then four corners each contribute three points
	testing.expect_value(t, len(points), 12)
}

@(test)
shapes_rounded_rect_points_start_on_the_left_edge :: proc(t: ^testing.T) {
	// Given a rounded rect with a 5 pixel radius
	rect := Rect{0, 0, 100, 50}

	// When
	points := shapes_rounded_rect_points(rect, 5, 4, context.allocator)
	defer delete(points, context.allocator)

	// Then the first point is on the left edge below the top-left corner
	testing.expectf(t, abs(points[0].x) < 0.0001, "x was %v", points[0].x)
	testing.expectf(t, abs(points[0].y - 5) < 0.0001, "y was %v", points[0].y)
}

@(test)
shapes_rounded_rect_points_clamps_large_radius :: proc(t: ^testing.T) {
	// Given a radius larger than half of the short side
	rect := Rect{0, 0, 20, 10}

	// When
	points := shapes_rounded_rect_points(rect, 100, 2, context.allocator)
	defer delete(points, context.allocator)

	// Then the corner radius is 5, so the first point is at y = 5
	testing.expectf(t, abs(points[0].y - 5) < 0.0001, "y was %v", points[0].y)
}

@(test)
shapes_ellipse_points_returns_requested_count :: proc(t: ^testing.T) {
	// Given
	center := Vec2{10, 20}
	radius := Vec2{30, 15}

	// When
	points := shapes_ellipse_points(center, radius, 8, context.allocator)
	defer delete(points, context.allocator)

	// Then
	testing.expect_value(t, len(points), 8)
}

@(test)
shapes_ellipse_points_start_on_the_positive_x_axis :: proc(t: ^testing.T) {
	// Given
	center := Vec2{10, 20}
	radius := Vec2{30, 15}

	// When
	points := shapes_ellipse_points(center, radius, 8, context.allocator)
	defer delete(points, context.allocator)

	// Then
	testing.expectf(t, abs(points[0].x - 40) < 0.0001, "x was %v", points[0].x)
	testing.expectf(t, abs(points[0].y - 20) < 0.0001, "y was %v", points[0].y)
}

@(test)
shapes_ellipse_points_with_zero_radius_stay_at_center :: proc(t: ^testing.T) {
	// Given
	center := Vec2{10, 20}

	// When
	points := shapes_ellipse_points(center, {}, 8, context.allocator)
	defer delete(points, context.allocator)

	// Then
	testing.expect_value(t, len(points), 8)
	for point in points {
		testing.expect_value(t, point, center)
	}
}

@(test)
shapes_arc_points_include_both_ends :: proc(t: ^testing.T) {
	// Given a quarter circle from 0 to half pi
	center := Vec2{10, 20}
	radius := f32(5)

	// When
	points := shapes_arc_points(center, radius, 0, math.PI / 2, 4, context.allocator)
	defer delete(points, context.allocator)

	// Then
	testing.expect_value(t, len(points), 5)
	testing.expectf(t, abs(points[0].x - 15) < 0.0001, "start x was %v", points[0].x)
	testing.expectf(t, abs(points[0].y - 20) < 0.0001, "start y was %v", points[0].y)
	testing.expectf(t, abs(points[4].x - 10) < 0.0001, "end x was %v", points[4].x)
	testing.expectf(t, abs(points[4].y - 25) < 0.0001, "end y was %v", points[4].y)
}

@(test)
shapes_arc_points_with_equal_angles_is_empty :: proc(t: ^testing.T) {
	// Given an arc that starts and ends at the same angle
	// When
	points := shapes_arc_points({0, 0}, 5, 1, 1, 4, context.allocator)
	defer delete(points, context.allocator)

	// Then
	testing.expect_value(t, len(points), 0)
}

@(test)
shapes_arc_points_with_no_segments_is_empty :: proc(t: ^testing.T) {
	// Given an arc with no segments
	// When
	points := shapes_arc_points({0, 0}, 5, 0, math.PI, 0, context.allocator)
	defer delete(points, context.allocator)

	// Then
	testing.expect_value(t, len(points), 0)
}

@(test)
shapes_outline_placement_defaults_per_shape :: proc(t: ^testing.T) {
	// Given options with no placement
	options := Draw_Options{}

	// When the rectangle and circle defaults are read
	rectangle := _draw_options_placement(options, .Inside)
	circle := _draw_options_placement(options, .Center)

	// Then each keeps its old default
	testing.expect_value(t, rectangle, Outline_Placement.Inside)
	testing.expect_value(t, circle, Outline_Placement.Center)
}

@(test)
shapes_outline_placement_uses_the_option_value :: proc(t: ^testing.T) {
	// Given options with an outside placement
	options := Draw_Options {
		placement = Outline_Placement.Outside,
	}

	// When the placement is read
	placement := _draw_options_placement(options, .Center)

	// Then the option wins over the default
	testing.expect_value(t, placement, Outline_Placement.Outside)
}
