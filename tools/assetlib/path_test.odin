package assetlib

import "core:math"
import "core:testing"

@(private)
_path_test_parse :: proc(t: ^testing.T, text: string) -> Path {
	path, err := path_parse_svg(text)
	if !testing.expectf(
		t,
		err == .None,
		"expected %q to parse, got %s",
		text,
		path_error_string(err),
	) {
		return {}
	}
	return path
}

@(test)
path_parse_svg_reads_absolute_and_relative_commands :: proc(t: ^testing.T) {
	// Given a path that mixes absolute and relative commands
	path := _path_test_parse(t, "M 10 20 L 30 40 l 5 -5 H 50 h -10 V 60 v 5 Z")
	defer path_destroy(&path)

	// Then every command has the expected kind and endpoint
	if !testing.expect_value(t, len(path.commands), 8) {
		return
	}
	_geom_test_close(t, path.commands[0].to.x, 10, 1e-12, "move x")
	_geom_test_close(t, path.commands[0].to.y, 20, 1e-12, "move y")
	_geom_test_close(t, path.commands[1].to.x, 30, 1e-12, "line x")
	_geom_test_close(t, path.commands[1].to.y, 40, 1e-12, "line y")
	_geom_test_close(t, path.commands[2].to.x, 35, 1e-12, "relative line x")
	_geom_test_close(t, path.commands[2].to.y, 35, 1e-12, "relative line y")
	_geom_test_close(t, path.commands[3].to.x, 50, 1e-12, "horizontal x")
	_geom_test_close(t, path.commands[3].to.y, 35, 1e-12, "horizontal y")
	_geom_test_close(t, path.commands[4].to.x, 40, 1e-12, "relative horizontal x")
	_geom_test_close(t, path.commands[5].to.y, 60, 1e-12, "vertical y")
	_geom_test_close(t, path.commands[6].to.y, 65, 1e-12, "relative vertical y")
	testing.expect_value(t, path.commands[7].kind, Path_Command_Kind.Close)
	_geom_test_close(t, path.commands[7].to.x, 10, 1e-12, "close x")
	_geom_test_close(t, path.commands[7].to.y, 20, 1e-12, "close y")
}

@(test)
path_parse_svg_repeats_coordinate_sets :: proc(t: ^testing.T) {
	// Given an absolute line command with three coordinate pairs
	path := _path_test_parse(t, "M0 0 L10 0 20 0 30 0")
	defer path_destroy(&path)

	// Then the repeated pairs become separate line commands
	if !testing.expect_value(t, len(path.commands), 4) {
		return
	}
	_geom_test_close(t, path.commands[3].to.x, 30, 1e-12, "last line x")

	// When a relative moveto carries further pairs
	relative := _path_test_parse(t, "m 5 5 10 0 10 0")
	defer path_destroy(&relative)

	// Then each pair advances from the previous point as a line
	if !testing.expect_value(t, len(relative.commands), 3) {
		return
	}
	testing.expect_value(t, relative.commands[0].kind, Path_Command_Kind.Move)
	testing.expect_value(t, relative.commands[1].kind, Path_Command_Kind.Line)
	_geom_test_close(t, relative.commands[1].to.x, 15, 1e-12, "relative repeated x")
	_geom_test_close(t, relative.commands[2].to.x, 25, 1e-12, "relative repeated last x")
}

@(test)
path_parse_svg_smooth_cubic_reflects_control :: proc(t: ^testing.T) {
	// Given a cubic followed by a smooth cubic
	path := _path_test_parse(t, "M0 0 C10 0 10 10 20 10 S30 20 40 10")
	defer path_destroy(&path)

	// Then the smooth cubic reflects the previous second control point
	if !testing.expect_value(t, len(path.commands), 3) {
		return
	}
	_geom_test_close(t, path.commands[2].control1.x, 30, 1e-12, "reflected x")
	_geom_test_close(t, path.commands[2].control1.y, 10, 1e-12, "reflected y")
	_geom_test_close(t, path.commands[2].to.x, 40, 1e-12, "endpoint x")
}

