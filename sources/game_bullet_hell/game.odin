package sources

import k2 "../../karl2d"
import "../engine"
import "core:math"

// Vec2 :: k2.Vec2
// Vec3 :: k2.Vec3
// Color :: k2.Color
// Texture :: k2.Texture
// Rect :: k2.Rect

// texture_atlas: Texture_Atlas
// bullet_pool: Bullet_Pool

// texture_atlas_section_static := Texture_Atlas_Section_Static {
// 	source = {0, 0, 32, 32},
// }

// texture_atlas_section_animated := Texture_Atlas_Section_Animated {
// 	sources         = {{0, 0, 16, 16}, {16, 0, 16, 16}, {32, 0, 16, 16}},
// 	origins         = {{0, 0}, {0, 0}, {0, 0}},
// 	animation_type  = .Forward,
// 	animation_speed = 1,
// }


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
	
	// screen_init()
	// texture_atlas_load(&texture_atlas)
	// bullet_pool_init(&bullet_pool)
	// bullet_pool_spawn_to_direction(
	// 	&bullet_pool,
	// 	{100, 100},
	// 	250,
	// 	-math.PI / 2,
	// 	texture_atlas_section_static,
	// )
	// bullet_pool_spawn_to_target(&bullet_pool, {90, 90}, 250, {0, 0}, texture_atlas_section_static)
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



	// game_state_update()
	// camera_update(&game_state.camera)
	// bullet_pool_update(&bullet_pool, game_state.camera, game_state.delta_time)

	// screen_clear()

	// camera_begin(game_state.camera)
	// scene_map_draw({}, game_state.camera)
	// bullet_pool_draw(&bullet_pool)
	// texture_atlas_draw_section(texture_atlas, texture_atlas_section_static, {0, 0})
	// texture_atlas_draw_section(
	// 	texture_atlas,
	// 	texture_atlas_section_animated,
	// 	{32, 32},
	// 	game_state.elapsed_time,
	// )
	// camera_end()

	// ui_draw(game_state)

	// screen_present()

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
