package engine

import "core:math"

// Circle is a center point and radius in pixels.
Circle :: struct {
	center: Vec2,
	radius: f32,
}

// Line is a segment from start to end in pixels.
Line :: struct {
	start: Vec2,
	end:   Vec2,
}

// Polygon is a closed shape given by a list of points. The edges join each point
// to the next and the last point back to the first.
Polygon :: struct {
	points: []Vec2,
}

// `normal` points from shape B to shape A. Move A by `normal * depth` to
// separate the shapes.
Contact :: struct {
	normal: Vec2,
	depth:  f32,
	point:  Vec2,
}

// Line_Intersection is a hit between two lines. t and u are the fractions along
// the first and second line from 0 to 1.
Line_Intersection :: struct {
	point: Vec2,
	t:     f32,
	u:     f32,
}

// Line_Contact is where a line enters a rectangle. t is the fraction along the
// line, and normal is zero when the start point is inside.
Line_Contact :: struct {
	point:  Vec2,
	normal: Vec2,
	t:      f32,
}

@(private)
_collision_dot :: proc(a, b: Vec2) -> f32 {
	return a.x * b.x + a.y * b.y
}

@(private)
_collision_cross :: proc(a, b: Vec2) -> f32 {
	return a.x * b.y - a.y * b.x
}

@(private)
_collision_distance_squared :: proc(value: Vec2) -> f32 {
	return value.x * value.x + value.y * value.y
}

// collision_circle_circle returns the contact when two circles touch or overlap.
// The normal points from circle_b to circle_a.
collision_circle_circle :: proc(circle_a, circle_b: Circle) -> (contact: Contact, hit: bool) {
	delta := circle_a.center - circle_b.center
	radius_sum := circle_a.radius + circle_b.radius
	distance_squared := _collision_distance_squared(delta)
	if distance_squared > radius_sum * radius_sum {
		return {}, false
	}
	if distance_squared == 0 {
		return Contact{normal = {0, -1}, depth = radius_sum, point = circle_a.center}, true
	}
	distance := math.sqrt_f32(distance_squared)
	normal := delta / distance
	return Contact {
			normal = normal,
			depth = radius_sum - distance,
			point = circle_a.center - normal * circle_a.radius,
		},
		true
}

// collision_circle_rect returns the contact that pushes the circle out of rect.
// The normal points from the rectangle to the circle.
collision_circle_rect :: proc(circle: Circle, rect: Rect) -> (contact: Contact, hit: bool) {
	rect_max := Vec2{rect.x + rect.w, rect.y + rect.h}
	closest := Vec2 {
		clamp(circle.center.x, rect.x, rect_max.x),
		clamp(circle.center.y, rect.y, rect_max.y),
	}
	delta := circle.center - closest
	distance_squared := _collision_distance_squared(delta)
	if distance_squared > circle.radius * circle.radius {
		return {}, false
	}
	if distance_squared > 0 {
		distance := math.sqrt_f32(distance_squared)
		normal := delta / distance
		return Contact{normal = normal, depth = circle.radius - distance, point = closest}, true
	}

	left := circle.center.x - rect.x
	right := rect_max.x - circle.center.x
	top := circle.center.y - rect.y
	bottom := rect_max.y - circle.center.y
	minimum := min(left, min(right, min(top, bottom)))
	switch minimum {
	case left:
		return Contact {
				normal = {-1, 0},
				depth = circle.radius + left,
				point = {rect.x, circle.center.y},
			},
			true
	case right:
		return Contact {
				normal = {1, 0},
				depth = circle.radius + right,
				point = {rect_max.x, circle.center.y},
			},
			true
	case top:
		return Contact {
				normal = {0, -1},
				depth = circle.radius + top,
				point = {circle.center.x, rect.y},
			},
			true
	case bottom:
		return Contact {
				normal = {0, 1},
				depth = circle.radius + bottom,
				point = {circle.center.x, rect_max.y},
			},
			true
	}
	return {}, false
}

