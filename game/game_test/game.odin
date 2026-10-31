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

game_texture_atlas: engine.Texture_Atlas
game_scene_manager: engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data)
game_state: engine.Game_State
game_action_map: engine.Input_Action_Map(Game_Action)
world_action_map: engine.Input_Action_Map(World_Action)
game_quit_requested: bool
game_music_bus: engine.Audio_Bus
game_sfx_bus: engine.Audio_Bus
game_post_process: engine.Post_Process
game_post_process_enabled: bool = true

// Game_Platform lets a desktop wrapper add platform callbacks without the
// common game importing a platform package.
Game_Platform :: struct {
	init:     proc(game_state: ^engine.Game_State),
	update:   proc(game_state: ^engine.Game_State),
	shutdown: proc(),
}

@(private)
game_platform: Game_Platform

// game_set_platform installs platform callbacks. Call it before game.main.
game_set_platform :: proc(platform: Game_Platform) {
	game_platform = platform
}

GAME_CLIPBOARD_MAX :: 4096

@(private)
_game_clipboard_buf: [GAME_CLIPBOARD_MAX]u8
@(private)
_game_clipboard_len: int

// A small in-process clipboard keeps the default build usable without SDL3.
// The desktop wrapper replaces it with the OS clipboard.
@(private)
_game_clipboard_set :: proc(_: rawptr, text: string) -> bool {
	length := min(len(text), len(_game_clipboard_buf))
	copy(_game_clipboard_buf[:length], text[:length])
	_game_clipboard_len = length
	return true
}

@(private)
_game_clipboard_get :: proc(_: rawptr) -> (text: string, ok: bool) {
	if _game_clipboard_len == 0 {
		return "", false
	}
	return string(_game_clipboard_buf[:_game_clipboard_len]), true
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
	engine.arena_init(&game_state.scene_arena)
	engine.arena_init(&game_state.gameplay_arena)

	engine.input_map_init(
		&game_action_map,
		0.2,
		engine.arena_allocator(&game_state.gameplay_arena),
	)
	engine.input_camera_map_init(
		&game_state.camera_action_map,
		engine.arena_allocator(&game_state.gameplay_arena),
	)
	engine.input_map_init(
		&world_action_map,
		0.2,
		engine.arena_allocator(&game_state.gameplay_arena),
	)
	world_input_bind_defaults(&world_action_map)
	game_action_bind_defaults(&game_action_map)
	input_settings_load()

	engine.engine_init(
		GAME_DEFAULT_SCREEN_WIDTH,
		GAME_DEFAULT_SCREEN_HEIGHT,
		GAME_DEFAULT_WINDOW_TITLE,
		{window_mode = GAME_DEFAULT_WINDOW_MODE},
	)
	engine.window_init(&game_state.window, GAME_DEFAULT_WINDOW_TITLE, GAME_DEFAULT_WINDOW_MODE)
	game_music_bus = engine.audio_bus_create()
	game_sfx_bus = engine.audio_bus_create()

	screen_size := engine.screen_get_physical_size()
	if engine.post_process_init(&game_post_process, int(screen_size.x), int(screen_size.y)) {
		vignette_pass, vignette_err := engine.post_process_vignette_pass(0.5)
		if engine.asset_error_ok(vignette_err) {
			engine.post_process_add_pass(&game_post_process, vignette_pass)
		} else {
			engine.logger_warn("Post FX: vignette shader failed to load")
		}
	}

	engine.camera_init(&game_state.camera, {GAME_DEFAULT_SCREEN_WIDTH, GAME_DEFAULT_SCREEN_HEIGHT})
	engine.ui_init(&game_state.ui)
	engine.ui_set_theme(&game_state.ui, engine.LIGHT_THEME)
	engine.ui_set_clipboard(&game_state.ui, _game_clipboard_set, _game_clipboard_get)
	if game_platform.init != nil {
		game_platform.init(&game_state)
	}
	engine.texture_atlas_init_with_descriptor(
		&game_texture_atlas,
		#load(GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH),
		#load(GAME_TEXTURE_ATLAS_DESCRIPTOR_RELATIVE_FILE_PATH),
		engine.arena_allocator(&game_state.gameplay_arena),
	)
	engine.cursor_set_hidden(false)
	engine.scene_manager_init(&game_scene_manager)
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.Start, start_scene_create())
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.World, world_scene_create())
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.Test, test_scene_create())
	engine.scene_manager_add_scene(
		&game_scene_manager,
		Game_Scene_Id.Physics,
		physics_scene_create(),
	)
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.End, end_scene_create())
	engine.scene_manager_switch_scene_instant(
		&game_scene_manager,
		Game_Scene_Id.Start,
		&game_state,
	)
}

step :: proc() -> bool {
	// Logic update
	if !engine.engine_update() {
		return false
	}
	engine.game_state_update(&game_state)
	if game_platform.update != nil {
		game_platform.update(&game_state)
	}
	engine.input_begin(&game_state.input_manager)
	debug_overlay_toggle_on_key(&game_state)

	quit := game_quit_requested
	if !quit && !input_settings_is_rebinding() {
		quit = engine.input_action_went_down(
			game_action_map,
			&game_state.input_manager,
			.Global,
			Game_Action.Quit,
		)
	}
	game_quit_requested = false
	if quit {return false}

	engine.ui_begin(&game_state.ui, &game_state.input_manager)
	engine.camera_update(&game_state.camera, &game_state)
	engine.scene_manager_update_scene(&game_scene_manager, &game_state)

	if game_post_process.initialized {
		screen_size := engine.screen_get_physical_size()
		width := int(screen_size.x)
		height := int(screen_size.y)
		if width != game_post_process.width || height != game_post_process.height {
			engine.post_process_resize(&game_post_process, width, height)
		}
	}

	//Draw update
	post_process_active := game_post_process.initialized && game_post_process_enabled
	if post_process_active {
		engine.post_process_begin(&game_post_process, GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	} else {
		engine.screen_clear(GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	}
	engine.scene_manager_draw_scene(&game_scene_manager, &game_state)
	if post_process_active {
		engine.post_process_end(&game_post_process)
		engine.post_process_draw(&game_post_process)
	}
	engine.ui_end(&game_state.ui)
	engine.ui_render(&game_state.ui)
	engine.screen_present()

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	engine.scene_manager_destroy(&game_scene_manager)
	engine.texture_atlas_destroy(&game_texture_atlas)
	engine.ui_destroy(&game_state.ui)
	engine.arena_destroy(&game_state.scene_arena)
	engine.arena_destroy(&game_state.gameplay_arena)
	engine.audio_bus_destroy(&game_sfx_bus)
	engine.audio_bus_destroy(&game_music_bus)
	engine.post_process_destroy(&game_post_process)
	if game_platform.shutdown != nil {
		game_platform.shutdown()
	}
	engine.engine_shutdown()
}

main :: proc() {
	when ODIN_DEBUG {context.allocator = engine.debug_install_tracking_allocator()}

	init()
	for step() {}
	shutdown()

	when ODIN_DEBUG {engine.debug_report_tracking_allocator()}
}
