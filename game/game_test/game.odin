package game_test

import "../../engine"
GAME_DEFAULT_SCREEN_WIDTH :: 1280
GAME_DEFAULT_SCREEN_HEIGHT :: 720
GAME_DEFAULT_SCREEN_CLEAR_COLOR :: engine.COLOR_DARK_GRAY

GAME_DEFAULT_WINDOW_TITLE :: "Test Game!"
GAME_DEFAULT_WINDOW_MODE :: engine.Window_Mode.Windowed_Resizable

GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "assets/colored-transparent_packed.png"
GAME_TEXTURE_ATLAS_DESCRIPTOR_RELATIVE_FILE_PATH :: "assets/colored-transparent_packed.json"

Game_Scene_Id :: enum {
	Start,
	World,
	Test,
	Physics,
	End,
}

Game_Scene_Data :: union {
	Start_Scene_Data,
	World_Scene_Data,
	Test_Scene_Data,
	Physics_Scene_Data,
	End_Scene_Data,
}

Game_Action :: enum {
	Fire,
	Quit,
}

// GAME_SCENE_FADE_DURATION is the length of each half of a scene transition in seconds.
GAME_SCENE_FADE_DURATION :: 0.35

// Scene_Transition_Phase is the stage of a fade-out, switch, fade-in sequence.
Scene_Transition_Phase :: enum {
	// None means no transition is running.
	None,
	// Fade_Out darkens the current scene before the switch.
	Fade_Out,
	// Fade_In clears the new scene after the switch.
	Fade_In,
}

// Game_Data holds the demo's shared game data. It outlives every scene, so the
// game stores it in Engine_State.user_data once in init. The engine never reads
// that field. Scene callbacks reach this struct with game_data_from_state.
// scene_init has no engine state, so it reads the package value game_data.
Game_Data :: struct {
	texture_atlas:           engine.Texture_Atlas,
	scene_manager:           engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data),
	action_map:              engine.Input_Action_Map(Game_Action),
	world_action_map:        engine.Input_Action_Map(World_Action),
	quit_requested:          bool,
	music_bus:               engine.Audio_Bus,
	sfx_bus:                 engine.Audio_Bus,
	post_process:            engine.Post_Process,
	post_process_enabled:    bool,
	// scene_fade darkens the frame during a scene transition.
	scene_fade:              engine.Fade,
	// scene_transition_phase is the current stage of the transition.
	scene_transition_phase:  Scene_Transition_Phase,
	// scene_transition_target is the scene to switch to at full black.
	scene_transition_target: Game_Scene_Id,
}

engine_state: engine.Engine_State
game_data: Game_Data = {
	post_process_enabled = true,
}

// game_data_from_state returns the demo's shared game data from the engine
// state. It asserts when the game has not set Engine_State.user_data.
game_data_from_state :: proc(engine_state: ^engine.Engine_State) -> ^Game_Data {
	assert(engine_state.user_data != nil, "game_data_from_state: user_data is nil")
	return (^Game_Data)(engine_state.user_data)
}

// game_scene_transition_start fades the frame to black, then queues target for
// an instant switch at full black, then fades the new scene in. A transition
// that is already running is left alone.
game_scene_transition_start :: proc(data: ^Game_Data, target: Game_Scene_Id) {
	if data.scene_transition_phase != .None {
		return
	}
	data.scene_transition_target = target
	data.scene_transition_phase = .Fade_Out
	engine.fade_start(&data.scene_fade, engine.COLOR_BLACK, 0, 1, GAME_SCENE_FADE_DURATION)
}