@(test)
path_parse_svg_smooth_quad_reflects_control :: proc(t: ^testing.T) {
	// Given a quadratic followed by a smooth quadratic
	path := _path_test_parse(t, "M0 0 Q10 0 20 10 T40 10")
	defer path_destroy(&path)

	// Then the smooth quadratic reflects the previous control point
	if !testing.expect_value(t, len(path.commands), 3) {
		return
	}
	_geom_test_close(t, path.commands[2].control1.x, 30, 1e-12, "reflected x")
	_geom_test_close(t, path.commands[2].control1.y, 20, 1e-12, "reflected y")
	_geom_test_close(t, path.commands[2].to.x, 40, 1e-12, "endpoint x")
}

@(test)
path_parse_svg_reads_exponent_numbers :: proc(t: ^testing.T) {
	// Given numbers with exponent notation and a leading dot
	path := _path_test_parse(t, "M 1e1 2e0 L .5e1 -1e-1")
	defer path_destroy(&path)

	// Then the values are parsed as decimal numbers
	if !testing.expect_value(t, len(path.commands), 2) {
		return
	}
	_geom_test_close(t, path.commands[0].to.x, 10, 1e-12, "move x")
	_geom_test_close(t, path.commands[0].to.y, 2, 1e-12, "move y")
	_geom_test_close(t, path.commands[1].to.x, 5, 1e-12, "line x")
	_geom_test_close(t, path.commands[1].to.y, -0.1, 1e-12, "line y")
}

@(test)
path_parse_svg_reads_arc_fields :: proc(t: ^testing.T) {
	// Given an elliptical arc command
	path := _path_test_parse(t, "M0 0 A 10 20 30 1 0 40 50")
	defer path_destroy(&path)

	// Then every arc parameter is stored
	if !testing.expect_value(t, len(path.commands), 2) {
		return
	}
	arc := path.commands[1]
	testing.expect_value(t, arc.kind, Path_Command_Kind.Arc)
	_geom_test_close(t, arc.radius_x, 10, 1e-12, "radius x")
	_geom_test_close(t, arc.radius_y, 20, 1e-12, "radius y")
	_geom_test_close(t, arc.rotation_degrees, 30, 1e-12, "rotation")
	testing.expect(t, arc.large_arc)
	testing.expect(t, !arc.sweep)
	_geom_test_close(t, arc.to.x, 40, 1e-12, "endpoint x")
	_geom_test_close(t, arc.to.y, 50, 1e-12, "endpoint y")
}

@(test)
path_flatten_rect_has_one_closed_polyline :: proc(t: ^testing.T) {
	// Given a rectangle path
	path, path_err := path_rect(Rect{x = 1, y = 2, w = 10, h = 5})
	if !testing.expect_value(t, path_err, Path_Error.None) {
		return
	}
	defer path_destroy(&path)

	// When it is flattened
	polylines, flatten_err := path_flatten(path)
	if !testing.expect_value(t, flatten_err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polylines)

	// Then there is one closed polyline with the four corners and the start
	if !testing.expect_value(t, len(polylines), 1) {
		return
	}
	testing.expect(t, polylines[0].closed)
	testing.expect_value(t, len(polylines[0].points), 5)
	bounds := polyline_bounds(polylines[0])
	_geom_test_close(t, bounds.x, 1, 1e-12, "bounds x")
	_geom_test_close(t, bounds.y, 2, 1e-12, "bounds y")
	_geom_test_close(t, bounds.w, 10, 1e-12, "bounds w")
	_geom_test_close(t, bounds.h, 5, 1e-12, "bounds h")
}

