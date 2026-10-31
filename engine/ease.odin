package engine

// ease_in_cubic starts slowly and ends fast. Pass a progress value from 0 to 1.
ease_in_cubic :: proc(t: f32) -> f32 {
	return t * t * t
}

// ease_out_cubic starts fast and ends slowly. Pass a progress value from 0 to 1.
ease_out_cubic :: proc(t: f32) -> f32 {
	inverse := 1 - t
	return 1 - inverse * inverse * inverse
}

// ease_in_out_cubic starts slowly, speeds up in the middle, and ends slowly.
// Pass a progress value from 0 to 1.
ease_in_out_cubic :: proc(t: f32) -> f32 {
	if t < 0.5 {
		return 4 * t * t * t
	}
	inverse := -2 * t + 2
	return 1 - inverse * inverse * inverse / 2
}

// ease_out_back overshoots the end value, then settles at 1. Pass a progress
// value from 0 to 1.
ease_out_back :: proc(t: f32) -> f32 {
	overshoot :: 1.70158
	shifted := t - 1
	return 1 + (overshoot + 1) * shifted * shifted * shifted + overshoot * shifted * shifted
}