// game_scene_transition_update advances the fade and switches the scene when
// the fade-out finishes. Call it before the scene update.
game_scene_transition_update :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) {
	switch data.scene_transition_phase {
	case .None:
		return
	case .Fade_Out:
		engine.fade_update(&data.scene_fade, engine_state.delta_time)
		if engine.fade_finished(data.scene_fade) {
			engine.scene_manager_switch_scene_instant(
				&data.scene_manager,
				data.scene_transition_target,
				engine_state,
			)
			data.scene_transition_phase = .Fade_In
			engine.fade_start(&data.scene_fade, engine.COLOR_BLACK, 1, 0, GAME_SCENE_FADE_DURATION)
		}
	case .Fade_In:
		engine.fade_update(&data.scene_fade, engine_state.delta_time)
		if engine.fade_finished(data.scene_fade) {
			data.scene_transition_phase = .None
		}
	}
}

// Game_Platform lets a desktop wrapper add platform callbacks without the
// common game importing a platform package.
Game_Platform :: struct {
	init:     proc(engine_state: ^engine.Engine_State),
	update:   proc(engine_state: ^engine.Engine_State),
	shutdown: proc(),
}

@(private)
game_platform: Game_Platform

// game_set_platform installs platform callbacks. Call it before game.main.
game_set_platform :: proc(platform: Game_Platform) {
	game_platform = platform
}

game_action_bind_defaults :: proc(input_action_map: ^engine.Input_Action_Map(Game_Action)) {
	engine.input_bind(input_action_map, Game_Action.Fire, engine.input_mouse_binding(.Left))
	engine.input_bind(input_action_map, Game_Action.Fire, engine.input_keyboard_binding(.Space))
	engine.input_bind(
		input_action_map,
		Game_Action.Fire,
		engine.input_gamepad_button_binding(0, .Right_Face_Down),
	)
	engine.input_bind(input_action_map, Game_Action.Quit, engine.input_keyboard_binding(.Escape))
	engine.input_bind(
		input_action_map,
		Game_Action.Quit,
		engine.input_gamepad_button_binding(0, .Middle_Face_Right),
	)
}

init :: proc() {
	engine_state.user_data = &game_data
	engine.arena_init(&engine_state.scene_arena)
	engine.arena_init(&engine_state.gameplay_arena)

	engine.input_map_init(
		&game_data.action_map,
		0.2,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	engine.input_camera_map_init(
		&engine_state.camera_action_map,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	engine.input_map_init(
		&game_data.world_action_map,
		0.2,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	world_input_bind_defaults(&game_data.world_action_map)
	game_action_bind_defaults(&game_data.action_map)
	input_settings_load(&game_data)

	engine.engine_init(
		GAME_DEFAULT_SCREEN_WIDTH,
		GAME_DEFAULT_SCREEN_HEIGHT,
		GAME_DEFAULT_WINDOW_TITLE,
		{window_mode = GAME_DEFAULT_WINDOW_MODE},
	)
	engine.window_init(&engine_state.window, GAME_DEFAULT_WINDOW_TITLE, GAME_DEFAULT_WINDOW_MODE)
	game_data.music_bus = engine.audio_bus_create()
	game_data.sfx_bus = engine.audio_bus_create()

	screen_size := engine.screen_get_physical_size()
	if engine.post_process_init(&game_data.post_process, int(screen_size.x), int(screen_size.y)) {
		vignette_pass, vignette_err := engine.post_process_vignette_pass(0.5)
		if engine.asset_error_ok(vignette_err) {
			engine.post_process_add_pass(&game_data.post_process, vignette_pass)
		} else {
			engine.logger_warn("Post FX: vignette shader failed to load")
		}
	}

	engine.camera_init(
		&engine_state.camera,
		{GAME_DEFAULT_SCREEN_WIDTH, GAME_DEFAULT_SCREEN_HEIGHT},
	)
	engine.ui_init(&engine_state.ui)
	engine.ui_set_theme(&engine_state.ui, engine.LIGHT_THEME)
	game_settings_load(&engine_state)
	if game_platform.init != nil {
		game_platform.init(&engine_state)
	}
	engine.texture_atlas_init_with_descriptor(
		&game_data.texture_atlas,
		#load(GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH),
		#load(GAME_TEXTURE_ATLAS_DESCRIPTOR_RELATIVE_FILE_PATH),
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	engine.cursor_set_hidden(false)
	engine.scene_manager_init(&game_data.scene_manager)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Start,
		start_scene_create(),
	)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.World,
		world_scene_create(),
	)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Test,
		test_scene_create(),
	)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Physics,
		physics_scene_create(),
	)
	engine.scene_manager_add_scene(&game_data.scene_manager, Game_Scene_Id.End, end_scene_create())
	engine.scene_manager_switch_scene_instant(
		&game_data.scene_manager,
		Game_Scene_Id.Start,
		&engine_state,
	)
}

