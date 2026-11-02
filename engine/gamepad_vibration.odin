package engine

// Gamepad_Vibration holds the state of one timed gamepad vibration. The game
// owns the value, calls gamepad_vibration_update each frame, and passes the
// returned strengths to gamepad_set_vibration for its gamepad index. No global
// timer or background thread is involved.
Gamepad_Vibration :: struct {
	// active is true while the vibration still runs.
	active:   bool,
	// elapsed is the time already played, in seconds.
	elapsed:  f32,
	// duration is the full vibration length, in seconds.
	duration: f32,
	// left is the left motor strength at the start, from 0 to 1.
	left:     f32,
	// right is the right motor strength at the start, from 0 to 1.
	right:    f32,
}

// gamepad_vibration_start starts a vibration that fades to zero over
// `duration` seconds. Strengths are clamped to 0 to 1. A zero duration, or two
// zero strengths, starts no vibration. The start clears any previous vibration.
gamepad_vibration_start :: proc(
	vibration: ^Gamepad_Vibration,
	left: f32,
	right: f32,
	duration: f32,
) {
	vibration.left = clamp(left, 0, 1)
	vibration.right = clamp(right, 0, 1)
	vibration.duration = max(duration, 0)
	vibration.elapsed = 0
	vibration.active = vibration.duration > 0 && (vibration.left > 0 || vibration.right > 0)
	if !vibration.active {
		vibration.left = 0
		vibration.right = 0
	}
}

// gamepad_vibration_update advances the vibration by `delta_time` seconds and
// returns the current left and right strengths. The strengths fall in a straight
// line from the start value to zero. When the duration ends, the strengths are
// zero and the state clears. A zero or negative `delta_time` changes nothing.
gamepad_vibration_update :: proc(
	vibration: ^Gamepad_Vibration,
	delta_time: f32,
) -> (
	left: f32,
	right: f32,
) {
	if !vibration.active {
		return 0, 0
	}

	if delta_time > 0 {
		vibration.elapsed += delta_time
		if vibration.elapsed >= vibration.duration {
			vibration.active = false
			vibration.elapsed = vibration.duration
			return 0, 0
		}
	}

	remaining := 1 - vibration.elapsed / vibration.duration
	return vibration.left * remaining, vibration.right * remaining
}

// gamepad_vibration_stop clears the vibration and its strengths at once.
gamepad_vibration_stop :: proc(vibration: ^Gamepad_Vibration) {
	vibration.active = false
	vibration.elapsed = 0
	vibration.left = 0
	vibration.right = 0
}

// gamepad_vibration_is_active reports whether the vibration still runs.
gamepad_vibration_is_active :: proc(vibration: Gamepad_Vibration) -> bool {
	return vibration.active
}
