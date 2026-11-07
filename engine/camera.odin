package engine

import k2 "../vendor/karl2d"
import "core:math"
import "core:math/linalg"

// Camera_Mode selects how camera_update drives the camera.
Camera_Mode :: enum {
	// Interactive: mouse drag and wheel zoom, plus actions from the camera action map.
	Interactive,
	// Static: no input and no animation. Screen resizes still apply.
	Static,
	// Follow: ease toward target, zoom, and rotation set by camera_follow.
	Follow,
	// GoTo: tween target, zoom, and rotation set by camera_go_to.
	GoTo,
}

// Camera is a 2D view with a target point, rotation, and zoom.
Camera :: struct {
	// target is the world point the camera looks at.
	target:             Vec2,
	// offset places target on the screen. camera_init centers it.
	offset:             Vec2,
	// rotation is the view angle in radians.
	rotation:           f32,
	// zoom scales world units to screen pixels. It is clamped by min_zoom and max_zoom.
	zoom:               f32,
	// move_speed is the target speed in world units per second at zoom 1.
	move_speed:         f32,
	// rotation_speed is the turn rate in radians per second.
	rotation_speed:     f32,
	// zoom_delta is the zoom change per wheel notch or zoom step.
	zoom_delta:         f32,
	// default_zoom is the zoom set by camera_init and camera_reset.
	default_zoom:       f32,
	// min_zoom and max_zoom clamp zoom.
	min_zoom:           f32,
	max_zoom:           f32,
	// camera_scale is the window scale factor, set from window_get_scale.
	camera_scale:       f32,
	// visibility_padding adds world units to each side of the visible area for culling.
	visibility_padding: f32,
	// off_target_padding limits target.x and target.y to plus or minus this value.
	off_target_padding: f32,
	// follow_speed is the smoothing rate used in Follow mode.
	follow_speed:       f32,
	// default_rotation is the rotation set by camera_reset.
	default_rotation:   f32,
	// mode selects the update behavior in camera_update.
	mode:               Camera_Mode,
	// animation_target drives target in Follow and GoTo modes.
	animation_target:   Animation(Vec2),
	// animation_zoom drives zoom in Follow and GoTo modes.
	animation_zoom:     Animation(f32),
	// animation_rotation drives rotation in Follow and GoTo modes.
	animation_rotation: Animation(f32),
	// shake_offset is the current shake displacement in world units. It is
	// separate from target, and _camera_as_k2 adds it to target.
	shake_offset:       Vec2,
	// shake_strength is the starting shake amplitude in world units.
	shake_strength:     f32,
	// shake_duration is the shake length in seconds.
	shake_duration:     f32,
	// shake_elapsed is the time already spent in the shake in seconds.
	shake_elapsed:      f32,
}

// CAMERA_SHAKE_RADIANS_PER_SECOND sets how fast the shake wave oscillates.
CAMERA_SHAKE_RADIANS_PER_SECOND :: 40

// DEFAULT_CAMERA is the starting camera. It is interactive, unrotated, and zoomed to 1.
// Zoom is clamped between 0.25 and 4, and target movement is limited to plus or minus 1000 world units.
DEFAULT_CAMERA :: Camera {
	target             = {},
	offset             = {},
	rotation           = 0,
	zoom               = 1,
	move_speed         = 300,
	rotation_speed     = 1,
	zoom_delta         = 0.3,
	default_zoom       = 1,
	min_zoom           = 0.25,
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
	shake_offset       = {},
	shake_strength     = 0,
	shake_duration     = 0,
	shake_elapsed      = 0,
}

@(private)
_camera_as_k2 :: proc(camera: Camera) -> k2.Camera {
	return k2.Camera {
		target = camera.target + camera.shake_offset,
		offset = camera.offset,
		rotation = camera.rotation,
		zoom = camera.zoom * camera.camera_scale,
	}
}

// camera_init resets the camera to DEFAULT_CAMERA and applies default_zoom.
// It then reads the current window scale and physical screen size.
// The initial_screen_size argument is not used.
camera_init :: proc(camera: ^Camera, initial_screen_size: Vec2) {
	camera^ = DEFAULT_CAMERA
	camera.zoom = camera.default_zoom
	_camera_apply_resize(camera, window_get_scale(), screen_get_physical_size())
}

// camera_new returns a camera initialized like camera_init.
camera_new :: proc(initial_screen_size: Vec2) -> Camera {
	camera: Camera
	camera_init(&camera, initial_screen_size)
	return camera
}

