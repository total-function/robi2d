package engine

import "core:math"
import k2 "../vendor/karl2d"

//TODO: Add other shapes to the file as well

Shapes_Triangle :: struct {
    position: Vec2,
    radiuses: Vec3,
    direction: f32,
    color: Color
}

shapes_draw_triangle :: proc(shapes_triangle: Shapes_Triangle) {
	vertices: [3]Vec2
	for i in 0 ..< 3 {
		vertices[i] = Vec2 {
			shapes_triangle.position.x +
			shapes_triangle.radiuses[i] * math.cos_f32(shapes_triangle.direction + f32(i) * 2 * math.PI / 3),
			shapes_triangle.position.y +
			shapes_triangle.radiuses[i] * math.sin_f32(shapes_triangle.direction + f32(i) * 2 * math.PI / 3),
		}
	}
	k2.draw_triangle(vertices, shapes_triangle.color)
}
