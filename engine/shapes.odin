package engine

import k2 "../vendor/karl2d"
import "core:math"

// Shapes draw in the current draw space. Outside camera_begin, that space is
// physical screen pixels. The engine's screen_get_size returns logical pixels;
// multiply by window_get_scale before drawing, or use screen_get_physical_size.

// shapes_draw_triangle_vertices fills the triangle a, b, c with color.
shapes_draw_triangle_vertices :: proc(a, b, c: Vec2, color: Color) {
	k2.draw_triangle([3]Vec2{a, b, c}, color)
}

// shapes_draw_triangle fills a triangle at position. radiuses are the three
// corner distances in pixels and direction is in radians.
shapes_draw_triangle :: proc(position: Vec2, radiuses: Vec3, direction: f32, color: Color) {
	vertices: [3]Vec2
	for i in 0 ..< 3 {
		vertices[i] = Vec2 {
			position.x + radiuses[i] * math.cos_f32(direction + f32(i) * 2 * math.PI / 3),
			position.y + radiuses[i] * math.sin_f32(direction + f32(i) * 2 * math.PI / 3),
		}
	}
	k2.draw_triangle(vertices, color)
}

// shapes_draw_rectangle fills rect. origin is the rotation pivot and rotation is
// in radians.
shapes_draw_rectangle :: proc(rect: Rect, color: Color, origin: Vec2 = {}, rotation: f32 = 0) {
	shapes_draw_rectangle_with_options(rect, color, {origin = origin, rotation = rotation})
}

// shapes_draw_rectangle_with_options fills rect with the transform in options.
shapes_draw_rectangle_with_options :: proc(rect: Rect, color: Color, options: Draw_Options) {
	k2.draw_rect(rect, color, options.origin, options.rotation)
}

// shapes_draw_rectangle_outline draws a rect border thickness pixels wide.
// placement defaults to .Inside. origin is the rotation pivot and rotation is
// in radians.
shapes_draw_rectangle_outline :: proc(
	rect: Rect,
	thickness: f32,
	color: Color,
	placement := Outline_Placement.Inside,
	origin: Vec2 = {},
	rotation: f32 = 0,
) {
	shapes_draw_rectangle_outline_with_options(
		rect,
		thickness,
		color,
		{placement = placement, origin = origin, rotation = rotation},
	)
}

// shapes_draw_rectangle_outline_with_options draws a rect border. The options
// carry the placement, origin, and rotation. An unset placement means .Inside.
shapes_draw_rectangle_outline_with_options :: proc(
	rect: Rect,
	thickness: f32,
	color: Color,
	options: Draw_Options,
) {
	placement := _draw_options_placement(options, .Inside)
	k2.draw_rect_outline(rect, thickness, color, placement, options.origin, options.rotation)
}

// shapes_draw_rectangle_outline_vec draws a rect border from its top-left
// position and size. placement defaults to .Inside. origin is the rotation
// pivot and rotation is in radians.
shapes_draw_rectangle_outline_vec :: proc(
	position: Vec2,
	size: Vec2,
	thickness: f32,
	color: Color,
	placement := Outline_Placement.Inside,
	origin: Vec2 = {},
	rotation: f32 = 0,
) {
	k2.draw_rect_outline_vec(position, size, thickness, color, placement, origin, rotation)
}

// shapes_draw_circle fills a circle from segments triangle wedges.
shapes_draw_circle :: proc(center: Vec2, radius: f32, color: Color, segments := 16) {
	shapes_draw_circle_with_options(center, radius, color, {segments = segments})
}

// shapes_draw_circle_with_options fills a circle. options.segments sets the
// wedge count, and 0 uses 16.
shapes_draw_circle_with_options :: proc(
	center: Vec2,
	radius: f32,
	color: Color,
	options: Draw_Options,
) {
	segments := options.segments
	if segments <= 0 {
		segments = 16
	}
	k2.draw_circle(center, radius, color, segments)
}

// shapes_draw_circle_outline draws a ring thickness pixels wide. placement
// defaults to .Center.
shapes_draw_circle_outline :: proc(
	center: Vec2,
	radius: f32,
	thickness: f32,
	color: Color,
	segments := 16,
	placement := Outline_Placement.Center,
) {
	shapes_draw_circle_outline_with_options(
		center,
		radius,
		thickness,
		color,
		{segments = segments, placement = placement},
	)
}

// shapes_draw_circle_outline_with_options draws a ring. options.segments sets the
// wedge count, and 0 uses 16. options.placement defaults to .Center.
shapes_draw_circle_outline_with_options :: proc(
	center: Vec2,
	radius: f32,
	thickness: f32,
	color: Color,
	options: Draw_Options,
) {
	segments := options.segments
	if segments <= 0 {
		segments = 16
	}
	placement := _draw_options_placement(options, .Center)
	k2.draw_circle_outline(center, radius, thickness, color, placement, segments)
}