@(test)
path_flatten_circle_is_smooth_and_bounded :: proc(t: ^testing.T) {
	// Given a circle path
	path, path_err := path_circle(Vec2{10, 20}, 10)
	if !testing.expect_value(t, path_err, Path_Error.None) {
		return
	}
	defer path_destroy(&path)

	// When it is flattened
	polylines, flatten_err := path_flatten(path, 0.1)
	if !testing.expect_value(t, flatten_err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polylines)

	// Then the curve has many points and the expected bounds
	if !testing.expect_value(t, len(polylines), 1) {
		return
	}
	testing.expect(t, len(polylines[0].points) > 16)
	bounds := polyline_bounds(polylines[0])
	_geom_test_close(t, bounds.x, 0, 1e-6, "bounds x")
	_geom_test_close(t, bounds.y, 10, 1e-6, "bounds y")
	_geom_test_close(t, bounds.w, 20, 1e-6, "bounds w")
	_geom_test_close(t, bounds.h, 20, 1e-6, "bounds h")
}

@(test)
path_flatten_samples_arc_by_radius :: proc(t: ^testing.T) {
	// Given a half circle drawn with a sweep arc
	path := _path_test_parse(t, "M0 0 A 10 10 0 0 1 20 0 Z")
	defer path_destroy(&path)

	// When it is flattened at a fine tolerance
	polylines, flatten_err := path_flatten(path, 0.2)
	if !testing.expect_value(t, flatten_err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polylines)

	// Then the sampled arc stays on the expected circle
	if !testing.expect_value(t, len(polylines), 1) {
		return
	}
	bounds := polyline_bounds(polylines[0])
	_geom_test_close(t, bounds.x, 0, 0.3, "bounds x")
	_geom_test_close(t, bounds.w, 20, 0.3, "bounds w")
	_geom_test_close(t, bounds.y, -10, 0.3, "bounds y")
	_geom_test_close(t, bounds.h, 10, 0.3, "bounds h")
}

@(test)
path_transform_moves_points_and_controls :: proc(t: ^testing.T) {
	// Given a cubic and a scale plus translation
	path := _path_test_parse(t, "M0 0 C0 10 10 10 10 0")
	defer path_destroy(&path)
	transform := geom_multiply(geom_translate(5, 7), geom_scale(2, 2))

	// When the path is transformed
	transformed, transform_err := path_transform(path, transform)
	if !testing.expect_value(t, transform_err, Path_Error.None) {
		return
	}
	defer path_destroy(&transformed)

	// Then endpoints and control points move together
	if !testing.expect_value(t, len(transformed.commands), 2) {
		return
	}
	_geom_test_close(t, transformed.commands[1].to.x, 25, 1e-12, "endpoint x")
	_geom_test_close(t, transformed.commands[1].to.y, 7, 1e-12, "endpoint y")
	_geom_test_close(t, transformed.commands[1].control1.x, 5, 1e-12, "control1 x")
	_geom_test_close(t, transformed.commands[1].control1.y, 27, 1e-12, "control1 y")
	_geom_test_close(t, transformed.commands[1].control2.x, 25, 1e-12, "control2 x")
	_geom_test_close(t, transformed.commands[1].control2.y, 27, 1e-12, "control2 y")
}

@(test)
path_transform_converts_arcs_to_cubics :: proc(t: ^testing.T) {
	// Given an arc path
	path := _path_test_parse(t, "M0 0 A 10 10 0 0 1 20 0")
	defer path_destroy(&path)

	// When the path is scaled
	transformed, transform_err := path_transform(path, geom_scale(2, 2))
	if !testing.expect_value(t, transform_err, Path_Error.None) {
		return
	}
	defer path_destroy(&transformed)

	// Then the arc becomes cubic segments with a transformed endpoint
	if !testing.expect_value(t, len(transformed.commands), 3) {
		return
	}
	testing.expect_value(t, transformed.commands[1].kind, Path_Command_Kind.Cubic)
	testing.expect_value(t, transformed.commands[2].kind, Path_Command_Kind.Cubic)
	_geom_test_close(t, transformed.commands[2].to.x, 40, 1e-9, "endpoint x")
	_geom_test_close(t, transformed.commands[2].to.y, 0, 1e-9, "endpoint y")
}

