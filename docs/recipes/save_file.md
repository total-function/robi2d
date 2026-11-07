# Save file recipe

Goal: write game data to a file you own, then read it back.

`engine/save.odin` wraps your value in a versioned JSON envelope. The engine
encodes and decodes; the game owns the type, the version, and the file name.
`save_path` picks the folder.

Define the data and its current version:

```odin
SETTINGS_VERSION :: 1

Settings :: struct {
	music_volume: f32,
	sfx_volume:   f32,
	fullscreen:   bool,
}
```

Save it under the app's folder:

```odin
path, path_err := engine.save_path("my_game", "settings.json")
if !engine.save_error_ok(path_err) {
	return path_err
}
err := engine.save_write_file(path, settings, SETTINGS_VERSION)
if !engine.save_error_ok(err) {
	message_buf: [256]u8
	engine.logger_warnf("%s", engine.save_error_format(err, message_buf[:]))
}
```

The default path is `.saves/my_game/settings.json`. Set `ROBI2D_SAVE_ROOT` or
pass `--save-dir` to move the root. On web, the same path becomes a localStorage
key with the `robi2d:` prefix, and the value is base64-encoded JSON.

Load it before you use the values:

```odin
path, path_err := engine.save_path("my_game", "settings.json")
if !engine.save_error_ok(path_err) {
	return false
}
loaded: Settings
saved_version, err := engine.save_read_file(path, &loaded, SETTINGS_VERSION)
if !engine.save_error_ok(err) {
	// .Not_Found means first run. Other kinds are invalid data or a read failure.
} else if saved_version < SETTINGS_VERSION {
	// Migrate the older fields here.
}
```

The envelope is `{"version": 1, "data": {...}}`. A saved version lower than the
current one loads and reports its version, so you can migrate it. A newer version
fails with `Version_Too_New`. A missing file returns `.Not_Found` and leaves the
destination at the zero value; it is not an assert. Corrupt JSON and an empty
file return `.Invalid_Data`.

`save_write_file` creates the parent directory, then writes `path.tmp` and
renames it over `path`. A crash during the write leaves the old file intact.

`save_encode` returns bytes from the allocator you pass. Free them with
`delete(bytes, allocator)`. The file helpers free their own buffers. If your type
holds strings or slices, `save_decode` allocates them from the same allocator,
and you free them.

One file can hold settings and input bindings. Add a `bindings: []string` field,
fill it with `input_map_encode`, and restore it with `input_map_decode` on load.
The template does this in `.saves/my_game/settings.json`.

```odin
Settings :: struct {
	music_volume: f32,
	fullscreen:   bool,
	bindings:     []string,
}

bindings, encoded := engine.input_map_encode(data.action_map, action_name)
if !encoded {
	return engine.Save_Error{kind = .Invalid_Data}
}
defer engine.input_map_lines_destroy(&bindings)
settings.bindings = bindings
path, path_err := engine.save_path("my_game", "settings.json")
if !engine.save_error_ok(path_err) {
	return path_err
}
err := engine.save_write_file(path, settings, SETTINGS_VERSION)
```

The engine does not read game files on its own. `save_path` only resolves the
location; the game still decides which files to write.

Source: `engine/save.odin` (`save_write_file`, `save_read_file`),
`engine/save_path.odin` (`save_path`), `game/_template/settings.odin`, and
`game/game_test/game_settings.odin`.