@(private)
_camera_apply_target_movement :: proc(camera: ^Camera, world_delta: Vec2) {
	camera_rotation_matrix := linalg.matrix2_rotate(-camera.rotation)
	camera.target += camera_rotation_matrix * world_delta

	camera.target = {
		clamp(camera.target.x, -camera.off_target_padding, camera.off_target_padding),
		clamp(camera.target.y, -camera.off_target_padding, camera.off_target_padding),
	}
}

@(private)
_camera_handle_movement :: proc(camera: ^Camera, engine_state: ^Engine_State) {
	physical_zoom := camera.zoom * camera.camera_scale
	world_delta: Vec2
	if mouse_button_is_held(&engine_state.input_manager, .Gameplay, .Left) {
		world_delta -= mouse_get_delta() / physical_zoom
	}

	_camera_apply_target_movement(camera, world_delta)
}

@(private)
_camera_apply_reset :: proc(camera: ^Camera, scale: f32, screen_physical_size: Vec2) {
	camera.target = {}
	camera.rotation = camera.default_rotation
	camera.zoom = camera.default_zoom
	camera.camera_scale = scale
	camera.offset = screen_physical_size / 2
	camera.shake_offset = {}
	camera.shake_strength = 0
	camera.shake_duration = 0
	camera.shake_elapsed = 0
}

// _camera_apply_shake advances the shake clock and rebuilds the offset. The
// wave uses sine and cosine of the elapsed time, so it needs no random state.
// The offset decays linearly to zero and is cleared at the end.
@(private)
_camera_apply_shake :: proc(camera: ^Camera, delta_time: f32) {
	if camera.shake_duration <= 0 {
		camera.shake_offset = {}
		return
	}

	if delta_time > 0 {
		camera.shake_elapsed = min(camera.shake_elapsed + delta_time, camera.shake_duration)
	}
	if camera.shake_elapsed >= camera.shake_duration {
		camera.shake_offset = {}
		camera.shake_strength = 0
		camera.shake_duration = 0
		camera.shake_elapsed = 0
		return
	}

	remaining := 1 - camera.shake_elapsed / camera.shake_duration
	phase := camera.shake_elapsed * CAMERA_SHAKE_RADIANS_PER_SECOND
	camera.shake_offset = {
		camera.shake_strength * remaining * math.sin_f32(phase),
		camera.shake_strength * remaining * math.cos_f32(phase),
	}
}

@(private)
_camera_apply_zoom :: proc(camera: ^Camera, zoom_step: f32) {
	camera.zoom += zoom_step
	camera.zoom = clamp(camera.zoom, camera.min_zoom, camera.max_zoom)
}

@(private)
_camera_handle_zoom :: proc(camera: ^Camera, engine_state: ^Engine_State) {
	mouse_wheel_delta := mouse_get_wheel_delta(&engine_state.input_manager, .Gameplay)
	if mouse_wheel_delta > 0 {_camera_apply_zoom(camera, camera.zoom_delta)}
	if mouse_wheel_delta < 0 {_camera_apply_zoom(camera, -camera.zoom_delta)}
}

// _camera_apply_follow_zoom moves the Follow mode zoom target. The camera eases
// toward it on the next animation update.
@(private)
_camera_apply_follow_zoom :: proc(camera: ^Camera, zoom_step: f32) {
	camera.animation_zoom.end = clamp(
		camera.animation_zoom.end + zoom_step,
		camera.min_zoom,
		camera.max_zoom,
	)
}

@(private)
_camera_handle_follow_zoom :: proc(camera: ^Camera, engine_state: ^Engine_State) {
	if camera.animation_zoom.end <= 0 {
		camera.animation_zoom.end = camera.zoom
	}
	mouse_wheel_delta := mouse_get_wheel_delta(&engine_state.input_manager, .Gameplay)
	if mouse_wheel_delta > 0 {_camera_apply_follow_zoom(camera, camera.zoom_delta)}
	if mouse_wheel_delta < 0 {_camera_apply_follow_zoom(camera, -camera.zoom_delta)}
}

@(private)
_camera_apply_rotation :: proc(camera: ^Camera, rotation_step: f32) {
	camera.rotation += rotation_step
}

