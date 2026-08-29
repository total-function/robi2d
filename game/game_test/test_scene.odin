package game_test

import "../../engine"
import "base:runtime"
import "core:math"

Test_Scene_Data :: struct {
	bullet_pool:       Bullet_Pool,
	scene_map:         Scene_Map,
	camera_demo_angle: f32,
}

camera_demo_target: engine.Vec2

test_scene_init :: proc(game_scene_data: ^Game_Scene_Data, allocator: runtime.Allocator) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	engine.object_pool_init(&test_scene_data.bullet_pool, allocator)

	bullet_pool_spawn_to_direction(
		&test_scene_data.bullet_pool,
		{100, 100},
		250,
		-math.PI / 2,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	bullet_pool_spawn_to_target(
		&test_scene_data.bullet_pool,
		{90, 90},
		250,
		{0, 0},
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
}

test_scene_update :: proc(game_scene_data: ^Game_Scene_Data, game_state: ^engine.Game_State) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	if engine.input_action_went_down(
		game_action_map,
		&game_state.input_manager,
		.Gameplay,
		Game_Action.Fire,
	) {
		direction := math.atan2_f32(
			game_state.mouse_world_position.y - game_state.camera.target.y,
			game_state.mouse_world_position.x - game_state.camera.target.x,
		)
		bullet_pool_spawn_to_direction(
			&test_scene_data.bullet_pool,
			game_state.camera.target,
			100,
			direction,
			engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
		)
	}
	bullet_pool_update(&test_scene_data.bullet_pool, game_state)

	test_scene_data.camera_demo_angle += game_state.delta_time * 0.5
	camera_demo_target = engine.Vec2 {
		math.cos_f32(test_scene_data.camera_demo_angle) * 200,
		math.sin_f32(test_scene_data.camera_demo_angle) * 200,
	}

	if game_state.camera.mode == .Follow {
		game_state.camera.animation_target.end = camera_demo_target
	}
}

test_scene_draw :: proc(game_scene_data: ^Game_Scene_Data, game_state: ^engine.Game_State) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	engine.camera_begin(game_state.camera)
	bullet_pool_draw(&test_scene_data.bullet_pool, game_texture_atlas)
	if tree_section, found := engine.texture_atlas_get_tile(game_texture_atlas, "tree_oak");
	   found {
		engine.texture_atlas_draw_tile(game_texture_atlas, tree_section, {0, 0})
	} else {
		engine.texture_atlas_draw_tile(
			game_texture_atlas,
			engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
			{0, 0},
		)
	}
	if door_section, found := engine.texture_atlas_get_tile(game_texture_atlas, "door_blue");
	   found {
		engine.texture_atlas_draw_tile(game_texture_atlas, door_section, camera_demo_target)
	} else {
		engine.texture_atlas_draw_tile(
			game_texture_atlas,
			engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
			camera_demo_target,
		)
	}
	if imp_section, found := engine.texture_atlas_get_animation(
		game_texture_atlas,
		"imp_blue_walk",
	); found {
		engine.texture_atlas_draw_animation(
			game_texture_atlas,
			imp_section,
			{50, 50},
			game_state.elapsed_time,
		)
	} else {
		engine.texture_atlas_draw_animation(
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
	}
	if spinner_section, found := engine.texture_atlas_get_animation(game_texture_atlas, "spinner");
	   found {
		engine.texture_atlas_draw_animation(
			game_texture_atlas,
			spinner_section,
			{100, 50},
			game_state.elapsed_time,
		)
	}
	if flag_section, found := engine.texture_atlas_get_animation(game_texture_atlas, "flag_red");
	   found {
		engine.texture_atlas_draw_animation(
			game_texture_atlas,
			flag_section,
			{150, 50},
			game_state.elapsed_time,
		)
	}
	if drop_section, found := engine.texture_atlas_get_animation(game_texture_atlas, "water_drop");
	   found {
		engine.texture_atlas_draw_animation(
			game_texture_atlas,
			drop_section,
			{200, 50},
			game_state.elapsed_time,
		)
	}
	scene_map_draw(test_scene_data.scene_map, game_state.camera)
	engine.camera_end()

	test_ui_draw(game_state, test_scene_data)

}

test_scene_destroy :: proc(game_scene_data: ^Game_Scene_Data) {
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