step :: proc() -> bool {
	// Logic update
	if !engine.engine_update() {
		return false
	}
	if engine.debug_sigint_received() {
		return false
	}
	engine.engine_state_update(&engine_state)
	if game_platform.update != nil {
		game_platform.update(&engine_state)
	}
	engine.input_begin(&engine_state.input_manager)
	debug_overlay_toggle_on_key(&engine_state)

	data := game_data_from_state(&engine_state)
	quit := data.quit_requested
	if !quit && !input_settings_is_rebinding() {
		quit = engine.input_action_went_down(
			data.action_map,
			&engine_state.input_manager,
			.Global,
			Game_Action.Quit,
		)
	}
	data.quit_requested = false
	if quit {return false}

	engine.ui_begin(&engine_state.ui, &engine_state.input_manager)
	engine.camera_update(&engine_state.camera, &engine_state)
	engine.engine_state_update_mouse(&engine_state)
	game_scene_transition_update(data, &engine_state)
	engine.scene_manager_update_scene(&data.scene_manager, &engine_state)

	if data.post_process.initialized {
		screen_size := engine.screen_get_physical_size()
		width := int(screen_size.x)
		height := int(screen_size.y)
		if width != data.post_process.width || height != data.post_process.height {
			engine.post_process_resize(&data.post_process, width, height)
		}
	}

	//Draw update
	post_process_active := data.post_process.initialized && data.post_process_enabled
	if post_process_active {
		engine.post_process_begin(&data.post_process, GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	} else {
		engine.screen_clear(GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	}
	engine.scene_manager_draw_scene(&data.scene_manager, &engine_state)
	debug_overlay_draw(&engine_state)
	if post_process_active {
		engine.post_process_end(&data.post_process)
		engine.post_process_draw(&data.post_process)
	}
	engine.fade_draw(data.scene_fade)
	engine.ui_end(&engine_state.ui)
	engine.ui_render(&engine_state.ui)
	engine.screen_present()

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	data := game_data_from_state(&engine_state)
	settings_error := game_settings_save(data)
	if !engine.save_error_ok(settings_error) {
		message_buf: [256]u8
		engine.logger_warnf(
			"settings: %s",
			engine.save_error_format(settings_error, message_buf[:]),
		)
	}
	engine.scene_manager_destroy(&data.scene_manager)
	engine.texture_atlas_destroy(&data.texture_atlas)
	engine.ui_destroy(&engine_state.ui)
	engine.arena_destroy(&engine_state.scene_arena)
	engine.arena_destroy(&engine_state.gameplay_arena)
	engine.audio_bus_destroy(&data.sfx_bus)
	engine.audio_bus_destroy(&data.music_bus)
	engine.post_process_destroy(&data.post_process)
	if game_platform.shutdown != nil {
		game_platform.shutdown()
	}
	engine.window_destroy(&engine_state.window)
	engine.engine_shutdown()
}

main :: proc() {
	engine.debug_install_sigint_handler()

	when ODIN_DEBUG {context.allocator = engine.debug_install_tracking_allocator()}

	init()
	for step() {}
	shutdown()

	when ODIN_DEBUG {engine.debug_report_tracking_allocator()}
}
