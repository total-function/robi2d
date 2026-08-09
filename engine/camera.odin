package engine

import k2 "../vendor/karl2d"
import "core:math/linalg"

Camera_Mode :: enum {
	Interactive,
	Static,
	Follow,
	GoTo,
}

Camera :: struct {
	target:             Vec2,
	offset:             Vec2,
	rotation:           f32,
	zoom:               f32,
	move_speed:         f32,
	rotation_speed:     f32,
	zoom_delta:         f32,
	default_zoom:       f32,
	min_zoom:           f32,
	max_zoom:           f32,
	camera_scale:       f32,
	visibility_padding: f32,
	off_target_padding: f32,
	follow_speed:       f32,
	default_rotation:   f32,
	mode:               Camera_Mode,
	animation_target:   Animation(Vec2),
	animation_zoom:     Animation(f32),
	animation_rotation: Animation(f32),
}

DEFAULT_CAMERA :: Camera {
	target             = {},
	offset             = {},
	rotation           = 0,
	zoom               = 1,
	move_speed         = 300,
	rotation_speed     = 1,
	zoom_delta         = 0.3,
	default_zoom       = 1,
	min_zoom           = 1,
	max_zoom           = 4,
	camera_scale       = 1,
	visibility_padding = 100,
	off_target_padding = 1000,
	mode               = .Interactive,
	follow_speed       = 5,
	default_rotation   = 0,
	animation_target   = Animation(Vec2){},
	animation_zoom     = Animation(f32){},
	animation_rotation = Animation(f32){},
}

@(private)
_camera_as_k2 :: proc(camera: Camera) -> k2.Camera {
	return k2.Camera {
		target = camera.target,
		offset = camera.offset,
		rotation = camera.rotation,
		zoom = camera.zoom * camera.camera_scale,
	}
}

camera_init :: proc(camera: ^Camera, initial_screen_size: Vec2) {
	camera^ = DEFAULT_CAMERA
	camera.zoom = camera.default_zoom
	_camera_apply_resize(camera, window_get_scale(), screen_get_physical_size())
}

_camera_apply_target_movement :: proc(camera: ^Camera, world_delta: Vec2) {
	camera_rotation_matrix := linalg.matrix2_rotate(-camera.rotation)
	camera.target += camera_rotation_matrix * world_delta

	camera.target = {
		clamp(camera.target.x, -camera.off_target_padding, camera.off_target_padding),
		clamp(camera.target.y, -camera.off_target_padding, camera.off_target_padding),
	}
}

_camera_handle_movement :: proc(camera: ^Camera, game_state: ^Game_State) {
	physical_zoom := camera.zoom * camera.camera_scale
	world_delta: Vec2
	if mouse_button_is_held(&game_state.input_manager, .Gameplay, .Left) {
		world_delta -= mouse_get_delta() / physical_zoom
	}

	camera_move_delta := camera.move_speed * game_state.delta_time / physical_zoom
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Right,
	) {world_delta.x += camera_move_delta}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Left,
	) {world_delta.x -= camera_move_delta}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Down,
	) {world_delta.y += camera_move_delta}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Up,
	) {world_delta.y -= camera_move_delta}

	_camera_apply_target_movement(camera, world_delta)
}

_camera_apply_reset :: proc(camera: ^Camera, scale: f32, screen_physical_size: Vec2) {
	camera.target = {}
	camera.rotation = camera.default_rotation
	camera.zoom = camera.default_zoom
	camera.camera_scale = scale
	camera.offset = screen_physical_size / 2
}

_camera_handle_reset :: proc(camera: ^Camera, game_state: ^Game_State) {
	if keyboard_key_went_down(&game_state.input_manager, .Gameplay, .R) {
		_camera_apply_reset(camera, window_get_scale(), screen_get_physical_size())
	}
}

_camera_apply_zoom :: proc(camera: ^Camera, zoom_step: f32) {
	camera.zoom += zoom_step
	camera.zoom = clamp(camera.zoom, camera.min_zoom, camera.max_zoom)
}

