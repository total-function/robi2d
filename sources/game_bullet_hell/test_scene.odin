package sources

import "../engine"
import k2log "../../karl2d/log"

test_scene_init :: proc(scene: ^engine.Scene) {
	engine.bullet_pool_init(&scene.bullet_pool)
	// bullet_pool_spawn_to_direction(
	// 	&bullet_pool,
	// 	{100, 100},
	// 	250,
	// 	-math.PI / 2,
	// 	texture_atlas_section_static,
	// )
	// bullet_pool_spawn_to_target(&bullet_pool, {90, 90}, 250, {0, 0}, texture_atlas_section_static)
	engine.bullet_pool_spawn_to_target(
		&scene.bullet_pool,
		{90, 90},
		250,
		{0, 0},
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
}

test_scene_update :: proc(scene: ^engine.Scene, game_state: engine.Game_State) {
	engine.bullet_pool_update(&scene.bullet_pool, game_state)
}

test_scene_draw :: proc(scene: ^engine.Scene, game_state: engine.Game_State) {
	engine.camera_begin(game_state.camera)
	engine.bullet_pool_draw(&scene.bullet_pool, game_texture_atlas)
	engine.texture_atlas_draw_section(game_texture_atlas, engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}}, {0,0})
	engine.scene_map_draw(scene.scene_map, game_state.camera)
	engine.camera_end()

	engine.ui_draw(game_state)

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
