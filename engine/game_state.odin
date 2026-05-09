package engine

import k2 "../vendor/karl2d"

Game_State :: struct {
	delta_time:            f32,
	elapsed_time:          f64,
	mouse_screen_position: Vec2,
	mouse_world_position:  Vec2,
	window:                Window,
	screen:                Screen,
	camera:                Camera,
}

game_state_update :: proc(game_state: ^Game_State) {
	game_state.delta_time = k2.get_frame_time()
	game_state.elapsed_time = k2.get_time()
	game_state.mouse_screen_position = mouse_get_position()
	game_state.mouse_world_position = camera_screen_to_world(
		game_state.camera,
		game_state.mouse_screen_position,
	)
}
