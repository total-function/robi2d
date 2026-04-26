package kill_the_sun_prot

import "core:math"
import k2 "karl2d"

Vec2 :: k2.Vec2
Vec3 :: k2.Vec3
Color :: k2.Color

bullet: Bullet = Bullet{}

init :: proc() {
	ui_init()
	bullet = Bullet{
		position = {100, 100},
		radiuses = {30, 10, 10},
		speed = 550,
		direction = -90,
		color = k2.YELLOW,
	}
}

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	game_state_update()
    camera_update(&game_state.camera)
	bullet_update(&bullet)

	k2.clear(k2.DARK_GRAY)

	camera_begin(game_state.camera)
	world_draw(game_state.camera)
	bullet_draw(bullet)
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
