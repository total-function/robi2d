package assetlib

import "base:runtime"
import "core:math"
import "core:testing"

@(private)
_stroke_test_bounds :: proc(polylines: []Polyline) -> Rect {
	bounds: Rect
	has_bounds := false
	for polyline in polylines {
		if len(polyline.points) == 0 {
			continue
		}
		current := polyline_bounds(polyline)
		if !has_bounds {
			bounds = current
			has_bounds = true
		} else {
			bounds = geom_rect_union(bounds, current)
		}
	}
	return bounds
}

@(private)
_stroke_test_all_clockwise :: proc(t: ^testing.T, polylines: []Polyline) {
	for polyline in polylines {
		area := _stroke_signed_area(polyline.points)
		testing.expectf(t, area >= -1e-9, "polygon area is negative: %v", area)
	}
}

@(private)
_stroke_test_farthest_distance :: proc(points: []Vec2, origin: Vec2) -> f64 {
	farthest := f64(0)
	for point in points {
		farthest = max(farthest, _geom_vec2_length(_geom_vec2_sub(point, origin)))
	}
	return farthest
}

@(test)
stroke_expand_draws_horizontal_line_with_butt_caps :: proc(t: ^testing.T) {
	// Given a horizontal line
	points := [2]Vec2{{0, 0}, {10, 0}}
	polylines := []Polyline{{points = points[:], closed = false}}

	// When it is stroked with a width of four and butt caps
	expanded, err := stroke_expand(polylines, 4, .Butt, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then one rectangle covers the line and reaches exactly from end to end
	testing.expect_value(t, len(expanded), 1)
	bounds := _stroke_test_bounds(expanded)
	_geom_test_close(t, bounds.x, 0, 1e-9, "bounds x")
	_geom_test_close(t, bounds.y, -2, 1e-9, "bounds y")
	_geom_test_close(t, bounds.w, 10, 1e-9, "bounds w")
	_geom_test_close(t, bounds.h, 4, 1e-9, "bounds h")
	_stroke_test_all_clockwise(t, expanded)
}

@(test)
stroke_expand_draws_vertical_line_with_width :: proc(t: ^testing.T) {
	// Given a vertical line
	points := [2]Vec2{{3, 1}, {3, 11}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked
	expanded, err := stroke_expand(polylines, 6, .Butt, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then the stroke is six units wide across the line
	bounds := _stroke_test_bounds(expanded)
	_geom_test_close(t, bounds.x, 0, 1e-9, "bounds x")
	_geom_test_close(t, bounds.y, 1, 1e-9, "bounds y")
	_geom_test_close(t, bounds.w, 6, 1e-9, "bounds w")
	_geom_test_close(t, bounds.h, 10, 1e-9, "bounds h")
}

@(test)
stroke_expand_draws_diagonal_line_with_expected_extent :: proc(t: ^testing.T) {
	// Given a diagonal line
	points := [2]Vec2{{0, 0}, {10, 10}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked with a width of two
	expanded, err := stroke_expand(polylines, 2, .Butt, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then the stroke is one unit either side of the diagonal
	bounds := _stroke_test_bounds(expanded)
	half_diagonal: f64 = math.sqrt(2.0) / 2
	_geom_test_close(t, bounds.x, -half_diagonal, 1e-9, "bounds x")
	_geom_test_close(t, bounds.y, -half_diagonal, 1e-9, "bounds y")
	_geom_test_close(t, bounds.w, 10.0 + math.sqrt(2.0), 1e-9, "bounds w")
	_geom_test_close(t, bounds.h, 10.0 + math.sqrt(2.0), 1e-9, "bounds h")
}

@(test)
stroke_expand_round_cap_extends_past_the_end :: proc(t: ^testing.T) {
	// Given a horizontal line
	points := [2]Vec2{{0, 0}, {10, 0}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked with round caps
	expanded, err := stroke_expand(polylines, 4, .Round, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then a circle at each end pushes the bounds out by half the width
	testing.expect_value(t, len(expanded), 3)
	bounds := _stroke_test_bounds(expanded)
	_geom_test_close(t, bounds.x, -2, 1e-9, "bounds x")
	_geom_test_close(t, bounds.w, 14, 1e-9, "bounds w")
	_geom_test_close(t, bounds.y, -2, 1e-9, "bounds y")
	_geom_test_close(t, bounds.h, 4, 1e-9, "bounds h")
}

@(test)
stroke_expand_square_cap_extends_past_the_end :: proc(t: ^testing.T) {
	// Given a horizontal line
	points := [2]Vec2{{0, 0}, {10, 0}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked with square caps
	expanded, err := stroke_expand(polylines, 4, .Square, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then the square caps extend by half the width
	testing.expect_value(t, len(expanded), 3)
	bounds := _stroke_test_bounds(expanded)
	_geom_test_close(t, bounds.x, -2, 1e-9, "bounds x")
	_geom_test_close(t, bounds.w, 14, 1e-9, "bounds w")
}

@(test)
stroke_expand_closed_path_has_no_end_caps :: proc(t: ^testing.T) {
	// Given a closed square
	points := [4]Vec2{{0, 0}, {10, 0}, {10, 10}, {0, 10}}
	polylines := []Polyline{{points = points[:], closed = true}}

	// When it is stroked with round joins and round caps
	expanded, err := stroke_expand(polylines, 2, .Round, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then there are four segments and four joins, and no caps
	testing.expect_value(t, len(expanded), 8)
	for polyline in expanded {
		testing.expect(t, polyline.closed)
	}
	bounds := _stroke_test_bounds(expanded)
	_geom_test_close(t, bounds.x, -1, 1e-9, "bounds x")
	_geom_test_close(t, bounds.y, -1, 1e-9, "bounds y")
	_geom_test_close(t, bounds.w, 12, 1e-9, "bounds w")
	_geom_test_close(t, bounds.h, 12, 1e-9, "bounds h")
	_stroke_test_all_clockwise(t, expanded)
}

@(test)
stroke_expand_supports_bevel_and_miter_joins :: proc(t: ^testing.T) {
	// Given an open right-angle corner
	points := [3]Vec2{{0, 0}, {10, 0}, {10, 10}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked with each join mode
	joins := [3]Stroke_Join{.Bevel, .Miter, .Round}
	for join in joins {
		expanded, err := stroke_expand(polylines, 2, .Butt, join)
		testing.expectf(t, err == .None, "join %v failed: %s", join, stroke_error_string(err))
		if err != .None {
			continue
		}
		testing.expectf(t, len(expanded) > 2, "join %v produced too few polygons", join)
		_stroke_test_all_clockwise(t, expanded)
		stroke_polylines_destroy(expanded)
	}
}

@(test)
stroke_expand_rejects_bad_width :: proc(t: ^testing.T) {
	// Given a line
	points := [2]Vec2{{0, 0}, {10, 0}}
	polylines := []Polyline{{points = points[:]}}

	// When the width is zero, negative, or not a number
	widths := [3]f64{0, -2, math.QNAN_F64}
	for width in widths {
		expanded, err := stroke_expand(polylines, width, .Butt, .Round)

		// Then expansion fails and returns nothing
		testing.expect_value(t, err, Stroke_Error.Invalid_Width)
		testing.expect_value(t, len(expanded), 0)
	}
}

@(test)
stroke_expand_rejects_unknown_cap_and_join :: proc(t: ^testing.T) {
	// Given a line
	points := [2]Vec2{{0, 0}, {10, 0}}
	polylines := []Polyline{{points = points[:]}}

	// When a cap value outside the enum is passed
	_, cap_err := stroke_expand(polylines, 2, Stroke_Cap(7), .Round)

	// Then it is reported, not silently changed
	testing.expect_value(t, cap_err, Stroke_Error.Unsupported_Cap)

	// When a join value outside the enum is passed
	_, join_err := stroke_expand(polylines, 2, .Butt, Stroke_Join(7))

	// Then it is reported, not silently changed
	testing.expect_value(t, join_err, Stroke_Error.Unsupported_Join)
}

@(test)
stroke_expand_zero_length_subpath_draws_round_cap :: proc(t: ^testing.T) {
	// Given a zero-length open subpath
	points := [2]Vec2{{10, 10}, {10, 10}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked with round caps
	expanded, err := stroke_expand(polylines, 4, .Round, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then a circle centered on the point is emitted
	if !testing.expect_value(t, len(expanded), 1) {
		return
	}
	bounds := _stroke_test_bounds(expanded)
	_geom_test_close(t, bounds.x, 8, 1e-9, "bounds x")
	_geom_test_close(t, bounds.y, 8, 1e-9, "bounds y")
	_geom_test_close(t, bounds.w, 4, 1e-9, "bounds w")
	_geom_test_close(t, bounds.h, 4, 1e-9, "bounds h")
}

@(test)
stroke_expand_zero_length_subpath_draws_square_cap :: proc(t: ^testing.T) {
	// Given a zero-length open subpath
	points := [2]Vec2{{10, 10}, {10, 10}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked with square caps
	expanded, err := stroke_expand(polylines, 4, .Square, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then a square centered on the point is emitted
	if !testing.expect_value(t, len(expanded), 1) {
		return
	}
	bounds := _stroke_test_bounds(expanded)
	_geom_test_close(t, bounds.x, 8, 1e-9, "bounds x")
	_geom_test_close(t, bounds.y, 8, 1e-9, "bounds y")
	_geom_test_close(t, bounds.w, 4, 1e-9, "bounds w")
	_geom_test_close(t, bounds.h, 4, 1e-9, "bounds h")
}

@(test)
stroke_expand_zero_length_subpath_with_butt_cap_draws_nothing :: proc(t: ^testing.T) {
	// Given a zero-length open subpath
	points := [2]Vec2{{10, 10}, {10, 10}}
	polylines := []Polyline{{points = points[:]}}

	// When it is stroked with butt caps
	expanded, err := stroke_expand(polylines, 4, .Butt, .Round)
	if !testing.expect_value(t, err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(expanded)

	// Then it emits nothing
	testing.expect_value(t, len(expanded), 0)

	// Given a subpath that is only a moveto
	single_points := [1]Vec2{{10, 10}}
	single := []Polyline{{points = single_points[:]}}

	// When it is stroked with round caps
	single_expanded, single_err := stroke_expand(single, 4, .Round, .Round)
	if !testing.expect_value(t, single_err, Stroke_Error.None) {
		return
	}
	defer stroke_polylines_destroy(single_expanded)

	// Then it also emits nothing
	testing.expect_value(t, len(single_expanded), 0)
}

@(test)
stroke_expand_miter_join_obeys_the_limit :: proc(t: ^testing.T) {
	// Given corners that turn 150 and 160 degrees
	turns := [2]f64{150, 160}
	expected_farthest := [2]f64{3.8, 1}
	for turn, index in turns {
		radians := turn * math.PI / 180
		next := Vec2{10 + 10 * math.cos(radians), 10 * math.sin(radians)}
		points := [3]Vec2{{0, 0}, {10, 0}, next}
		polylines := []Polyline{{points = points[:]}}

		// When the corner is stroked with a miter join
		expanded, err := stroke_expand(polylines, 2, .Butt, .Miter)
		if !testing.expect_value(t, err, Stroke_Error.None) {
			continue
		}
		if !testing.expect_value(t, len(expanded), 3) {
			stroke_polylines_destroy(expanded)
			continue
		}

		// Then the join polygon stays inside or falls back to a bevel
		farthest := _stroke_test_farthest_distance(expanded[2].points, Vec2{10, 0})
		if index == 0 {
			testing.expectf(
				t,
				farthest > expected_farthest[index],
				"miter inside the limit reached only %v",
				farthest,
			)
		} else {
			testing.expectf(
				t,
				farthest < expected_farthest[index] + 0.5,
				"miter past the limit reached %v",
				farthest,
			)
		}
		stroke_polylines_destroy(expanded)
	}
}

@(private)
_Stroke_Test_Allocator :: struct {
	backing:     runtime.Allocator,
	fail_after:  int,
	allocations: int,
}

@(private)
_stroke_test_allocator :: proc(state: ^_Stroke_Test_Allocator) -> runtime.Allocator {
	return runtime.Allocator{procedure = _stroke_test_alloc_proc, data = state}
}

@(private)
_stroke_test_alloc_proc :: proc(
	allocator_data: rawptr,
	mode: runtime.Allocator_Mode,
	size, alignment: int,
	old_memory: rawptr,
	old_size: int,
	loc := #caller_location,
) -> (
	[]byte,
	runtime.Allocator_Error,
) {
	state := cast(^_Stroke_Test_Allocator)allocator_data
	if mode == .Alloc || mode == .Alloc_Non_Zeroed {
		if state.allocations >= state.fail_after {
			return nil, .Out_Of_Memory
		}
		state.allocations += 1
	}
	return state.backing.procedure(
		state.backing.data,
		mode,
		size,
		alignment,
		old_memory,
		old_size,
		loc,
	)
}

@(test)
stroke_expand_returns_no_partial_output_on_allocation_failure :: proc(t: ^testing.T) {
	// Given a corner that needs several allocations
	points := [3]Vec2{{0, 0}, {10, 0}, {10, 10}}
	polylines := []Polyline{{points = points[:]}}

	// When each allocation in turn fails
	failures := 0
	for fail_after in 1 ..= 8 {
		state := _Stroke_Test_Allocator {
			backing    = context.allocator,
			fail_after = fail_after,
		}
		allocator := _stroke_test_allocator(&state)
		expanded, err := stroke_expand(polylines, 2, .Round, .Round, allocator)
		if err == .None {
			stroke_polylines_destroy(expanded, allocator)
			continue
		}

		// Then the error is reported and no short polygon escapes
		failures += 1
		testing.expect_value(t, err, Stroke_Error.Allocation_Failed)
		testing.expect_value(t, len(expanded), 0)
	}
	testing.expect(t, failures > 0, "the test did not reach an allocation failure")
}