@(test)
path_transform_drops_zero_length_lines :: proc(t: ^testing.T) {
	// Given a path whose first line a scale collapses onto its start point
	path := _path_test_parse(t, "M0 0 L10 0 L0 10")
	defer path_destroy(&path)

	// When x is scaled to zero
	transformed, err := path_transform(path, geom_scale(0, 1))
	if !testing.expect_value(t, err, Path_Error.None) {
		return
	}
	defer path_destroy(&transformed)

	// Then the collapsed line is dropped and the visible line remains
	if !testing.expect_value(t, len(transformed.commands), 2) {
		return
	}
	testing.expect_value(t, transformed.commands[0].kind, Path_Command_Kind.Move)
	testing.expect_value(t, transformed.commands[1].kind, Path_Command_Kind.Line)
	_geom_test_close(t, transformed.commands[1].to.x, 0, 1e-12, "line x")
	_geom_test_close(t, transformed.commands[1].to.y, 10, 1e-12, "line y")
}

@(test)
path_parse_svg_reports_error_position_and_problem :: proc(t: ^testing.T) {
	// Given inputs with different malformed parts
	cases := []struct {
		text:     string,
		error:    Path_Error,
		position: int,
	} {
		{"L 0 0", .Missing_Command, 0},
		{"M0 0 X 1 1", .Unknown_Command, 5},
		{"M0 0 L 10", .Missing_Number, 9},
		{"M 1e 2", .Invalid_Number, 2},
		{"M0 0 A 5 5 0 2 0 10 10", .Invalid_Arc, 13},
		{"M0 0 L 1 2 3", .Missing_Number, 12},
	}

	for item in cases {
		// When the input is parsed
		info: Path_Error_Info
		path, err := path_parse_svg_with_info(item.text, &info)

		// Then the error kind and byte offset are reported
		testing.expectf(
			t,
			err == item.error,
			"%q: got %s, want %s",
			item.text,
			path_error_string(err),
			path_error_string(item.error),
		)
		testing.expectf(
			t,
			info.position == item.position,
			"%q: got position %d, want %d",
			item.text,
			info.position,
			item.position,
		)
		testing.expectf(t, info.message != "", "%q: message is empty", item.text)
		testing.expect_value(t, len(path.commands), 0)
	}
}

@(test)
path_constructors_build_expected_commands :: proc(t: ^testing.T) {
	// Given a rectangle path
	rect_path, rect_err := path_rect(Rect{x = 1, y = 2, w = 4, h = 6})
	if !testing.expect_value(t, rect_err, Path_Error.None) {
		return
	}
	defer path_destroy(&rect_path)

	// Then it moves, draws three sides, and closes
	if !testing.expect_value(t, len(rect_path.commands), 5) {
		return
	}
	testing.expect_value(t, rect_path.commands[0].kind, Path_Command_Kind.Move)
	testing.expect_value(t, rect_path.commands[4].kind, Path_Command_Kind.Close)
	_geom_test_close(t, rect_path.commands[2].to.x, 5, 1e-12, "rectangle right")
	_geom_test_close(t, rect_path.commands[2].to.y, 8, 1e-12, "rectangle bottom")

	// When a polygon path is built from three points
	points := [3]Vec2{{0, 0}, {4, 0}, {0, 4}}
	polygon_path, polygon_err := path_polygon(points[:])
	if !testing.expect_value(t, polygon_err, Path_Error.None) {
		return
	}
	defer path_destroy(&polygon_path)

	// Then it has one move, two lines, and a close
	testing.expect_value(t, len(polygon_path.commands), 4)
	testing.expect_value(t, polygon_path.commands[1].kind, Path_Command_Kind.Line)
	testing.expect_value(t, polygon_path.commands[2].kind, Path_Command_Kind.Line)
	testing.expect_value(t, polygon_path.commands[3].kind, Path_Command_Kind.Close)
}