@(private)
_camera_handle_actions :: proc(camera: ^Camera, engine_state: ^Engine_State) {
	camera_action_map := &engine_state.camera_action_map
	input_manager := &engine_state.input_manager

	move_x := input_action_axis(
		camera_action_map^,
		input_manager,
		.Gameplay,
		Input_Camera_Action.Move_X,
	)
	move_y := input_action_axis(
		camera_action_map^,
		input_manager,
		.Gameplay,
		Input_Camera_Action.Move_Y,
	)
	camera_move(camera, move_x, move_y, engine_state.time.delta)

	rotate_direction := input_action_axis(
		camera_action_map^,
		input_manager,
		.Gameplay,
		Input_Camera_Action.Rotate,
	)
	camera_rotate(camera, rotate_direction, engine_state.time.delta)

	if input_action_went_down(
		camera_action_map^,
		input_manager,
		.Gameplay,
		Input_Camera_Action.Zoom_In,
	) {
		camera_zoom_step(camera, 1)
	}
	if input_action_went_down(
		camera_action_map^,
		input_manager,
		.Gameplay,
		Input_Camera_Action.Zoom_Out,
	) {
		camera_zoom_step(camera, -1)
	}
	if input_action_went_down(
		camera_action_map^,
		input_manager,
		.Gameplay,
		Input_Camera_Action.Reset,
	) {
		camera_reset(camera)
	}
}

@(private)
_camera_apply_resize :: proc(camera: ^Camera, scale: f32, screen_physical_size: Vec2) {
	camera.camera_scale = scale
	camera.offset = screen_physical_size / 2
}

@(private)
_camera_handle_screen_resize :: proc(camera: ^Camera, events: []Event) {
	for event in events {
		#partial switch _ in event {
		case Event_Screen_Resize, Event_Window_Scale_Changed:
			_camera_apply_resize(camera, window_get_scale(), screen_get_physical_size())
		}
	}
}

// camera_update applies screen resizes, then updates the camera for its mode.
// Interactive mode handles mouse drag, wheel zoom, and camera actions.
// Follow and GoTo modes advance their animations. Static mode changes nothing else.
camera_update :: proc(camera: ^Camera, engine_state: ^Engine_State) {
	_camera_handle_screen_resize(camera, engine_state.input_manager.events)
	_camera_apply_shake(camera, engine_state.time.delta)
	switch camera.mode {
	case .Interactive:
		_camera_handle_movement(camera, engine_state)
		_camera_handle_zoom(camera, engine_state)
		_camera_handle_actions(camera, engine_state)
	case .Static:
	case .Follow:
		_camera_handle_follow_zoom(camera, engine_state)
		animation_update(&camera.animation_target, &camera.target, engine_state.time.delta)
		animation_update(&camera.animation_zoom, &camera.zoom, engine_state.time.delta)
		animation_update(&camera.animation_rotation, &camera.rotation, engine_state.time.delta)
	case .GoTo:
		animation_update(&camera.animation_target, &camera.target, engine_state.time.delta)
		animation_update(&camera.animation_zoom, &camera.zoom, engine_state.time.delta)
		animation_update(&camera.animation_rotation, &camera.rotation, engine_state.time.delta)
	}
	debug_assert_finite(camera.target.x, "camera.target.x")
	debug_assert_finite(camera.target.y, "camera.target.y")
	debug_assert_finite(camera.zoom, "camera.zoom")
	debug_assert_finite(camera.rotation, "camera.rotation")
}

// camera_begin applies the camera transform to later draws until camera_end.
camera_begin :: proc(camera: Camera) {
	k2.set_camera(_camera_as_k2(camera))
}

// camera_end clears the camera transform. Later draws use screen space.
camera_end :: proc() {
	k2.set_camera(nil)
}

// camera_move moves the target by move_x and move_y world units per second.
// It scales the step by delta_time and zoom, and rotates it with the camera.
// It returns early when both axes are zero.
camera_move :: proc(camera: ^Camera, move_x: f32, move_y: f32, delta_time: f32) {
	if move_x == 0 && move_y == 0 {
		return
	}

	physical_zoom := camera.zoom * camera.camera_scale
	move_delta := camera.move_speed * delta_time / physical_zoom
	_camera_apply_target_movement(camera, {move_x * move_delta, move_y * move_delta})
}

// camera_rotate turns the camera by rotation_speed * delta_time * direction radians.
// It returns early when direction is zero.
camera_rotate :: proc(camera: ^Camera, direction: f32, delta_time: f32) {
	if direction == 0 {
		return
	}
	_camera_apply_rotation(camera, camera.rotation_speed * delta_time * direction)
}

// camera_zoom_step changes zoom by zoom_delta * direction.
// The result is clamped to min_zoom and max_zoom.
camera_zoom_step :: proc(camera: ^Camera, direction: f32) {
	_camera_apply_zoom(camera, camera.zoom_delta * direction)
}

