#+build !js
package engine

import "core:math"
import "core:math/linalg"
import "core:testing"

@(test)
camera_is_target_visible_when_target_at_center :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	// When
	result := camera_is_target_visible(camera, {0, 0}, screen_size)

	// Then
	testing.expect_value(t, result, true)
}

@(test)
camera_is_target_visible_rotated_90_swaps_axes :: proc(t: ^testing.T) {
	// Given: 1280x720 view, no padding, rotated 90 degrees
	screen_size := Vec2{1280, 720}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	camera.rotation = linalg.PI / 2

	// When/Then: tall axis is now 640 half-height, narrow axis 360 half-width
	testing.expect_value(t, camera_is_target_visible(camera, {0, 600}, screen_size), true)
	testing.expect_value(t, camera_is_target_visible(camera, {600, 0}, screen_size), false)
}

@(test)
camera_is_target_visible_when_target_outside_bounds :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	// When
	result := camera_is_target_visible(camera, {2000, 2000}, screen_size)

	// Then
	testing.expect_value(t, result, false)
}

@(test)
camera_is_target_visible_at_edge_of_visibility :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	visible_size := screen_size / camera.zoom
	edge_x := visible_size.x / 2 + DEFAULT_CAMERA.visibility_padding - 1
	edge_y := visible_size.y / 2 + DEFAULT_CAMERA.visibility_padding - 1

	// When
	result := camera_is_target_visible(camera, {edge_x, edge_y}, screen_size)

	// Then
	testing.expect_value(t, result, true)
}

@(test)
camera_is_target_visible_outside_padding :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	visible_size := screen_size / camera.zoom
	outside_padding_x := visible_size.x / 2 + DEFAULT_CAMERA.visibility_padding + 1
	outside_padding_y := visible_size.y / 2 + DEFAULT_CAMERA.visibility_padding + 1

	// When
	result := camera_is_target_visible(camera, {outside_padding_x, outside_padding_y}, screen_size)

	// Then
	testing.expect_value(t, result, false)
}

@(test)
camera_is_target_visible_with_zoom :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 2
	visible_size := screen_size / camera.zoom
	edge_x := visible_size.x / 2 + DEFAULT_CAMERA.visibility_padding - 1

	// When
	result := camera_is_target_visible(camera, {edge_x, 0}, {1920, 1080})

	// Then
	testing.expect_value(t, result, true)
}

@(test)
camera_is_target_visible_with_different_screen_size :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{800, 600}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	// When
	result := camera_is_target_visible(camera, {0, 0}, screen_size)

	// Then
	testing.expect_value(t, result, true)
}

@(test)
camera_is_target_visible_when_target_offset_from_camera :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {100, 100}
	camera.zoom = 1

	// When
	result := camera_is_target_visible(camera, {100, 100}, screen_size)

	// Then
	testing.expect_value(t, result, true)
}

@(test)
camera_is_target_visible_negative_coordinates :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	// When
	result := camera_is_target_visible(camera, {-500, -500}, screen_size)

	// Then
	testing.expect_value(t, result, true)
}

@(test)
camera_is_target_visible_far_outside_bounds :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1920, 1080}
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1

	// When
	result := camera_is_target_visible(camera, {-5000, 0}, screen_size)

	// Then
	testing.expect_value(t, result, false)
}

@(test)
camera_world_to_screen_applies_camera_scale :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {0, 0}
	camera.zoom = 2
	camera.camera_scale = 1.5

	// When
	result := camera_world_to_screen(camera, {10, 20})

	// Then
	testing.expect_value(t, result.x, f32(30))
	testing.expect_value(t, result.y, f32(60))
}

@(test)
camera_update_go_to_animates_zoom :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera_go_to(&camera, {0, 0}, 1, zoom = 2, ease = .Linear)

	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 1

	// When
	camera_update(&camera, engine_state)

	// Then
	testing.expect_value(t, camera.mode, Camera_Mode.GoTo)
	testing.expect_value(t, camera.zoom, f32(2))
}

@(test)
camera_world_to_screen_applies_zoom :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {0, 0}
	camera.zoom = 2

	// When
	result := camera_world_to_screen(camera, {10, 20})

	// Then
	testing.expect_value(t, result.x, f32(20))
	testing.expect_value(t, result.y, f32(40))
}

@(test)
camera_world_to_screen_applies_offset :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {100, 50}
	camera.zoom = 1

	// When
	result := camera_world_to_screen(camera, {10, 20})

	// Then
	testing.expect_value(t, result.x, f32(110))
	testing.expect_value(t, result.y, f32(70))
}

@(test)
camera_screen_to_world_round_trips_world_to_screen :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.offset = {0, 0}
	camera.zoom = 2

	// When
	screen_pos := camera_world_to_screen(camera, {1.5, 2.5})
	result := camera_screen_to_world(camera, screen_pos)

	// Then
	testing.expect_value(t, result.x, f32(1.5))
	testing.expect_value(t, result.y, f32(2.5))
}

