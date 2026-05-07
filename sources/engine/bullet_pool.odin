package engine

import hm "core:container/handle_map"
import "core:math"

//TODO: Create generic object pool for only data and move the bullet pool with it's logic into the game section
Bullet :: struct {
	handle:                Bullet_Handle,
	position:              Vec2,
	speed:                 f32,
	direction:             f32,
	has_target:            bool,
	target:                Vec2,
	texture_atlas_section: Texture_Atlas_Section,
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
	speed: f32,
	direction: f32,
	texture_atlas_section: Texture_Atlas_Section,
) -> Bullet_Handle {
	bullet := Bullet {
		position              = position,
		speed                 = speed,
		direction             = direction,
		texture_atlas_section = texture_atlas_section,
	}

	bullet_handle, err := hm.dynamic_add(bullet_pool, bullet)
	if err != .None {
		logger_errorf("bullet_pool_spawn_to_direction failure: %v!", err)
	}

	return bullet_handle
}

bullet_pool_spawn_to_target :: proc(
	bullet_pool: ^Bullet_Pool,
	position: Vec2,
	speed: f32,
	target: Vec2,
	texture_atlas_section: Texture_Atlas_Section,
) -> Bullet_Handle {
	direction := math.atan2_f32(target.y - position.y, target.x - position.x)

	bullet := Bullet {
		position              = position,
		speed                 = speed,
		direction             = direction,
		has_target            = true,
		target                = target,
		texture_atlas_section = texture_atlas_section,
	}

	bullet_handle, err := hm.dynamic_add(bullet_pool, bullet)
	if err != .None {
		logger_errorf("bullet_pool_spawn_to_target failure: %v!", err)
	}

	return bullet_handle
}

bullet_pool_despawn_bullet :: proc(bullet_pool: ^Bullet_Pool, bullet_handle: Bullet_Handle) {
	found, err := hm.dynamic_remove(bullet_pool, bullet_handle)
	if err != .None {
		logger_errorf("bullet_pool_despawn_bullet failure: %v!", err)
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

bullet_pool_update :: proc(bullet_pool: ^Bullet_Pool, game_state: Game_State) {
	bullet_pool_update_position(bullet_pool, game_state.delta_time)
	bullet_pool_cull_bullets(bullet_pool, game_state)
}

bullet_pool_draw :: proc(bullet_pool: ^Bullet_Pool, texture_atlas: Texture_Atlas) {
	it := hm.dynamic_iterator_make(bullet_pool)
	for bullet, bullet_handle in hm.dynamic_iterate(&it) {
		texture_atlas_draw_rect(texture_atlas, bullet.texture_atlas_section, bullet.position)
	}
}

bullet_pool_update_position :: proc(bullet_pool: ^Bullet_Pool, delta_time: f32) {
	it := hm.dynamic_iterator_make(bullet_pool)

	for bullet, bullet_handle in hm.dynamic_iterate(&it) {
		bullet.position.x += bullet.speed * math.cos_f32(bullet.direction) * delta_time
		bullet.position.y += bullet.speed * math.sin_f32(bullet.direction) * delta_time
	}
}

bullet_pool_cull_bullets :: proc(bullet_pool: ^Bullet_Pool, game_state: Game_State) {
	it := hm.dynamic_iterator_make(bullet_pool)
	for bullet, bullet_handle in hm.dynamic_iterate(&it) {
		if !camera_is_target_visible(game_state.camera, bullet.position, game_state.screen.size) {
			bullet_pool_despawn_bullet(bullet_pool, bullet_handle)
		}
	}
}
