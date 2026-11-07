# Settings menu recipe

Goal: edit audio, window, and input settings, then save them in one file.

The template keeps one `Settings` struct in `game/_template/settings.odin`:

```odin
SETTINGS_APP_NAME :: "my_game"
SETTINGS_FILE :: "settings.json"
SETTINGS_VERSION :: 1

Settings :: struct {
	music_volume: f32,
	sfx_volume:   f32,
	muted:        bool,
	fullscreen:   bool,
	bindings:     []string,
}
```

`settings_apply` copies the values to the audio buses and the window mode:

```odin
music_volume := data.settings.muted ? 0 : data.settings.music_volume
sfx_volume := data.settings.muted ? 0 : data.settings.sfx_volume
engine.audio_bus_set_volume(&data.music_bus, music_volume)
engine.audio_bus_set_volume(&data.sfx_bus, sfx_volume)

window_mode := data.settings.fullscreen ? engine.Window_Mode.Borderless_Fullscreen : TEMPLATE_WINDOW_MODE
if engine_state.window.mode != window_mode {
	engine.window_set_mode(&engine_state.window, window_mode)
}
```

`settings_save` encodes the bindings, then writes the whole struct:

```odin
settings := data.settings
bindings, encoded := engine.input_map_encode(data.action_map, action_name)
if !encoded {
	return engine.Save_Error{kind = .Invalid_Data}
}
defer engine.input_map_lines_destroy(&bindings)
settings.bindings = bindings
path, path_err := engine.save_path(SETTINGS_APP_NAME, SETTINGS_FILE)
if !engine.save_error_ok(path_err) {
	return path_err
}
return engine.save_write_file(path, settings, SETTINGS_VERSION)
```

`settings_load` reads the file and restores the bindings. A missing file is a
normal first run. The default path is `.saves/my_game/settings.json`.
`ROBI2D_SAVE_ROOT` or `--save-dir` moves the root.

```odin
path, path_err := engine.save_path(SETTINGS_APP_NAME, SETTINGS_FILE)
if !engine.save_error_ok(path_err) {
	return false
}
settings: Settings
_, err := engine.save_read_file(path, &settings, SETTINGS_VERSION)
if !engine.save_error_ok(err) {
	return false
}
defer engine.input_map_lines_destroy(&settings.bindings)
if len(settings.bindings) > 0 {
	engine.input_map_decode(settings.bindings, &data.action_map, action_from_name)
}
```

The rebind UI lives in `game/_template/settings_ui.odin`. It calls
`input_capture_binding`, checks `input_action_has_conflict`, then replaces the
binding:

```odin
binding, captured := engine.input_capture_binding(&engine_state.input_manager)
if !captured {
	return
}
_, conflict := engine.input_action_has_conflict(&data.action_map, action, binding)
if conflict {
	settings_message = "Conflict: that input is already bound."
	return
}
engine.input_clear_bindings(&data.action_map, action)
engine.input_bind(&data.action_map, action, binding)
```

The panel is a normal UI panel. Draw it from the menu, or from a pause overlay.
`settings_is_rebinding` reports whether a capture is active, so the game loop
can keep the Quit action from firing.

Source: `game/_template/settings.odin` (`Settings`, `settings_save`,
`settings_load`, `settings_apply`) and `game/_template/settings_ui.odin`
(`settings_update`, `settings_ui_draw`).