@(test)
path_bounds_reports_rectangle_and_ellipse :: proc(t: ^testing.T) {
	// Given a rectangle path and a tolerance
	rect_path, rect_err := path_rect(Rect{x = 10, y = 20, w = 30, h = 40})
	if !testing.expect_value(t, rect_err, Path_Error.None) {
		return
	}
	defer path_destroy(&rect_path)

	// Then the bounds match the rectangle inflated by the tolerance
	bounds, bounds_err := path_bounds(rect_path, 0.25)
	if !testing.expect_value(t, bounds_err, Path_Error.None) {
		return
	}
	_geom_test_close(t, bounds.x, 9.75, 1e-9, "rectangle bounds x")
	_geom_test_close(t, bounds.y, 19.75, 1e-9, "rectangle bounds y")
	_geom_test_close(t, bounds.w, 30.5, 1e-9, "rectangle bounds w")
	_geom_test_close(t, bounds.h, 40.5, 1e-9, "rectangle bounds h")

	// Given an ellipse path
	ellipse_path, ellipse_err := path_ellipse(Vec2{50, 50}, 20, 10)
	if !testing.expect_value(t, ellipse_err, Path_Error.None) {
		return
	}
	defer path_destroy(&ellipse_path)

	// Then the bounds match the radii plus the tolerance
	ellipse_bounds, ellipse_bounds_err := path_bounds(ellipse_path, 0.25)
	if !testing.expect_value(t, ellipse_bounds_err, Path_Error.None) {
		return
	}
	_geom_test_close(t, ellipse_bounds.x, 29.75, 1e-9, "ellipse bounds x")
	_geom_test_close(t, ellipse_bounds.y, 39.75, 1e-9, "ellipse bounds y")
	_geom_test_close(t, ellipse_bounds.w, 40.5, 1e-9, "ellipse bounds w")
	_geom_test_close(t, ellipse_bounds.h, 20.5, 1e-9, "ellipse bounds h")
}

@(test)
path_bounds_is_conservative_for_curves :: proc(t: ^testing.T) {
	// Given a cubic whose peak falls between flattened vertices
	path := _path_test_parse(t, "M0 0 C0 10 10 20 10 0")
	defer path_destroy(&path)
	tolerance := 0.5

	// When the path is flattened and both bounds are computed
	polylines, flatten_err := path_flatten(path, tolerance)
	if !testing.expect_value(t, flatten_err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polylines)
	if !testing.expect_value(t, len(polylines), 1) {
		return
	}
	flattened := polyline_bounds(polylines[0])
	bounds, bounds_err := path_bounds(path, tolerance)
	if !testing.expect_value(t, bounds_err, Path_Error.None) {
		return
	}

	// Then the flattened vertices clip the true peak and the reported bounds
	// reach past it
	true_peak := 20 / math.sqrt(f64(3))
	flattened_peak := flattened.y + flattened.h
	reported_peak := bounds.y + bounds.h
	_geom_test_close(t, flattened_peak, 11.42578125, 1e-9, "flattened peak")
	testing.expectf(
		t,
		flattened_peak < true_peak,
		"flattened peak %v does not clip %v",
		flattened_peak,
		true_peak,
	)
	testing.expectf(
		t,
		reported_peak >= true_peak,
		"reported peak %v does not contain %v",
		reported_peak,
		true_peak,
	)
}

