package assetlib

import "base:runtime"
import "core:math"

// STROKE_MITER_LIMIT is the largest miter length divided by half the stroke
// width. A sharper corner falls back to a bevel.
STROKE_MITER_LIMIT :: 4.0

// STROKE_CIRCLE_TOLERANCE is the sagitta budget used to pick a round join and
// round cap segment count, in path units. It shrinks for small radii.
STROKE_CIRCLE_TOLERANCE :: 0.25

// STROKE_MIN_CIRCLE_SEGMENTS is the lowest segment count for a round join or
// round cap.
STROKE_MIN_CIRCLE_SEGMENTS :: 8

// STROKE_MAX_CIRCLE_SEGMENTS is the highest segment count for a round join or
// round cap.
STROKE_MAX_CIRCLE_SEGMENTS :: 128

// STROKE_POINT_EPSILON is the distance below which two points count as one.
STROKE_POINT_EPSILON :: 1.0e-12

// Stroke_Cap selects the shape at an open path end.
Stroke_Cap :: enum {
	Butt,
	Round,
	Square,
}

// Stroke_Join selects the shape at an interior vertex.
Stroke_Join :: enum {
	Miter,
	Round,
	Bevel,
}

// Stroke_Error names a recoverable stroke expansion failure.
Stroke_Error :: enum {
	None,
	Invalid_Width,
	Unsupported_Cap,
	Unsupported_Join,
	Allocation_Failed,
}

// stroke_error_string returns a short message for a stroke error.
stroke_error_string :: proc(err: Stroke_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Width:
		return "stroke width must be finite and greater than zero"
	case .Unsupported_Cap:
		return "unsupported stroke cap"
	case .Unsupported_Join:
		return "unsupported stroke join"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown stroke error"
}

// stroke_expand converts stroked polylines to fill polygons.
//
// width is the full stroke width in path units. Scale the path before stroking
// when the output needs another unit; scaling the result would scale the width
// twice. The result is a set of closed polygons with consistent orientation, so
// a nonzero fill unions them. A closed input subpath gets no end caps. The
// caller owns the result and frees every point buffer with
// stroke_polylines_destroy, using the same allocator.
//
// Round joins and round caps use a sampled circle. Miter joins fall back to a
// bevel when the miter would exceed STROKE_MITER_LIMIT times half the width.
// An open zero-length subpath draws its cap centered on its point. A
// single-point subpath is only a moveto and produces no polygons.
stroke_expand :: proc(
	polylines: []Polyline,
	width: f64,
	cap: Stroke_Cap,
	join: Stroke_Join,
	allocator := context.allocator,
) -> (
	expanded: []Polyline,
	err: Stroke_Error,
) {
	if !_geom_is_finite(width) || width <= 0 {
		return nil, .Invalid_Width
	}
	switch cap {
	case .Butt, .Round, .Square:
	case:
		return nil, .Unsupported_Cap
	}
	switch join {
	case .Miter, .Round, .Bevel:
	case:
		return nil, .Unsupported_Join
	}

	output, output_err := make([dynamic]Polyline, 0, 64, allocator)
	if output_err != nil {
		return nil, .Allocation_Failed
	}
	scratch: _Stroke_Scratch
	half_width := width / 2

	for polyline in polylines {
		points, clean_ok := _stroke_clean_points(polyline.points, polyline.closed, allocator)
		if !clean_ok {
			_stroke_output_destroy(output[:], allocator)
			delete(output)
			return nil, .Allocation_Failed
		}
		count := len(points)
		if count < 2 {
			// A zero-length open subpath still draws its cap. A single-point
			// subpath is only a moveto and draws nothing.
			zero_length_ok := true
			if !polyline.closed && len(polyline.points) >= 2 && count == 1 {
				zero_length_ok = _stroke_add_zero_length_cap(
					&output,
					&scratch,
					points[0],
					half_width,
					cap,
					allocator,
				)
			}
			delete(points, allocator)
			if !zero_length_ok {
				_stroke_output_destroy(output[:], allocator)
				delete(output)
				return nil, .Allocation_Failed
			}
			continue
		}

		ok := true
		if polyline.closed {
			for index in 0 ..< count {
				start := points[index]
				end := points[(index + 1) % count]
				ok = _stroke_add_segment(&output, &scratch, start, end, half_width, allocator)
				if !ok {
					break
				}
			}
			if ok {
				for index in 0 ..< count {
					previous := points[(index + count - 1) % count]
					vertex := points[index]
					next := points[(index + 1) % count]
					ok = _stroke_add_join(
						&output,
						&scratch,
						previous,
						vertex,
						next,
						half_width,
						join,
						allocator,
					)
					if !ok {
						break
					}
				}
			}
		} else {
			for index in 0 ..< count - 1 {
				ok = _stroke_add_segment(
					&output,
					&scratch,
					points[index],
					points[index + 1],
					half_width,
					allocator,
				)
				if !ok {
					break
				}
			}
			if ok {
				for index in 1 ..< count - 1 {
					ok = _stroke_add_join(
						&output,
						&scratch,
						points[index - 1],
						points[index],
						points[index + 1],
						half_width,
						join,
						allocator,
					)
					if !ok {
						break
					}
				}
			}
			if ok {
				start_direction := _geom_vec2_normalize(_geom_vec2_sub(points[0], points[1]))
				ok = _stroke_add_cap(
					&output,
					&scratch,
					points[0],
					start_direction,
					half_width,
					cap,
					allocator,
				)
			}
			if ok {
				end_direction := _geom_vec2_normalize(
					_geom_vec2_sub(points[count - 1], points[count - 2]),
				)
				ok = _stroke_add_cap(
					&output,
					&scratch,
					points[count - 1],
					end_direction,
					half_width,
					cap,
					allocator,
				)
			}
		}

		delete(points, allocator)
		if !ok {
			_stroke_output_destroy(output[:], allocator)
			delete(output)
			return nil, .Allocation_Failed
		}
	}

	result, result_err := make([]Polyline, len(output), allocator)
	if result_err != nil {
		_stroke_output_destroy(output[:], allocator)
		delete(output)
		return nil, .Allocation_Failed
	}
	copy(result, output[:])
	delete(output)
	return result, .None
}

