package engine

import k2 "../vendor/karl2d"

Audio_Sound :: k2.Sound
Audio_Sound_None :: k2.SOUND_NONE

// The audio clip behind the sound stays alive until karl2d shuts down. karl2d destroys a sound
// independently from its clip, and the wrapper does not keep the clip handle.
audio_sound_load_from_file :: proc(filename: string) -> (sound: Audio_Sound, err: Asset_Error) {
	clip, clip_err := audio_clip_load_from_file(filename)
	if !asset_error_ok(clip_err) {
		return Audio_Sound_None, clip_err
	}
	return _audio_sound_from_clip(clip, filename)
}

audio_sound_load_from_bytes :: proc(bytes: []u8) -> (sound: Audio_Sound, err: Asset_Error) {
	clip, clip_err := audio_clip_load_from_bytes(bytes)
	if !asset_error_ok(clip_err) {
		return Audio_Sound_None, clip_err
	}
	return _audio_sound_from_clip(clip, "")
}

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
	return _audio_sound_from_clip(clip, "")
}

audio_sound_create_from_audio_clip :: proc(
	clip: Audio_Clip,
) -> (
	sound: Audio_Sound,
	err: Asset_Error,
) {
	return _audio_sound_from_clip(clip, "")
}

@(private)
_audio_sound_from_clip :: proc(
	clip: Audio_Clip,
	path: string,
) -> (
	sound: Audio_Sound,
	err: Asset_Error,
) {
	created := k2.create_sound(clip)
	if created == Audio_Sound_None {
		return Audio_Sound_None, Asset_Error{kind = .Create_Failed, path = path}
	}
	return created, {}
}

audio_sound_destroy :: proc(sound: Audio_Sound) {
	k2.destroy_sound(sound)
}

audio_sound_play :: proc(sound: Audio_Sound) {
	k2.play_sound(sound)
}

audio_sound_stop :: proc(sound: Audio_Sound) {
	k2.stop_sound(sound)
}

audio_sound_is_playing :: proc(sound: Audio_Sound) -> bool {
	return k2.sound_is_playing(sound)
}

audio_sound_set_volume :: proc(sound: Audio_Sound, volume: f32) {
	k2.set_sound_volume(sound, volume)
}

audio_sound_set_pan :: proc(sound: Audio_Sound, pan: f32) {
	k2.set_sound_pan(sound, pan)
}

audio_sound_set_pitch :: proc(sound: Audio_Sound, pitch: f32) {
	k2.set_sound_pitch(sound, pitch)
}

audio_sound_set_loop :: proc(sound: Audio_Sound, loop: bool) {
	k2.set_sound_loop(sound, loop)
}
