package engine

// Fade is a full-screen color fade. The alpha values run from 0 (clear) to 1
// (opaque). The caller owns the value, calls fade_update each frame, and calls
// fade_draw after camera_end and before the UI render.
Fade :: struct {
	// color is the fill color. Only its alpha channel is scaled by the fade.
	color:      Color,
	// from_alpha is the starting opacity from 0 to 1.
	from_alpha: f32,
	// to_alpha is the ending opacity from 0 to 1.
	to_alpha:   f32,
	// duration is the fade length in seconds.
	duration:   f32,
	// elapsed is the time already spent in the fade in seconds.
	elapsed:    f32,
	// finished is true when the fade reached its end value.
	finished:   bool,
}

// fade_start sets up a fade of color from from_alpha to to_alpha over duration
// seconds. The alphas are clamped to 0 to 1. A zero duration, or equal alphas,
// jumps to the end value at once.
fade_start :: proc(fade: ^Fade, color: Color, from_alpha: f32, to_alpha: f32, duration: f32) {
	fade.color = color
	fade.from_alpha = clamp(from_alpha, 0, 1)
	fade.to_alpha = clamp(to_alpha, 0, 1)
	fade.duration = max(duration, 0)
	fade.elapsed = 0
	fade.finished = fade.duration <= 0 || fade.from_alpha == fade.to_alpha
	if fade.finished {
		fade.elapsed = fade.duration
	}
}

// fade_update advances the fade by delta_time seconds and marks it finished at
// the end. A negative or zero delta time changes nothing.
fade_update :: proc(fade: ^Fade, delta_time: f32) {
	if fade.finished || delta_time <= 0 {
		return
	}
	fade.elapsed = min(fade.elapsed + delta_time, fade.duration)
	if fade.elapsed >= fade.duration {
		fade.finished = true
	}
}

// fade_alpha returns the current opacity from 0 to 1. It returns the end value
// when the duration is zero, so the result is always finite.
fade_alpha :: proc(fade: Fade) -> f32 {
	if fade.duration <= 0 {
		return fade.to_alpha
	}
	progress := clamp(fade.elapsed / fade.duration, 0, 1)
	return fade.from_alpha + (fade.to_alpha - fade.from_alpha) * progress
}

// fade_finished reports whether the fade reached its end value.
fade_finished :: proc(fade: Fade) -> bool {
	return fade.finished
}

// fade_draw fills the whole frame with the fade color at the current alpha.
// It draws in physical screen pixels, so call it after camera_end and before
// the UI render. An alpha of zero draws nothing.
fade_draw :: proc(fade: Fade) {
	alpha := fade_alpha(fade)
	if alpha <= 0 {
		return
	}

	size := screen_get_physical_size()
	if size.x <= 0 || size.y <= 0 {
		return
	}

	color := fade.color
	color[3] = _color_channel(f32(color[3]) * alpha)
	shapes_draw_rectangle({0, 0, size.x, size.y}, color)
}
