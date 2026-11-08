package game

import "../../engine"
import "core:reflect"

// EXAMPLE_APP_NAME is the directory under the save root that holds this app's
// files.
EXAMPLE_APP_NAME :: "examples"

// EXAMPLE_SETTINGS_FILE is the app-owned name for the settings file. It holds
// the audio, window, and input settings.
EXAMPLE_SETTINGS_FILE :: "settings.json"

// EXAMPLE_SETTINGS_VERSION is the layout version written to the settings file.
// Bump it when a field changes meaning, and migrate older data on load.
EXAMPLE_SETTINGS_VERSION :: 1

// example_action_name returns the stable name used in the settings file.
example_action_name :: proc(action: Example_Action) -> (string, bool) {
	return reflect.enum_name_from_value(action)
}

// example_action_from_name resolves a name written by example_action_name.
example_action_from_name :: proc(name: string) -> (Example_Action, bool) {
	return reflect.enum_from_name(Example_Action, name)
}

// example_settings_save encodes the action map and writes every setting.
example_settings_save :: proc(data: ^Example_Data) -> engine.Save_Error {
	settings := data.settings
	settings.music_volume = data.music_bus.volume
	settings.sfx_volume = data.sfx_bus.volume
	settings.show_debug = data.show_debug

	bindings, encoded := engine.input_map_encode(data.action_map, example_action_name)
	if !encoded {
		return engine.Save_Error{kind = .Invalid_Data}
	}
	defer engine.input_map_lines_destroy(&bindings)
	settings.bindings = bindings

	path, path_error := engine.save_path(EXAMPLE_APP_NAME, EXAMPLE_SETTINGS_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, settings, EXAMPLE_SETTINGS_VERSION)
}

// example_settings_load reads the settings file and applies it. A missing file
// is a normal first run. Older data loads, and a newer version is rejected.
example_settings_load :: proc(data: ^Example_Data, engine_state: ^engine.Engine_State) -> bool {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, EXAMPLE_SETTINGS_FILE)
	if !engine.save_error_ok(path_error) {
		message_buf: [256]u8
		engine.logger_warnf("settings: %s", engine.save_error_format(path_error, message_buf[:]))
		engine.ui_toast(&engine_state.ui.ctx, "Settings path is unavailable.", .CLOSE, 180)
		example_settings_apply(data, engine_state)
		return false
	}

	settings: Example_Settings
	_, err := engine.save_read_file(path, &settings, EXAMPLE_SETTINGS_VERSION)
	if !engine.save_error_ok(err) {
		if err.kind != .Not_Found {
			message_buf: [256]u8
			engine.logger_warnf("settings: %s", engine.save_error_format(err, message_buf[:]))
			engine.ui_toast(&engine_state.ui.ctx, "Settings load failed.", .CLOSE, 180)
		}
		example_settings_apply(data, engine_state)
		return false
	}
	defer engine.input_map_lines_destroy(&settings.bindings)

	if len(settings.bindings) > 0 {
		if !engine.input_map_decode(
			settings.bindings,
			&data.action_map,
			example_action_from_name,
		) {
			engine.logger_warnf("settings: no input bindings loaded")
		}
	}

	data.settings = settings
	data.settings.bindings = nil
	data.show_debug = settings.show_debug
	example_settings_apply(data, engine_state)
	engine.ui_toast(&engine_state.ui.ctx, "Settings loaded.", .CHECK, 150)
	return true
}
