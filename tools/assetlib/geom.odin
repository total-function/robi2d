package assetlib

import "core:math"

// Vec2 is a two-dimensional point or vector in double precision.
//
// The asset pipeline uses double precision because SVG path data and affine
// transforms are specified in doubles. The rasterizer converts to fixed point
// only inside the pixel loop.
Vec2 :: struct {
	x: f64,
	y: f64,
}

// Rect is an axis-aligned rectangle in double precision.
//
// w and h must not be negative. x,y is the top-left corner when y grows down,
// which is the image convention.
Rect :: struct {
	x: f64,
	y: f64,
	w: f64,
	h: f64,
}

// Transform is an affine transform in SVG order.
//
// A point maps as x' = a*x + c*y + e and y' = b*x + d*y + f.
Transform :: struct {
	a: f64,
	b: f64,
	c: f64,
	d: f64,
	e: f64,
	f: f64,
}

// Winding selects how overlapping polygons fill.
Winding :: enum {
	Non_Zero,
	Even_Odd,
}

// geom_identity returns the identity transform.
geom_identity :: proc() -> Transform {
	return Transform{a = 1, b = 0, c = 0, d = 1, e = 0, f = 0}
}

// geom_translate returns a translation by x and y.
geom_translate :: proc(x, y: f64) -> Transform {
	return Transform{a = 1, b = 0, c = 0, d = 1, e = x, f = y}
}

// geom_rotate returns a rotation by radians around the origin.
//
// Positive radians turn clockwise on screen because y grows down.
geom_rotate :: proc(radians: f64) -> Transform {
	cos_value := math.cos(radians)
	sin_value := math.sin(radians)
	return Transform{a = cos_value, b = sin_value, c = -sin_value, d = cos_value, e = 0, f = 0}
}

// geom_scale returns a scale by x and y.
geom_scale :: proc(x, y: f64) -> Transform {
	return Transform{a = x, b = 0, c = 0, d = y, e = 0, f = 0}
}

// geom_multiply returns left * right.
//
// The result applies right first, then left: geom_apply(result, point) equals
// geom_apply(left, geom_apply(right, point)).
geom_multiply :: proc(left, right: Transform) -> Transform {
	return Transform {
		a = left.a * right.a + left.c * right.b,
		b = left.b * right.a + left.d * right.b,
		c = left.a * right.c + left.c * right.d,
		d = left.b * right.c + left.d * right.d,
		e = left.a * right.e + left.c * right.f + left.e,
		f = left.b * right.e + left.d * right.f + left.f,
	}
}

// geom_apply transforms a point, including translation.
geom_apply :: proc(transform: Transform, point: Vec2) -> Vec2 {
	return Vec2 {
		x = transform.a * point.x + transform.c * point.y + transform.e,
		y = transform.b * point.x + transform.d * point.y + transform.f,
	}
}

// geom_apply_vector transforms a direction vector and ignores translation.
geom_apply_vector :: proc(transform: Transform, vector: Vec2) -> Vec2 {
	return Vec2 {
		x = transform.a * vector.x + transform.c * vector.y,
		y = transform.b * vector.x + transform.d * vector.y,
	}
}

// geom_rect_union returns the smallest rectangle that contains both inputs.
//
// A zero rectangle at the origin is not empty, so its corner takes part in the
// union. An empty path has no meaningful bounds and callers should not union
// it.
geom_rect_union :: proc(a, b: Rect) -> Rect {
	left := min(a.x, b.x)
	top := min(a.y, b.y)
	right := max(a.x + a.w, b.x + b.w)
	bottom := max(a.y + a.h, b.y + b.h)
	return Rect{x = left, y = top, w = right - left, h = bottom - top}
}

// geom_rect_contains reports whether point lies inside rect.
//
// The test includes the left, top, right, and bottom edges.
geom_rect_contains :: proc(rect: Rect, point: Vec2) -> bool {
	return(
		point.x >= rect.x &&
		point.y >= rect.y &&
		point.x <= rect.x + rect.w &&
		point.y <= rect.y + rect.h \
	)
}

// geom_rect_clamp returns point moved inside rect.
//
// A point already inside is returned unchanged.
geom_rect_clamp :: proc(rect: Rect, point: Vec2) -> Vec2 {
	return Vec2 {
		x = clamp(point.x, rect.x, rect.x + rect.w),
		y = clamp(point.y, rect.y, rect.y + rect.h),
	}
}

// _geom_vec2_add returns a + b.
@(private)
_geom_vec2_add :: proc(a, b: Vec2) -> Vec2 {
	return Vec2{a.x + b.x, a.y + b.y}
}

// _geom_vec2_sub returns a - b.
@(private)
_geom_vec2_sub :: proc(a, b: Vec2) -> Vec2 {
	return Vec2{a.x - b.x, a.y - b.y}
}

// _geom_vec2_scale returns vector * factor.
@(private)
_geom_vec2_scale :: proc(vector: Vec2, factor: f64) -> Vec2 {
	return Vec2{vector.x * factor, vector.y * factor}
}

// _geom_vec2_dot returns the dot product of a and b.
@(private)
_geom_vec2_dot :: proc(a, b: Vec2) -> f64 {
	return a.x * b.x + a.y * b.y
}

// _geom_vec2_length returns the Euclidean length of vector.
@(private)
_geom_vec2_length :: proc(vector: Vec2) -> f64 {
	return math.hypot(vector.x, vector.y)
}

// _geom_vec2_normalize returns a unit vector, or the zero vector for a zero
// input.
@(private)
_geom_vec2_normalize :: proc(vector: Vec2) -> Vec2 {
	length := _geom_vec2_length(vector)
	if length <= 0 {
		return {}
	}
	return Vec2{vector.x / length, vector.y / length}
}

// geom_is_finite reports whether value is not NaN and not infinite.
@(private)
_geom_is_finite :: proc(value: f64) -> bool {
	return !math.is_nan(value) && !math.is_inf(value)
}
