package engine

// Game_State is the shared state that scenes, the camera, and input read each frame.
Game_State :: struct {
	// delta_time is the previous frame time in seconds.
	delta_time:            f32,
	// fixed_delta_time is the current fixed step length in seconds. The scene manager sets it.
	fixed_delta_time:      f32,
	// fixed_alpha is the fraction from 0 to 1 between fixed steps. Use it to interpolate drawing.
	fixed_alpha:           f32,
	// elapsed_time is the number of seconds since engine start.
	elapsed_time:          f64,
	// mouse_screen_position is the mouse position in physical screen pixels.
	mouse_screen_position: Vec2,
	// mouse_world_position is the mouse position converted to world space.
	mouse_world_position:  Vec2,
	// window holds the window title, mode, and position.
	window:                Window,
	// camera is the active camera.
	camera:                Camera,
	// ui holds immediate-mode UI state.
	ui:                    UI,
	// input_manager holds input device state and input layers.
	input_manager:         Input_Manager,
	// camera_action_map maps camera actions to input bindings.
	camera_action_map:     Input_Action_Map(Input_Camera_Action),
	// scene_arena is reset on every scene switch. Allocate scene-local data from it.
	scene_arena:           Arena,
	// gameplay_arena persists across scene switches. Use it for long-lived game data.
	gameplay_arena:        Arena,
}

// game_state_update refreshes delta_time, elapsed_time, and both mouse positions.
// mouse_world_position uses the camera as it is at call time. If the camera moves
// later in the frame, call `game_state_update_mouse` after `camera_update`.
game_state_update :: proc(game_state: ^Game_State) {
	game_state.delta_time = engine_get_frame_time()
	game_state.elapsed_time = engine_get_time()
	game_state.mouse_screen_position = mouse_get_physical_position()
	game_state_update_mouse(game_state)
}

// game_state_update_mouse converts the current physical mouse position to world
// space. Call it after camera_update, so a camera that moves this frame is
// included in the result.
game_state_update_mouse :: proc(game_state: ^Game_State) {
	game_state.mouse_world_position = camera_screen_to_world(
		game_state.camera,
		game_state.mouse_screen_position,
	)
}
