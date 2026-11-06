package engine

import k2 "../vendor/karl2d"

// Audio_Clip is a decoded audio clip held in memory.
Audio_Clip :: k2.Audio_Clip
// Audio_Clip_None is the zero clip. It plays nothing and owns no data.
Audio_Clip_None :: k2.AUDIO_CLIP_NONE

// Audio_Channels selects mono or stereo for raw audio.
Audio_Channels :: k2.Audio_Channels

// Audio_Raw_Sound_Format is the sample layout of raw audio bytes.
Audio_Raw_Sound_Format :: k2.Raw_Audio_Format

// audio_clip_load_from_file decodes an audio file into a clip. Destroy it with
// audio_clip_destroy.
@(require_results)
audio_clip_load_from_file :: proc(filename: string) -> (clip: Audio_Clip, err: Asset_Error) {
	data, read_err := _asset_read_file(filename)
	if !asset_error_ok(read_err) {
		return Audio_Clip_None, read_err
	}
	defer delete(data, context.temp_allocator)
	return audio_clip_load_from_bytes(data)
}

// audio_clip_load_from_bytes decodes encoded audio bytes into a clip. It does
// not keep the bytes after the call.
@(require_results)
audio_clip_load_from_bytes :: proc(bytes: []u8) -> (clip: Audio_Clip, err: Asset_Error) {
	loaded, ok := k2.load_audio_clip_from_bytes(bytes)
	if !ok {
		return Audio_Clip_None, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
}

// audio_clip_load_from_bytes_raw builds a clip from uncompressed samples.
// sample_rate is in hertz.
@(require_results)
audio_clip_load_from_bytes_raw :: proc(
	bytes: []u8,
	format: Audio_Raw_Sound_Format,
	sample_rate: int,
	channels: Audio_Channels,
) -> (
	clip: Audio_Clip,
	err: Asset_Error,
) {
	loaded, ok := k2.load_audio_clip_from_bytes_raw(bytes, format, sample_rate, channels)
	if !ok {
		return Audio_Clip_None, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
}

// audio_clip_destroy frees the clip data. Do not use the clip after this call.
audio_clip_destroy :: proc(clip: Audio_Clip) {
	k2.destroy_audio_clip(clip)
}

// audio_clip_play plays a clip once with no persistent playback state. Use a
// sound when you need to pause, seek, or loop.
audio_clip_play :: proc(
	clip: Audio_Clip,
	volume: f32 = 1,
	pan: f32 = 0,
	pitch: f32 = 1,
	bus: Audio_Bus = AUDIO_BUS_MASTER,
) {
	k2.play_audio_clip(clip, volume, pan, pitch, bus.handle)
}

// audio_clip_get_duration returns the clip length in seconds, or 0 when the
// clip is destroyed.
audio_clip_get_duration :: proc(clip: Audio_Clip) -> f32 {
	return k2.get_audio_clip_duration(clip)
}

// audio_clip_count_instances returns how many voices play this clip, including
// paused voices.
audio_clip_count_instances :: proc(clip: Audio_Clip) -> int {
	return k2.count_audio_clip_instances(clip)
}
