# Scene recipe

Goal: register a scene, give it a data struct, and make it current.

A scene is a `Scene(Scene_Data, Game_Data)` value. The manager owns the value. The
callbacks receive the scene data and the game's shared data. `scene_init`
runs on every switch, and `scene_destroy` runs before the next scene starts.
The starter template registers two scenes, `Menu` and `Play`, from
`menu_scene_create` and `play_scene_create`.

Create the scene and its callbacks:

```odin
start_scene_init :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {}

start_scene_update :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {}

start_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = Start_Scene_Data{},
		scene_init = start_scene_init,
		scene_update = start_scene_update,
		scene_draw = start_scene_draw,
		scene_destroy = start_scene_destroy,
	}
}
```

Register it once, then switch:

```odin
engine.scene_manager_init(&game_data.scene_manager, &game_data)
engine.scene_manager_add_scene(
	&game_data.scene_manager,
	Game_Scene_Id.Start,
	start_scene_create(),
)

engine.scene_manager_switch_scene_instant(
	&game_data.scene_manager,
	Game_Scene_Id.Start,
	&engine_state,
)
```

`scene_manager_switch_scene_delayed` waits until the next update. Use it from a
button or another scene callback. A scene that needs a `scene_fixed_update`
callback adds that field to the same struct.

Source: `game/game_test/start_scene.odin` (`start_scene_create`),
`game/game_test/game.odin` (`init`), and `game/_template/main.odin` (`init`).
