package engine

import k2 "../vendor/karl2d"

Audio_Clip :: k2.Audio_Clip
Audio_Clip_None :: k2.AUDIO_CLIP_NONE

Audio_Channels :: k2.Audio_Channels

Audio_Raw_Sound_Format :: k2.Raw_Audio_Format

audio_clip_load_from_file :: proc(filename: string) -> Audio_Clip {
	return k2.load_audio_clip_from_file(filename)
}

audio_clip_load_from_bytes :: proc(bytes: []u8) -> Audio_Clip {
	return k2.load_audio_clip_from_bytes(bytes)
}

audio_clip_load_from_bytes_raw :: proc(
	bytes: []u8,
	format: Audio_Raw_Sound_Format,
	sample_rate: int,
	channels: Audio_Channels,
) -> Audio_Clip {
	return k2.load_audio_clip_from_bytes_raw(bytes, format, sample_rate, channels)
}

audio_clip_destroy :: proc(clip: Audio_Clip) {
	k2.destroy_audio_clip(clip)
}
