package sources

import "../engine"

test_scene_init :: proc(scene: ^engine.Scene) {
	engine.bullet_pool_init(&scene.bullet_pool)
}

test_scene_update :: proc(scene: ^engine.Scene, game_state: engine.Game_State) {

}

test_scene_draw :: proc(scene: engine.Scene, game_state: engine.Game_State) {

}

test_scene_destroy :: proc(scene: ^engine.Scene) {
	engine.bullet_pool_destroy(&scene.bullet_pool)
}

test_scene_create :: proc() -> engine.Scene {
	return {
		scene_init = test_scene_init,
		scene_update = test_scene_update,
		scene_draw = test_scene_draw,
		scene_destroy = test_scene_destroy,
	}
}
