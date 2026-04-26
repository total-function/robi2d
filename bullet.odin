package kill_the_sun_prot

import "core:math"
import k2 "karl2d"

Bullet :: struct {
	position:   Vec2,
	radiuses:   Vec3,
	speed:      f32,
	direction:  f32,
	has_target: bool,
	target:     Vec2,
	color:      Color,
}

bullet_update :: proc(bullet: ^Bullet) {
	bullet.position.x += bullet.speed * math.cos_f32(bullet.direction) * k2.get_frame_time()
	bullet.position.y += bullet.speed * math.sin_f32(bullet.direction) * k2.get_frame_time()
}

bullet_draw :: proc(bullet: Bullet) {
	vertices: [3]Vec2
	for i in 0 ..< 3 {
		vertices[i] = Vec2 {
			bullet.position.x +
			bullet.radiuses[i] * math.cos_f32(bullet.direction + f32(i) * 2 * math.PI / 3),
			bullet.position.y +
			bullet.radiuses[i] * math.sin_f32(bullet.direction + f32(i) * 2 * math.PI / 3),
		}
	}
	k2.draw_triangle(vertices, bullet.color)
}

bullet_create_to_direction :: proc(
	position: Vec2,
	radiuses: Vec3,
	speed: f32,
	direction: f32,
	color: Color,
) -> Bullet {
	return Bullet{
        position = position,
        radiuses = radiuses,
        speed = speed,
        direction = direction,
        color = color,
    }
}

bullet_create_to_target :: proc(
	position: Vec2,
	radiuses: Vec3,
	speed: f32,
	target: Vec2,
	color: Color,
) -> Bullet {
    direction := math.atan2_f32(target.y - position.y, target.x - position.x)

	return Bullet{
        position = position,
        radiuses = radiuses,
        speed = speed,
        direction = direction,
        has_target = true,
        target = target,
        color = color,
    }
}
