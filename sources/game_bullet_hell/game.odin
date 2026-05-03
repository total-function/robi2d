package sources

import k2 "../../karl2d"
import "../engine"

GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "../../assets/urizen_onebit_tileset__v2d0.png"

game_texture_atlas: engine.Texture_Atlas
game_scene_manager: engine.Scene_Manager
game_state: engine.Game_State

init :: proc() {
	engine.screen_init()
	engine.texture_atlas_load(&game_texture_atlas, #load(GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH))
	engine.scene_manager_init(&game_scene_manager)
	engine.scene_manager_add_scene(&game_scene_manager, "test", test_scene_create())
	engine.scene_manager_switch_scene_instant(&game_scene_manager, "test")
}

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	engine.game_state_update(&game_state)
	engine.camera_update(&game_state.camera, game_state)

	engine.scene_manager_update_scene(game_scene_manager, game_state)

	engine.screen_clear()

	engine.scene_manager_draw_scene(game_scene_manager, game_state)

	engine.screen_present()

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	engine.scene_manager_destroy(&game_scene_manager)
	k2.shutdown()
}

main :: proc() {
	init()
	for step() {}
	shutdown()
}
