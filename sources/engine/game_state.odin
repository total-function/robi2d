package engine

import k2 "../../karl2d"

//TODO: Add screen to this
//TODO: Camera should be initialized with zoom value
Game_State :: struct {
	screen_size:           Vec2,
	delta_time:            f32,
	elapsed_time:          f32,
	mouse_screen_position: Vec2,
	mouse_world_position:  Vec2,
	camera:                Camera,
}

game_state_update :: proc(game_state: ^Game_State) {
	game_state.screen_size = Vec2{f32(k2.get_screen_width()), f32(k2.get_screen_height())}
	game_state.delta_time = k2.get_frame_time()
	game_state.elapsed_time += game_state.delta_time
	game_state.mouse_screen_position = k2.get_mouse_position()
	game_state.mouse_world_position = k2.screen_to_world(
		k2.get_mouse_position(),
		game_state.camera,
	)
}
