package assetlib

import "core:math"
import "core:os"
import "core:testing"

@(test)
wav_write_float_writes_a_stereo_pcm16_header_and_samples :: proc(t: ^testing.T) {
	// Given stereo float samples
	samples := []f32{0.0, 0.5, -0.5, 1.0, -1.0, 2.0}
	directory, path := _wav_test_temp_file(t, "stereo.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	// When the samples are written
	ok, write_err := wav_write_float(path, samples, 22050, 2)
	testing.expect(t, ok, "wav_write_float failed")
	testing.expect_value(t, write_err, Wav_Write_Error.None)

	// Then the header and samples parse back
	data := _wav_test_read_file(t, path)
	if data == nil {
		return
	}
	defer delete(data, context.temp_allocator)

	if !testing.expect(t, len(data) == 44 + 12, "unexpected file size") {
		return
	}
	testing.expect(t, _wav_test_has_text(data[0:4], "RIFF"), "missing RIFF")
	testing.expect(t, _wav_test_has_text(data[8:12], "WAVE"), "missing WAVE")
	testing.expect(t, _wav_test_has_text(data[12:16], "fmt "), "missing fmt chunk")
	testing.expect(t, _wav_test_has_text(data[36:40], "data"), "missing data chunk")

	testing.expect_value(t, _wav_test_u32le(data, 4), u32(48))
	testing.expect_value(t, _wav_test_u16le(data, 20), u16(1))
	testing.expect_value(t, _wav_test_u16le(data, 22), u16(2))
	testing.expect_value(t, _wav_test_u32le(data, 24), u32(22050))
	testing.expect_value(t, _wav_test_u32le(data, 28), u32(88200))
	testing.expect_value(t, _wav_test_u16le(data, 32), u16(4))
	testing.expect_value(t, _wav_test_u16le(data, 34), u16(16))
	testing.expect_value(t, _wav_test_u32le(data, 40), u32(12))

	testing.expect_value(t, _wav_test_i16le(data, 44), i16(0))
	testing.expect_value(t, _wav_test_i16le(data, 46), i16(16383))
	testing.expect_value(t, _wav_test_i16le(data, 48), i16(-16383))
	testing.expect_value(t, _wav_test_i16le(data, 50), i16(32767))
	testing.expect_value(t, _wav_test_i16le(data, 52), i16(-32767))
	testing.expect_value(t, _wav_test_i16le(data, 54), i16(32767))
}

@(test)
wav_write_i16_writes_a_mono_pcm16_header_and_samples :: proc(t: ^testing.T) {
	// Given mono signed samples
	samples := []i16{-32768, -1, 0, 1, 32767}
	directory, path := _wav_test_temp_file(t, "mono.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	// When the samples are written
	ok, write_err := wav_write_i16(path, samples, 44100, 1)
	testing.expect(t, ok, "wav_write_i16 failed")
	testing.expect_value(t, write_err, Wav_Write_Error.None)

	// Then the header and samples parse back
	data := _wav_test_read_file(t, path)
	if data == nil {
		return
	}
	defer delete(data, context.temp_allocator)

	testing.expect_value(t, _wav_test_u32le(data, 4), u32(46))
	testing.expect_value(t, _wav_test_u16le(data, 22), u16(1))
	testing.expect_value(t, _wav_test_u32le(data, 24), u32(44100))
	testing.expect_value(t, _wav_test_u32le(data, 28), u32(88200))
	testing.expect_value(t, _wav_test_u16le(data, 32), u16(2))
	testing.expect_value(t, _wav_test_u32le(data, 40), u32(10))

	testing.expect_value(t, _wav_test_i16le(data, 44), i16(-32768))
	testing.expect_value(t, _wav_test_i16le(data, 46), i16(-1))
	testing.expect_value(t, _wav_test_i16le(data, 48), i16(0))
	testing.expect_value(t, _wav_test_i16le(data, 50), i16(1))
	testing.expect_value(t, _wav_test_i16le(data, 52), i16(32767))
}

@(test)
wav_write_rejects_bad_channel_counts :: proc(t: ^testing.T) {
	// Given a path and two samples
	directory, path := _wav_test_temp_file(t, "bad_channel.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	// When the channel count is invalid
	ok, write_err := wav_write_float(path, []f32{0.0, 0.5}, 22050, 3)

	// Then the write fails before it touches the file
	testing.expect(t, !ok)
	testing.expect_value(t, write_err, Wav_Write_Error.Invalid_Channels)
	testing.expect(t, !os.exists(path))
}

@(test)
wav_write_rejects_an_invalid_sample_rate :: proc(t: ^testing.T) {
	// Given a path and a sample
	directory, path := _wav_test_temp_file(t, "bad_rate.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	// When the sample rate is zero
	ok, write_err := wav_write_float(path, []f32{0.0}, 0, 1)

	// Then the write fails and leaves no file
	testing.expect(t, !ok)
	testing.expect_value(t, write_err, Wav_Write_Error.Invalid_Sample_Rate)
	testing.expect(t, !os.exists(path))
}

@(test)
wav_write_rejects_a_partial_stereo_frame :: proc(t: ^testing.T) {
	// Given three samples for a stereo file
	directory, path := _wav_test_temp_file(t, "partial_frame.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	// When the sample count does not fill whole frames
	ok, write_err := wav_write_i16(path, []i16{1, 2, 3}, 22050, 2)

	// Then the write fails and leaves no file
	testing.expect(t, !ok)
	testing.expect_value(t, write_err, Wav_Write_Error.Invalid_Sample_Count)
	testing.expect(t, !os.exists(path))
}

@(test)
wav_write_rejects_a_non_finite_float_sample :: proc(t: ^testing.T) {
	// Given NaN and infinity samples
	directory, path := _wav_test_temp_file(t, "non_finite.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	for sample in ([]f32{math.nan_f32(), math.inf_f32(1), math.inf_f32(-1)}) {
		// When the sample is written
		ok, write_err := wav_write_float(path, []f32{0.0, sample}, 22050, 1)

		// Then the write is rejected and leaves no file
		testing.expect(t, !ok)
		testing.expect_value(t, write_err, Wav_Write_Error.Invalid_Sample)
		testing.expect(t, !os.exists(path))
	}
}

@(test)
wav_write_float_writes_a_zero_length_file :: proc(t: ^testing.T) {
	// Given no samples
	directory, path := _wav_test_temp_file(t, "empty.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	// When the empty sample list is written
	ok, write_err := wav_write_float(path, []f32{}, 22050, 1)

	// Then the file holds only a valid header
	testing.expect(t, ok, "wav_write_float failed")
	testing.expect_value(t, write_err, Wav_Write_Error.None)
	data := _wav_test_read_file(t, path)
	if data == nil {
		return
	}
	defer delete(data, context.temp_allocator)
	testing.expect_value(t, len(data), 44)
	testing.expect_value(t, _wav_test_u32le(data, 40), u32(0))
	testing.expect_value(t, _wav_test_u32le(data, 4), u32(36))
}

@(test)
wav_write_float_writes_one_mono_sample :: proc(t: ^testing.T) {
	// Given one mono sample
	directory, path := _wav_test_temp_file(t, "one_sample.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)

	// When the sample is written
	ok, write_err := wav_write_float(path, []f32{0.5}, 22050, 1)

	// Then the file holds one sample
	testing.expect(t, ok, "wav_write_float failed")
	testing.expect_value(t, write_err, Wav_Write_Error.None)
	data := _wav_test_read_file(t, path)
	if data == nil {
		return
	}
	defer delete(data, context.temp_allocator)
	testing.expect_value(t, len(data), 46)
	testing.expect_value(t, _wav_test_u32le(data, 40), u32(2))
	testing.expect_value(t, _wav_test_i16le(data, 44), i16(16383))
}

@(test)
wav_write_float_keeps_stereo_interleaving :: proc(t: ^testing.T) {
	// Given two stereo frames as left then right
	directory, path := _wav_test_temp_file(t, "interleaved.wav")
	if directory == "" || path == "" {
		return
	}
	defer os.remove_all(directory)
	samples := []f32{-1.0, 1.0, 0.0, 0.5}

	// When the samples are written
	ok, write_err := wav_write_float(path, samples, 22050, 2)

	// Then the file stores them in the same order
	testing.expect(t, ok, "wav_write_float failed")
	testing.expect_value(t, write_err, Wav_Write_Error.None)
	data := _wav_test_read_file(t, path)
	if data == nil {
		return
	}
	defer delete(data, context.temp_allocator)
	testing.expect_value(t, _wav_test_i16le(data, 44), i16(-32767))
	testing.expect_value(t, _wav_test_i16le(data, 46), i16(32767))
	testing.expect_value(t, _wav_test_i16le(data, 48), i16(0))
	testing.expect_value(t, _wav_test_i16le(data, 50), i16(16383))
}

@(private)
_wav_test_temp_file :: proc(t: ^testing.T, name: string) -> (directory: string, path: string) {
	created, directory_err := os.make_directory_temp(
		"",
		"robi2d_assetlib_wav_*",
		context.temp_allocator,
	)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return "", ""
	}
	joined, join_err := os.join_path({created, name}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the temp path") {
		return created, ""
	}
	return created, joined
}

@(private)
_wav_test_read_file :: proc(t: ^testing.T, path: string) -> []u8 {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "cannot read the WAV file") {
		return nil
	}
	return data
}

@(private)
_wav_test_has_text :: proc(data: []u8, text: string) -> bool {
	if len(data) < len(text) {
		return false
	}
	for index in 0 ..< len(text) {
		if data[index] != text[index] {
			return false
		}
	}
	return true
}

@(private)
_wav_test_u16le :: proc(data: []u8, offset: int) -> u16 {
	return u16(data[offset]) | u16(data[offset + 1]) << 8
}

@(private)
_wav_test_u32le :: proc(data: []u8, offset: int) -> u32 {
	return(
		u32(data[offset]) |
		u32(data[offset + 1]) << 8 |
		u32(data[offset + 2]) << 16 |
		u32(data[offset + 3]) << 24 \
	)
}

@(private)
_wav_test_i16le :: proc(data: []u8, offset: int) -> i16 {
	return i16(_wav_test_u16le(data, offset))
}
