# Save file recipe

Goal: write game data to a file you own, then read it back.

`engine/save.odin` wraps your value in a versioned JSON envelope. The engine
encodes and decodes; the game owns the type, the version, and the path.

Define the data and its current version:

```odin
SETTINGS_VERSION :: 1

Settings :: struct {
	music_volume: f32,
	sfx_volume:   f32,
	fullscreen:   bool,
}
```

Save it with the path you choose:

```odin
err := engine.save_write_file("settings.json", settings, SETTINGS_VERSION)
if !engine.save_error_ok(err) {
	message_buf: [256]u8
	engine.logger_warnf("%s", engine.save_error_format(err, message_buf[:]))
}
```

Load it before you use the values:

```odin
loaded: Settings
saved_version, err := engine.save_read_file("settings.json", &loaded, SETTINGS_VERSION)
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

`save_encode` returns bytes from the allocator you pass. Free them with
`delete(bytes, allocator)`. The file helpers free their own buffers. If your type
holds strings or slices, `save_decode` allocates them from the same allocator,
and you free them.

The engine does not choose a path and does not read game files on its own. The
demo writes one file for settings and keeps the input bindings in a separate
text file.

Source: `engine/save.odin` (`save_write_file`, `save_read_file`) and
`game/game_test/game_settings.odin` (`game_settings_save`, `game_settings_load`).
