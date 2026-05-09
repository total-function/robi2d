package engine

import k2 "../vendor/karl2d"
import "core:math"

Shapes_Triangle :: struct {
	position:  Vec2,
	radiuses:  Vec3,
	direction: f32,
	color:     Color,
}

Shapes_Rectangle :: struct {
	position: Vec2,
	size:     Vec2,
	color:    Color,
	origin:   Vec2,
	rotation: f32,
}

Shapes_Rectangle_Outline :: struct {
	position:  Vec2,
	size:      Vec2,
	thickness: f32,
	color:     Color,
}

Shapes_Circle :: struct {
	position: Vec2,
	radius:   f32,
	color:    Color,
	segments: int,
}

Shapes_Circle_Outline :: struct {
	position:  Vec2,
	radius:    f32,
	thickness: f32,
	color:     Color,
	segments:  int,
}

Shapes_Line :: struct {
	start:     Vec2,
	end:       Vec2,
	thickness: f32,
	color:     Color,
}

shapes_draw_triangle :: proc(shapes_triangle: Shapes_Triangle) {
	vertices: [3]Vec2
	for i in 0 ..< 3 {
		vertices[i] = Vec2 {
			shapes_triangle.position.x +
			shapes_triangle.radiuses[i] *
				math.cos_f32(shapes_triangle.direction + f32(i) * 2 * math.PI / 3),
			shapes_triangle.position.y +
			shapes_triangle.radiuses[i] *
				math.sin_f32(shapes_triangle.direction + f32(i) * 2 * math.PI / 3),
		}
	}
	k2.draw_triangle(vertices, shapes_triangle.color)
}

shapes_draw_rectangle :: proc(shapes_rectangle: Shapes_Rectangle) {
	k2.draw_rect_vec(
		shapes_rectangle.position,
		shapes_rectangle.size,
		shapes_rectangle.color,
		shapes_rectangle.origin,
		shapes_rectangle.rotation,
	)
}

shapes_draw_rectangle_outline :: proc(shapes_rectangle_outline: Shapes_Rectangle_Outline) {
	rect := Rect {
		shapes_rectangle_outline.position.x,
		shapes_rectangle_outline.position.y,
		shapes_rectangle_outline.size.x,
		shapes_rectangle_outline.size.y,
	}
	k2.draw_rect_outline(rect, shapes_rectangle_outline.thickness, shapes_rectangle_outline.color)
}

shapes_draw_circle :: proc(shapes_circle: Shapes_Circle) {
	segments := shapes_circle.segments
	if segments == 0 {
		segments = 16
	}
	k2.draw_circle(shapes_circle.position, shapes_circle.radius, shapes_circle.color, segments)
}

shapes_draw_circle_outline :: proc(shapes_circle_outline: Shapes_Circle_Outline) {
	segments := shapes_circle_outline.segments
	if segments == 0 {
		segments = 16
	}
	k2.draw_circle_outline(
		shapes_circle_outline.position,
		shapes_circle_outline.radius,
		shapes_circle_outline.thickness,
		shapes_circle_outline.color,
		segments,
	)
}

shapes_draw_line :: proc(shapes_line: Shapes_Line) {
	k2.draw_line(shapes_line.start, shapes_line.end, shapes_line.thickness, shapes_line.color)
}
