package kill_the_sun_prot

import "core:math"
import k2 "karl2d"

Vec2 :: k2.Vec2
Vec3 :: k2.Vec3
Color :: k2.Color

bullet: Bullet
bullet2: Bullet

init :: proc() {
	ui_init()
	bullet = bullet_create_to_direction({100, 100}, {30, 10, 10}, 250, -math.PI / 2, k2.YELLOW)
	bullet2 = bullet_create_to_target({90, 90}, {10, 10, 10}, 250, {0, 0}, k2.YELLOW)
}

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	game_state_update()
	camera_update(&game_state.camera)
	bullet_update(&bullet)
	bullet_update(&bullet2)

	k2.clear(k2.DARK_GRAY)

	camera_begin(game_state.camera)
	world_draw(game_state.camera)
	bullet_draw(bullet)
	bullet_draw(bullet2)
	camera_end()

	ui_draw(game_state)

	k2.present()
	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	k2.shutdown()
}

main :: proc() {
	init()
	for step() {}
	shutdown()
}
