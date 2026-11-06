package game_test

import "../../engine"
import "core:math"

Bullet :: struct {
	handle:                Bullet_Handle,
	position:              engine.Vec2,
	speed:                 f32,
	direction:             f32,
	has_target:            bool,
	target:                engine.Vec2,
	texture_atlas_section: engine.Texture_Atlas_Tile,
}

Bullet_Handle :: engine.Object_Handle
Bullet_Pool :: engine.Object_Pool(Bullet, Bullet_Handle)

bullet_pool_spawn_to_direction :: proc(
	bullet_pool: ^Bullet_Pool,
	position: engine.Vec2,
	speed: f32,
	direction: f32,
	texture_atlas_section: engine.Texture_Atlas_Tile,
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
	texture_atlas_section: engine.Texture_Atlas_Tile,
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

bullet_pool_update :: proc(bullet_pool: ^Bullet_Pool, engine_state: ^engine.Engine_State) {
	bullet_pool_update_position(bullet_pool, engine_state.time.delta)
	bullet_pool_cull_bullets(bullet_pool, engine_state, engine.screen_get_size())
}

bullet_pool_draw :: proc(bullet_pool: ^Bullet_Pool, texture_atlas: engine.Texture_Atlas) {
	it := engine.object_pool_iterator_make(bullet_pool)
	for bullet in engine.object_pool_iterate(&it) {
		engine.texture_atlas_draw_tile(
			texture_atlas,
			bullet.texture_atlas_section,
			bullet.position,
		)
	}
}

bullet_pool_update_position :: proc(bullet_pool: ^Bullet_Pool, delta_time: f32) {
	it := engine.object_pool_iterator_make(bullet_pool)
	for bullet in engine.object_pool_iterate(&it) {
		bullet.position.x += bullet.speed * math.cos_f32(bullet.direction) * delta_time
		bullet.position.y += bullet.speed * math.sin_f32(bullet.direction) * delta_time
	}
}

bullet_pool_cull_bullets :: proc(
	bullet_pool: ^Bullet_Pool,
	engine_state: ^engine.Engine_State,
	screen_size: engine.Vec2,
) {
	it := engine.object_pool_iterator_make(bullet_pool)
	for bullet, bullet_handle in engine.object_pool_iterate(&it) {
		if !engine.camera_is_target_visible(engine_state.camera, bullet.position, screen_size) {
			_, remove_err := engine.object_pool_remove(bullet_pool, bullet_handle)
			if remove_err != .None {
				engine.logger_errorf(
					"bullet pool: failed to cull offscreen bullet: %v",
					remove_err,
				)
			}
		}
	}
}

bullet_pool_cull_solid_tiles :: proc(
	bullet_pool: ^Bullet_Pool,
	world_map: ^engine.World_Map($Tile),
	layer: int,
	is_solid: proc(tile: Tile) -> bool,
) {
	it := engine.object_pool_iterator_make(bullet_pool)
	for bullet, bullet_handle in engine.object_pool_iterate(&it) {
		tile_position := engine.world_map_pixel_vec_to_tile(world_map^, bullet.position)
		tile, found := engine.world_map_get(world_map, tile_position, layer)
		if found && is_solid(tile) {
			_, remove_err := engine.object_pool_remove(bullet_pool, bullet_handle)
			if remove_err != .None {
				engine.logger_errorf(
					"bullet pool: failed to cull bullet on a solid tile: %v",
					remove_err,
				)
			}
		}
	}
}
