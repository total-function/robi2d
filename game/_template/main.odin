// Package game is the Robi2D starter template. It has a menu scene, a play
// scene, a settings panel, input bindings, and saved settings.
//
// Copy this directory with `make new GAME=my_game`, then build it with
// `make run GAME=my_game`.
package game

import "robi2d:engine"
import "robi2d:engine_runtime"

TEMPLATE_SCREEN_WIDTH :: 1280
TEMPLATE_SCREEN_HEIGHT :: 720
TEMPLATE_WINDOW_TITLE :: "My Game"
TEMPLATE_CLEAR_COLOR :: engine.COLOR_DARK_GRAY
TEMPLATE_WINDOW_MODE :: engine.Window_Mode.Windowed_Resizable
// TEMPLATE_PANEL_MARGIN is the space between a panel and the screen edge.
TEMPLATE_PANEL_MARGIN :: 24

// Game_Scene_Id names every scene the game registers.
Game_Scene_Id :: enum {
	Menu,
	Play,
}

// Game_Scene_Data holds one variant per scene. Each scene casts to its own
// variant at the top of its callbacks.
Game_Scene_Data :: union {
	Menu_Scene_Data,
	Play_Scene_Data,
}

// Game_Action names every rebindable action.
Game_Action :: enum {
	Pause,
	Quit,
}

// Game_Data is the shared game state that outlives every scene. The scene
// manager passes it to every callback, and the engine never reads it.
Game_Data :: struct {
	scene_manager:  engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data, Game_Data),
	action_map:     engine.Input_Action_Map(Game_Action),
	music_bus:      engine.Audio_Bus,
	sfx_bus:        engine.Audio_Bus,
	settings:       Settings,
	quit_requested: bool,
}

screenshot_args: engine.Screenshot_Args
screenshot_frame: int
screenshot_done: bool

engine_state: engine.Engine_State
game_data: Game_Data

game_action_bind_defaults :: proc(input_action_map: ^engine.Input_Action_Map(Game_Action)) {
	engine.input_bind(input_action_map, .Pause, engine.input_keyboard_binding(.P))
	engine.input_bind(
		input_action_map,
		.Pause,
		engine.input_gamepad_button_binding(0, .Middle_Face_Right),
	)
	engine.input_bind(input_action_map, .Quit, engine.input_keyboard_binding(.Escape))
	engine.input_bind(
		input_action_map,
		.Quit,
		engine.input_gamepad_button_binding(0, .Middle_Face_Left),
	)
}

// game_camera_bind_defaults adds the default keyboard and gamepad camera bindings.
game_camera_bind_defaults :: proc(
	camera_action_map: ^engine.Input_Action_Map(engine.Input_Camera_Action),
) {
	engine.input_camera_map_bind_defaults(camera_action_map)
}

init :: proc() {
	screenshot_args = engine.screenshot_parse_args()
	engine.engine_start(
		&engine_state,
		{
			width = TEMPLATE_SCREEN_WIDTH,
			height = TEMPLATE_SCREEN_HEIGHT,
			title = TEMPLATE_WINDOW_TITLE,
			window_mode = TEMPLATE_WINDOW_MODE,
			ui_theme = engine.LIGHT_THEME,
		},
	)

	engine.input_map_init(
		&game_data.action_map,
		0.2,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	game_action_bind_defaults(&game_data.action_map)
	engine.input_camera_map_init(
		&engine_state.camera_action_map,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)

	game_data.music_bus = engine.audio_bus_create()
	game_data.sfx_bus = engine.audio_bus_create()
	game_data.settings = settings_defaults()

	settings_load(&game_data, &engine_state)
	engine_runtime.platform_init(&engine_state)

	engine.scene_manager_init(&game_data.scene_manager, &game_data)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Menu,
		menu_scene_create(),
	)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Play,
		play_scene_create(),
	)
	engine.scene_manager_switch_scene_instant(
		&game_data.scene_manager,
		Game_Scene_Id.Menu,
		&engine_state,
	)
}

step :: proc() -> bool {
	if !engine.engine_update() {
		return false
	}
	if engine.debug_sigint_received() {
		return false
	}

	engine.engine_state_update(&engine_state)
	engine_runtime.platform_update(&engine_state)
	engine.input_begin(&engine_state.input_manager)

	if game_data.quit_requested {
		return false
	}

	// A rebind capture owns the keyboard, mouse, and gamepad for this frame.
	rebinding := settings_is_rebinding()
	if rebinding {
		engine.input_block_layers(&engine_state.input_manager, {.UI})
	}
	engine.ui_begin(&engine_state.ui, &engine_state.input_manager)
	if rebinding {
		engine.input_unblock_layers(&engine_state.input_manager, {.UI})
	}
	settings_update(&game_data, &engine_state)
	engine.camera_update(&engine_state.camera, &engine_state)
	engine.scene_manager_update_scene(&game_data.scene_manager, &engine_state)

	engine.screen_clear(TEMPLATE_CLEAR_COLOR)
	engine.scene_manager_draw_scene(&game_data.scene_manager, &engine_state)
	engine.ui_end(&engine_state.ui)
	engine.ui_render(&engine_state.ui)

	screenshot_frame += 1
	if screenshot_args.enabled && !screenshot_done && screenshot_frame >= screenshot_args.frame {
		if engine.screenshot_capture(screenshot_args.path) {
			engine.logger_infof("screenshot: wrote %s", screenshot_args.path)
		} else {
			engine.logger_error("screenshot: capture failed")
		}
		screenshot_done = true
	}
	engine.screen_present()
	if screenshot_done {
		return false
	}

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	settings_save(&game_data)
	engine.scene_manager_destroy(&game_data.scene_manager)
	engine.input_map_destroy(&engine_state.camera_action_map)
	engine.ui_destroy(&engine_state.ui)
	engine.arena_destroy(&engine_state.scene_arena)
	engine.arena_destroy(&engine_state.gameplay_arena)
	engine.audio_bus_destroy(&game_data.music_bus)
	engine.audio_bus_destroy(&game_data.sfx_bus)
	engine_runtime.platform_shutdown()
	engine.window_destroy(&engine_state.window)
	engine.engine_shutdown()
}

main :: proc() {
	engine_runtime.run({init = init, step = step, shutdown = shutdown}, {})
}
