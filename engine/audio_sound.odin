package engine

import k2 "../vendor/karl2d"

// Audio_Sound is a persistent playback handle for one clip. It tracks its
// settings, because karl2d has no getters for them. A sound created by the load
// functions owns its clip and destroys it in audio_sound_destroy.
Audio_Sound :: struct {
	handle:    k2.Sound,
	clip:      Audio_Clip,
	owns_clip: bool,
	volume:    f32,
	pan:       f32,
	pitch:     f32,
	loop:      bool,
	bus:       Audio_Bus,
}

// Audio_Sound_None is the zero sound. It has no handle and owns no clip.
Audio_Sound_None :: Audio_Sound{}

// audio_sound_load_from_file loads a clip from filename and creates a sound that
// owns the clip. Destroy it with audio_sound_destroy.
@(require_results)
audio_sound_load_from_file :: proc(filename: string) -> (sound: Audio_Sound, err: Asset_Error) {
	clip, clip_err := audio_clip_load_from_file(filename)
	if !asset_error_ok(clip_err) {
		return Audio_Sound_None, clip_err
	}
	return _audio_sound_from_clip(clip, filename, true, AUDIO_BUS_MASTER)
}

// audio_sound_load_from_bytes decodes encoded bytes and creates a sound that owns
// the new clip.
@(require_results)
audio_sound_load_from_bytes :: proc(bytes: []u8) -> (sound: Audio_Sound, err: Asset_Error) {
	clip, clip_err := audio_clip_load_from_bytes(bytes)
	if !asset_error_ok(clip_err) {
		return Audio_Sound_None, clip_err
	}
	return _audio_sound_from_clip(clip, "", true, AUDIO_BUS_MASTER)
}

// audio_sound_load_from_bytes_raw creates a sound from raw samples. sample_rate
// is in hertz. The sound owns the new clip.
@(require_results)
audio_sound_load_from_bytes_raw :: proc(
	bytes: []u8,
	format: Audio_Raw_Sound_Format,
	sample_rate: int,
	channels: Audio_Channels,
) -> (
	sound: Audio_Sound,
	err: Asset_Error,
) {
	clip, clip_err := audio_clip_load_from_bytes_raw(bytes, format, sample_rate, channels)
	if !asset_error_ok(clip_err) {
		return Audio_Sound_None, clip_err
	}
	return _audio_sound_from_clip(clip, "", true, AUDIO_BUS_MASTER)
}

// audio_sound_create_from_audio_clip creates a sound for a clip the caller
// owns. Destroying the sound does not destroy the clip.
@(require_results)
audio_sound_create_from_audio_clip :: proc(
	clip: Audio_Clip,
	bus: Audio_Bus = AUDIO_BUS_MASTER,
) -> (
	sound: Audio_Sound,
	err: Asset_Error,
) {
	return _audio_sound_from_clip(clip, "", false, bus)
}

@(private)
@(require_results)
_audio_sound_from_clip :: proc(
	clip: Audio_Clip,
	path: string,
	owns_clip: bool,
	bus: Audio_Bus,
) -> (
	sound: Audio_Sound,
	err: Asset_Error,
) {
	created := k2.create_sound(clip, bus = bus.handle)
	if created == k2.SOUND_NONE {
		if owns_clip {
			k2.destroy_audio_clip(clip)
		}
		return Audio_Sound_None, Asset_Error{kind = .Create_Failed, path = path}
	}
	return Audio_Sound {
		handle = created,
		clip = clip,
		owns_clip = owns_clip,
		volume = 1,
		pan = 0,
		pitch = 1,
		loop = false,
		bus = bus,
	}, {}
}

// audio_sound_destroy frees the sound handle. When the sound owns its clip,
// this also destroys the clip.
audio_sound_destroy :: proc(sound: Audio_Sound) {
	if sound.handle != k2.SOUND_NONE {
		k2.destroy_sound(sound.handle)
	}
	if sound.owns_clip {
		audio_clip_destroy(sound.clip)
	}
}

