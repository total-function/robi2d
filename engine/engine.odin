package engine

import k2 "../vendor/karl2d"

// Pixel_Format lists the pixel formats that textures and shader inputs can use.
Pixel_Format :: k2.Pixel_Format

// Engine_Init_Options holds the options for engine_init, such as window mode and FPS limit.
Engine_Init_Options :: k2.Init_Options
// Engine_Runtime_State is the karl2d runtime state. engine_init returns a pointer to it.
Engine_Runtime_State :: k2.State

// _engine_initialized records whether engine_init ran and engine_shutdown has not.
// karl2d has no public state getter, so the package tracks it here.
@(private)
_engine_initialized: bool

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
	state := k2.init(screen_width, screen_height, window_title, options, allocator, loc)
	_engine_initialized = true
	return state
}

// HEADLESS_FRAME_LIMIT stops the loop after this many frames. It is zero in a
// normal build. `make headless` sets it so a headless run exits by itself.
HEADLESS_FRAME_LIMIT :: #config(ROBI2D_HEADLESS_FRAMES, 0)

when HEADLESS_FRAME_LIMIT > 0 {
	@(private)
	_engine_frame_count: int
}

// engine_update advances one frame. It resets the frame allocator, updates frame
// times, audio, and input events.
// It returns true while the game should keep running. It returns false when the user
// requests a window close, or when a headless build reaches its frame limit.
engine_update :: proc() -> bool {
	if !k2.update() {
		return false
	}
	when HEADLESS_FRAME_LIMIT > 0 {
		_engine_frame_count += 1
		if _engine_frame_count >= HEADLESS_FRAME_LIMIT {
			return false
		}
	}
	return true
}

// engine_shutdown closes the window and frees the engine state.
// It does nothing when engine_init has not run, so shutdown before init is safe.
engine_shutdown :: proc() {
	if !_engine_initialized {
		return
	}
	k2.shutdown()
	_engine_initialized = false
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
