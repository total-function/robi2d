package game_bullet_hell

import "../engine"
import "base:runtime"
import "core:math"

Bullet :: struct {
	handle:                Bullet_Handle,
	position:              engine.Vec2,
	speed:                 f32,
	direction:             f32,
	has_target:            bool,
	target:                engine.Vec2,
	texture_atlas_section: engine.Texture_Atlas_Section,
}

Bullet_Handle :: engine.Object_Handle
Bullet_Pool :: engine.Object_Pool(Bullet, Bullet_Handle)

bullet_pool_init :: proc(bullet_pool: ^Bullet_Pool, allocator: runtime.Allocator) {
	engine.object_pool_init(bullet_pool, allocator)
}

bullet_pool_destroy :: proc(bullet_pool: ^Bullet_Pool) {
	engine.object_pool_destroy(bullet_pool)
}

bullet_pool_spawn_to_direction :: proc(
	bullet_pool: ^Bullet_Pool,
	position: engine.Vec2,
	speed: f32,
	direction: f32,
	texture_atlas_section: engine.Texture_Atlas_Section,
) -> Bullet_Handle {
	bullet := Bullet {
		position              = position,
		speed                 = speed,
		direction             = direction,
		texture_atlas_section = texture_atlas_section,
	}

	bullet_handle, err := engine.object_pool_add(bullet_pool, bullet)
	if err != .None {
		engine.logger_errorf("bullet_pool_spawn_to_direction failure: %v!", err)
	}

	return bullet_handle
}

bullet_pool_spawn_to_target :: proc(
	bullet_pool: ^Bullet_Pool,
	position: engine.Vec2,
	speed: f32,
	target: engine.Vec2,
	texture_atlas_section: engine.Texture_Atlas_Section,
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

	bullet_handle, err := engine.object_pool_add(bullet_pool, bullet)
	if err != .None {
		engine.logger_errorf("bullet_pool_spawn_to_target failure: %v!", err)
	}

	return bullet_handle
}

bullet_pool_despawn_bullet :: proc(bullet_pool: ^Bullet_Pool, bullet_handle: Bullet_Handle) {
	found, err := engine.object_pool_remove(bullet_pool, bullet_handle)
	if err != .None {
		engine.logger_errorf("bullet_pool_despawn_bullet failure: %v!", err)
	}
}

bullet_pool_cap :: proc(bullet_pool: Bullet_Pool) -> uint {
	return engine.object_pool_cap(bullet_pool)
}

bullet_pool_len :: proc(bullet_pool: Bullet_Pool) -> uint {
	return engine.object_pool_len(bullet_pool)
}

bullet_pool_is_valid_bullet :: proc(
	bullet_pool: ^Bullet_Pool,
	bullet_handle: Bullet_Handle,
) -> bool {
	return engine.object_pool_is_valid(bullet_pool, bullet_handle)
}

bullet_pool_get_bullet :: proc(
	bullet_pool: ^Bullet_Pool,
	bullet_handle: Bullet_Handle,
) -> (
	bullet: ^Bullet,
	found: bool,
) {
	return engine.object_pool_get(bullet_pool, bullet_handle)
}

bullet_pool_update :: proc(bullet_pool: ^Bullet_Pool, game_state: engine.Game_State) {
	bullet_pool_update_position(bullet_pool, game_state.delta_time)
	bullet_pool_cull_bullets(bullet_pool, game_state)
}

bullet_pool_draw :: proc(bullet_pool: ^Bullet_Pool, texture_atlas: engine.Texture_Atlas) {
	it := engine.object_pool_iterator_make(bullet_pool)
	for bullet, bullet_handle in engine.object_pool_iterate(&it) {
		engine.texture_atlas_draw_rect(
			texture_atlas,
			bullet.texture_atlas_section,
			bullet.position,
		)
	}
}

bullet_pool_update_position :: proc(bullet_pool: ^Bullet_Pool, delta_time: f32) {
	it := engine.object_pool_iterator_make(bullet_pool)
	for bullet, bullet_handle in engine.object_pool_iterate(&it) {
		bullet.position.x += bullet.speed * math.cos_f32(bullet.direction) * delta_time
		bullet.position.y += bullet.speed * math.sin_f32(bullet.direction) * delta_time
	}
}

bullet_pool_cull_bullets :: proc(bullet_pool: ^Bullet_Pool, game_state: engine.Game_State) {
	it := engine.object_pool_iterator_make(bullet_pool)
	for bullet, bullet_handle in engine.object_pool_iterate(&it) {
		if !engine.camera_is_target_visible(
			game_state.camera,
			bullet.position,
			game_state.screen.size,
		) {
			bullet_pool_despawn_bullet(bullet_pool, bullet_handle)
		}
	}
}