// camera_reset restores target, rotation, and zoom to their defaults.
// It also applies the current window scale and centers offset on the physical screen.
camera_reset :: proc(camera: ^Camera) {
	_camera_apply_reset(camera, window_get_scale(), screen_get_physical_size())
}

// camera_shake starts a shake that decays to zero over duration seconds.
// strength is the peak offset in world units. A duration or strength of zero
// starts no shake. The offset uses a sine and cosine wave, so it needs no
// random state. Call camera_update every frame to advance the decay.
camera_shake :: proc(camera: ^Camera, strength: f32, duration: f32) {
	if duration <= 0 || strength <= 0 {
		return
	}
	camera.shake_strength = strength
	camera.shake_duration = duration
	camera.shake_elapsed = 0
	_camera_apply_shake(camera, 0)
}

// camera_visible_half_extents returns half the width and height of the visible world area.
// It divides screen_size by zoom, adds visibility_padding, and expands the box to cover rotation.
// Pass a logical screen size such as `screen_get_size`, not the physical size.
camera_visible_half_extents :: proc(camera: Camera, screen_size: Vec2) -> Vec2 {
	visible_size := screen_size / camera.zoom
	half_width := visible_size.x / 2 + camera.visibility_padding
	half_height := visible_size.y / 2 + camera.visibility_padding

	cos_rotation := abs(math.cos_f32(camera.rotation))
	sin_rotation := abs(math.sin_f32(camera.rotation))
	return {
		half_width * cos_rotation + half_height * sin_rotation,
		half_width * sin_rotation + half_height * cos_rotation,
	}
}

// camera_visible_tile_range returns the inclusive tile range that covers the padded visible area.
// Both ends are rounded down to whole tiles. The range includes tile_max.
camera_visible_tile_range :: proc(
	camera: Camera,
	screen_size: Vec2,
	tile_size: int,
) -> (
	tile_min: Tile_Position,
	tile_max: Tile_Position,
) {
	half_extents := camera_visible_half_extents(camera, screen_size)

	left := camera.target.x - half_extents.x
	top := camera.target.y - half_extents.y
	right := camera.target.x + half_extents.x
	bottom := camera.target.y + half_extents.y

	tile_min.x = int(math.floor_f32(left / f32(tile_size)))
	tile_min.y = int(math.floor_f32(top / f32(tile_size)))
	tile_max.x = int(math.floor_f32(right / f32(tile_size)))
	tile_max.y = int(math.floor_f32(bottom / f32(tile_size)))
	return tile_min, tile_max
}

// camera_is_target_visible reports whether target lies inside the padded visible area.
// Rotation is taken into account.
camera_is_target_visible :: proc(camera: Camera, target: Vec2, screen_size: Vec2) -> bool {
	half_extents := camera_visible_half_extents(camera, screen_size)

	return(
		target.x >= camera.target.x - half_extents.x &&
		target.x <= camera.target.x + half_extents.x &&
		target.y >= camera.target.y - half_extents.y &&
		target.y <= camera.target.y + half_extents.y \
	)
}

// camera_world_to_screen converts a world point to physical screen pixels.
// It applies target, offset, rotation, zoom, and camera_scale. Mouse input is
// logical, so divide the result by `window_get_scale` to compare with it.
camera_world_to_screen :: proc(camera: Camera, world_pos: Vec2) -> Vec2 {
	return k2.camera_to_screen(world_pos, _camera_as_k2(camera))
}

// camera_screen_to_world converts a physical screen pixel to world coordinates.
// It is the inverse of camera_world_to_screen. Multiply a logical mouse position
// by `window_get_scale` before the call.
camera_screen_to_world :: proc(camera: Camera, screen_pos: Vec2) -> Vec2 {
	return k2.screen_to_camera(screen_pos, _camera_as_k2(camera))
}

// camera_follow makes the camera ease toward target, zoom, and rotation at camera.follow_speed.
// It switches the camera to Follow mode. The default arguments use DEFAULT_CAMERA.default_zoom and
// DEFAULT_CAMERA.default_rotation, not the camera's own default fields.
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

// camera_go_to animates target, zoom, and rotation to new values over duration seconds.
// It switches the camera to GoTo mode. ease selects the interpolation curve.
// The default arguments use DEFAULT_CAMERA.default_zoom and DEFAULT_CAMERA.default_rotation.
// After the animation ends, the camera stays in GoTo mode at the end values.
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
