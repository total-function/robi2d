package engine

// Time_State holds the frame and fixed-step clocks for one frame.
// The scene manager sets fixed_delta and fixed_alpha.
Time_State :: struct {
	// delta is the previous frame time in seconds.
	delta:       f32,
	// fixed_delta is the current fixed step length in seconds.
	fixed_delta: f32,
	// fixed_alpha is the fraction from 0 to 1 between fixed steps. Use it to
	// interpolate drawing.
	fixed_alpha: f32,
	// elapsed is the number of seconds since engine start.
	elapsed:     f64,
}

// Engine_State is the engine services that scenes, the camera, and input read
// each frame.
Engine_State :: struct {
	// time holds the frame and fixed-step clocks.
	time:              Time_State,
	// window holds the window title, mode, and position.
	window:            Window,
	// camera is the active camera.
	camera:            Camera,
	// ui holds immediate-mode UI state.
	ui:                UI,
	// input_manager holds input device state and input layers.
	input_manager:     Input_Manager,
	// camera_action_map maps camera actions to input bindings.
	camera_action_map: Input_Action_Map(Input_Camera_Action),
	// scene_arena is reset on every scene switch. Allocate scene-local data from it.
	scene_arena:       Arena,
	// gameplay_arena persists across scene switches. Use it for long-lived game data.
	gameplay_arena:    Arena,
}

// engine_state_update refreshes the frame clocks. It runs once at the start of
// the frame, before input and scenes.
//
// Mouse position is not stored here. Call mouse_get_world_position with the
// current camera when you need it, so camera order does not matter.
engine_state_update :: proc(engine_state: ^Engine_State) {
	engine_state.time.delta = engine_get_frame_time()
	engine_state.time.elapsed = engine_get_time()
	window_update(&engine_state.window, event_get_events())
}