// stroke_polylines_destroy frees every polygon and its points.
//
// Pass the allocator that stroke_expand used.
stroke_polylines_destroy :: proc(polylines: []Polyline, allocator := context.allocator) {
	for polyline, index in polylines {
		delete(polyline.points, allocator)
		polylines[index] = {}
	}
	delete(polylines, allocator)
}

@(private)
_stroke_output_destroy :: proc(polylines: []Polyline, allocator: runtime.Allocator) {
	for &polyline in polylines {
		delete(polyline.points, allocator)
	}
}

// _Stroke_Scratch holds one polygon while it is built. A round join or cap
// needs at most STROKE_MAX_CIRCLE_SEGMENTS points, so the fixed buffer cannot
// overflow.
@(private)
_Stroke_Scratch :: struct {
	points: [STROKE_MAX_CIRCLE_SEGMENTS]Vec2,
	count:  int,
}

@(private)
_stroke_scratch_add :: proc(scratch: ^_Stroke_Scratch, point: Vec2) -> bool {
	if scratch.count >= len(scratch.points) {
		return false
	}
	scratch.points[scratch.count] = point
	scratch.count += 1
	return true
}

@(private)
_stroke_same_point :: proc(a, b: Vec2) -> bool {
	return _geom_vec2_length(_geom_vec2_sub(a, b)) <= STROKE_POINT_EPSILON
}

@(private)
_stroke_clean_points :: proc(
	points: []Vec2,
	closed: bool,
	allocator: runtime.Allocator,
) -> (
	cleaned: []Vec2,
	ok: bool,
) {
	if len(points) == 0 {
		return nil, true
	}
	count := 0
	previous: Vec2
	last_unique: Vec2
	has_previous := false
	for point in points {
		if has_previous && _stroke_same_point(previous, point) {
			continue
		}
		previous = point
		last_unique = point
		has_previous = true
		count += 1
	}
	if closed && count >= 2 && _stroke_same_point(points[0], last_unique) {
		count -= 1
	}
	if count == 0 {
		return nil, true
	}
	result, alloc_err := make([]Vec2, count, allocator)
	if alloc_err != nil {
		return nil, false
	}
	// The first pass counts the points the second pass writes, so the whole
	// buffer is filled.
	written := 0
	previous = {}
	has_previous = false
	for point in points {
		if written >= count {
			break
		}
		if has_previous && _stroke_same_point(previous, point) {
			continue
		}
		result[written] = point
		written += 1
		previous = point
		has_previous = true
	}
	assert(written == count, "stroke point count changed between passes")
	return result, true
}

@(private)
_stroke_signed_area :: proc(points: []Vec2) -> f64 {
	if len(points) < 3 {
		return 0
	}
	area := f64(0)
	for index in 0 ..< len(points) {
		a := points[index]
		b := points[(index + 1) % len(points)]
		area += a.x * b.y - b.x * a.y
	}
	return area / 2
}

