package tests_game_bullet_hell

import "core:testing"

import under_test "../../game/game_test"
import engine "../../engine"

@(test)
test_bullet_pool_spawn_to_direction :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	//When
	under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{2, 2},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{2, 2},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	result_cap := engine.object_pool_cap(bullet_pool)
	result_len := engine.object_pool_len(bullet_pool)

	//Then
	testing.expect_value(t, result_len, 2)
}

@(test)
test_bullet_pool_spawn_to_target :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	//When
	under_test.bullet_pool_spawn_to_target(
		&bullet_pool,
		{2, 2},
		8,
		{16, 16},
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	under_test.bullet_pool_spawn_to_target(
		&bullet_pool,
		{2, 2},
		8,
		{16, 16},
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	len := engine.object_pool_len(bullet_pool)

	//Then
	testing.expect_value(t, len, 2)
}

@(test)
test_bullet_pool_despawn_bullet :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	despawned_bullet_handle := under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{2, 2},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	kept_bullet_handle := under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{3, 3},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)

	//When
	len_before := engine.object_pool_len(bullet_pool)
	engine.object_pool_remove(&bullet_pool, despawned_bullet_handle)
	len_after := engine.object_pool_len(bullet_pool)
	is_valid_despawn_bullet := engine.object_pool_is_valid(
		&bullet_pool,
		despawned_bullet_handle,
	)
	is_valid_kept_bullet := engine.object_pool_is_valid(
		&bullet_pool,
		kept_bullet_handle,
	)

	//Then
	testing.expect_value(t, len_before, 2)
	testing.expect_value(t, len_after, 1)
	testing.expect_value(t, is_valid_despawn_bullet, false)
	testing.expect_value(t, is_valid_kept_bullet, true)
}

@(test)
test_bullet_pool_is_valid_bullet :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	bullet_handle := under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{2, 2},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)

	//When
	is_valid_before := engine.object_pool_is_valid(&bullet_pool, bullet_handle)
	engine.object_pool_remove(&bullet_pool, bullet_handle)
	is_valid_after := engine.object_pool_is_valid(&bullet_pool, bullet_handle)

	//Then
	testing.expect_value(t, is_valid_before, true)
	testing.expect_value(t, is_valid_after, false)
}

@(test)
test_bullet_pool_get_bullet :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	bullet_handle := under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{2, 2},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)

	//When
	bullet, ok := engine.object_pool_get(&bullet_pool, bullet_handle)

	//Then
	testing.expect_value(t, ok, true)
	testing.expect_value(t, bullet.position.x, f32(2))
	testing.expect_value(t, bullet.position.y, f32(2))
	testing.expect_value(t, bullet.speed, f32(8))
}

@(test)
test_bullet_pool_get_bullet_when_invalid_handle :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	invalid_bullet_handle := under_test.Bullet_Handle {
		idx = 9999,
	}

	//When
	_, ok := engine.object_pool_get(&bullet_pool, invalid_bullet_handle)

	//Then
	testing.expect_value(t, ok, false)
}

@(test)
test_bullet_update_position :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	dt: f32 = 1
	speed: f32 = 8
	direction_right: f32 = 0
	bullet_handle := under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{10, 10},
		speed,
		direction_right,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)

	//When
	under_test.bullet_pool_update_position(&bullet_pool, dt)
	bullet, _ := engine.object_pool_get(&bullet_pool, bullet_handle)

	//Then
	testing.expect_value(t, bullet.position.x, 18)
	testing.expect_value(t, bullet.position.y, 10)
}

@(test)
test_bullet_pool_cull_bullets :: proc(t: ^testing.T) {
	//Given
	bullet_pool: under_test.Bullet_Pool
	engine.object_pool_init(&bullet_pool, context.allocator)
	defer engine.object_pool_destroy(&bullet_pool)

	game_state := new(engine.Game_State)
	game_state^ = {camera = engine.Camera{logical_zoom = 1}}
	defer free(game_state)
	under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{2, 2},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)
	under_test.bullet_pool_spawn_to_direction(
		&bullet_pool,
		{1000, 1000},
		8,
		16,
		engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
	)

	//When
	len_before := engine.object_pool_len(bullet_pool)
	under_test.bullet_pool_cull_bullets(&bullet_pool, game_state, {1920, 1080})
	len_after := engine.object_pool_len(bullet_pool)

	//Then
	testing.expect_value(t, len_before, 2)
	testing.expect_value(t, len_after, 1)
}
