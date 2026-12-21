package game

import "../../engine"

// Shared gamepad controls for the example scenes. Every read uses the Gameplay
// layer, so a focused UI menu still owns input.
//
// Use the left stick or D-pad for movement and cursors. South face (A) confirms
// or uses the main action, East face (B) cancels or clears, West face (X) is a
// secondary action, North face (Y) is an alternate action, shoulders switch
// tools or restart, triggers zoom or accelerate, and Start pauses through the
// shell.

// EXAMPLE_GAMEPAD_DEADZONE is the stick threshold for gameplay movement and
// cursor steps.
EXAMPLE_GAMEPAD_DEADZONE :: 0.35
// EXAMPLE_GAMEPAD_REPEAT_DELAY is how long a held direction waits before it
// repeats for cursor and tile movement.
EXAMPLE_GAMEPAD_REPEAT_DELAY :: 0.35
// EXAMPLE_GAMEPAD_REPEAT_RATE is the time between repeated direction steps.
EXAMPLE_GAMEPAD_REPEAT_RATE :: 0.10

// Example_Gamepad_Nav tracks a held discrete direction for cursor and tile
// movement. A zero value starts with no direction held.
Example_Gamepad_Nav :: struct {
	dx, dy: i32,
	timer:  f32,
}

// example_gamepad_axis returns the strongest value of one axis across connected
// gamepads. A blocked Gameplay layer returns 0.
example_gamepad_axis :: proc(input: ^engine.Input_Manager, axis: engine.Gamepad_Axis) -> f32 {
	best: f32
	for pad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		value := engine.gamepad_get_axis(input, .Gameplay, pad, axis, EXAMPLE_GAMEPAD_DEADZONE)
		if abs(value) > abs(best) {
			best = value
		}
	}
	return best
}

// example_gamepad_button_held reports whether a button is held on any gamepad.
example_gamepad_button_held :: proc(
	input: ^engine.Input_Manager,
	button: engine.Gamepad_Button,
) -> bool {
	for pad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if engine.gamepad_button_is_held(input, .Gameplay, pad, button) {
			return true
		}
	}
	return false
}

// example_gamepad_button_went_down reports whether a button went down this
// frame on any gamepad.
example_gamepad_button_went_down :: proc(
	input: ^engine.Input_Manager,
	button: engine.Gamepad_Button,
) -> bool {
	for pad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if engine.gamepad_button_went_down(input, .Gameplay, pad, button) {
			return true
		}
	}
	return false
}

// example_gamepad_button_went_up reports whether a button went up this frame on
// any gamepad.
example_gamepad_button_went_up :: proc(
	input: ^engine.Input_Manager,
	button: engine.Gamepad_Button,
) -> bool {
	for pad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if engine.gamepad_button_went_up(input, .Gameplay, pad, button) {
			return true
		}
	}
	return false
}

// example_gamepad_move returns a movement vector from the left stick and D-pad.
// The result is clamped to length 1 so diagonal input is not faster.
example_gamepad_move :: proc(input: ^engine.Input_Manager) -> engine.Vec2 {
	move := engine.Vec2 {
		example_gamepad_axis(input, .Left_Stick_X),
		example_gamepad_axis(input, .Left_Stick_Y),
	}
	if example_gamepad_button_held(input, .Left_Face_Left) {move.x -= 1}
	if example_gamepad_button_held(input, .Left_Face_Right) {move.x += 1}
	if example_gamepad_button_held(input, .Left_Face_Up) {move.y -= 1}
	if example_gamepad_button_held(input, .Left_Face_Down) {move.y += 1}
	if engine.vec_length_squared(move) > 1 {
		move = engine.vec_normalize(move)
	}
	return move
}

// example_gamepad_dpad_held_direction returns one cardinal step from the
// D-pad only. Use it when the left stick controls the camera or a cursor.
example_gamepad_dpad_held_direction :: proc(input: ^engine.Input_Manager) -> (dx, dy: i32) {
	raw_x, raw_y: f32
	if example_gamepad_button_held(input, .Left_Face_Left) {raw_x -= 1}
	if example_gamepad_button_held(input, .Left_Face_Right) {raw_x += 1}
	if example_gamepad_button_held(input, .Left_Face_Up) {raw_y -= 1}
	if example_gamepad_button_held(input, .Left_Face_Down) {raw_y += 1}
	return _example_gamepad_cardinal(raw_x, raw_y)
}

// example_gamepad_held_direction returns one cardinal step from the D-pad or
// left stick. The larger axis wins when both axes are active.
example_gamepad_held_direction :: proc(input: ^engine.Input_Manager) -> (dx, dy: i32) {
	if dx, dy = example_gamepad_dpad_held_direction(input); dx != 0 || dy != 0 {
		return dx, dy
	}
	raw_x := example_gamepad_axis(input, .Left_Stick_X)
	raw_y := example_gamepad_axis(input, .Left_Stick_Y)
	return _example_gamepad_cardinal(raw_x, raw_y)
}

// example_gamepad_nav_update turns a held direction into one step on a fresh
// direction and repeated steps after the delay. Call it once per update frame.
example_gamepad_nav_update :: proc(
	nav: ^Example_Gamepad_Nav,
	input: ^engine.Input_Manager,
	delta_time: f32,
) -> (
	dx: i32,
	dy: i32,
) {
	held_dx, held_dy := example_gamepad_held_direction(input)
	return example_gamepad_nav_update_direction(nav, held_dx, held_dy, delta_time)
}

// example_gamepad_nav_update_direction is example_gamepad_nav_update with a
// caller-supplied held direction. It lets a scene reserve the left stick for
// camera movement while the D-pad moves a cursor.
example_gamepad_nav_update_direction :: proc(
	nav: ^Example_Gamepad_Nav,
	held_dx: i32,
	held_dy: i32,
	delta_time: f32,
) -> (
	dx: i32,
	dy: i32,
) {
	if held_dx == 0 && held_dy == 0 {
		nav^ = {}
		return 0, 0
	}
	if held_dx != nav.dx || held_dy != nav.dy {
		nav.dx = held_dx
		nav.dy = held_dy
		nav.timer = EXAMPLE_GAMEPAD_REPEAT_DELAY
		return held_dx, held_dy
	}
	nav.timer -= delta_time
	if nav.timer <= 0 {
		nav.timer = EXAMPLE_GAMEPAD_REPEAT_RATE
		return held_dx, held_dy
	}
	return 0, 0
}

@(private)
_example_gamepad_cardinal :: proc(x, y: f32) -> (dx, dy: i32) {
	if x == 0 && y == 0 {
		return 0, 0
	}
	if abs(x) >= abs(y) {
		return x > 0 ? 1 : -1, 0
	}
	return 0, y > 0 ? 1 : -1
}
