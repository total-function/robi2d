package engine

import "core:os"

import k2 "../vendor/karl2d"

Audio_Stream :: k2.Audio_Stream
Audio_Stream_None :: k2.AUDIO_STREAM_NONE

// A stream reads from disk while it plays, so it cannot be pre-read like a
// clip. Open the file first to report a missing file separately from bad data.
audio_stream_load_from_file :: proc(filename: string) -> (stream: Audio_Stream, err: Asset_Error) {
	file, open_err := os.open(filename)
	if open_err != nil {
		return Audio_Stream_None, _asset_error_from_os(filename, open_err)
	}
	os.close(file)

	loaded, ok := k2.load_audio_stream_from_file(filename)
	if !ok {
		return Audio_Stream_None, Asset_Error{kind = .Invalid_Data, path = filename}
	}
	return loaded, {}
}

audio_stream_load_from_bytes :: proc(bytes: []u8) -> (stream: Audio_Stream, err: Asset_Error) {
	loaded, ok := k2.load_audio_stream_from_bytes(bytes)
	if !ok {
		return Audio_Stream_None, Asset_Error{kind = .Invalid_Data}
	}
	return loaded, {}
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
