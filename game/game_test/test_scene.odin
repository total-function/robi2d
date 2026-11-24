package game_test

import "../../engine"
import "base:runtime"
import "core:math"

Test_Scene_Data :: struct {
	bullet_pool:       Bullet_Pool,
	particle_pool:     engine.Particle_Pool,
	particle_emitter:  engine.Particle_Emitter,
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

// Visuals resolved from the atlas once at scene init.
bullet_tile: engine.Texture_Atlas_Tile // placeholder fallback on miss
tree_tile: engine.Texture_Atlas_Tile // placeholder fallback on miss
door_tile: engine.Texture_Atlas_Tile // placeholder fallback on miss
imp_animation: engine.Texture_Atlas_Animation // placeholder fallback on miss
demo_animation: engine.Texture_Atlas_Animation // intentionally missing name -> always placeholder
spinner_animation: Maybe(engine.Texture_Atlas_Animation) // drawn only when found
flag_animation: Maybe(engine.Texture_Atlas_Animation)
drop_animation: Maybe(engine.Texture_Atlas_Animation)

test_scene_init :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	engine.object_pool_init(&test_scene_data.bullet_pool, allocator)

	tile, found := engine.texture_atlas_get_tile(game_data.texture_atlas, "dagger")
	if !found {tile = placeholder_tile}
	bullet_tile = tile

	engine.particle_pool_init(&test_scene_data.particle_pool, 256, allocator)
	engine.particle_emitter_init(
		&test_scene_data.particle_emitter,
		engine.Particle_Emitter_Config {
			lifetime_min = 0.35,
			lifetime_max = 0.8,
			speed_min = 40,
			speed_max = 140,
			spread = 2 * math.PI,
			acceleration = {0, 180},
			start_color = engine.COLOR_YELLOW,
			end_color = engine.COLOR_RED,
			start_size = {8, 8},
			end_size = {2, 2},
			spin_min = -5,
			spin_max = 5,
			tile = bullet_tile,
		},
		1234,
	)

	tile, found = engine.texture_atlas_get_tile(game_data.texture_atlas, "tree_oak")
	if !found {tile = placeholder_tile}
	tree_tile = tile

	tile, found = engine.texture_atlas_get_tile(game_data.texture_atlas, "door_blue")
	if !found {tile = placeholder_tile}
	door_tile = tile

	animation: engine.Texture_Atlas_Animation
	animation, found = game_test_animation(game_data.texture_atlas, "imp_blue_walk", allocator)
	if !found {animation = placeholder_animation}
	imp_animation = animation

	spinner_animation = nil
	animation, found = game_test_animation(game_data.texture_atlas, "spinner", allocator)
	if found {spinner_animation = animation}

	flag_animation = nil
	animation, found = game_test_animation(game_data.texture_atlas, "flag_red", allocator)
	if found {flag_animation = animation}

	drop_animation = nil
	animation, found = game_test_animation(game_data.texture_atlas, "water_drop", allocator)
	if found {drop_animation = animation}

	bullet_pool_spawn_to_direction(
		&test_scene_data.bullet_pool,
		{100, 100},
		250,
		-math.PI / 2,
		bullet_tile,
	)
	bullet_pool_spawn_to_target(&test_scene_data.bullet_pool, {90, 90}, 250, {0, 0}, bullet_tile)
}

test_scene_update :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	shared := game_data
	input_settings_update(game_data, engine_state)
	if !input_settings_is_rebinding() &&
	   engine.input_action_went_down(
		   shared.action_map,
		   &engine_state.input_manager,
		   .Gameplay,
		   Game_Action.Fire,
	   ) {
		direction := math.atan2_f32(
			engine.mouse_get_world_position(&engine_state.camera).y - engine_state.camera.target.y,
			engine.mouse_get_world_position(&engine_state.camera).x - engine_state.camera.target.x,
		)
		bullet_pool_spawn_to_direction(
			&test_scene_data.bullet_pool,
			engine_state.camera.target,
			100,
			direction,
			bullet_tile,
		)
		test_scene_data.particle_emitter.position = engine_state.camera.target
		engine.particle_emitter_burst(
			&test_scene_data.particle_emitter,
			&test_scene_data.particle_pool,
			24,
		)
	}
	bullet_pool_update(&test_scene_data.bullet_pool, engine_state)
	engine.particle_pool_update(&test_scene_data.particle_pool, engine_state.time.delta)

	test_scene_data.camera_demo_angle += engine_state.time.delta * 0.5
	camera_demo_target = engine.Vec2 {
		math.cos_f32(test_scene_data.camera_demo_angle) * 200,
		math.sin_f32(test_scene_data.camera_demo_angle) * 200,
	}

	if engine_state.camera.mode == .Follow {
		engine_state.camera.animation_target.end = camera_demo_target
	}

	engine.debug_watch_set_vec2(&shared.debug_watches, "test.demo_target", camera_demo_target)
	engine.debug_watch_set_int(
		&shared.debug_watches,
		"test.bullets",
		int(engine.object_pool_len(test_scene_data.bullet_pool)),
	)
}

test_scene_draw :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	shared := game_data
	engine.camera_begin(engine_state.camera)
	engine.particle_pool_draw(&test_scene_data.particle_pool, shared.texture_atlas)
	bullet_pool_draw(&test_scene_data.bullet_pool, shared.texture_atlas)
	engine.texture_atlas_draw_tile(shared.texture_atlas, tree_tile, {0, 0})
	engine.texture_atlas_draw_tile(shared.texture_atlas, door_tile, camera_demo_target)
	spinning_sprite := engine.Sprite {
		texture = shared.texture_atlas.texture,
		source  = tree_tile.source,
	}
	engine.sprite_draw(spinning_sprite, {-200, 100}, 2, f32(engine_state.time.elapsed) * 0.4)
	engine.texture_atlas_draw_animation(
		shared.texture_atlas,
		imp_animation,
		{50, 50},
		engine_state.time.elapsed,
	)
	if animation, ok := spinner_animation.?; ok {
		engine.texture_atlas_draw_animation(
			shared.texture_atlas,
			animation,
			{100, 50},
			engine_state.time.elapsed,
		)
	}
	if animation, ok := flag_animation.?; ok {
		engine.texture_atlas_draw_animation(
			shared.texture_atlas,
			animation,
			{150, 50},
			engine_state.time.elapsed,
		)
	}
	if animation, ok := drop_animation.?; ok {
		engine.texture_atlas_draw_animation(
			shared.texture_atlas,
			animation,
			{200, 50},
			engine_state.time.elapsed,
		)
	}

	engine.camera_end()

	test_ui_draw(engine_state, shared, test_scene_data)

}

test_scene_destroy :: proc(game_scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {
	test_scene_data := &game_scene_data.(Test_Scene_Data)
	engine.particle_pool_destroy(&test_scene_data.particle_pool)
	input_settings_rebind_action = nil
}

test_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = Test_Scene_Data{},
		scene_init = test_scene_init,
		scene_update = test_scene_update,
		scene_draw = test_scene_draw,
		scene_destroy = test_scene_destroy,
	}
}
