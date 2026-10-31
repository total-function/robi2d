package engine

// Audio_Fade holds the state of one volume fade. The caller owns it, calls
// audio_fade_update once per frame, and applies the returned volume to a sound,
// a stream, or a bus.
Audio_Fade :: struct {
	active:   bool,
	from:     f32,
	to:       f32,
	volume:   f32,
	elapsed:  f32,
	duration: f32,
}

// audio_fade_to starts a fade from one volume to another over `duration`
// seconds. The volumes are clamped to 0 to 1. A zero duration, or equal
// volumes, jumps to the target at once.
audio_fade_to :: proc(fade: ^Audio_Fade, from: f32, to: f32, duration: f32) {
	fade.from = clamp(from, 0, 1)
	fade.to = clamp(to, 0, 1)
	fade.elapsed = 0
	fade.duration = max(duration, 0)
	fade.volume = fade.from
	fade.active = fade.duration > 0 && fade.from != fade.to
	if !fade.active {
		fade.volume = fade.to
	}
}

// audio_fade_out starts a fade from `from` to silence.
audio_fade_out :: proc(fade: ^Audio_Fade, from: f32, duration: f32) {
	audio_fade_to(fade, from, 0, duration)
}

// audio_fade_update advances the fade by `delta_time` and returns the current
// volume. It clears `active` and returns the target volume when the fade ends.
// An inactive fade returns its last volume.
audio_fade_update :: proc(fade: ^Audio_Fade, delta_time: f32) -> f32 {
	if !fade.active {
		return fade.volume
	}

	fade.elapsed += max(delta_time, 0)
	progress := fade.elapsed / fade.duration
	if progress >= 1 {
		fade.volume = fade.to
		fade.active = false
		return fade.volume
	}

	fade.volume = fade.from + (fade.to - fade.from) * progress
	return fade.volume
}