@(test)
camera_follow_sets_mode_and_zoom_animation :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA

	// When
	camera_follow(&camera, {10, 10}, zoom = 2)

	// Then
	testing.expect_value(t, camera.mode, Camera_Mode.Follow)
	testing.expect_value(t, camera.animation_zoom.end, f32(2))
}

@(test)
camera_go_to_sets_mode_and_zoom_animation :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA

	// When
	camera_go_to(&camera, {10, 10}, 2, zoom = 2, ease = .Linear)

	// Then
	testing.expect_value(t, camera.mode, Camera_Mode.GoTo)
	testing.expect_value(t, camera.animation_zoom.start, camera.zoom)
	testing.expect_value(t, camera.animation_zoom.end, f32(2))
	testing.expect_value(t, camera.animation_zoom.duration, f32(2))
}

@(test)
camera_apply_target_movement_moves_target :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.rotation = 0
	camera.off_target_padding = 1000

	// When
	_camera_apply_target_movement(&camera, {10, 20})

	// Then
	testing.expect_value(t, camera.target.x, f32(10))
	testing.expect_value(t, camera.target.y, f32(20))
}

@(test)
camera_apply_target_movement_rotates_delta :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.rotation = linalg.PI / 2
	camera.off_target_padding = 1000

	// When
	_camera_apply_target_movement(&camera, {10, 0})

	// Then: matrix2_rotate(-90°) turns (10, 0) into (0, -10)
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
camera_apply_target_movement_clamps_to_padding :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.rotation = 0
	camera.off_target_padding = 100

	// When
	_camera_apply_target_movement(&camera, {500, -500})

	// Then
	testing.expect_value(t, camera.target.x, f32(100))
	testing.expect_value(t, camera.target.y, f32(-100))
}

@(test)
camera_apply_zoom_increases :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.zoom = 1
	camera.min_zoom = 1
	camera.max_zoom = 4

	// When
	_camera_apply_zoom(&camera, 0.5)

	// Then
	testing.expect_value(t, camera.zoom, f32(1.5))
}

@(test)
camera_apply_zoom_clamps_to_max :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.zoom = 3.9
	camera.min_zoom = 1
	camera.max_zoom = 4

	// When
	_camera_apply_zoom(&camera, 0.5)

	// Then
	testing.expect_value(t, camera.zoom, f32(4))
}

@(test)
camera_apply_zoom_clamps_to_min :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.zoom = 1.1
	camera.min_zoom = 1
	camera.max_zoom = 4

	// When
	_camera_apply_zoom(&camera, -0.5)

	// Then
	testing.expect_value(t, camera.zoom, f32(1))
}

@(test)
camera_apply_rotation_increases :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.rotation = 0

	// When
	_camera_apply_rotation(&camera, 0.5)

	// Then
	testing.expect_value(t, camera.rotation, f32(0.5))
}

@(test)
camera_apply_rotation_decreases :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.rotation = 0

	// When
	_camera_apply_rotation(&camera, -0.5)

	// Then
	testing.expect_value(t, camera.rotation, f32(-0.5))
}

@(test)
camera_apply_reset_restores_defaults :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {500, 500}
	camera.rotation = 2
	camera.zoom = 3
	camera.camera_scale = 2
	camera.offset = {0, 0}

	// When
	_camera_apply_reset(&camera, 2, {1920, 1080})

	// Then
	testing.expect_value(t, camera.target.x, f32(0))
	testing.expect_value(t, camera.target.y, f32(0))
	testing.expect_value(t, camera.rotation, DEFAULT_CAMERA.default_rotation)
	testing.expect_value(t, camera.zoom, DEFAULT_CAMERA.default_zoom)
	testing.expect_value(t, camera.camera_scale, f32(2))
	testing.expect_value(t, camera.offset, Vec2{960, 540})
}

@(test)
camera_apply_resize_sets_scale_and_offset :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA

	// When
	_camera_apply_resize(&camera, 1.5, {1920, 1080})

	// Then
	testing.expect_value(t, camera.camera_scale, f32(1.5))
	testing.expect_value(t, camera.offset, Vec2{960, 540})
}

@(test)
camera_update_follow_animates_target :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.follow_speed = 5
	camera_follow(&camera, {10, 0}, zoom = 1)

	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 0.1

	// When
	camera_update(&camera, engine_state)

	// Then: target := current + (end - current) * speed * dt = 0 + 10 * 5 * 0.1
	testing.expectf(
		t,
		abs(camera.target.x - f32(5)) < f32(0.0001),
		"expected target.x to be ~5, got %v",
		camera.target.x,
	)
}

