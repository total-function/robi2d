package tests_unit

import "core:math/linalg"
import "core:testing"

import under_test "../../engine"

@(test)
test_camera_is_target_visible_when_target_at_center :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {0, 0}, screen_size)

	//Then
	testing.expect_value(t, result, true)
}

@(test)
test_camera_is_target_visible_rotated_90_swaps_axes :: proc(t: ^testing.T) {
	//Given — 1280x720 view, no padding, rotated 90 degrees
	screen_size := under_test.Vec2{1280, 720}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	camera.rotation = linalg.PI / 2

	//When/Then — tall axis is now 640 half-height, narrow axis 360 half-width
	testing.expect_value(
		t,
		under_test.camera_is_target_visible(camera, {0, 600}, screen_size),
		true,
	)
	testing.expect_value(
		t,
		under_test.camera_is_target_visible(camera, {600, 0}, screen_size),
		false,
	)
}

@(test)
test_camera_is_target_visible_when_target_outside_bounds :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {2000, 2000}, screen_size)

	//Then
	testing.expect_value(t, result, false)
}

@(test)
test_camera_is_target_visible_at_edge_of_visibility :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	visible_size := screen_size / camera.zoom
	edge_x := visible_size.x / 2 + under_test.DEFAULT_CAMERA.visibility_padding - 1
	edge_y := visible_size.y / 2 + under_test.DEFAULT_CAMERA.visibility_padding - 1

	//When
	result := under_test.camera_is_target_visible(camera, {edge_x, edge_y}, screen_size)

	//Then
	testing.expect_value(t, result, true)
}

@(test)
test_camera_is_target_visible_outside_padding :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	visible_size := screen_size / camera.zoom
	outside_padding_x := visible_size.x / 2 + under_test.DEFAULT_CAMERA.visibility_padding + 1
	outside_padding_y := visible_size.y / 2 + under_test.DEFAULT_CAMERA.visibility_padding + 1

	//When
	result := under_test.camera_is_target_visible(
		camera,
		{outside_padding_x, outside_padding_y},
		screen_size,
	)

	//Then
	testing.expect_value(t, result, false)
}

@(test)
test_camera_is_target_visible_with_zoom :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 2
	visible_size := screen_size / camera.zoom
	edge_x := visible_size.x / 2 + under_test.DEFAULT_CAMERA.visibility_padding - 1

	//When
	result := under_test.camera_is_target_visible(camera, {edge_x, 0}, {1920, 1080})

	//Then
	testing.expect_value(t, result, true)
}

@(test)
test_camera_is_target_visible_with_different_screen_size :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{800, 600}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {0, 0}, screen_size)

	//Then
	testing.expect_value(t, result, true)
}

@(test)
test_camera_is_target_visible_when_target_offset_from_camera :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {100, 100}
	camera.zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {100, 100}, screen_size)

	//Then
	testing.expect_value(t, result, true)
}

@(test)
test_camera_is_target_visible_negative_coordinates :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {-500, -500}, screen_size)

	//Then
	testing.expect_value(t, result, true)
}

@(test)
test_camera_is_target_visible_far_outside_bounds :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {-5000, 0}, screen_size)

	//Then
	testing.expect_value(t, result, false)
}

@(test)
test_camera_world_to_screen_applies_camera_scale :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {0, 0}
	camera.zoom = 2
	camera.camera_scale = 1.5

	//When
	result := under_test.camera_world_to_screen(camera, {10, 20})

	//Then
	testing.expect_value(t, result.x, f32(30))
	testing.expect_value(t, result.y, f32(60))
}

@(test)
test_camera_update_go_to_animates_zoom :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	under_test.camera_go_to(&camera, {0, 0}, 1, zoom = 2, ease = .Linear)

	game_state := new(under_test.Game_State)
	defer free(game_state)
	game_state.delta_time = 1

	//When
	under_test.camera_update(&camera, game_state)

	//Then
	testing.expect_value(t, camera.mode, under_test.Camera_Mode.GoTo)
	testing.expect_value(t, camera.zoom, f32(2))
}

