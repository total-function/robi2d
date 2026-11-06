# Autosave recipe

Goal: save game state on a timer, before a scene switch, and at shutdown.

The engine has no autosave policy. The game owns the path, the data, and when to
write. `save_write_file` writes `path.tmp` and renames it, so a crash during a
save leaves the old file intact.

Define the save type and version:

```odin
SAVE_FILE :: "save.json"
SAVE_VERSION :: 1

Save_Data :: struct {
	player_x: f32,
	player_y: f32,
	level:    int,
}
```

Write it with the path you choose:

```odin
save_game :: proc(data: ^Game_Data) {
	save := Save_Data{
		player_x = data.player.position.x,
		player_y = data.player.position.y,
		level    = data.level,
	}
	err := engine.save_write_file(SAVE_FILE, save, SAVE_VERSION)
	if !engine.save_error_ok(err) {
		message_buf: [256]u8
		engine.logger_warnf("autosave: %s", engine.save_error_format(err, message_buf[:]))
	}
}
```

Run the timer from the game loop. `engine_state.time.delta` holds the frame time:

```odin
AUTOSAVE_SECONDS :: 30

data.autosave_timer += engine_state.time.delta
if data.autosave_timer >= AUTOSAVE_SECONDS {
	save_game(data)
	data.autosave_timer = 0
}
```

Save before a scene switch:

```odin
save_game(data)
engine.scene_manager_switch_scene_delayed(&data.scene_manager, .Play)
```

Save at shutdown, before you destroy the scene manager and arenas:

```odin
shutdown :: proc() {
	save_game(&game_data)
	engine.scene_manager_destroy(&game_data.scene_manager)
	// ...
}
```

Load once at startup. A missing file is a normal first run:

```odin
saved: Save_Data
saved_version, err := engine.save_read_file(SAVE_FILE, &saved, SAVE_VERSION)
if !engine.save_error_ok(err) {
	if err.kind != .Not_Found {
		// Log the error. Corrupt data returns .Invalid_Data.
	}
} else if saved_version < SAVE_VERSION {
	// Migrate the older fields here.
}
```

Source: `engine/save.odin` (`save_write_file`, `save_read_file`) and
`game/_template/settings.odin` (`settings_save`, `settings_load`).