// collision_rect_rect returns the contact on the axis with the smallest overlap.
// The normal points from rect_b to rect_a.
collision_rect_rect :: proc(rect_a, rect_b: Rect) -> (contact: Contact, hit: bool) {
	overlap_x := min(rect_a.x + rect_a.w, rect_b.x + rect_b.w) - max(rect_a.x, rect_b.x)
	overlap_y := min(rect_a.y + rect_a.h, rect_b.y + rect_b.h) - max(rect_a.y, rect_b.y)
	if overlap_x <= 0 || overlap_y <= 0 {
		return {}, false
	}

	center_a := Vec2{rect_a.x + rect_a.w / 2, rect_a.y + rect_a.h / 2}
	center_b := Vec2{rect_b.x + rect_b.w / 2, rect_b.y + rect_b.h / 2}
	point := Vec2{max(rect_a.x, rect_b.x) + overlap_x / 2, max(rect_a.y, rect_b.y) + overlap_y / 2}
	if overlap_x < overlap_y {
		normal := Vec2{1, 0}
		if center_a.x < center_b.x {
			normal = {-1, 0}
		}
		return Contact{normal = normal, depth = overlap_x, point = point}, true
	}

	normal := Vec2{0, 1}
	if center_a.y < center_b.y {
		normal = {0, -1}
	}
	return Contact{normal = normal, depth = overlap_y, point = point}, true
}

// collision_point_circle returns true when point is inside or on the circle.
collision_point_circle :: proc(point: Vec2, circle: Circle) -> bool {
	delta := point - circle.center
	return _collision_distance_squared(delta) <= circle.radius * circle.radius
}

// collision_point_rect returns true when point is inside or on the rectangle.
// All edges count.
collision_point_rect :: proc(point: Vec2, rect: Rect) -> bool {
	return(
		point.x >= rect.x &&
		point.x <= rect.x + rect.w &&
		point.y >= rect.y &&
		point.y <= rect.y + rect.h \
	)
}

// collision_line_line returns the intersection of two segments. It returns false
// for parallel lines or a hit outside either segment.
collision_line_line :: proc(line_a, line_b: Line) -> (intersection: Line_Intersection, hit: bool) {
	direction_a := line_a.end - line_a.start
	direction_b := line_b.end - line_b.start
	denominator := _collision_cross(direction_a, direction_b)
	if abs(denominator) <= 1e-6 {
		return {}, false
	}

	offset := line_b.start - line_a.start
	t := _collision_cross(offset, direction_b) / denominator
	u := _collision_cross(offset, direction_a) / denominator
	if t < 0 || t > 1 || u < 0 || u > 1 {
		return {}, false
	}
	return Line_Intersection{point = line_a.start + direction_a * t, t = t, u = u}, true
}

// `normal` is zero when the start point is inside the rectangle.
collision_line_rect :: proc(line: Line, rect: Rect) -> (contact: Line_Contact, hit: bool) {
	direction := line.end - line.start
	t_min: f32 = 0
	t_max: f32 = 1
	normal: Vec2

	if abs(direction.x) <= 1e-6 {
		if line.start.x < rect.x || line.start.x > rect.x + rect.w {
			return {}, false
		}
	} else {
		inverse_x := 1 / direction.x
		t1 := (rect.x - line.start.x) * inverse_x
		t2 := (rect.x + rect.w - line.start.x) * inverse_x
		enter_normal := Vec2{-1, 0}
		if t1 > t2 {
			t1, t2 = t2, t1
			enter_normal = {1, 0}
		}
		if t1 > t_min {
			t_min = t1
			normal = enter_normal
		}
		if t2 < t_max {
			t_max = t2
		}
	}

	if abs(direction.y) <= 1e-6 {
		if line.start.y < rect.y || line.start.y > rect.y + rect.h {
			return {}, false
		}
	} else {
		inverse_y := 1 / direction.y
		t1 := (rect.y - line.start.y) * inverse_y
		t2 := (rect.y + rect.h - line.start.y) * inverse_y
		enter_normal := Vec2{0, -1}
		if t1 > t2 {
			t1, t2 = t2, t1
			enter_normal = {0, 1}
		}
		if t1 > t_min {
			t_min = t1
			normal = enter_normal
		}
		if t2 < t_max {
			t_max = t2
		}
	}

	if t_min > t_max {
		return {}, false
	}
	if t_min < 0 {
		return Line_Contact{point = line.start, normal = {}, t = 0}, true
	}
	return Line_Contact{point = line.start + direction * t_min, normal = normal, t = t_min}, true
}