@(test)
camera_update_static_is_no_op :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.mode = .Static
	camera.target = {50, 50}
	camera.zoom = 2
	camera.rotation = 1

	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 1

	// When
	camera_update(&camera, engine_state)

	// Then
	testing.expect_value(t, camera.target, Vec2{50, 50})
	testing.expect_value(t, camera.zoom, f32(2))
	testing.expect_value(t, camera.rotation, f32(1))
}

@(test)
camera_move_moves_target_along_axes :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.camera_scale = 1

	// When: move_speed 300 * delta_time 1 / zoom 1 = 300 world units
	camera_move(&camera, 1, -1, 1)

	// Then
	testing.expect_value(t, camera.target.x, f32(300))
	testing.expect_value(t, camera.target.y, f32(-300))
}

@(test)
camera_move_scales_with_zoom :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.zoom = 2
	camera.camera_scale = 1

	// When
	camera_move(&camera, 1, 0, 1)

	// Then
	testing.expect_value(t, camera.target.x, f32(150))
}

@(test)
camera_move_zero_input_is_no_op :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {42, 42}

	// When
	camera_move(&camera, 0, 0, 1)

	// Then
	testing.expect_value(t, camera.target, Vec2{42, 42})
}

@(test)
camera_move_clamps_to_off_target_padding :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {990, 0}

	// When
	camera_move(&camera, 1, 0, 1)

	// Then
	testing.expect_value(t, camera.target.x, f32(1000))
}

@(test)
camera_rotate_applies_direction :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.rotation = 0

	// When: rotation_speed 1 * delta_time 1 * direction
	camera_rotate(&camera, 1, 1)
	camera_rotate(&camera, -1, 1)

	// Then
	testing.expect_value(t, camera.rotation, f32(0))
}

@(test)
camera_zoom_step_respects_direction_and_clamps :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.zoom = 1

	// When/Then: zoom_delta 0.3, min_zoom 0.25
	camera_zoom_step(&camera, -1)
	testing.expectf(t, abs(camera.zoom - 0.7) < 0.001, "expected 0.7, got %v", camera.zoom)

	camera_zoom_step(&camera, 1)
	testing.expectf(t, abs(camera.zoom - 1) < 0.001, "expected 1, got %v", camera.zoom)
}

@(test)
camera_zoom_step_clamps_to_max :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.zoom = 4

	// When
	camera_zoom_step(&camera, 1)

	// Then
	testing.expect_value(t, camera.zoom, f32(4))
}

@(test)
camera_update_interactive_with_empty_action_map_is_no_op :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.mode = .Interactive
	camera.target = {50, 50}
	camera.rotation = 1
	camera.zoom = 2

	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 1
	engine_state.input_manager.input_layer_block_set = {.Gameplay}

	// When
	camera_update(&camera, engine_state)

	// Then
	testing.expect_value(t, camera.target, Vec2{50, 50})
	testing.expect_value(t, camera.rotation, f32(1))
	testing.expect_value(t, camera.zoom, f32(2))
}

@(test)
camera_visible_tile_range_centered_camera :: proc(t: ^testing.T) {
	// Given
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := Vec2{1280, 720}

	// When
	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, 16)

	// Then
	testing.expect_value(t, tile_min.x, -40) // floor(-640/16)
	testing.expect_value(t, tile_min.y, -23) // floor(-360/16)
	testing.expect_value(t, tile_max.x, 40)
	testing.expect_value(t, tile_max.y, 22)
}

@(test)
camera_visible_tile_range_rotated_90_swaps_extents :: proc(t: ^testing.T) {
	// Given: 90-degree rotation turns the 1280x720 view on its side
	camera := DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	camera.rotation = linalg.PI / 2
	screen_size := Vec2{1280, 720}

	// When
	tile_min, tile_max := camera_visible_tile_range(camera, screen_size, 16)

	// Then: half extents swap: 360 wide, 640 tall
	testing.expect_value(t, tile_min.x, -23)
	testing.expect_value(t, tile_min.y, -40)
	testing.expect_value(t, tile_max.x, 22)
	testing.expect_value(t, tile_max.y, 40)
}

