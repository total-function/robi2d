package engine

import k2 "../vendor/karl2d"

Audio_Stream :: k2.Audio_Stream
Audio_Stream_None :: k2.AUDIO_STREAM_NONE

audio_stream_load_from_file :: proc(filename: string) -> Audio_Stream {
	return k2.load_audio_stream_from_file(filename)
}

audio_stream_load_from_bytes :: proc(bytes: []u8) -> Audio_Stream {
	return k2.load_audio_stream_from_bytes(bytes)
}

audio_stream_destroy :: proc(stream: Audio_Stream) {
	k2.destroy_audio_stream(stream)
}

audio_stream_update :: proc(stream: Audio_Stream) {
	k2.update_audio_stream(stream)
}

audio_stream_play :: proc(stream: Audio_Stream) {
	k2.play_audio_stream(stream)
}

audio_stream_stop :: proc(stream: Audio_Stream) {
	k2.stop_audio_stream(stream)
}

audio_stream_pause :: proc(stream: Audio_Stream) {
	k2.pause_audio_stream(stream)
}

audio_stream_set_volume :: proc(stream: Audio_Stream, volume: f32) {
	k2.set_audio_stream_volume(stream, volume)
}

audio_stream_set_pan :: proc(stream: Audio_Stream, pan: f32) {
	k2.set_audio_stream_pan(stream, pan)
}

audio_stream_set_pitch :: proc(stream: Audio_Stream, pitch: f32) {
	k2.set_audio_stream_pitch(stream, pitch)
}

audio_stream_set_loop :: proc(stream: Audio_Stream, loop: bool) {
	k2.set_audio_stream_loop(stream, loop)
}
