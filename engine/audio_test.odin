#+build !js
package engine

import "../vendor/karl2d"
import "core:testing"

@(test)
audio_fade_to_midpoint_is_half_volume :: proc(t: ^testing.T) {
	// Given a fade from full volume to silence over one second
	fade: Audio_Fade
	audio_fade_to(&fade, 1, 0, 1)

	// When half of the duration passes
	volume := audio_fade_update(&fade, 0.5)

	// Then
	testing.expect_value(t, volume, f32(0.5))
	testing.expect_value(t, fade.active, true)
}

@(test)
audio_fade_to_end_reaches_target_and_stops :: proc(t: ^testing.T) {
	// Given
	fade: Audio_Fade
	audio_fade_to(&fade, 1, 0, 1)

	// When the full duration passes
	volume := audio_fade_update(&fade, 1)

	// Then
	testing.expect_value(t, volume, f32(0))
	testing.expect_value(t, fade.active, false)
}

@(test)
audio_fade_out_starts_from_the_given_volume :: proc(t: ^testing.T) {
	// Given a fade out that starts at 0.8
	fade: Audio_Fade
	audio_fade_out(&fade, 0.8, 2)

	// When a quarter of the duration passes
	volume := audio_fade_update(&fade, 0.5)

	// Then
	testing.expect_value(t, volume, f32(0.6))
}

@(test)
audio_fade_to_same_volume_jumps_at_once :: proc(t: ^testing.T) {
	// Given a fade with equal start and target
	fade: Audio_Fade

	// When
	audio_fade_to(&fade, 0.5, 0.5, 1)

	// Then
	testing.expect_value(t, fade.active, false)
	testing.expect_value(t, fade.volume, f32(0.5))
}

@(test)
audio_fade_to_zero_duration_jumps_at_once :: proc(t: ^testing.T) {
	// Given a fade with no duration
	fade: Audio_Fade

	// When
	audio_fade_to(&fade, 1, 0, 0)

	// Then
	testing.expect_value(t, fade.active, false)
	testing.expect_value(t, fade.volume, f32(0))
}

@(test)
audio_fade_update_when_inactive_keeps_the_last_volume :: proc(t: ^testing.T) {
	// Given an inactive fade with a stored volume
	fade := Audio_Fade {
		active = false,
		volume = 0.25,
	}

	// When
	volume := audio_fade_update(&fade, 1)

	// Then
	testing.expect_value(t, volume, f32(0.25))
}

@(test)
audio_fade_to_clamps_volumes :: proc(t: ^testing.T) {
	// Given out of range volumes
	fade: Audio_Fade

	// When
	audio_fade_to(&fade, 2, -1, 1)

	// Then
	testing.expect_value(t, fade.from, f32(1))
	testing.expect_value(t, fade.to, f32(0))
}

@(test)
audio_bus_master_is_full_volume_and_centered :: proc(t: ^testing.T) {
	// Given/When
	bus := AUDIO_BUS_MASTER

	// Then
	testing.expect_value(t, audio_bus_get_volume(bus), f32(1))
	testing.expect_value(t, audio_bus_get_pan(bus), f32(0))
}

@(test)
audio_stream_defaults_are_audible_and_unrouted :: proc(t: ^testing.T) {
	// Given a handle from karl2d
	handle: karl2d.Audio_Stream

	// When wrapped by the engine
	stream := _audio_stream_from_handle(handle)

	// Then the tracked settings match the karl2d defaults
	testing.expect_value(t, audio_stream_get_volume(stream), f32(1))
	testing.expect_value(t, audio_stream_get_pan(stream), f32(0))
	testing.expect_value(t, audio_stream_get_pitch(stream), f32(1))
	testing.expect_value(t, audio_stream_get_loop(stream), false)
	testing.expect_value(t, audio_stream_get_bus(stream), AUDIO_BUS_MASTER)
}

@(test)
audio_sound_none_has_no_handle_and_owns_no_clip :: proc(t: ^testing.T) {
	// Given/When
	sound := Audio_Sound_None

	// Then
	testing.expect_value(t, sound.handle, karl2d.SOUND_NONE)
	testing.expect_value(t, sound.owns_clip, false)
}

@(test)
audio_sound_getters_return_the_tracked_settings :: proc(t: ^testing.T) {
	// Given a sound value with tracked settings
	sound := Audio_Sound {
		volume = 0.4,
		pan    = -0.5,
		pitch  = 1.5,
		loop   = true,
		bus    = AUDIO_BUS_MASTER,
	}

	// When/Then
	testing.expect_value(t, audio_sound_get_volume(sound), f32(0.4))
	testing.expect_value(t, audio_sound_get_pan(sound), f32(-0.5))
	testing.expect_value(t, audio_sound_get_pitch(sound), f32(1.5))
	testing.expect_value(t, audio_sound_get_loop(sound), true)
	testing.expect_value(t, audio_sound_get_bus(sound), AUDIO_BUS_MASTER)
}

@(test)
audio_stream_getters_return_the_tracked_settings :: proc(t: ^testing.T) {
	// Given a stream value with tracked settings
	stream := Audio_Stream {
		volume = 0.6,
		pan    = 0.25,
		pitch  = 0.75,
		loop   = true,
		bus    = AUDIO_BUS_MASTER,
	}

	// When/Then
	testing.expect_value(t, audio_stream_get_volume(stream), f32(0.6))
	testing.expect_value(t, audio_stream_get_pan(stream), f32(0.25))
	testing.expect_value(t, audio_stream_get_pitch(stream), f32(0.75))
	testing.expect_value(t, audio_stream_get_loop(stream), true)
	testing.expect_value(t, audio_stream_get_bus(stream), AUDIO_BUS_MASTER)
}

@(test)
audio_stream_none_wrappers_are_no_ops :: proc(t: ^testing.T) {
	// Given the zero stream
	stream := Audio_Stream_None

	// When every wrapper runs
	audio_stream_update(stream)
	audio_stream_play(stream)
	audio_stream_pause(stream)
	audio_stream_stop(stream)
	audio_stream_destroy(stream)
	audio_stream_set_time(&stream, 1)
	audio_stream_set_bus(&stream, AUDIO_BUS_MASTER)

	// Then the queries report a silent stream and nothing reached karl2d
	testing.expect_value(t, audio_stream_is_playing(stream), false)
	testing.expect_value(t, audio_stream_is_paused(stream), false)
	testing.expect_value(t, audio_stream_get_time(stream), f32(0))
	testing.expect_value(t, audio_stream_get_duration(stream), f32(0))
}
