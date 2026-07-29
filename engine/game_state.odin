package engine

Game_State :: struct {
	delta_time:            f32,
	elapsed_time:          f64,
	mouse_screen_position: Vec2,
	mouse_world_position:  Vec2,
	window:                Window,
	camera:                Camera,
	ui:                    UI,
	input_manager:         Input_Manager,
	scene_arena:           Arena,
	gameplay_arena:        Arena,
}

game_state_update :: proc(game_state: ^Game_State) {
	game_state.delta_time = engine_get_frame_time()
	game_state.elapsed_time = engine_get_time()
	game_state.mouse_screen_position = mouse_get_position()
	game_state.mouse_world_position = camera_screen_to_world(
		game_state.camera,
		game_state.mouse_screen_position,
	)

	for event in event_get_events() {
		if _, ok := event.(Event_Screen_Resize); ok {
			game_state.camera.offset = screen_get_size() / 2
		}
	}
}
