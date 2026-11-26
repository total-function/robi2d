package game

import "core:reflect"
import "robi2d:engine"

// SETTINGS_APP_NAME is the directory under the save root that holds this
// game's files. Rename it when you copy the template.
SETTINGS_APP_NAME :: "my_game"

// SETTINGS_FILE is the game-owned name for the settings file. It holds the
// audio, window, and input settings.
SETTINGS_FILE :: "settings.json"

// SETTINGS_VERSION is the layout version written to the settings file. Bump it
// when a field changes meaning, and migrate older data on load.
SETTINGS_VERSION :: 1

// Settings holds the values the settings panel edits.
Settings :: struct {
	music_volume: f32,
	sfx_volume:   f32,
	muted:        bool,
	fullscreen:   bool,
	// bindings holds one "Action<TAB>binding" line per binding. The game stores
	// no pointer to this list after load, because it belongs to the action map.
	bindings:     []string,
}

// settings_defaults returns the values used on a first run.
settings_defaults :: proc() -> Settings {
	return {music_volume = 0.8, sfx_volume = 0.8}
}

// action_name returns the stable name used in the settings file.
action_name :: proc(action: Game_Action) -> (string, bool) {
	return reflect.enum_name_from_value(action)
}

// action_from_name resolves a name written by action_name.
action_from_name :: proc(name: string) -> (Game_Action, bool) {
	return reflect.enum_from_name(Game_Action, name)
}

// settings_apply copies settings into the audio buses and the window mode.
settings_apply :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) {
	music_volume := data.settings.muted ? 0 : data.settings.music_volume
	sfx_volume := data.settings.muted ? 0 : data.settings.sfx_volume
	engine.audio_bus_set_volume(&data.music_bus, music_volume)
	engine.audio_bus_set_volume(&data.sfx_bus, sfx_volume)

	window_mode :=
		data.settings.fullscreen ? engine.Window_Mode.Borderless_Fullscreen : TEMPLATE_WINDOW_MODE
	if engine_state.window.mode != window_mode {
		engine.window_set_mode(&engine_state.window, window_mode)
	}
}

// settings_save encodes the action map and writes every setting.
settings_save :: proc(data: ^Game_Data) -> engine.Save_Error {
	settings := data.settings
	settings.music_volume = data.music_bus.volume
	settings.sfx_volume = data.sfx_bus.volume

	bindings, encoded := engine.input_map_encode(data.action_map, action_name)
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

// settings_load reads the settings file and applies it. A missing file is a
// normal first run. Older data loads, and a newer version is rejected.
settings_load :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) -> bool {
	path, path_error := engine.save_path(SETTINGS_APP_NAME, SETTINGS_FILE)
	if !engine.save_error_ok(path_error) {
		message_buf: [256]u8
		engine.logger_warnf("settings: %s", engine.save_error_format(path_error, message_buf[:]))
		settings_apply(data, engine_state)
		return false
	}

	settings: Settings
	_, err := engine.save_read_file(path, &settings, SETTINGS_VERSION)
	if !engine.save_error_ok(err) {
		if err.kind != .Not_Found {
			message_buf: [256]u8
			engine.logger_warnf("settings: %s", engine.save_error_format(err, message_buf[:]))
		}
		settings_apply(data, engine_state)
		return false
	}
	defer engine.input_map_lines_destroy(&settings.bindings)

	if len(settings.bindings) > 0 {
		if !engine.input_map_decode(settings.bindings, &data.action_map, action_from_name) {
			engine.logger_warnf("settings: no input bindings loaded")
		}
	}

	data.settings = settings
	data.settings.bindings = nil
	settings_apply(data, engine_state)
	return true
}
