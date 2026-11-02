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

Source: `game/game_test/game.odin` (`game_action_bind_defaults`, `init`) and
`game/game_test/test_scene.odin` (`test_scene_update`).
