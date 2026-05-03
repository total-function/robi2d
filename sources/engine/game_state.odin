package engine

import k2 "../../karl2d"

Game_State :: struct {
	delta_time:            f32,
	elapsed_time:          f64,
	mouse_screen_position: Vec2,
	mouse_world_position:  Vec2,
	window:                Window,
	screen:                Screen,
	camera:                Camera,
}

game_state_init :: proc(game_state: ^Game_State, window: Window, screen: Screen, camera: Camera) {
	game_state.window = window
	game_state.screen = screen
	game_state.camera = camera
}

game_state_update :: proc(game_state: ^Game_State) {
	game_state.delta_time = k2.get_frame_time()
	game_state.elapsed_time = k2.get_time()
	game_state.mouse_screen_position = k2.get_mouse_position()
	game_state.mouse_world_position = k2.screen_to_world(
		k2.get_mouse_position(),
		game_state.camera,
	)
}