_camera_handle_zoom :: proc(camera: ^Camera, game_state: ^Game_State) {
	mouse_wheel_delta := mouse_get_wheel_delta(&game_state.input_manager, .Gameplay)
	if mouse_wheel_delta > 0 ||
	   keyboard_key_went_down(
		   &game_state.input_manager,
		   .Gameplay,
		   .NP_Add,
	   ) {_camera_apply_zoom(camera, camera.zoom_delta)}
	if mouse_wheel_delta < 0 ||
	   keyboard_key_went_down(
		   &game_state.input_manager,
		   .Gameplay,
		   .NP_Subtract,
	   ) {_camera_apply_zoom(camera, -camera.zoom_delta)}
}

_camera_apply_rotation :: proc(camera: ^Camera, rotation_step: f32) {
	camera.rotation += rotation_step
}

_camera_handle_rotation :: proc(camera: ^Camera, game_state: ^Game_State) {
	camera_rotation_delta := camera.rotation_speed * game_state.delta_time
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.Z,
	) {_camera_apply_rotation(camera, camera_rotation_delta)}
	if keyboard_key_is_held(
		&game_state.input_manager,
		.Gameplay,
		.X,
	) {_camera_apply_rotation(camera, -camera_rotation_delta)}
}

_camera_apply_resize :: proc(camera: ^Camera, scale: f32, screen_physical_size: Vec2) {
	camera.camera_scale = scale
	camera.offset = screen_physical_size / 2
}

_camera_handle_screen_resize :: proc(camera: ^Camera, events: []Event) {
	for event in events {
		#partial switch _ in event {
		case Event_Screen_Resize:
			_camera_apply_resize(camera, window_get_scale(), screen_get_physical_size())
		}
	}
}

camera_update :: proc(camera: ^Camera, game_state: ^Game_State) {
	_camera_handle_screen_resize(camera, game_state.input_manager.events)
	switch camera.mode {
	case .Interactive:
		_camera_handle_movement(camera, game_state)
		_camera_handle_reset(camera, game_state)
		_camera_handle_zoom(camera, game_state)
		_camera_handle_rotation(camera, game_state)
	case .Static:
	case .Follow, .GoTo:
		animation_update(&camera.animation_target, &camera.target, game_state.delta_time)
		animation_update(&camera.animation_zoom, &camera.zoom, game_state.delta_time)
		animation_update(&camera.animation_rotation, &camera.rotation, game_state.delta_time)
	}
}

camera_begin :: proc(camera: Camera) {
	k2.set_camera(_camera_as_k2(camera))
}

camera_end :: proc() {
	k2.set_camera(nil)
}

camera_is_target_visible :: proc(camera: Camera, target: Vec2, screen_size: Vec2) -> bool {
	visible_size := screen_size / camera.zoom
	return(
		target.x >= camera.target.x - visible_size.x / 2 - camera.visibility_padding &&
		target.x <= camera.target.x + visible_size.x / 2 + camera.visibility_padding &&
		target.y >= camera.target.y - visible_size.y / 2 - camera.visibility_padding &&
		target.y <= camera.target.y + visible_size.y / 2 + camera.visibility_padding \
	)
}

camera_world_to_screen :: proc(camera: Camera, world_pos: Vec2) -> Vec2 {
	return k2.world_to_screen(world_pos, _camera_as_k2(camera))
}

camera_screen_to_world :: proc(camera: Camera, screen_pos: Vec2) -> Vec2 {
	return k2.screen_to_world(screen_pos, _camera_as_k2(camera))
}

camera_follow :: proc(
	camera: ^Camera,
	target: Vec2,
	zoom: f32 = DEFAULT_CAMERA.default_zoom,
	rotation: f32 = DEFAULT_CAMERA.default_rotation,
) {
	animation_set_follow(&camera.animation_target, target, camera.follow_speed)
	animation_set_follow(&camera.animation_zoom, zoom, camera.follow_speed)
	animation_set_follow(&camera.animation_rotation, rotation, camera.follow_speed)
	camera.mode = .Follow
}

camera_go_to :: proc(
	camera: ^Camera,
	target: Vec2,
	duration: f32,
	zoom: f32 = DEFAULT_CAMERA.default_zoom,
	rotation: f32 = DEFAULT_CAMERA.default_rotation,
	ease: Tween_Ease = .SmoothStep,
) {
	animation_set_go_to(&camera.animation_target, camera.target, target, duration, ease)
	animation_set_go_to(&camera.animation_zoom, camera.zoom, zoom, duration, ease)
	animation_set_go_to(&camera.animation_rotation, camera.rotation, rotation, duration, ease)
	camera.mode = .GoTo
}