@(private)
_stroke_reverse_points :: proc(points: []Vec2) {
	left := 0
	right := len(points) - 1
	for left < right {
		points[left], points[right] = points[right], points[left]
		left += 1
		right -= 1
	}
}

@(private)
_stroke_push_polygon :: proc(
	output: ^[dynamic]Polyline,
	scratch: ^_Stroke_Scratch,
	allocator: runtime.Allocator,
) -> bool {
	count := scratch.count
	defer scratch^ = {}
	if count < 3 {
		return true
	}
	points_slice := scratch.points[:count]
	if _stroke_signed_area(points_slice) < 0 {
		_stroke_reverse_points(points_slice)
	}
	points, alloc_err := make([]Vec2, count, allocator)
	if alloc_err != nil {
		return false
	}
	copy(points, points_slice)
	if _, append_err := append(output, Polyline{points = points, closed = true});
	   append_err != nil {
		delete(points, allocator)
		return false
	}
	return true
}

@(private)
_stroke_add_segment :: proc(
	output: ^[dynamic]Polyline,
	scratch: ^_Stroke_Scratch,
	start, end: Vec2,
	half_width: f64,
	allocator: runtime.Allocator,
) -> bool {
	direction := _geom_vec2_sub(end, start)
	length := _geom_vec2_length(direction)
	if length <= STROKE_POINT_EPSILON {
		return true
	}
	normal := Vec2{-direction.y / length * half_width, direction.x / length * half_width}
	ok :=
		_stroke_scratch_add(scratch, _geom_vec2_add(start, normal)) &&
		_stroke_scratch_add(scratch, _geom_vec2_add(end, normal)) &&
		_stroke_scratch_add(scratch, _geom_vec2_sub(end, normal)) &&
		_stroke_scratch_add(scratch, _geom_vec2_sub(start, normal))
	if !ok {
		scratch^ = {}
		return false
	}
	return _stroke_push_polygon(output, scratch, allocator)
}

@(private)
_stroke_circle_segments :: proc(radius: f64) -> int {
	if radius <= 0 {
		return 0
	}
	tolerance := min(STROKE_CIRCLE_TOLERANCE, radius * 0.5)
	ratio := clamp(1 - tolerance / radius, -1, 1)
	step := 2 * math.acos(ratio)
	if !_geom_is_finite(step) || step <= 0 {
		step = math.PI / 2
	}
	step = min(step, math.PI / 2)
	segments := int(math.ceil(2 * math.PI / step))
	return clamp(segments, STROKE_MIN_CIRCLE_SEGMENTS, STROKE_MAX_CIRCLE_SEGMENTS)
}

@(private)
_stroke_add_circle :: proc(
	output: ^[dynamic]Polyline,
	scratch: ^_Stroke_Scratch,
	center: Vec2,
	radius: f64,
	allocator: runtime.Allocator,
) -> bool {
	segments := _stroke_circle_segments(radius)
	if segments < 3 {
		return true
	}
	for index in 0 ..< segments {
		angle := 2 * math.PI * f64(index) / f64(segments)
		if !_stroke_scratch_add(
			scratch,
			Vec2{center.x + radius * math.cos(angle), center.y + radius * math.sin(angle)},
		) {
			scratch^ = {}
			return false
		}
	}
	return _stroke_push_polygon(output, scratch, allocator)
}

@(private)
_stroke_add_cap :: proc(
	output: ^[dynamic]Polyline,
	scratch: ^_Stroke_Scratch,
	point, direction: Vec2,
	half_width: f64,
	cap: Stroke_Cap,
	allocator: runtime.Allocator,
) -> bool {
	if _geom_vec2_length(direction) <= STROKE_POINT_EPSILON {
		return true
	}
	switch cap {
	case .Butt:
		return true
	case .Round:
		return _stroke_add_circle(output, scratch, point, half_width, allocator)
	case .Square:
		normal := Vec2{-direction.y * half_width, direction.x * half_width}
		extension := _geom_vec2_scale(direction, half_width)
		ok :=
			_stroke_scratch_add(scratch, _geom_vec2_add(point, normal)) &&
			_stroke_scratch_add(
				scratch,
				_geom_vec2_add(_geom_vec2_add(point, normal), extension),
			) &&
			_stroke_scratch_add(
				scratch,
				_geom_vec2_add(_geom_vec2_sub(point, normal), extension),
			) &&
			_stroke_scratch_add(scratch, _geom_vec2_sub(point, normal))
		if !ok {
			scratch^ = {}
			return false
		}
		return _stroke_push_polygon(output, scratch, allocator)
	}
	return true
}

