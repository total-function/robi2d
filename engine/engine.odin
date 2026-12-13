package engine

import k2 "../vendor/karl2d"

// Pixel_Format lists the pixel formats that textures and shader inputs can use.
Pixel_Format :: k2.Pixel_Format

// Engine_Init_Options holds the options for engine_init, such as window mode and FPS limit.
Engine_Init_Options :: k2.Init_Options
// Engine_Runtime_State is the karl2d runtime state. engine_init returns a pointer to it.
Engine_Runtime_State :: k2.State

// Engine_Init_Options_Builder collects option overrides with a starting default.
Engine_Init_Options_Builder :: struct {
	options: Engine_Init_Options,
}

// _engine_initialized records whether engine_init ran and engine_shutdown has not.
// karl2d has no public state getter, so the package tracks it here.
@(private)
_engine_initialized: bool

// _engine_frame_stats feeds engine_get_fps from engine_update.
@(private)
_engine_frame_stats: Frame_Stats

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
	_engine_frame_stats = {}
	_screen_content_scale = 0
	return state
}

// engine_init_options starts a builder with the default engine options.
engine_init_options :: proc() -> Engine_Init_Options_Builder {
	return {}
}

// engine_init_options_set_window_mode overrides the window mode.
engine_init_options_set_window_mode :: proc(
	builder: ^Engine_Init_Options_Builder,
	window_mode: Window_Mode,
) {
	builder.options.window_mode = window_mode
}

// engine_init_options_set_fps_limit overrides the FPS limit. Zero means no limit.
engine_init_options_set_fps_limit :: proc(builder: ^Engine_Init_Options_Builder, fps_limit: int) {
	builder.options.fps_limit = fps_limit
}

// engine_init_options_set_anti_alias enables or disables anti-aliasing.
engine_init_options_set_anti_alias :: proc(
	builder: ^Engine_Init_Options_Builder,
	anti_alias: bool,
) {
	builder.options.anti_alias = anti_alias
}

// engine_init_options_set_vsync enables or disables vertical sync.
engine_init_options_set_vsync :: proc(builder: ^Engine_Init_Options_Builder, enabled: bool) {
	builder.options.disable_vsync = !enabled
}

// engine_init_options_set_depth_test enables or disables depth testing.
engine_init_options_set_depth_test :: proc(
	builder: ^Engine_Init_Options_Builder,
	depth_test: bool,
) {
	builder.options.depth_test = depth_test
}

// engine_init_options_build returns the options to pass to engine_init.
engine_init_options_build :: proc(builder: ^Engine_Init_Options_Builder) -> Engine_Init_Options {
	return builder.options
}

// engine_set_runtime_state restores karl2d's internal state after a library
// reload. Pass the pointer that engine_init returned before the reload.
engine_set_runtime_state :: proc(state: ^Engine_Runtime_State) {
	k2.set_internal_state(state)
	_engine_initialized = state != nil
	_screen_content_scale = 0
	if _engine_initialized {
		k2.set_render_texture(nil)
		k2.set_content_scale(0)
	}
}

// Engine_Start_Config holds the common startup values. engine_start uses it to
// initialize the arenas, window, renderer, camera, and UI in one call.
Engine_Start_Config :: struct {
	// width and height size the drawable area.
	width:       int,
	height:      int,
	// title is the OS window title.
	title:       string,
	// window_mode is the initial window mode.
	window_mode: Window_Mode,
	// ui_theme styles the immediate-mode UI.
	ui_theme:    UI_Style,
}

// engine_start initializes the engine services a game needs at startup.
// It creates the scene and gameplay arenas, opens the window, creates the
// camera, and initializes the UI with `config.ui_theme`.
//
// Call engine_shutdown and destroy the arenas and UI when done, or use
// engine_runtime.run, which does that through the game's shutdown callback.
engine_start :: proc(
	engine_state: ^Engine_State,
	config: Engine_Start_Config,
	allocator := context.allocator,
	loc := #caller_location,
) -> ^Engine_Runtime_State {
	arena_init(&engine_state.scene_arena)
	arena_init(&engine_state.gameplay_arena)
	state := engine_init(
		config.width,
		config.height,
		config.title,
		{window_mode = config.window_mode},
		allocator,
		loc,
	)
	window_init(&engine_state.window, config.title, config.window_mode)
	camera_init(&engine_state.camera, {f32(config.width), f32(config.height)})
	ui_init(&engine_state.ui, allocator = allocator)
	ui_set_theme(&engine_state.ui, config.ui_theme)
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
	frame_stats_add(&_engine_frame_stats, k2.get_frame_time())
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

// engine_get_fps returns the average frames per second over the last
// FRAME_STATS_WINDOW frames. It returns zero before the first frame.
engine_get_fps :: proc() -> f32 {
	return frame_stats_fps(&_engine_frame_stats)
}

// engine_get_frame_stats returns a copy of the rolling frame-time window.
engine_get_frame_stats :: proc() -> Frame_Stats {
	return _engine_frame_stats
}

// engine_get_time returns how many seconds have passed since engine_init.
// The f64 type keeps the value precise during long runs.
engine_get_time :: proc() -> f64 {
	return k2.get_time()
}