@(test)
path_bounds_reports_empty_path_as_none :: proc(t: ^testing.T) {
	// Given an empty path
	path, parse_err := path_parse_svg("")
	if !testing.expect_value(t, parse_err, Path_Error.None) {
		return
	}
	defer path_destroy(&path)

	// When its bounds are computed
	bounds, bounds_err := path_bounds(path)

	// Then the result is the zero rectangle with no error
	testing.expect_value(t, bounds_err, Path_Error.None)
	testing.expect_value(t, bounds, Rect{})
}

@(test)
path_flatten_arc_honors_large_arc_and_sweep :: proc(t: ^testing.T) {
	// Given the four large-arc and sweep combinations for one arc
	cases := []struct {
		text:   string,
		left:   f64,
		top:    f64,
		width:  f64,
		height: f64,
	} {
		{"M0 0 A 10 10 0 0 0 10 10", 0, 0, 10, 10},
		{"M0 0 A 10 10 0 0 1 10 10", 0, 0, 10, 10},
		{
			"M0 0 A 10 10 0 1 0 10 10",
			-9.898214418809328,
			0,
			19.898214418809328,
			19.898214418809324,
		},
		{
			"M0 0 A 10 10 0 1 1 10 10",
			0,
			-9.898214418809328,
			19.898214418809324,
			19.898214418809328,
		},
	}

	for item in cases {
		// When the arc is flattened
		path := _path_test_parse(t, item.text)
		polylines, flatten_err := path_flatten(path)
		path_destroy(&path)
		if !testing.expect_value(t, flatten_err, Path_Error.None) {
			continue
		}
		if !testing.expect_value(t, len(polylines), 1) {
			path_polylines_destroy(polylines)
			continue
		}

		// Then the bounds show the expected side and extent
		bounds := polyline_bounds(polylines[0])
		_geom_test_close(t, bounds.x, item.left, 1e-6, item.text)
		_geom_test_close(t, bounds.y, item.top, 1e-6, item.text)
		_geom_test_close(t, bounds.w, item.width, 1e-6, item.text)
		_geom_test_close(t, bounds.h, item.height, 1e-6, item.text)
		path_polylines_destroy(polylines)
	}
}

@(test)
path_parse_svg_rejects_negative_radii :: proc(t: ^testing.T) {
	// Given an arc with a negative radius
	_, err := path_parse_svg("M0 0 A -5 5 0 0 1 10 0")

	// Then the parse reports an invalid arc
	testing.expect_value(t, err, Path_Error.Invalid_Arc)
}

@(test)
path_flatten_zero_radius_arc_draws_a_line :: proc(t: ^testing.T) {
	// Given an arc with a zero radius
	path := _path_test_parse(t, "M0 0 A 0 5 0 0 1 10 0")
	defer path_destroy(&path)

	// When it is flattened
	polylines, err := path_flatten(path)
	if !testing.expect_value(t, err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polylines)

	// Then the arc becomes one straight segment
	if !testing.expect_value(t, len(polylines), 1) {
		return
	}
	if !testing.expect_value(t, len(polylines[0].points), 2) {
		return
	}
	bounds := polyline_bounds(polylines[0])
	_geom_test_close(t, bounds.x, 0, 1e-12, "line x")
	_geom_test_close(t, bounds.y, 0, 1e-12, "line y")
	_geom_test_close(t, bounds.w, 10, 1e-12, "line w")
	_geom_test_close(t, bounds.h, 0, 1e-12, "line h")
}

@(test)
path_flatten_identical_arc_endpoints_add_no_point :: proc(t: ^testing.T) {
	// Given an arc that starts and ends at the same point
	path := _path_test_parse(t, "M5 5 A 10 10 0 0 1 5 5")
	defer path_destroy(&path)

	// When it is flattened
	polylines, err := path_flatten(path)
	if !testing.expect_value(t, err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polylines)

	// Then the subpath keeps only the moveto point
	if !testing.expect_value(t, len(polylines), 1) {
		return
	}
	testing.expect_value(t, len(polylines[0].points), 1)
	bounds := polyline_bounds(polylines[0])
	_geom_test_close(t, bounds.x, 5, 1e-12, "point x")
	_geom_test_close(t, bounds.y, 5, 1e-12, "point y")
	_geom_test_close(t, bounds.w, 0, 1e-12, "point w")
	_geom_test_close(t, bounds.h, 0, 1e-12, "point h")
}

