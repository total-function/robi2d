# Save file recipe

Goal: write game data to a file you own, then read it back.

The engine has no save API. The demo builds text and writes it with
`core:os`. A missing file is a normal load failure, not a crash. The game owns
the file path and the data.

```odin
input_settings_save :: proc(data: ^Game_Data) -> bool {
	builder := strings.builder_make(context.temp_allocator)
	defer strings.builder_destroy(&builder)
	for entry in data.action_map.actions {
		action_name, action_ok := reflect.enum_name_from_value(entry.action)
		if !action_ok {
			continue
		}
		for binding in entry.bindings {
			text, encoded := engine.input_binding_to_string(binding, context.temp_allocator)
			if !encoded {
				continue
			}
			fmt.sbprintf(&builder, "%s %s\n", action_name, text)
		}
	}
	return os.write_entire_file(INPUT_BINDINGS_FILE, strings.to_string(builder)) == nil
}
```

The loader starts the same way. A read error returns false:

```odin
contents, read_error := os.read_entire_file(INPUT_BINDINGS_FILE, context.temp_allocator)
if read_error != nil {
	return false
}
```

Source: `game/game_test/input_settings.odin` (`input_settings_save`,
`input_settings_load`).
