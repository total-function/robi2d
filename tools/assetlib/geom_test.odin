package assetlib

import "core:math"
import "core:testing"

@(private)
_geom_test_close :: proc(t: ^testing.T, actual, expected, tolerance: f64, what: string) {
	testing.expectf(
		t,
		math.abs(actual - expected) <= tolerance,
		"%s: got %v, want %v plus or minus %v",
		what,
		actual,
		expected,
		tolerance,
	)
}

@(test)
geom_multiply_composes_in_apply_order :: proc(t: ^testing.T) {
	// Given a scale and a translation
	scale := geom_scale(2, 3)
	translation := geom_translate(10, 20)

	// When they are multiplied as translation * scale
	combined := geom_multiply(translation, scale)

	// Then a point scales first and translates second
	point := Vec2{1, 1}
	result := geom_apply(combined, point)
	_geom_test_close(t, result.x, 12, 1e-12, "x")
	_geom_test_close(t, result.y, 23, 1e-12, "y")
	stepwise := geom_apply(translation, geom_apply(scale, point))
	_geom_test_close(t, result.x, stepwise.x, 1e-12, "x matches stepwise apply")
	_geom_test_close(t, result.y, stepwise.y, 1e-12, "y matches stepwise apply")
}

@(test)
geom_rotate_maps_x_axis_to_y_axis :: proc(t: ^testing.T) {
	// Given a quarter turn
	rotation := geom_rotate(math.PI / 2)

	// When the x axis is rotated
	result := geom_apply(rotation, Vec2{1, 0})

	// Then it points along the y axis
	_geom_test_close(t, result.x, 0, 1e-12, "x")
	_geom_test_close(t, result.y, 1, 1e-12, "y")
}

@(test)
geom_apply_vector_ignores_translation :: proc(t: ^testing.T) {
	// Given a translation
	translation := geom_translate(100, -50)

	// When a vector is transformed
	result := geom_apply_vector(translation, Vec2{2, 3})

	// Then the translation is ignored
	_geom_test_close(t, result.x, 2, 1e-12, "x")
	_geom_test_close(t, result.y, 3, 1e-12, "y")
}

@(test)
geom_rect_union_and_contains_cover_edges :: proc(t: ^testing.T) {
	// Given two overlapping rectangles
	first := Rect {
		x = 0,
		y = 0,
		w = 10,
		h = 10,
	}
	second := Rect {
		x = 5,
		y = -5,
		w = 10,
		h = 10,
	}

	// When they are united
	combined := geom_rect_union(first, second)

	// Then the union covers both extents
	_geom_test_close(t, combined.x, 0, 1e-12, "union x")
	_geom_test_close(t, combined.y, -5, 1e-12, "union y")
	_geom_test_close(t, combined.w, 15, 1e-12, "union w")
	_geom_test_close(t, combined.h, 15, 1e-12, "union h")

	// Then points on the edge count as inside and points outside do not
	testing.expect(t, geom_rect_contains(combined, Vec2{0, -5}))
	testing.expect(t, geom_rect_contains(combined, Vec2{15, 10}))
	testing.expect(t, !geom_rect_contains(combined, Vec2{16, 10}))
	testing.expect(t, !geom_rect_contains(combined, Vec2{0, 11}))
}

@(test)
geom_rect_clamp_keeps_point_inside :: proc(t: ^testing.T) {
	// Given a rectangle
	rect := Rect {
		x = 1,
		y = 2,
		w = 4,
		h = 6,
	}

	// When points outside are clamped
	low := geom_rect_clamp(rect, Vec2{-5, -5})
	high := geom_rect_clamp(rect, Vec2{100, 100})
	inside := geom_rect_clamp(rect, Vec2{3, 4})

	// Then they move to the nearest edge or stay put
	_geom_test_close(t, low.x, 1, 1e-12, "low x")
	_geom_test_close(t, low.y, 2, 1e-12, "low y")
	_geom_test_close(t, high.x, 5, 1e-12, "high x")
	_geom_test_close(t, high.y, 8, 1e-12, "high y")
	_geom_test_close(t, inside.x, 3, 1e-12, "inside x")
	_geom_test_close(t, inside.y, 4, 1e-12, "inside y")
}
