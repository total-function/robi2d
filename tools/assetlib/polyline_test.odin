package assetlib

import "core:testing"

@(test)
polyline_bounds_reports_extent :: proc(t: ^testing.T) {
	// Given a polyline with points of differing x and y
	points, alloc_err := make([]Vec2, 3)
	if !testing.expect(t, alloc_err == nil, "point allocation failed") {
		return
	}
	points[0] = Vec2{-2, 5}
	points[1] = Vec2{4, -3}
	points[2] = Vec2{1, 2}
	polyline := Polyline {
		points = points,
		closed = true,
	}

	// When its bounds are computed
	bounds := polyline_bounds(polyline)

	// Then the bounds enclose every point
	_geom_test_close(t, bounds.x, -2, 1e-12, "bounds x")
	_geom_test_close(t, bounds.y, -3, 1e-12, "bounds y")
	_geom_test_close(t, bounds.w, 6, 1e-12, "bounds w")
	_geom_test_close(t, bounds.h, 8, 1e-12, "bounds h")

	// When the polyline is destroyed
	polyline_destroy(&polyline)

	// Then the buffer is released and cleared
	testing.expect_value(t, len(polyline.points), 0)
	testing.expect(t, !polyline.closed)
}
