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

// Placeholder visuals used when the atlas has no entry under a requested name.
placeholder_tile: engine.Texture_Atlas_Tile : {source = {0, 0, 32, 32}}
placeholder_animation: engine.Texture_Atlas_Animation : {
	sources = {{0, 0, 16, 16}, {16, 0, 16, 16}, {32, 0, 16, 16}},
	origins = {{0, 0}, {0, 0}, {0, 0}},
	animation_type = .Forward,
	animation_speed = 1,
}

test_scene_init :: proc(game_scene_data: ^Game_Scene_Data, allocator: runtime.Allocator) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	engine.object_pool_init(&test_scene_data.bullet_pool, allocator)

	bullet_pool_spawn_to_direction(
		&test_scene_data.bullet_pool,
		{100, 100},
		250,
		-math.PI / 2,
		placeholder_tile,
	)
	bullet_pool_spawn_to_target(
		&test_scene_data.bullet_pool,
		{90, 90},
		250,
		{0, 0},
		placeholder_tile,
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
			placeholder_tile,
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

test_scene_draw_tile :: proc(name: string, position: engine.Vec2) {
	tile, found := engine.texture_atlas_get_tile(game_texture_atlas, name)
	if !found do tile = placeholder_tile
	engine.texture_atlas_draw_tile(game_texture_atlas, tile, position)
}

test_scene_draw_animation :: proc(name: string, position: engine.Vec2, elapsed_time: f64) {
	animation, found := engine.texture_atlas_get_animation(game_texture_atlas, name)
	if !found do animation = placeholder_animation
	engine.texture_atlas_draw_animation(game_texture_atlas, animation, position, elapsed_time)
}

test_scene_try_draw_animation :: proc(name: string, position: engine.Vec2, elapsed_time: f64) {
	animation, found := engine.texture_atlas_get_animation(game_texture_atlas, name)
	if found do engine.texture_atlas_draw_animation(game_texture_atlas, animation, position, elapsed_time)
}

test_scene_draw :: proc(game_scene_data: ^Game_Scene_Data, game_state: ^engine.Game_State) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	engine.camera_begin(game_state.camera)
	bullet_pool_draw(&test_scene_data.bullet_pool, game_texture_atlas)
	test_scene_draw_tile("tree_oak", {0, 0})
	test_scene_draw_tile("door_blue", camera_demo_target)
	test_scene_draw_animation("imp_blue_walk", {50, 50}, game_state.elapsed_time)
	test_scene_try_draw_animation("spinner", {100, 50}, game_state.elapsed_time)
	test_scene_try_draw_animation("flag_red", {150, 50}, game_state.elapsed_time)
	test_scene_try_draw_animation("water_drop", {200, 50}, game_state.elapsed_time)
	// Intentionally missing atlas entry - always renders the placeholder loop.
	//test_scene_draw_animation("missing_animation_demo", {250, 50}, game_state.elapsed_time)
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
