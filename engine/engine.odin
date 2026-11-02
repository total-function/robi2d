package engine

import k2 "../vendor/karl2d"

// Pixel_Format lists the pixel formats that textures and shader inputs can use.
Pixel_Format :: k2.Pixel_Format

// Engine_Init_Options holds the options for engine_init, such as window mode and FPS limit.
Engine_Init_Options :: k2.Init_Options
// Engine_Runtime_State is the karl2d runtime state. engine_init returns a pointer to it.
Engine_Runtime_State :: k2.State

// engine_init opens a window and starts the renderer and audio.
// screen_width and screen_height size the drawable area. options defaults to a normal window.
// allocator serves data that outlives one frame. It asserts when you call it twice.
// It returns a pointer to the engine state. Call engine_shutdown when done.
engine_init :: proc(
	screen_width: int,
	screen_height: int,
	window_title: string,
	options := Engine_Init_Options{},
	allocator := context.allocator,
	loc := #caller_location,
) -> ^Engine_Runtime_State {
	return k2.init(screen_width, screen_height, window_title, options, allocator, loc)
}

// engine_update advances one frame: it resets the frame allocator, updates frame times,
// audio, and input events.
// It returns true while the game should keep running. It returns false when the user
// requests a window close.
engine_update :: proc() -> bool {
	return k2.update()
}

// engine_shutdown closes the window and frees the engine state.
// It asserts when engine_init has not run.
engine_shutdown :: proc() {
	k2.shutdown()
}

// engine_get_frame_time returns how many seconds the previous frame took.
// engine_update refreshes the value.
engine_get_frame_time :: proc() -> f32 {
	return k2.get_frame_time()
}

// engine_get_time returns how many seconds have passed since engine_init.
// The f64 type keeps the value precise during long runs.
engine_get_time :: proc() -> f64 {
	return k2.get_time()
}