// audio_sound_play starts or resumes the sound.
audio_sound_play :: proc(sound: Audio_Sound) {
	k2.play_sound(sound.handle)
}

// audio_sound_stop stops playback and keeps the sound settings.
audio_sound_stop :: proc(sound: Audio_Sound) {
	k2.stop_sound(sound.handle)
}

// audio_sound_pause pauses playback. Call audio_sound_play to resume.
audio_sound_pause :: proc(sound: Audio_Sound) {
	k2.pause_sound(sound.handle)
}

// audio_sound_is_playing returns true when the sound plays and is not paused.
audio_sound_is_playing :: proc(sound: Audio_Sound) -> bool {
	return k2.sound_is_playing(sound.handle)
}

// audio_sound_is_paused returns true when the sound is paused.
audio_sound_is_paused :: proc(sound: Audio_Sound) -> bool {
	return k2.sound_is_paused(sound.handle)
}

// audio_sound_set_volume sets the sound volume from 0 to 1 and stores the
// clamped value.
audio_sound_set_volume :: proc(sound: ^Audio_Sound, volume: f32) {
	sound.volume = clamp(volume, 0, 1)
	k2.set_sound_volume(sound.handle, sound.volume)
}

// audio_sound_get_volume returns the volume last set on the sound.
audio_sound_get_volume :: proc(sound: Audio_Sound) -> f32 {
	return sound.volume
}

// audio_sound_set_pan sets the sound pan from -1 (left) to 1 (right) and stores
// the clamped value.
audio_sound_set_pan :: proc(sound: ^Audio_Sound, pan: f32) {
	sound.pan = clamp(pan, -1, 1)
	k2.set_sound_pan(sound.handle, sound.pan)
}

// audio_sound_get_pan returns the pan last set on the sound.
audio_sound_get_pan :: proc(sound: Audio_Sound) -> f32 {
	return sound.pan
}

// audio_sound_set_pitch sets the playback pitch. Values below 0.01 are raised
// to 0.01, which matches karl2d.
audio_sound_set_pitch :: proc(sound: ^Audio_Sound, pitch: f32) {
	sound.pitch = max(pitch, 0.01)
	k2.set_sound_pitch(sound.handle, sound.pitch)
}

// audio_sound_get_pitch returns the pitch last set on the sound.
audio_sound_get_pitch :: proc(sound: Audio_Sound) -> f32 {
	return sound.pitch
}

// audio_sound_set_loop enables or disables looping and stores the value.
audio_sound_set_loop :: proc(sound: ^Audio_Sound, loop: bool) {
	sound.loop = loop
	k2.set_sound_loop(sound.handle, loop)
}

// audio_sound_get_loop returns the loop setting last set on the sound.
audio_sound_get_loop :: proc(sound: Audio_Sound) -> bool {
	return sound.loop
}

// audio_sound_set_time seeks to `seconds` in the clip.
audio_sound_set_time :: proc(sound: ^Audio_Sound, seconds: f32) {
	k2.set_sound_time(sound.handle, seconds)
}

// audio_sound_get_time returns the current playback position in seconds.
audio_sound_get_time :: proc(sound: Audio_Sound) -> f32 {
	return k2.get_sound_time(sound.handle)
}

// audio_sound_get_duration returns the clip length in seconds.
audio_sound_get_duration :: proc(sound: Audio_Sound) -> f32 {
	return k2.get_sound_duration(sound.handle)
}

// audio_sound_set_bus routes the sound into `bus` and stores the routing
// target. The copy inside the sound is not the owner of the bus volume.
audio_sound_set_bus :: proc(sound: ^Audio_Sound, bus: Audio_Bus) {
	sound.bus = bus
	k2.set_sound_bus(sound.handle, bus.handle)
}

// audio_sound_get_bus returns the bus stored by audio_sound_set_bus.
audio_sound_get_bus :: proc(sound: Audio_Sound) -> Audio_Bus {
	return sound.bus
}

// audio_sound_count_from_clip returns how many sounds use `clip`.
audio_sound_count_from_clip :: proc(clip: Audio_Clip) -> int {
	return k2.count_sounds_from_clip(clip)
}
