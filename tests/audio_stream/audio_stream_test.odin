package tests_audio_stream

import "core:os"
import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

// The null platform and the nil audio backend decode the stream with no window
// or sound device. This package runs from the repository root, so the fixture
// path is relative to it.
@(test)
audio_stream_load_from_bytes_reports_duration_and_time :: proc(t: ^testing.T) {
	// Given karl2d with the null platform and nil audio backend
	k2.init(64, 64, "audio stream test")
	defer k2.shutdown()

	// And the OGG fixture loaded into memory
	bytes, read_err := os.read_entire_file(
		"tests/data/audio_stream_fixture.ogg",
		context.allocator,
	)
	defer delete(bytes)
	if !testing.expect(t, read_err == nil, "cannot read the OGG fixture") {
		return
	}

	// When the bytes load as an audio stream
	stream, err := under_test.audio_stream_load_from_bytes(bytes)
	defer under_test.audio_stream_destroy(stream)

	// Then the decoder reports the fixture length
	testing.expect_value(t, err.kind, under_test.Asset_Error_Kind.None)
	testing.expect(t, under_test.asset_error_ok(err), "expected a loaded stream")
	duration := under_test.audio_stream_get_duration(stream)
	testing.expectf(t, duration > 0, "duration was %v", duration)

	// And a seek reports a non-zero stream time
	under_test.audio_stream_set_time(&stream, duration / 2)
	time := under_test.audio_stream_get_time(stream)
	testing.expectf(t, time > 0, "stream time was %v", time)
}
