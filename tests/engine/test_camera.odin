package tests_engine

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
