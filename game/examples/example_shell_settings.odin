package game

import "../../engine"

// Example_Settings holds the values the settings panel edits.
Example_Settings :: struct {
	music_volume: f32,
	sfx_volume:   f32,
	muted:        bool,
	fullscreen:   bool,
	show_debug:   bool,
	// bindings holds one "Action<TAB>binding" line per binding. The game stores
	// no pointer to this list after load, because it belongs to the action map.
	bindings:     []string,
}

// example_settings_defaults returns the values used on a first run.
example_settings_defaults :: proc() -> Example_Settings {
	return {music_volume = 0.8, sfx_volume = 0.8}
}

// example_settings_apply copies settings into the audio buses and the window
// mode.
example_settings_apply :: proc(data: ^Example_Data, engine_state: ^engine.Engine_State) {
	music_volume := data.settings.muted ? 0 : data.settings.music_volume
	sfx_volume := data.settings.muted ? 0 : data.settings.sfx_volume
	engine.audio_bus_set_volume(&data.music_bus, music_volume)
	engine.audio_bus_set_volume(&data.sfx_bus, sfx_volume)

	window_mode :=
		data.settings.fullscreen ? engine.Window_Mode.Borderless_Fullscreen : EXAMPLE_WINDOW_MODE
	if engine_state.window.mode != window_mode {
		engine.window_set_mode(&engine_state.window, window_mode)
	}
}
