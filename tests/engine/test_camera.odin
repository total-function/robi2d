package tests_engine

import "core:testing"

import under_test "../../engine"

@(test)
test_camera_is_target_visible_when_target_at_center :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.logical_zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {0, 0}, screen_size)

	//Then
	testing.expect_value(t, result, true)
}

@(test)
test_camera_is_target_visible_when_target_outside_bounds :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1920, 1080}
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.logical_zoom = 1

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
	camera.logical_zoom = 1
	visible_size := screen_size / camera.logical_zoom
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
	camera.logical_zoom = 1
	visible_size := screen_size / camera.logical_zoom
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
	camera.logical_zoom = 2
	visible_size := screen_size / camera.logical_zoom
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
	camera.logical_zoom = 1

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
	camera.logical_zoom = 1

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
	camera.logical_zoom = 1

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
	camera.logical_zoom = 1

	//When
	result := under_test.camera_is_target_visible(camera, {-5000, 0}, screen_size)

	//Then
	testing.expect_value(t, result, false)
}

@(test)
test_camera_recompute_zoom_multiplies_logical_and_camera_scale :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.logical_zoom = 2
	camera.camera_scale = 1

	//When
	under_test.camera_recompute_zoom(&camera)

	//Then
	testing.expect_value(t, camera.zoom, f32(2))
}

@(test)
test_camera_recompute_zoom_uses_camera_scale :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.logical_zoom = 1
	camera.camera_scale = 2

	//When
	under_test.camera_recompute_zoom(&camera)

	//Then
	testing.expect_value(t, camera.zoom, f32(2))
}

@(test)
test_camera_recompute_zoom_zero_camera_scale :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.logical_zoom = 4
	camera.camera_scale = 0

	//When
	under_test.camera_recompute_zoom(&camera)

	//Then
	testing.expect_value(t, camera.zoom, f32(0))
}

@(test)
test_camera_update_interactive_recomputes_zoom :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.logical_zoom = 2
	camera.camera_scale = 1.5
	camera.zoom = 1

	game_state := new(under_test.Game_State)
	defer free(game_state)
	under_test.input_manager_block_layers(&game_state.input_manager, {.Gameplay})

	//When
	under_test.camera_update(&camera, game_state)

	//Then
	testing.expect_value(t, camera.zoom, f32(3))
}

@(test)
test_camera_update_go_to_animates_zoom_and_recomputes :: proc(t: ^testing.T) {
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
	testing.expect_value(t, camera.logical_zoom, f32(2))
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
	testing.expect_value(t, camera.animation_zoom.start, camera.logical_zoom)
	testing.expect_value(t, camera.animation_zoom.end, f32(2))
	testing.expect_value(t, camera.animation_zoom.duration, f32(2))
}
