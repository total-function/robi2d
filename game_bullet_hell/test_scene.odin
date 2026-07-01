package game_bullet_hell

import "../engine"
import "core:math"

Test_Scene_Data :: struct {
	bullet_pool: Bullet_Pool,
	scene_map:   Scene_Map,
	ui:          engine.UI,
	click_count: int,
	ui_open:     bool,
}

test_scene_init :: proc(scene_data: ^Game_Scene_Data) {
	scene_data := &scene_data.(Test_Scene_Data)
	engine.ui_init(&scene_data.ui)
	bullet_pool_init(&scene_data.bullet_pool, context.allocator)

	bullet_pool_spawn_to_direction(
		&scene_data.bullet_pool,
		{100, 100},
		250,
		-math.PI / 2,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	bullet_pool_spawn_to_target(
		&scene_data.bullet_pool,
		{90, 90},
		250,
		{0, 0},
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
}

test_scene_update :: proc(scene_data: ^Game_Scene_Data, game_state: engine.Game_State) {
	scene_data := &scene_data.(Test_Scene_Data)
	bullet_pool_update(&scene_data.bullet_pool, game_state)
}

test_scene_draw :: proc(scene_data: ^Game_Scene_Data, game_state: engine.Game_State) {
	scene_data := &scene_data.(Test_Scene_Data)
	engine.camera_begin(game_state.camera)
	bullet_pool_draw(&scene_data.bullet_pool, game_texture_atlas)
	engine.texture_atlas_draw_rect(
		game_texture_atlas,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
		{0, 0},
	)
	engine.texture_atlas_draw_rect(
		game_texture_atlas,
		engine.Texture_Atlas_Section_Animated {
			sources = {{0, 0, 16, 16}, {16, 0, 16, 16}, {32, 0, 16, 16}},
			origins = {{0, 0}, {0, 0}, {0, 0}},
			animation_type = .Forward,
			animation_speed = 1,
		},
		{50, 50},
		game_state.elapsed_time,
	)
	scene_map_draw(scene_data.scene_map, game_state.camera)
	engine.camera_end()

	engine.ui_begin(&scene_data.ui)

	if engine.ui_window(&scene_data.ui.ctx, "Debug", {10, 10, 220, 200}) {
		engine.ui_label(&scene_data.ui.ctx, "Hello, world!")
		if .SUBMIT in engine.ui_button(&scene_data.ui.ctx, "Click me") {
			scene_data.click_count += 1
		}
		engine.ui_checkbox(&scene_data.ui.ctx, "Check me", &scene_data.ui_open)
	}

	engine.ui_end(&scene_data.ui)
	engine.ui_render(&scene_data.ui)

	test_ui_draw(game_state, scene_data.bullet_pool)

}

test_scene_destroy :: proc(scene_data: ^Game_Scene_Data) {
	scene_data := &scene_data.(Test_Scene_Data)
	bullet_pool_destroy(&scene_data.bullet_pool)
}

test_scene_create :: proc() -> engine.Scene(Game_Scene_Data) {
	return {
		scene_data = Test_Scene_Data{},
		scene_init = test_scene_init,
		scene_update = test_scene_update,
		scene_draw = test_scene_draw,
		scene_destroy = test_scene_destroy,
	}
}