// shapes_draw_line draws a line from start to end, thickness pixels wide.
shapes_draw_line :: proc(start: Vec2, end: Vec2, thickness: f32, color: Color) {
	k2.draw_line(start, end, thickness, color)
}

// shapes_rounded_rect_points returns the outline of a rounded rectangle in
// clockwise order. The radius is clamped to half of the shorter side. A radius
// of zero returns the four corners. The caller owns the result through
// `allocator`.
shapes_rounded_rect_points :: proc(
	rect: Rect,
	radius: f32,
	segments_per_corner := 4,
	allocator := context.temp_allocator,
) -> []Vec2 {
	normalized := _rect_normalized(rect)
	max_radius := min(normalized.w, normalized.h) / 2
	corner_radius := clamp(radius, 0, max_radius)

	if corner_radius <= 0 {
		points := make([]Vec2, 4, allocator)
		points[0] = {normalized.x, normalized.y}
		points[1] = {normalized.x + normalized.w, normalized.y}
		points[2] = {normalized.x + normalized.w, normalized.y + normalized.h}
		points[3] = {normalized.x, normalized.y + normalized.h}
		return points
	}

	segments := max(segments_per_corner, 1)
	points := make([]Vec2, 4 * (segments + 1), allocator)
	centers := [4]Vec2 {
		{normalized.x + corner_radius, normalized.y + corner_radius},
		{normalized.x + normalized.w - corner_radius, normalized.y + corner_radius},
		{normalized.x + normalized.w - corner_radius, normalized.y + normalized.h - corner_radius},
		{normalized.x + corner_radius, normalized.y + normalized.h - corner_radius},
	}
	start_angles := [4]f32{math.PI, 1.5 * math.PI, 0, 0.5 * math.PI}
	quarter_turn := f32(0.5 * math.PI)

	index := 0
	for corner in 0 ..< 4 {
		for step in 0 ..= segments {
			angle := start_angles[corner] + f32(step) / f32(segments) * quarter_turn
			points[index] = {
				centers[corner].x + corner_radius * math.cos_f32(angle),
				centers[corner].y + corner_radius * math.sin_f32(angle),
			}
			index += 1
		}
	}
	return points
}

// shapes_ellipse_points returns points around an ellipse. The first point is on
// the positive x axis and the points run clockwise. A zero radius returns
// points at the center. The caller owns the result through `allocator`.
shapes_ellipse_points :: proc(
	center: Vec2,
	radius: Vec2,
	segments := 32,
	allocator := context.temp_allocator,
) -> []Vec2 {
	count := max(segments, 3)
	points := make([]Vec2, count, allocator)
	for index in 0 ..< count {
		angle := f32(index) * 2 * math.PI / f32(count)
		points[index] = {
			center.x + radius.x * math.cos_f32(angle),
			center.y + radius.y * math.sin_f32(angle),
		}
	}
	return points
}

// shapes_arc_points returns points along an arc, including both ends. The
// angles are in radians. An arc with equal angles or no segments returns an
// empty slice. The caller owns the result through `allocator`.
shapes_arc_points :: proc(
	center: Vec2,
	radius: f32,
	start_angle: f32,
	end_angle: f32,
	segments := 16,
	allocator := context.temp_allocator,
) -> []Vec2 {
	if segments <= 0 || start_angle == end_angle {
		return make([]Vec2, 0, allocator)
	}
	points := make([]Vec2, segments + 1, allocator)
	for index in 0 ..= segments {
		angle := start_angle + (end_angle - start_angle) * f32(index) / f32(segments)
		points[index] = {
			center.x + radius * math.cos_f32(angle),
			center.y + radius * math.sin_f32(angle),
		}
	}
	return points
}

// shapes_draw_rounded_rect fills a rounded rectangle. The radius is clamped to
// half of the shorter side. It allocates its points from `context.temp_allocator`.
shapes_draw_rounded_rect :: proc(rect: Rect, radius: f32, color: Color, segments_per_corner := 4) {
	shapes_draw_rounded_rect_with_options(rect, radius, color, {segments = segments_per_corner})
}

// shapes_draw_rounded_rect_with_options fills a rounded rectangle.
// options.segments is the per-corner segment count, and 0 uses 4.
shapes_draw_rounded_rect_with_options :: proc(
	rect: Rect,
	radius: f32,
	color: Color,
	options: Draw_Options,
) {
	segments := options.segments
	if segments <= 0 {
		segments = 4
	}
	points := shapes_rounded_rect_points(rect, radius, segments)
	defer delete(points, context.temp_allocator)
	shapes_draw_polygon(points, color)
}

