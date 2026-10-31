package engine

import k2 "../vendor/karl2d"
import "core:math"

shapes_draw_triangle_vertices :: proc(a, b, c: Vec2, color: Color) {
	k2.draw_triangle([3]Vec2{a, b, c}, color)
}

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

shapes_draw_rectangle :: proc(rect: Rect, color: Color, origin: Vec2 = {}, rotation: f32 = 0) {
	k2.draw_rect(rect, color, origin, rotation)
}

shapes_draw_rectangle_outline :: proc(rect: Rect, thickness: f32, color: Color) {
	k2.draw_rect_outline(rect, thickness, color)
}

shapes_draw_circle :: proc(center: Vec2, radius: f32, color: Color, segments := 16) {
	k2.draw_circle(center, radius, color, segments)
}

shapes_draw_circle_outline :: proc(
	center: Vec2,
	radius: f32,
	thickness: f32,
	color: Color,
	segments := 16,
) {

	k2.draw_circle_outline(center, radius, thickness, color, segments)
}

shapes_draw_line :: proc(start: Vec2, end: Vec2, thickness: f32, color: Color) {
	k2.draw_line(start, end, thickness, color)
}
