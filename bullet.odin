package kill_the_sun_prot

import "core:math"
import k2 "karl2d"

Bullet :: struct {
	position:  Vec2,
	radiuses:  Vec3,
	speed:     f32,
	direction: f32,
	color:     Color,
}

bullet_update :: proc(bullet: ^Bullet) {
	direction_in_radian := bullet.direction * (math.PI / 180)
	bullet.position.x += bullet.speed * math.cos_f32(direction_in_radian) * k2.get_frame_time()
	bullet.position.y += bullet.speed * math.sin_f32(direction_in_radian) * k2.get_frame_time()
}

bullet_draw :: proc(bullet: Bullet) {
	vertices: [3]Vec2
    direction_in_radian := bullet.direction * (math.PI / 180)
	for i in 0 ..< 3 {
		vertices[i] = Vec2 {
			bullet.position.x +
			bullet.radiuses[i] * math.cos_f32(direction_in_radian + f32(i) * 2 * math.PI / 3),
			bullet.position.y +
			bullet.radiuses[i] * math.sin_f32(direction_in_radian + f32(i) * 2 * math.PI / 3),
		}
	}
	k2.draw_triangle(vertices, bullet.color)
}
