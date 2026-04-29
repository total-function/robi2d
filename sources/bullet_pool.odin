package sources

import hm "core:container/handle_map"
import "core:math"
import k2 "../karl2d"
import k2log "../karl2d/log"

Bullet :: struct {
	handle:     Bullet_Handle,
	position:   Vec2,
	radiuses:   Vec3,
	speed:      f32,
	direction:  f32,
	has_target: bool,
	target:     Vec2,
	color:      Color,
}

Bullet_Handle :: hm.Handle32
Bullet_Pool :: hm.Dynamic_Handle_Map(Bullet, Bullet_Handle)

bullet_pool_init :: proc(bullet_pool: ^Bullet_Pool) {
	hm.dynamic_init(bullet_pool, context.allocator)
}

bullet_pool_destroy :: proc(bullet_pool: ^Bullet_Pool) {
	hm.dynamic_destroy(bullet_pool)
}

bullet_pool_spawn_to_direction :: proc(
	bullet_pool: ^Bullet_Pool,
	position: Vec2,
	radiuses: Vec3,
	speed: f32,
	direction: f32,
	color: Color,
) -> Bullet_Handle {
	bullet := Bullet {
		position  = position,
		radiuses  = radiuses,
		speed     = speed,
		direction = direction,
		color     = color,
	}

	bullet_handle, err := hm.dynamic_add(bullet_pool, bullet)
	if err != .None {
		k2log.errorf("bullet_pool_spawn_to_direction failure: %v!", err)
	}

	return bullet_handle
}

bullet_pool_spawn_to_target :: proc(
	bullet_pool: ^Bullet_Pool,
	position: Vec2,
	radiuses: Vec3,
	speed: f32,
	target: Vec2,
	color: Color,
) -> Bullet_Handle {
	direction := math.atan2_f32(target.y - position.y, target.x - position.x)

	bullet := Bullet {
		position   = position,
		radiuses   = radiuses,
		speed      = speed,
		direction  = direction,
		has_target = true,
		target     = target,
		color      = color,
	}

	bullet_handle, err := hm.dynamic_add(bullet_pool, bullet)
	if err != .None {
		k2log.errorf("bullet_pool_spawn_to_target failure: %v!", err)
	}

	return bullet_handle
}

bullet_pool_despawn_bullet :: proc(bullet_pool: ^Bullet_Pool, bullet_handle: Bullet_Handle) {
	found, err := hm.dynamic_remove(bullet_pool, bullet_handle)
	if err != .None {
		k2log.errorf("bullet_pool_despawn_bullet failure: %v!", err)
	}
}

bullet_pool_is_valid_bullet :: proc(
	bullet_pool: ^Bullet_Pool,
	bullet_handle: Bullet_Handle,
) -> bool {
	return hm.is_valid(bullet_pool, bullet_handle)
}

bullet_pool_get_bullet :: proc(
	bullet_pool: ^Bullet_Pool,
	bullet_handle: Bullet_Handle,
) -> (
	^Bullet,
	bool,
) {
	return hm.dynamic_get(bullet_pool, bullet_handle)
}

bullet_pool_len :: proc(bullet_pool: Bullet_Pool) -> uint {
	return hm.len(bullet_pool)
}

bullet_pool_cap :: proc(bullet_pool: Bullet_Pool) -> uint {
	return hm.cap(bullet_pool)
}

bullet_pool_update :: proc(bullet_pool: ^Bullet_Pool, camera: Camera, delta_time: f32) {
	bullet_update_position(bullet_pool, delta_time)
	bullet_pool_cull_bullets(bullet_pool, camera)
}

bullet_pool_draw :: proc(bullet_pool: ^Bullet_Pool) {
	it := hm.dynamic_iterator_make(bullet_pool)
	for bullet, bullet_handle in hm.dynamic_iterate(&it) {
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
}

bullet_update_position :: proc(bullet_pool: ^Bullet_Pool, delta_time: f32) {
	it := hm.dynamic_iterator_make(bullet_pool)

	for bullet, bullet_handle in hm.dynamic_iterate(&it) {
		bullet.position.x += bullet.speed * math.cos_f32(bullet.direction) * delta_time
		bullet.position.y += bullet.speed * math.sin_f32(bullet.direction) * delta_time
	}
}

bullet_pool_cull_bullets :: proc(bullet_pool: ^Bullet_Pool, camera: Camera) {
	it := hm.dynamic_iterator_make(bullet_pool)
	for bullet, bullet_handle in hm.dynamic_iterate(&it) {
		if !camera_is_target_visible(camera, bullet.position) {
			bullet_pool_despawn_bullet(bullet_pool, bullet_handle)
		}
	}
}
