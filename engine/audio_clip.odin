package engine

import k2 "../vendor/karl2d"

Audio_Clip :: k2.Audio_Clip
Audio_Clip_None :: k2.AUDIO_CLIP_NONE

Audio_Channels :: k2.Audio_Channels

Audio_Raw_Sound_Format :: k2.Raw_Audio_Format

audio_clip_load_from_file :: proc(filename: string) -> (clip: Audio_Clip, err: Asset_Error) {
	data, read_err := _asset_read_file(filename)
	if !asset_error_ok(read_err) {
		return Audio_Clip_None, read_err
	}
	defer delete(data, context.temp_allocator)
	return audio_clip_load_from_bytes(data)
}

audio_clip_load_from_bytes :: proc(bytes: []u8) -> (clip: Audio_Clip, err: Asset_Error) {
	loaded, ok := k2.load_audio_clip_from_bytes(bytes)
	if !ok {
		return Audio_Clip_None, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
}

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

audio_clip_destroy :: proc(clip: Audio_Clip) {
	k2.destroy_audio_clip(clip)
}