@(test)
test_camera_world_to_screen_applies_zoom :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {0, 0}
	camera.zoom = 2

	//When
	result := under_test.camera_world_to_screen(camera, {10, 20})

	//Then
	testing.expect_value(t, result.x, f32(20))
	testing.expect_value(t, result.y, f32(40))
}

@(test)
test_camera_world_to_screen_applies_offset :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {100, 50}
	camera.zoom = 1

	//When
	result := under_test.camera_world_to_screen(camera, {10, 20})

	//Then
	testing.expect_value(t, result.x, f32(110))
	testing.expect_value(t, result.y, f32(70))
}

@(test)
test_camera_screen_to_world_round_trips_world_to_screen :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {0, 0}
	camera.zoom = 2

	//When
	screen_pos := under_test.camera_world_to_screen(camera, {1.5, 2.5})
	result := under_test.camera_screen_to_world(camera, screen_pos)

	//Then
	testing.expect_value(t, result.x, f32(1.5))
	testing.expect_value(t, result.y, f32(2.5))
}

@(test)
test_camera_follow_sets_mode_and_zoom_animation :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA

	//When
	under_test.camera_follow(&camera, {10, 10}, zoom = 2)

	//Then
	testing.expect_value(t, camera.mode, under_test.Camera_Mode.Follow)
	testing.expect_value(t, camera.animation_zoom.end, f32(2))
}

@(test)
test_camera_go_to_sets_mode_and_zoom_animation :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA

	//When
	under_test.camera_go_to(&camera, {10, 10}, 2, zoom = 2, ease = .Linear)

	//Then
	testing.expect_value(t, camera.mode, under_test.Camera_Mode.GoTo)
	testing.expect_value(t, camera.animation_zoom.start, camera.zoom)
	testing.expect_value(t, camera.animation_zoom.end, f32(2))
	testing.expect_value(t, camera.animation_zoom.duration, f32(2))
}

@(test)
test_camera_apply_target_movement_moves_target :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.rotation = 0
	camera.off_target_padding = 1000

	//When
	under_test._camera_apply_target_movement(&camera, {10, 20})

	//Then
	testing.expect_value(t, camera.target.x, f32(10))
	testing.expect_value(t, camera.target.y, f32(20))
}

@(test)
test_camera_apply_target_movement_rotates_delta :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.rotation = linalg.PI / 2
	camera.off_target_padding = 1000

	//When
	under_test._camera_apply_target_movement(&camera, {10, 0})

	//Then — matrix2_rotate(-90°) turns (10, 0) into (0, -10)
	testing.expectf(
		t,
		abs(camera.target.x) < f32(0.0001),
		"expected x to be ~0, got %v",
		camera.target.x,
	)
	testing.expectf(
		t,
		abs(camera.target.y - (-10)) < f32(0.0001),
		"expected y to be ~-10, got %v",
		camera.target.y,
	)
}

@(test)
test_camera_apply_target_movement_clamps_to_padding :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.rotation = 0
	camera.off_target_padding = 100

	//When
	under_test._camera_apply_target_movement(&camera, {500, -500})

	//Then
	testing.expect_value(t, camera.target.x, f32(100))
	testing.expect_value(t, camera.target.y, f32(-100))
}

@(test)
test_camera_apply_zoom_increases :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.zoom = 1
	camera.min_zoom = 1
	camera.max_zoom = 4

	//When
	under_test._camera_apply_zoom(&camera, 0.5)

	//Then
	testing.expect_value(t, camera.zoom, f32(1.5))
}

@(test)
test_camera_apply_zoom_clamps_to_max :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.zoom = 3.9
	camera.min_zoom = 1
	camera.max_zoom = 4

	//When
	under_test._camera_apply_zoom(&camera, 0.5)

	//Then
	testing.expect_value(t, camera.zoom, f32(4))
}

