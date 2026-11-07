# Input action recipe

Goal: name an action once, bind several inputs to it, then read it each frame.

Create the map with an allocator that outlives the game. The action enum is a
type parameter.

```odin
engine.input_map_init(
	&game_data.action_map,
	0.2,
	engine.arena_allocator(&engine_state.gameplay_arena),
)
engine.input_bind(input_action_map, Game_Action.Fire, engine.input_mouse_binding(.Left))
engine.input_bind(input_action_map, Game_Action.Fire, engine.input_keyboard_binding(.Space))
```

Read the action after `input_begin`:

```odin
if engine.input_action_went_down(
	shared.action_map,
	&engine_state.input_manager,
	.Gameplay,
	Game_Action.Fire,
) {
	// fire
}
```

Save and load the bindings with a settings file. `input_map_encode` writes one
`Action<TAB>binding` line per binding. `input_map_decode` replaces the bindings
of every action the lines name, and keeps actions the lines omit.

```odin
bindings, encoded := engine.input_map_encode(data.action_map, action_name)
if !encoded {
	return engine.Save_Error{kind = .Invalid_Data}
}
defer engine.input_map_lines_destroy(&bindings)
settings.bindings = bindings
path, _ := engine.save_path("my_game", "settings.json")
engine.save_write_file(path, settings, SETTINGS_VERSION)

// On load, after save_read_file has filled settings.bindings:
defer engine.input_map_lines_destroy(&settings.bindings)
if !engine.input_map_decode(settings.bindings, &data.action_map, action_from_name) {
	engine.logger_warn("settings: no input bindings loaded")
}
```

The template does this in `game/_template/settings.odin` (`settings_save`,
`settings_load`). Its rebind UI is in `settings_ui.odin`.

Source: `game/_template/main.odin` (`game_action_bind_defaults`, `init`),
`game/_template/settings.odin`, and `game/game_test/test_scene.odin`
(`test_scene_update`).