@(test)
camera_visible_tile_range_rotated_45_covers_unrotated :: proc(t: ^testing.T) {
	// Given
	screen_size := Vec2{1280, 720}
	plain := DEFAULT_CAMERA
	plain.target = {0, 0}
	plain.zoom = 1
	plain.visibility_padding = 0
	rotated := plain
	rotated.rotation = linalg.PI / 4

	// When
	plain_min, plain_max := camera_visible_tile_range(plain, screen_size, 16)
	rot_min, rot_max := camera_visible_tile_range(rotated, screen_size, 16)

	// Then: rotated AABB must be a superset of the unrotated one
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

@(test)
camera_shake_offset_is_non_zero_and_finite_while_running :: proc(t: ^testing.T) {
	// Given a camera with a running shake
	camera := DEFAULT_CAMERA
	camera.mode = .Static
	camera_shake(&camera, 10, 0.5)
	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 0.1

	// When one frame advances the shake
	camera_update(&camera, engine_state)

	// Then the offset moved the view and every value is finite
	testing.expect(t, camera.shake_offset.x != 0 || camera.shake_offset.y != 0)
	testing.expect(t, !math.is_nan(camera.shake_offset.x))
	testing.expect(t, !math.is_nan(camera.shake_offset.y))
	testing.expect(t, !math.is_inf(camera.shake_offset.x))
	testing.expect(t, !math.is_inf(camera.shake_offset.y))
}

@(test)
camera_shake_offset_reaches_zero_after_duration :: proc(t: ^testing.T) {
	// Given a camera with a 0.5 second shake
	camera := DEFAULT_CAMERA
	camera.mode = .Static
	camera_shake(&camera, 10, 0.5)
	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 0.5

	// When the frame covers the whole duration
	camera_update(&camera, engine_state)

	// Then the shake is over and the offset is zero
	testing.expect_value(t, camera.shake_offset, Vec2{})
	testing.expect_value(t, camera.shake_strength, f32(0))
	testing.expect_value(t, camera.shake_duration, f32(0))
	testing.expect_value(t, camera.shake_elapsed, f32(0))
}

@(test)
camera_shake_zero_duration_does_nothing :: proc(t: ^testing.T) {
	// Given a camera with no shake
	camera := DEFAULT_CAMERA
	camera.mode = .Static
	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 0.1

	// When a zero-duration shake is started
	camera_shake(&camera, 10, 0)

	// Then no shake state exists and the offset stays zero
	testing.expect_value(t, camera.shake_offset, Vec2{})
	testing.expect_value(t, camera.shake_duration, f32(0))
	camera_update(&camera, engine_state)
	testing.expect_value(t, camera.shake_offset, Vec2{})
}

@(test)
camera_shake_zero_delta_time_stays_finite :: proc(t: ^testing.T) {
	// Given a running shake
	camera := DEFAULT_CAMERA
	camera.mode = .Static
	camera_shake(&camera, 10, 0.5)
	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 0

	// When the frame has no time
	camera_update(&camera, engine_state)

	// Then the wave is still finite and not NaN
	testing.expect(t, !math.is_nan(camera.shake_offset.x))
	testing.expect(t, !math.is_nan(camera.shake_offset.y))
	testing.expect(t, !math.is_inf(camera.shake_offset.x))
	testing.expect(t, !math.is_inf(camera.shake_offset.y))
}

@(test)
camera_shake_keeps_mouse_pick_on_the_same_world_point :: proc(t: ^testing.T) {
	// Given a zoomed camera with a shake
	camera := DEFAULT_CAMERA
	camera.mode = .Static
	camera.target = {20, -10}
	camera.offset = {640, 360}
	camera.zoom = 1.5
	camera_shake(&camera, 15, 1)
	engine_state := new(Engine_State)
	defer free(engine_state)
	engine_state.time.delta = 0.1
	camera_update(&camera, engine_state)
	screen_point := Vec2{300, 220}

	// When the screen point is converted to world and back
	world_point := camera_screen_to_world(camera, screen_point)
	result := camera_world_to_screen(camera, world_point)

	// Then the same transform is used for both directions
	testing.expectf(t, abs(result.x - screen_point.x) < 0.001, "x was %v", result.x)
	testing.expectf(t, abs(result.y - screen_point.y) < 0.001, "y was %v", result.y)
}

@(test)
camera_follow_zoom_moves_the_animation_target :: proc(t: ^testing.T) {
	// Given a Follow camera zoomed to 2
	camera := DEFAULT_CAMERA
	camera.mode = .Follow
	camera.animation_zoom.end = 2

	// When zooming in and then out
	_camera_apply_follow_zoom(&camera, 0.5)
	testing.expectf(
		t,
		abs(camera.animation_zoom.end - 2.5) < 0.001,
		"got %v",
		camera.animation_zoom.end,
	)
	_camera_apply_follow_zoom(&camera, -0.5)
	testing.expectf(
		t,
		abs(camera.animation_zoom.end - 2) < 0.001,
		"got %v",
		camera.animation_zoom.end,
	)

	// Then the target stays inside the zoom limits
	for _ in 0 ..< 20 {_camera_apply_follow_zoom(&camera, 1)}
	testing.expect_value(t, camera.animation_zoom.end, camera.max_zoom)
	for _ in 0 ..< 20 {_camera_apply_follow_zoom(&camera, -1)}
	testing.expect_value(t, camera.animation_zoom.end, camera.min_zoom)
}