@(test)
test_camera_apply_zoom_clamps_to_min :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.zoom = 1.1
	camera.min_zoom = 1
	camera.max_zoom = 4

	//When
	under_test._camera_apply_zoom(&camera, -0.5)

	//Then
	testing.expect_value(t, camera.zoom, f32(1))
}

@(test)
test_camera_apply_rotation_increases :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.rotation = 0

	//When
	under_test._camera_apply_rotation(&camera, 0.5)

	//Then
	testing.expect_value(t, camera.rotation, f32(0.5))
}

@(test)
test_camera_apply_rotation_decreases :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.rotation = 0

	//When
	under_test._camera_apply_rotation(&camera, -0.5)

	//Then
	testing.expect_value(t, camera.rotation, f32(-0.5))
}

@(test)
test_camera_apply_reset_restores_defaults :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {500, 500}
	camera.rotation = 2
	camera.zoom = 3
	camera.camera_scale = 2
	camera.offset = {0, 0}

	//When
	under_test._camera_apply_reset(&camera, 2, {1920, 1080})

	//Then
	testing.expect_value(t, camera.target.x, f32(0))
	testing.expect_value(t, camera.target.y, f32(0))
	testing.expect_value(t, camera.rotation, under_test.DEFAULT_CAMERA.default_rotation)
	testing.expect_value(t, camera.zoom, under_test.DEFAULT_CAMERA.default_zoom)
	testing.expect_value(t, camera.camera_scale, f32(2))
	testing.expect_value(t, camera.offset, under_test.Vec2{960, 540})
}

@(test)
test_camera_apply_resize_sets_scale_and_offset :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA

	//When
	under_test._camera_apply_resize(&camera, 1.5, {1920, 1080})

	//Then
	testing.expect_value(t, camera.camera_scale, f32(1.5))
	testing.expect_value(t, camera.offset, under_test.Vec2{960, 540})
}

@(test)
test_camera_update_follow_animates_target :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.follow_speed = 5
	under_test.camera_follow(&camera, {10, 0}, zoom = 1)

	game_state := new(under_test.Game_State)
	defer free(game_state)
	game_state.delta_time = 0.1

	//When
	under_test.camera_update(&camera, game_state)

	//Then — target := current + (end - current) * speed * dt = 0 + 10 * 5 * 0.1
	testing.expectf(
		t,
		abs(camera.target.x - f32(5)) < f32(0.0001),
		"expected target.x to be ~5, got %v",
		camera.target.x,
	)
}

@(test)
test_camera_update_static_is_no_op :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.mode = .Static
	camera.target = {50, 50}
	camera.zoom = 2
	camera.rotation = 1

	game_state := new(under_test.Game_State)
	defer free(game_state)
	game_state.delta_time = 1

	//When
	under_test.camera_update(&camera, game_state)

	//Then
	testing.expect_value(t, camera.target, under_test.Vec2{50, 50})
	testing.expect_value(t, camera.zoom, f32(2))
	testing.expect_value(t, camera.rotation, f32(1))
}

@(test)
test_camera_move_moves_target_along_axes :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.camera_scale = 1

	//When — move_speed 300 * delta_time 1 / zoom 1 = 300 world units
	under_test.camera_move(&camera, 1, -1, 1)

	//Then
	testing.expect_value(t, camera.target.x, f32(300))
	testing.expect_value(t, camera.target.y, f32(-300))
}

@(test)
test_camera_move_scales_with_zoom :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.zoom = 2
	camera.camera_scale = 1

	//When
	under_test.camera_move(&camera, 1, 0, 1)

	//Then
	testing.expect_value(t, camera.target.x, f32(150))
}

@(test)
test_camera_move_zero_input_is_no_op :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {42, 42}

	//When
	under_test.camera_move(&camera, 0, 0, 1)

	//Then
	testing.expect_value(t, camera.target, under_test.Vec2{42, 42})
}

@(test)
test_camera_move_clamps_to_off_target_padding :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {990, 0}

	//When
	under_test.camera_move(&camera, 1, 0, 1)

	//Then
	testing.expect_value(t, camera.target.x, f32(1000))
}

