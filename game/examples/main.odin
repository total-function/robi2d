// Package game is the Robi2D examples app. It has a launcher, one scene per
// example, and a small shared shell: settings, pause, debug overlay, and save.
// The examples own their rules. See docs/archive/examples.md.
package game

import "../../engine"
import "../../engine_runtime"
import "core:reflect"
import "core:strconv"

EXAMPLE_SCREEN_WIDTH :: 1280
EXAMPLE_SCREEN_HEIGHT :: 720
EXAMPLE_WINDOW_TITLE :: "Robi2D Examples"
EXAMPLE_CLEAR_COLOR :: engine.COLOR_DARK_GRAY
EXAMPLE_WINDOW_MODE :: engine.Window_Mode.Windowed_Resizable
// EXAMPLE_PANEL_MARGIN is the space between a panel and the screen edge.
EXAMPLE_PANEL_MARGIN :: 24

screenshot_args: engine.Screenshot_Args
screenshot_frame: int
screenshot_done: bool

// example_sprites_override lets `--sprites N` open bunnymark at a chosen count.
example_sprites_override: int

engine_state: engine.Engine_State
game_data: Example_Data

// example_action_bind_defaults adds the default shell bindings.
example_action_bind_defaults :: proc(input_action_map: ^engine.Input_Action_Map(Example_Action)) {
	engine.input_bind(input_action_map, .Pause, engine.input_keyboard_binding(.P))
	engine.input_bind(input_action_map, .Pause, engine.input_keyboard_binding(.Escape))
	engine.input_bind(
		input_action_map,
		.Pause,
		engine.input_gamepad_button_binding(0, .Middle_Face_Right),
	)
	engine.input_bind(input_action_map, .Debug, engine.input_keyboard_binding(.F3))
	engine.input_bind(
		input_action_map,
		.Debug,
		engine.input_gamepad_button_binding(0, .Middle_Face_Left),
	)
}

// example_parse_start_scene reads `--example <Enum_Name>` from the process
// arguments. A scenario can set the scene too. An unknown name exits, so a typo
// cannot silently open the launcher.
example_parse_start_scene :: proc() -> Example_Id {
	if example_play_has_start_scene {
		return example_play_start_scene
	}
	args := engine.process_args()
	for index in 0 ..< len(args) {
		if args[index] != "--example" {
			continue
		}
		if index + 1 >= len(args) {
			engine.logger_error("--example needs a scene name")
			example_exit(1)
		}
		if id, ok := reflect.enum_from_name(Example_Id, args[index + 1]); ok {
			return id
		}
		engine.logger_errorf("unknown example: %s", args[index + 1])
		example_exit(1)
	}
	return .Launcher
}

// example_parse_sprites reads `--sprites <n>` for a bunnymark run.
example_parse_sprites :: proc() -> int {
	args := engine.process_args()
	for index in 0 ..< len(args) - 1 {
		if args[index] != "--sprites" {
			continue
		}
		if value, ok := strconv.parse_int(args[index + 1]); ok {
			return value
		}
	}
	return 0
}

init :: proc() {
	screenshot_args = engine.screenshot_parse_args()
	example_sprites_override = example_parse_sprites()
	engine.engine_start(
		&engine_state,
		{
			width = EXAMPLE_SCREEN_WIDTH,
			height = EXAMPLE_SCREEN_HEIGHT,
			title = EXAMPLE_WINDOW_TITLE,
			window_mode = EXAMPLE_WINDOW_MODE,
			ui_theme = engine.DARK_THEME,
		},
	)
	engine.back_button_set_mode(.Escape)
	example_play_parse_args()

	engine.input_map_init(
		&game_data.action_map,
		0.2,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	example_action_bind_defaults(&game_data.action_map)

	game_data.music_bus = engine.audio_bus_create()
	game_data.sfx_bus = engine.audio_bus_create()
	game_data.settings = example_settings_defaults()

	example_settings_load(&game_data, &engine_state)
	example_shared_assets_load(&game_data, engine.arena_allocator(&engine_state.gameplay_arena))
	for arg in engine.process_args() {
		switch arg {
		case "--debug":
			game_data.show_debug = true
		case "--paused":
			game_data.paused = true
		case "--settings":
			game_data.show_settings = true
		}
	}
	engine_state.camera.mode = .Static
	engine_runtime.platform_init(&engine_state)

	engine.scene_manager_init(&game_data.scene_manager, &game_data)
	example_register_scenes(&game_data.scene_manager)
	engine.scene_manager_switch_scene_instant(
		&game_data.scene_manager,
		example_parse_start_scene(),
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
	example_play_advance_clock(&engine_state)
	engine_runtime.platform_update(&engine_state)
	engine.input_begin(&engine_state.input_manager)
	example_play_apply(&engine_state.input_manager)

	if game_data.quit_requested {
		return false
	}
	rebinding := example_shell_rebind_action != nil
	if rebinding {
		engine.input_block_layers(&engine_state.input_manager, {.UI})
	}
	engine.ui_begin(&engine_state.ui, &engine_state.input_manager)
	if rebinding {
		engine.input_unblock_layers(&engine_state.input_manager, {.UI})
	}
	example_shell_update_input(&game_data, &engine_state)
	example_shell_handle_back(&game_data, &engine_state)
	engine.camera_update(&engine_state.camera, &engine_state)
	example_shell_transition_update(&game_data, &engine_state)
	if !game_data.paused {
		game_data.debug_stats = {}
		engine.scene_manager_update_scene(&game_data.scene_manager, &engine_state)
	}
	example_music_update(&game_data, engine_state.time.delta)
	example_play_record(&game_data)
	example_play_frame += 1

	engine.screen_clear(EXAMPLE_CLEAR_COLOR)
	engine.scene_manager_draw_scene(&game_data.scene_manager, &engine_state)
	example_shell_draw(&game_data, &engine_state)
	example_shell_transition_draw(&game_data)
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
	if example_play_options.frames > 0 && example_play_frame >= example_play_options.frames {
		return false
	}

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	example_play_write_trace()
	example_play_destroy()
	example_settings_save(&game_data)
	example_shared_assets_destroy(&game_data)
	engine.scene_manager_destroy(&game_data.scene_manager)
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
	if example_play_list_examples() {
		return
	}
	engine_runtime.run({init = init, step = step, shutdown = shutdown}, {})
}
