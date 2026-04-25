package kill_the_sun_prot

import k2 "karl2d"

Vec2 :: k2.Vec2

init :: proc() {
	ui_init()
}

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	game_state_update()
    camera_update(&game_state.camera)

	k2.clear(k2.DARK_GRAY)

	camera_begin(game_state.camera)
	world_draw(game_state.camera)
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