@(test)
test_camera_rotate_applies_direction :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.rotation = 0

	//When — rotation_speed 1 * delta_time 1 * direction
	under_test.camera_rotate(&camera, 1, 1)
	under_test.camera_rotate(&camera, -1, 1)

	//Then
	testing.expect_value(t, camera.rotation, f32(0))
}

@(test)
test_camera_zoom_step_respects_direction_and_clamps :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.zoom = 1

	//When/Then — zoom_delta 0.3, min_zoom 1
	under_test.camera_zoom_step(&camera, -1)
	testing.expect_value(t, camera.zoom, f32(1))

	under_test.camera_zoom_step(&camera, 1)
	testing.expect_value(t, camera.zoom, f32(1.3))
}

@(test)
test_camera_zoom_step_clamps_to_max :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.zoom = 4

	//When
	under_test.camera_zoom_step(&camera, 1)

	//Then
	testing.expect_value(t, camera.zoom, f32(4))
}

@(test)
test_camera_update_interactive_with_empty_action_map_is_no_op :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.mode = .Interactive
	camera.target = {50, 50}
	camera.rotation = 1
	camera.zoom = 2

	game_state := new(under_test.Game_State)
	defer free(game_state)
	game_state.delta_time = 1
	game_state.input_manager.input_layer_block_set = {.Gameplay}

	//When
	under_test.camera_update(&camera, game_state)

	//Then
	testing.expect_value(t, camera.target, under_test.Vec2{50, 50})
	testing.expect_value(t, camera.rotation, f32(1))
	testing.expect_value(t, camera.zoom, f32(2))
}

@(test)
test_camera_visible_tile_range_centered_camera :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := under_test.Vec2{1280, 720}

	//When
	tile_min, tile_max := under_test.camera_visible_tile_range(camera, screen_size, 16)

	//Then
	testing.expect_value(t, tile_min.x, -40) // floor(-640/16)
	testing.expect_value(t, tile_min.y, -23) // floor(-360/16)
	testing.expect_value(t, tile_max.x, 40)
	testing.expect_value(t, tile_max.y, 22)
}

@(test)
test_camera_visible_tile_range_rotated_90_swaps_extents :: proc(t: ^testing.T) {
	//Given — 90-degree rotation turns the 1280x720 view on its side
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	camera.rotation = linalg.PI / 2
	screen_size := under_test.Vec2{1280, 720}

	//When
	tile_min, tile_max := under_test.camera_visible_tile_range(camera, screen_size, 16)

	//Then — half extents swap: 360 wide, 640 tall
	testing.expect_value(t, tile_min.x, -23)
	testing.expect_value(t, tile_min.y, -40)
	testing.expect_value(t, tile_max.x, 22)
	testing.expect_value(t, tile_max.y, 40)
}

@(test)
test_camera_visible_tile_range_rotated_45_covers_unrotated :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1280, 720}
	plain := under_test.DEFAULT_CAMERA
	plain.target = {0, 0}
	plain.zoom = 1
	plain.visibility_padding = 0
	rotated := plain
	rotated.rotation = linalg.PI / 4

	//When
	plain_min, plain_max := under_test.camera_visible_tile_range(plain, screen_size, 16)
	rot_min, rot_max := under_test.camera_visible_tile_range(rotated, screen_size, 16)

	//Then — rotated AABB must be a superset of the unrotated one
	testing.expect(t, rot_min.x <= plain_min.x, "rotated min.x must cover plain")
	testing.expect(t, rot_min.y <= plain_min.y, "rotated min.y must cover plain")
	testing.expect(t, rot_max.x >= plain_max.x, "rotated max.x must cover plain")
	testing.expect(t, rot_max.y >= plain_max.y, "rotated max.y must cover plain")
	testing.expect(
		t,
		rot_min.x < plain_min.x && rot_max.x > plain_max.x,
		"45-degree rotation must strictly expand the range",
	)
}
