package engine

import k2 "../vendor/karl2d"

// Audio_Stream plays from disk while it reads new data. It tracks its settings,
// because karl2d has no getters for them. Call audio_stream_update every frame.
Audio_Stream :: struct {
	handle: k2.Audio_Stream,
	volume: f32,
	pan:    f32,
	pitch:  f32,
	loop:   bool,
	bus:    Audio_Bus,
}

// Audio_Stream_None is the zero stream. It has no handle.
Audio_Stream_None :: Audio_Stream{}

// A stream reads from disk while it plays, so it cannot be pre-read like a
// clip. Open the file first to report a missing file separately from bad data.
@(require_results)
audio_stream_load_from_file :: proc(filename: string) -> (stream: Audio_Stream, err: Asset_Error) {
	if file_err, file_ok := _audio_stream_check_file(filename); !file_ok {
		return Audio_Stream_None, file_err
	}

	loaded, ok := k2.load_audio_stream_from_file(filename)
	if !ok {
		return Audio_Stream_None, Asset_Error{kind = .Invalid_Data, path = filename}
	}
	return _audio_stream_from_handle(loaded), {}
}

// audio_stream_load_from_bytes opens a stream from encoded bytes. The bytes are
// not copied and must stay valid while the stream plays.
@(require_results)
audio_stream_load_from_bytes :: proc(bytes: []u8) -> (stream: Audio_Stream, err: Asset_Error) {
	loaded, ok := k2.load_audio_stream_from_bytes(bytes)
	if !ok {
		return Audio_Stream_None, Asset_Error{kind = .Invalid_Data}
	}
	return _audio_stream_from_handle(loaded), {}
}

@(private)
_audio_stream_from_handle :: proc(handle: k2.Audio_Stream) -> Audio_Stream {
	return {handle = handle, volume = 1, pan = 0, pitch = 1, loop = false, bus = AUDIO_BUS_MASTER}
}

// audio_stream_destroy closes the stream file handle. Bytes passed to
// audio_stream_load_from_bytes stay owned by the caller.
audio_stream_destroy :: proc(stream: Audio_Stream) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	k2.destroy_audio_stream(stream.handle)
}

// audio_stream_update reads the next chunk from disk. Call it every frame while
// the stream plays.
audio_stream_update :: proc(stream: Audio_Stream) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	k2.update_audio_stream(stream.handle)
}

// audio_stream_play starts the stream and restarts it if it already plays.
audio_stream_play :: proc(stream: Audio_Stream) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	k2.play_audio_stream(stream.handle)
}

// audio_stream_stop stops the stream and resets its position.
audio_stream_stop :: proc(stream: Audio_Stream) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	k2.stop_audio_stream(stream.handle)
}

// audio_stream_pause pauses the stream and keeps its position.
audio_stream_pause :: proc(stream: Audio_Stream) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	k2.pause_audio_stream(stream.handle)
}

// audio_stream_is_playing returns true when the stream plays.
audio_stream_is_playing :: proc(stream: Audio_Stream) -> bool {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return false
	}
	return k2.audio_stream_is_playing(stream.handle)
}

// audio_stream_is_paused returns true when the stream is paused.
audio_stream_is_paused :: proc(stream: Audio_Stream) -> bool {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return false
	}
	return k2.audio_stream_is_paused(stream.handle)
}

// audio_stream_set_volume sets the stream volume from 0 to 1 and stores the
// clamped value.
audio_stream_set_volume :: proc(stream: ^Audio_Stream, volume: f32) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	stream.volume = clamp(volume, 0, 1)
	k2.set_audio_stream_volume(stream.handle, stream.volume)
}

// audio_stream_get_volume returns the volume last set on the stream.
audio_stream_get_volume :: proc(stream: Audio_Stream) -> f32 {
	return stream.volume
}

// audio_stream_set_pan sets the stream pan from -1 (left) to 1 (right) and
// stores the clamped value.
audio_stream_set_pan :: proc(stream: ^Audio_Stream, pan: f32) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	stream.pan = clamp(pan, -1, 1)
	k2.set_audio_stream_pan(stream.handle, stream.pan)
}

// audio_stream_get_pan returns the pan last set on the stream.
audio_stream_get_pan :: proc(stream: Audio_Stream) -> f32 {
	return stream.pan
}

// audio_stream_set_pitch sets the playback pitch and stores the value.
audio_stream_set_pitch :: proc(stream: ^Audio_Stream, pitch: f32) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	stream.pitch = max(pitch, 0.01)
	k2.set_audio_stream_pitch(stream.handle, stream.pitch)
}

// audio_stream_get_pitch returns the pitch last set on the stream.
audio_stream_get_pitch :: proc(stream: Audio_Stream) -> f32 {
	return stream.pitch
}

// audio_stream_set_loop enables or disables looping and stores the value.
audio_stream_set_loop :: proc(stream: ^Audio_Stream, loop: bool) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	stream.loop = loop
	k2.set_audio_stream_loop(stream.handle, loop)
}

// audio_stream_get_loop returns the loop setting last set on the stream.
audio_stream_get_loop :: proc(stream: Audio_Stream) -> bool {
	return stream.loop
}

// audio_stream_set_bus routes the stream into `bus` and stores the routing
// target.
audio_stream_set_bus :: proc(stream: ^Audio_Stream, bus: Audio_Bus) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	stream.bus = bus
	k2.set_audio_stream_bus(stream.handle, bus.handle)
}

// audio_stream_get_bus returns the bus stored by audio_stream_set_bus.
audio_stream_get_bus :: proc(stream: Audio_Stream) -> Audio_Bus {
	return stream.bus
}

// audio_stream_set_time seeks to `seconds` in the stream.
audio_stream_set_time :: proc(stream: ^Audio_Stream, seconds: f32) {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return
	}
	k2.set_audio_stream_time(stream.handle, seconds)
}

// audio_stream_get_time returns the current playback position in seconds.
audio_stream_get_time :: proc(stream: Audio_Stream) -> f32 {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return 0
	}
	return k2.get_audio_stream_time(stream.handle)
}

// audio_stream_get_duration returns the stream length in seconds.
audio_stream_get_duration :: proc(stream: Audio_Stream) -> f32 {
	if stream.handle == k2.AUDIO_STREAM_NONE {
		return 0
	}
	return k2.get_audio_stream_duration(stream.handle)
}