@(test)
path_parse_svg_repeats_horizontal_and_vertical_sets :: proc(t: ^testing.T) {
	// Given repeated horizontal and vertical coordinate sets
	path := _path_test_parse(t, "M0 0 H10 20 30 V5 15 25")
	defer path_destroy(&path)

	// Then each value becomes a line command in order
	if !testing.expect_value(t, len(path.commands), 7) {
		return
	}
	expected := [6]Vec2{{10, 0}, {20, 0}, {30, 0}, {30, 5}, {30, 15}, {30, 25}}
	for point, index in expected {
		testing.expect_value(t, path.commands[index + 1].kind, Path_Command_Kind.Line)
		_geom_test_close(t, path.commands[index + 1].to.x, point.x, 1e-12, "horizontal x")
		_geom_test_close(t, path.commands[index + 1].to.y, point.y, 1e-12, "horizontal y")
	}

	// When relative sets repeat
	relative := _path_test_parse(t, "M0 0 h5 5 v5 5")
	defer path_destroy(&relative)

	// Then each value advances from the previous point
	if !testing.expect_value(t, len(relative.commands), 5) {
		return
	}
	_geom_test_close(t, relative.commands[1].to.x, 5, 1e-12, "relative h first")
	_geom_test_close(t, relative.commands[2].to.x, 10, 1e-12, "relative h second")
	_geom_test_close(t, relative.commands[3].to.y, 5, 1e-12, "relative v first")
	_geom_test_close(t, relative.commands[4].to.y, 10, 1e-12, "relative v second")
}

@(test)
path_flatten_close_then_line_starts_new_subpath :: proc(t: ^testing.T) {
	// Given a closed triangle followed by a line command
	path := _path_test_parse(t, "M0 0 L10 0 L0 10 Z L20 0")
	defer path_destroy(&path)

	// When it is flattened
	polylines, err := path_flatten(path)
	if !testing.expect_value(t, err, Path_Error.None) {
		return
	}
	defer path_polylines_destroy(polylines)

	// Then the line starts a new open subpath at the close point
	if !testing.expect_value(t, len(polylines), 2) {
		return
	}
	testing.expect(t, polylines[0].closed)
	testing.expect(t, !polylines[1].closed)
	if !testing.expect_value(t, len(polylines[1].points), 2) {
		return
	}
	_geom_test_close(t, polylines[1].points[0].x, 0, 1e-12, "new subpath start x")
	_geom_test_close(t, polylines[1].points[0].y, 0, 1e-12, "new subpath start y")
	_geom_test_close(t, polylines[1].points[1].x, 20, 1e-12, "new subpath end x")
	_geom_test_close(t, polylines[1].points[1].y, 0, 1e-12, "new subpath end y")
}

@(test)
path_flatten_rejects_bad_tolerance :: proc(t: ^testing.T) {
	// Given a path
	path := _path_test_parse(t, "M0 0 L10 0")
	defer path_destroy(&path)

	// When the tolerance is zero, negative, or not a number
	bad_tolerances := []f64{0, -1, math.QNAN_F64}
	for tolerance in bad_tolerances {
		polylines, err := path_flatten(path, tolerance)

		// Then flattening fails without a result
		testing.expect_value(t, err, Path_Error.Invalid_Tolerance)
		testing.expect_value(t, len(polylines), 0)

		// And bounds report the same failure
		bounds, bounds_err := path_bounds(path, tolerance)
		testing.expect_value(t, bounds_err, Path_Error.Invalid_Tolerance)
		testing.expect_value(t, bounds, Rect{})
	}
}
