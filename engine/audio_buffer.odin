package engine

import k2 "../vendor/karl2d"

Audio_Buffer :: k2.Audio_Buffer
Audio_Buffer_None :: k2.AUDIO_BUFFER_NONE

Audio_Buffer_Audio_Channels :: k2.Audio_Channels

Audio_Buffer_Raw_Sound_Format :: k2.Raw_Sound_Format

audio_buffer_load_from_file :: proc(filename: string) -> Audio_Buffer {
	return k2.load_audio_buffer_from_file(filename)
}

audio_buffer_load_from_bytes :: proc(bytes: []u8) -> Audio_Buffer {
	return k2.load_audio_buffer_from_bytes(bytes)
}

audio_buffer_load_from_bytes_raw :: proc(
	bytes: []u8,
	format: Audio_Buffer_Raw_Sound_Format,
	sample_rate: int,
	channels: Audio_Buffer_Audio_Channels,
) -> Audio_Buffer {
	return k2.load_audio_buffer_from_bytes_raw(bytes, format, sample_rate, channels)
}

audio_buffer_destroy :: proc(audio_buffer: Audio_Buffer) {
	k2.destroy_audio_buffer(audio_buffer)
}