// _stroke_add_zero_length_cap draws the cap for an open subpath with one
// point. It has no direction, so the shape is centered on the point.
@(private)
_stroke_add_zero_length_cap :: proc(
	output: ^[dynamic]Polyline,
	scratch: ^_Stroke_Scratch,
	point: Vec2,
	half_width: f64,
	cap: Stroke_Cap,
	allocator: runtime.Allocator,
) -> bool {
	switch cap {
	case .Butt:
		return true
	case .Round:
		return _stroke_add_circle(output, scratch, point, half_width, allocator)
	case .Square:
		ok :=
			_stroke_scratch_add(scratch, Vec2{point.x - half_width, point.y - half_width}) &&
			_stroke_scratch_add(scratch, Vec2{point.x + half_width, point.y - half_width}) &&
			_stroke_scratch_add(scratch, Vec2{point.x + half_width, point.y + half_width}) &&
			_stroke_scratch_add(scratch, Vec2{point.x - half_width, point.y + half_width})
		if !ok {
			scratch^ = {}
			return false
		}
		return _stroke_push_polygon(output, scratch, allocator)
	}
	return true
}

@(private)
_stroke_add_join :: proc(
	output: ^[dynamic]Polyline,
	scratch: ^_Stroke_Scratch,
	previous, vertex, next: Vec2,
	half_width: f64,
	join: Stroke_Join,
	allocator: runtime.Allocator,
) -> bool {
	incoming := _geom_vec2_normalize(_geom_vec2_sub(vertex, previous))
	outgoing := _geom_vec2_normalize(_geom_vec2_sub(next, vertex))
	if _geom_vec2_length(incoming) <= STROKE_POINT_EPSILON ||
	   _geom_vec2_length(outgoing) <= STROKE_POINT_EPSILON {
		return true
	}
	cross := incoming.x * outgoing.y - incoming.y * outgoing.x
	dot := _geom_vec2_dot(incoming, outgoing)
	if math.abs(cross) <= 1.0e-9 {
		if dot > 0 {
			return true
		}
		// A reversal has no outer side. A round join still fills it.
		if join == .Round {
			return _stroke_add_circle(output, scratch, vertex, half_width, allocator)
		}
		return true
	}

	if join == .Round {
		return _stroke_add_circle(output, scratch, vertex, half_width, allocator)
	}

	normal_incoming := Vec2{-incoming.y, incoming.x}
	normal_outgoing := Vec2{-outgoing.y, outgoing.x}
	side := f64(1)
	if cross > 0 {
		side = -1
	}
	outer_incoming := _geom_vec2_add(vertex, _geom_vec2_scale(normal_incoming, side * half_width))
	outer_outgoing := _geom_vec2_add(vertex, _geom_vec2_scale(normal_outgoing, side * half_width))

	if join == .Bevel {
		return _stroke_add_bevel(
			output,
			scratch,
			vertex,
			outer_incoming,
			outer_outgoing,
			allocator,
		)
	}

	denominator := 1 + _geom_vec2_dot(normal_incoming, normal_outgoing)
	if denominator <= 1.0e-9 {
		return _stroke_add_bevel(
			output,
			scratch,
			vertex,
			outer_incoming,
			outer_outgoing,
			allocator,
		)
	}
	miter_vector := _geom_vec2_scale(
		_geom_vec2_add(normal_incoming, normal_outgoing),
		side * half_width / denominator,
	)
	miter_point := _geom_vec2_add(vertex, miter_vector)
	if _geom_vec2_length(miter_vector) > STROKE_MITER_LIMIT * half_width {
		return _stroke_add_bevel(
			output,
			scratch,
			vertex,
			outer_incoming,
			outer_outgoing,
			allocator,
		)
	}
	ok :=
		_stroke_scratch_add(scratch, vertex) &&
		_stroke_scratch_add(scratch, outer_incoming) &&
		_stroke_scratch_add(scratch, miter_point) &&
		_stroke_scratch_add(scratch, outer_outgoing)
	if !ok {
		scratch^ = {}
		return false
	}
	return _stroke_push_polygon(output, scratch, allocator)
}

@(private)
_stroke_add_bevel :: proc(
	output: ^[dynamic]Polyline,
	scratch: ^_Stroke_Scratch,
	vertex, outer_incoming, outer_outgoing: Vec2,
	allocator: runtime.Allocator,
) -> bool {
	ok :=
		_stroke_scratch_add(scratch, vertex) &&
		_stroke_scratch_add(scratch, outer_incoming) &&
		_stroke_scratch_add(scratch, outer_outgoing)
	if !ok {
		scratch^ = {}
		return false
	}
	return _stroke_push_polygon(output, scratch, allocator)
}
