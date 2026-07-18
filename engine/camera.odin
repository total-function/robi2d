package engine

import k2 "../vendor/karl2d"
import "core:math/linalg"

Camera :: k2.Camera

//TODO: We should be able to set this up from the game
CAMERA_MOVE_SPEED :: 300

CAMERA_ROTATION_SPEED :: 1

CAMERA_ZOOM_DELTA :: 0.3
CAMERA_DEFAULT_ZOOM :: 1
CAMERA_MINIMUM_ZOOM :: 1
CAMERA_MAXIMUM_ZOOM :: 4

CAMERA_VISIBILITY_PADDING :: 100
CAMERA_OFF_TARGET_MOVEMENT_PADDING :: 1000

camera_init :: proc(camera: ^Camera, game_state: Game_State) {
	camera^ = {
		zoom   = CAMERA_DEFAULT_ZOOM,
		offset = game_state.screen.size / 2,
	}
}

camera_handle_movement :: proc(camera: ^Camera, game_state: ^Game_State) {
	camera_target_movement: Vec2
	if mouse_button_is_held(&game_state.input_manager, .Gameplay, .Left) {
		camera_target_movement -= mouse_get_delta() / camera.zoom
	}

	camera_move_delta := CAMERA_MOVE_SPEED * game_state.delta_time / camera.zoom
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Right,
	) {camera_target_movement.x += camera_move_delta}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Left,
	) {camera_target_movement.x -= camera_move_delta}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Down,
	) {camera_target_movement.y += camera_move_delta}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Up,
	) {camera_target_movement.y -= camera_move_delta}

	camera_rotation_matrix := linalg.matrix2_rotate(-camera.rotation)
	camera.target += camera_rotation_matrix * camera_target_movement

	camera.target = {
		clamp(
			camera.target.x,
			-CAMERA_OFF_TARGET_MOVEMENT_PADDING,
			CAMERA_OFF_TARGET_MOVEMENT_PADDING,
		),
		clamp(
			camera.target.y,
			-CAMERA_OFF_TARGET_MOVEMENT_PADDING,
			CAMERA_OFF_TARGET_MOVEMENT_PADDING,
		),
	}
}

camera_handle_reset :: proc(camera: ^Camera, game_state: ^Game_State) {
	if keyboard_key_went_down(&game_state.input_manager, .Gameplay, .R) {
		camera^ = {
			zoom = CAMERA_DEFAULT_ZOOM,
		}
	}
}

camera_handle_zoom :: proc(camera: ^Camera, game_state: ^Game_State) {
	mouse_wheel_delta := mouse_get_wheel_delta()
	if mouse_wheel_delta > 0 ||
	   keyboard_key_went_down(
		   &game_state.input_manager,
		   .Gameplay,
		   .NP_Add,
	   ) {camera.zoom += CAMERA_ZOOM_DELTA}
	if mouse_wheel_delta < 0 ||
	   keyboard_key_went_down(
		   &game_state.input_manager,
		   .Gameplay,
		   .NP_Subtract,
	   ) {camera.zoom -= CAMERA_ZOOM_DELTA}

	camera.zoom = clamp(camera.zoom, CAMERA_MINIMUM_ZOOM, CAMERA_MAXIMUM_ZOOM)
	camera.offset = game_state.screen.size / 2
}

camera_handle_rotation :: proc(camera: ^Camera, game_state: ^Game_State) {
	camera_rotation_delta := CAMERA_ROTATION_SPEED * game_state.delta_time
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Z,
	) {camera.rotation += camera_rotation_delta}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.X,
	) {camera.rotation -= camera_rotation_delta}
}

camera_update :: proc(camera: ^Camera, game_state: ^Game_State) {
	camera_handle_movement(camera, game_state)
	camera_handle_reset(camera, game_state)
	camera_handle_zoom(camera, game_state)
	camera_handle_rotation(camera, game_state)
}

camera_begin :: proc(camera: Camera) {
	k2.set_camera(camera)
}

camera_end :: proc() {
	k2.set_camera(nil)
}

camera_is_target_visible :: proc(camera: Camera, target: Vec2, screen_size: Vec2) -> bool {
	visible_size := screen_size / camera.zoom
	return(
		target.x >= camera.target.x - visible_size.x / 2 - CAMERA_VISIBILITY_PADDING &&
		target.x <= camera.target.x + visible_size.x / 2 + CAMERA_VISIBILITY_PADDING &&
		target.y >= camera.target.y - visible_size.y / 2 - CAMERA_VISIBILITY_PADDING &&
		target.y <= camera.target.y + visible_size.y / 2 + CAMERA_VISIBILITY_PADDING \
	)
}

camera_world_to_screen :: proc(camera: Camera, world_pos: Vec2) -> Vec2 {
	return k2.world_to_screen(world_pos, camera)
}

camera_screen_to_world :: proc(camera: Camera, screen_pos: Vec2) -> Vec2 {
	return k2.screen_to_world(screen_pos, camera)
}