// shapes_draw_rounded_rect_outline draws the edge of a rounded rectangle. It
// allocates its points from `context.temp_allocator`.
shapes_draw_rounded_rect_outline :: proc(
	rect: Rect,
	radius: f32,
	thickness: f32,
	color: Color,
	segments_per_corner := 4,
) {
	shapes_draw_rounded_rect_outline_with_options(
		rect,
		radius,
		thickness,
		color,
		{segments = segments_per_corner},
	)
}

// shapes_draw_rounded_rect_outline_with_options draws the edge of a rounded
// rectangle. options.segments is the per-corner segment count, and 0 uses 4.
shapes_draw_rounded_rect_outline_with_options :: proc(
	rect: Rect,
	radius: f32,
	thickness: f32,
	color: Color,
	options: Draw_Options,
) {
	segments := options.segments
	if segments <= 0 {
		segments = 4
	}
	points := shapes_rounded_rect_points(rect, radius, segments)
	defer delete(points, context.temp_allocator)
	shapes_draw_polygon_outline(points, thickness, color)
}

// shapes_draw_ellipse fills an ellipse. It allocates its points from
// `context.temp_allocator`.
shapes_draw_ellipse :: proc(center: Vec2, radius: Vec2, color: Color, segments := 32) {
	shapes_draw_ellipse_with_options(center, radius, color, {segments = segments})
}

// shapes_draw_ellipse_with_options fills an ellipse. options.segments sets the
// point count, and 0 uses 32.
shapes_draw_ellipse_with_options :: proc(
	center: Vec2,
	radius: Vec2,
	color: Color,
	options: Draw_Options,
) {
	segments := options.segments
	if segments <= 0 {
		segments = 32
	}
	points := shapes_ellipse_points(center, radius, segments)
	defer delete(points, context.temp_allocator)
	shapes_draw_polygon(points, color)
}

// shapes_draw_ellipse_outline draws the edge of an ellipse. It allocates its
// points from `context.temp_allocator`.
shapes_draw_ellipse_outline :: proc(
	center: Vec2,
	radius: Vec2,
	thickness: f32,
	color: Color,
	segments := 32,
) {
	shapes_draw_ellipse_outline_with_options(
		center,
		radius,
		thickness,
		color,
		{segments = segments},
	)
}

// shapes_draw_ellipse_outline_with_options draws the edge of an ellipse.
// options.segments sets the point count, and 0 uses 32.
shapes_draw_ellipse_outline_with_options :: proc(
	center: Vec2,
	radius: Vec2,
	thickness: f32,
	color: Color,
	options: Draw_Options,
) {
	segments := options.segments
	if segments <= 0 {
		segments = 32
	}
	points := shapes_ellipse_points(center, radius, segments)
	defer delete(points, context.temp_allocator)
	shapes_draw_polygon_outline(points, thickness, color)
}

// shapes_draw_arc draws a line along an arc of a circle. It allocates its
// points from `context.temp_allocator`.
shapes_draw_arc :: proc(
	center: Vec2,
	radius: f32,
	start_angle: f32,
	end_angle: f32,
	thickness: f32,
	color: Color,
	segments := 16,
) {
	shapes_draw_arc_with_options(
		center,
		radius,
		start_angle,
		end_angle,
		thickness,
		color,
		{segments = segments},
	)
}

// shapes_draw_arc_with_options draws a line along an arc. options.segments sets
// the point count, and 0 uses 16.
shapes_draw_arc_with_options :: proc(
	center: Vec2,
	radius: f32,
	start_angle: f32,
	end_angle: f32,
	thickness: f32,
	color: Color,
	options: Draw_Options,
) {
	segments := options.segments
	if segments <= 0 {
		segments = 16
	}
	points := shapes_arc_points(center, radius, start_angle, end_angle, segments)
	defer delete(points, context.temp_allocator)
	shapes_draw_polyline(points, thickness, color)
}

// shapes_draw_polygon fills a convex polygon with a triangle fan.
shapes_draw_polygon :: proc(points: []Vec2, color: Color) {
	if len(points) < 3 {
		return
	}
	for index in 1 ..< len(points) - 1 {
		k2.draw_triangle([3]Vec2{points[0], points[index], points[index + 1]}, color)
	}
}

// shapes_draw_polygon_outline draws the closed edge of a polygon.
shapes_draw_polygon_outline :: proc(points: []Vec2, thickness: f32, color: Color) {
	if len(points) < 2 {
		return
	}
	if len(points) == 2 {
		k2.draw_line(points[0], points[1], thickness, color)
		return
	}
	for index in 0 ..< len(points) {
		k2.draw_line(points[index], points[(index + 1) % len(points)], thickness, color)
	}
}

// shapes_draw_polyline draws connected lines through the points. The last point
// is not joined to the first.
shapes_draw_polyline :: proc(points: []Vec2, thickness: f32, color: Color) {
	if len(points) < 2 {
		return
	}
	for index in 0 ..< len(points) - 1 {
		k2.draw_line(points[index], points[index + 1], thickness, color)
	}
}
