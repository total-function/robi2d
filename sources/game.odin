package sources

import k2 "../karl2d"
import "core:math"

Vec2 :: k2.Vec2
Vec3 :: k2.Vec3
Color :: k2.Color
Texture :: k2.Texture
Rect :: k2.Rect

texture_atlas: Texture_Atlas
bullet_pool: Bullet_Pool

texture_atlas_section_static := Texture_Atlas_Section_Static {
	source = {0, 0, 32, 32},
}

texture_atlas_section_animated := Texture_Atlas_Section_Animated {
	sources         = {{0, 0, 16, 16}, {16, 0, 16, 16}, {32, 0, 16, 16}},
	origins         = {{0, 0}, {0, 0}, {0, 0}},
	animation_type  = .Forward,
	animation_speed = 1,
}

init :: proc() {
	screen_init()
	texture_atlas_load(&texture_atlas)
	bullet_pool_init(&bullet_pool)
	bullet_pool_spawn_to_direction(
		&bullet_pool,
		{100, 100},
		250,
		-math.PI / 2,
		texture_atlas_section_static,
	)
	bullet_pool_spawn_to_target(&bullet_pool, {90, 90}, 250, {0, 0}, texture_atlas_section_static)
}

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	game_state_update()
	camera_update(&game_state.camera)
	bullet_pool_update(&bullet_pool, game_state.camera, game_state.delta_time)

	screen_clear()

	camera_begin(game_state.camera)
	scene_map_draw({}, game_state.camera)
	bullet_pool_draw(&bullet_pool)
	texture_atlas_draw_section(texture_atlas, texture_atlas_section_static, {0, 0})
	texture_atlas_draw_section(
		texture_atlas,
		texture_atlas_section_animated,
		{32, 32},
		game_state.elapsed_time,
	)
	camera_end()

	ui_draw(game_state)

	screen_present()

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	bullet_pool_destroy(&bullet_pool)
	k2.shutdown()
}

main :: proc() {
	init()
	for step() {}
	shutdown()
}