// collision_polygon_polygon tests two convex polygons with the separating axis
// method. It returns the contact with the smallest push.
collision_polygon_polygon :: proc(polygon_a, polygon_b: Polygon) -> (contact: Contact, hit: bool) {
	if len(polygon_a.points) < 3 || len(polygon_b.points) < 3 {
		return {}, false
	}

	center_a := _collision_polygon_center(polygon_a)
	center_b := _collision_polygon_center(polygon_b)
	minimum_overlap: f32 = 1e30
	minimum_axis: Vec2

	for polygon in ([2]Polygon{polygon_a, polygon_b}) {
		for index in 0 ..< len(polygon.points) {
			point := polygon.points[index]
			next := polygon.points[(index + 1) % len(polygon.points)]
			edge := next - point
			axis := Vec2{-edge.y, edge.x}
			length := math.sqrt_f32(_collision_distance_squared(axis))
			if length <= 1e-6 {
				continue
			}
			axis /= length
			overlap, separated := _collision_polygon_axis_overlap(polygon_a, polygon_b, axis)
			if separated {
				return {}, false
			}
			if overlap < minimum_overlap {
				minimum_overlap = overlap
				minimum_axis = axis
			}
		}
	}

	if _collision_dot(minimum_axis, center_a - center_b) < 0 {
		minimum_axis = -minimum_axis
	}
	point_a := _collision_polygon_support(polygon_a, -minimum_axis)
	point_b := _collision_polygon_support(polygon_b, minimum_axis)
	return Contact {
			normal = minimum_axis,
			depth = minimum_overlap,
			point = (point_a + point_b) / 2,
		},
		true
}

// collision_polygon_rect is collision_polygon_polygon with rect turned into a
// polygon.
collision_polygon_rect :: proc(polygon: Polygon, rect: Rect) -> (contact: Contact, hit: bool) {
	points := [4]Vec2 {
		{rect.x, rect.y},
		{rect.x + rect.w, rect.y},
		{rect.x + rect.w, rect.y + rect.h},
		{rect.x, rect.y + rect.h},
	}
	return collision_polygon_polygon(polygon, Polygon{points = points[:]})
}

@(private)
_collision_polygon_center :: proc(polygon: Polygon) -> Vec2 {
	if len(polygon.points) == 0 {
		return {}
	}
	total: Vec2
	for point in polygon.points {
		total += point
	}
	return total / f32(len(polygon.points))
}

@(private)
_collision_polygon_project :: proc(polygon: Polygon, axis: Vec2) -> (minimum: f32, maximum: f32) {
	minimum = _collision_dot(polygon.points[0], axis)
	maximum = minimum
	for point in polygon.points[1:] {
		projection := _collision_dot(point, axis)
		if projection < minimum {
			minimum = projection
		}
		if projection > maximum {
			maximum = projection
		}
	}
	return minimum, maximum
}

@(private)
_collision_polygon_axis_overlap :: proc(
	polygon_a, polygon_b: Polygon,
	axis: Vec2,
) -> (
	overlap: f32,
	separated: bool,
) {
	minimum_a, maximum_a := _collision_polygon_project(polygon_a, axis)
	minimum_b, maximum_b := _collision_polygon_project(polygon_b, axis)
	overlap = min(maximum_a, maximum_b) - max(minimum_a, minimum_b)
	return overlap, overlap <= 0
}

@(private)
_collision_polygon_support :: proc(polygon: Polygon, direction: Vec2) -> Vec2 {
	best := polygon.points[0]
	best_projection := _collision_dot(best, direction)
	for point in polygon.points[1:] {
		projection := _collision_dot(point, direction)
		if projection > best_projection {
			best = point
			best_projection = projection
		}
	}
	return best
}
