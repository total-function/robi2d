package game_test

import "../../engine"

// SETTINGS_APP_NAME is the directory under the save root that holds this
// game's files.
SETTINGS_APP_NAME :: "game_test"

// SETTINGS_FILE is the game-owned name for the demo settings. It holds the
// input bindings too, as engine-encoded lines.
SETTINGS_FILE :: "settings.json"

// SETTINGS_VERSION is the layout version written to settings.json. Bump it
// when a field changes meaning, and migrate older data on load.
SETTINGS_VERSION :: 1

// Game_Settings is the demo settings written through the engine save format.
// It holds only values the Settings window exposes.
Game_Settings :: struct {
	music_volume:  f32,
	sfx_volume:    f32,
	muted:         bool,
	ui_volume:     f32,
	show_hitboxes: bool,
	shadows:       bool,
	difficulty:    Difficulty,
	width:         int,
	height:        int,
	fullscreen:    bool,
	post_process:  bool,
	// bindings holds one "Action<TAB>binding" line per binding. The engine
	// encodes and decodes the lines, and the game owns the list.
	bindings:      []string,
}

@(private)
game_settings_message: string

// game_settings_collect copies the current demo values into a Game_Settings.
game_settings_collect :: proc(data: ^Game_Data) -> Game_Settings {
	return {
		music_volume = data.music_bus.volume,
		sfx_volume = data.sfx_bus.volume,
		muted = toggle_mute,
		ui_volume = f32(volume),
		show_hitboxes = toggle_hitboxes,
		shadows = toggle_shadows,
		difficulty = difficulty,
		width = engine.screen_get_width(),
		height = engine.screen_get_height(),
		fullscreen = toggle_fullscreen,
		post_process = data.post_process_enabled,
	}
}

// game_settings_apply copies settings into the buses, window mode, screen
// size, and the UI globals. Call it after the engine services exist.
game_settings_apply :: proc(
	settings: Game_Settings,
	data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {

	engine.audio_bus_set_volume(&data.music_bus, settings.music_volume)
	engine.audio_bus_set_volume(&data.sfx_bus, settings.sfx_volume)
	toggle_mute = settings.muted
	volume = engine.UI_Real(clamp(settings.ui_volume, 0, 1))
	toggle_hitboxes = settings.show_hitboxes
	toggle_shadows = settings.shadows
	difficulty = _game_settings_valid_difficulty(settings.difficulty)
	data.post_process_enabled = settings.post_process

	toggle_fullscreen = settings.fullscreen
	prev_toggle_fullscreen = settings.fullscreen
	if settings.fullscreen {
		engine.window_set_mode(&engine_state.window, .Borderless_Fullscreen)
	} else {
		engine.window_set_mode(&engine_state.window, GAME_DEFAULT_WINDOW_MODE)
	}

	if settings.width > 0 && settings.height > 0 {
		engine.screen_set_size(settings.width, settings.height)
		engine_state.camera.offset = engine.screen_get_physical_size() / 2
		dropdown_selected_resolution_index = _game_settings_resolution_index(
			settings.width,
			settings.height,
		)
		dropdown_previous_selected_resolution_index = dropdown_selected_resolution_index
	}

	engine_state.ui.ctx.style.shadow_offset = settings.shadows ? 3 : 0
	engine_state.ui.ctx.style.text_shadow_offset = settings.shadows ? 1 : 0
}

// game_settings_save writes the current demo values to SETTINGS_FILE. The
// engine owns the encoding; the game owns the path and the data.
game_settings_save :: proc(data: ^Game_Data) -> engine.Save_Error {
	settings := game_settings_collect(data)
	bindings, encoded := engine.input_map_encode(data.action_map, game_action_name)
	if !encoded {
		return engine.Save_Error{kind = .Invalid_Data}
	}
	defer engine.input_map_lines_destroy(&bindings)
	settings.bindings = bindings

	path, path_error := engine.save_path(SETTINGS_APP_NAME, SETTINGS_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, settings, SETTINGS_VERSION)
}

// game_settings_load reads SETTINGS_FILE and applies it, including the input
// bindings. A missing file is a normal first run: it returns false without
// logging. Older data loads, and a newer version is rejected with a warning.
game_settings_load :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) -> bool {
	path, path_error := engine.save_path(SETTINGS_APP_NAME, SETTINGS_FILE)
	if !engine.save_error_ok(path_error) {
		message_buf: [256]u8
		engine.logger_warnf("settings: %s", engine.save_error_format(path_error, message_buf[:]))
		return false
	}

	settings: Game_Settings
	_, err := engine.save_read_file(path, &settings, SETTINGS_VERSION)
	if !engine.save_error_ok(err) {
		if err.kind != .Not_Found {
			message_buf: [256]u8
			engine.logger_warnf("settings: %s", engine.save_error_format(err, message_buf[:]))
		}
		return false
	}
	defer engine.input_map_lines_destroy(&settings.bindings)

	if len(settings.bindings) > 0 {
		if !engine.input_map_decode(settings.bindings, &data.action_map, game_action_from_name) {
			engine.logger_warnf("settings: no input bindings loaded")
		}
	}
	game_settings_apply(settings, data, engine_state)
	return true
}

// game_settings_draw shows the Save Settings button and its status message.
// It sits below the Save, Load, and Reset Bindings controls.
game_settings_draw :: proc(ctx: ^engine.UI_Context, data: ^Game_Data) {
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Save Settings") {
		err := game_settings_save(data)
		if engine.save_error_ok(err) {
			game_settings_message = "Settings saved."
		} else {
			game_settings_message = "Could not save settings."
		}
	}
	if len(game_settings_message) > 0 {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, game_settings_message)
	}
}

@(private)
_game_settings_valid_difficulty :: proc(value: Difficulty) -> Difficulty {
	switch value {
	case .Easy, .Normal, .Hard:
		return value
	}
	return .Normal
}

@(private)
_game_settings_resolution_index :: proc(width, height: int) -> int {
	for resolution, index in dropdown_resolutions {
		if resolution.w == width && resolution.h == height {
			return index
		}
	}
	return -1
}
