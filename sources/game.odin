package sources

import "core:math"
import k2 "../karl2d"

Vec2 :: k2.Vec2
Vec3 :: k2.Vec3
Color :: k2.Color
Texture :: k2.Texture
Rect :: k2.Rect

bullet_pool: Bullet_Pool

init :: proc() {
	ui_init()
	bullet_pool_init(&bullet_pool)
	bullet_pool_spawn_to_direction(&bullet_pool, {100, 100}, {30, 10, 10}, 250, -math.PI / 2, k2.YELLOW)
	bullet_pool_spawn_to_target(&bullet_pool, {90, 90}, {10, 10, 10}, 250, {0, 0}, k2.YELLOW)
}

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	game_state_update()
	camera_update(&game_state.camera)
	bullet_pool_update(&bullet_pool, game_state.camera, game_state.frame_time)

	k2.clear(k2.DARK_GRAY)

	camera_begin(game_state.camera)
	world_draw(game_state.camera)
	bullet_pool_draw(&bullet_pool)
	camera_end()

	ui_draw(game_state)

	k2.present()
	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	bullet_pool_destroy(&bullet_pool)
	k2.shutdown()
}

main :: proc() {
	init()
	for step() {}
	shutdown()
}
