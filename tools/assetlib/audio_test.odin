package assetlib

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:testing"

@(private)
_audio_test_temp_directory :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(private)
_audio_test_temp_path :: proc(t: ^testing.T, directory, name: string) -> string {
	path, join_err := os.join_path({directory, name}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the temp path") {
		return ""
	}
	return path
}

@(private)
_audio_test_read_file :: proc(t: ^testing.T, path: string) -> []u8 {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "cannot read the file") {
		return nil
	}
	return data
}

@(private)
_audio_test_has_text :: proc(data: []u8, offset: int, text: string) -> bool {
	if offset + len(text) > len(data) {
		return false
	}
	for index in 0 ..< len(text) {
		if data[offset + index] != text[index] {
			return false
		}
	}
	return true
}

@(private)
_audio_test_u16le :: proc(data: []u8, offset: int) -> u16 {
	return u16(data[offset]) | u16(data[offset + 1]) << 8
}

@(private)
_audio_test_u32le :: proc(data: []u8, offset: int) -> u32 {
	return(
		u32(data[offset]) |
		u32(data[offset + 1]) << 8 |
		u32(data[offset + 2]) << 16 |
		u32(data[offset + 3]) << 24 \
	)
}

@(private)
_audio_test_i16le :: proc(data: []u8, offset: int) -> i16 {
	return i16(_audio_test_u16le(data, offset))
}

@(private)
_audio_test_write_file :: proc(t: ^testing.T, path, text: string) -> bool {
	if !testing.expectf(
		t,
		os.write_entire_file(path, transmute([]u8)text) == nil,
		"cannot write %s",
		path,
	) {
		return false
	}
	return true
}

@(private)
_audio_test_write_tool :: proc(t: ^testing.T, directory, name, text: string) -> string {
	path := _audio_test_temp_path(t, directory, name)
	if path == "" {
		return ""
	}
	if !_audio_test_write_file(t, path, text) {
		return ""
	}
	mode := os.Permissions_Read_All + os.Permissions_Write_All + os.Permissions_Execute_All
	if !testing.expectf(t, os.chmod(path, mode) == nil, "cannot make %s executable", name) {
		return ""
	}
	return path
}

@(private)
_audio_test_valid_ogg :: proc(t: ^testing.T) -> []u8 {
	page := _audio_test_page()
	if !testing.expect_value(t, _audio_ogg_normalize(page), Audio_Error.None) {
		return nil
	}
	return page
}

@(private)
_audio_test_crc_is_valid :: proc(data: []u8, offset: int) -> bool {
	if offset + 27 > len(data) {
		return false
	}
	segment_count := int(data[offset + 26])
	table_end := offset + 27 + segment_count
	if table_end > len(data) {
		return false
	}
	body_size := 0
	for index in offset + 27 ..< table_end {
		body_size += int(data[index])
	}
	page_end := table_end + body_size
	if page_end > len(data) {
		return false
	}
	page := make([]u8, page_end - offset, context.temp_allocator)
	copy(page, data[offset:page_end])
	stored := _audio_test_u32le(page, 22)
	for index in 22 ..< 26 {
		page[index] = 0
	}
	return _audio_ogg_crc(page) == stored
}

@(private)
_audio_test_expect_no_temp_files :: proc(t: ^testing.T, path: string) {
	wav_tmp := fmt.tprintf("%s.tmp.wav", path)
	ogg_tmp := fmt.tprintf("%s.tmp.ogg", path)
	testing.expectf(t, !os.exists(wav_tmp), "%s remains", wav_tmp)
	testing.expectf(t, !os.exists(ogg_tmp), "%s remains", ogg_tmp)
}

@(private)
_audio_test_expect_ogg_failure :: proc(
	t: ^testing.T,
	directory, label, tool: string,
	expected: Audio_Error,
) {
	path := _audio_test_temp_path(t, directory, fmt.tprintf("%s.ogg", label))
	if path == "" {
		return
	}
	sentinel := []u8{'k', 'e', 'e', 'p'}
	if !testing.expect(
		t,
		os.write_entire_file(path, sentinel) == nil,
		"cannot write the old output",
	) {
		return
	}

	// When the write runs through a tool that fails
	ok, err := audio_write_ogg_file(path, []f32{0.5}, 22050, context.allocator, tool)

	// Then the error is reported and the old file is unchanged
	testing.expectf(t, !ok, "%s: the write was accepted", label)
	testing.expectf(t, err == expected, "%s: got %v", label, err)
	data := _audio_test_read_file(t, path)
	if data != nil {
		testing.expectf(t, slice.equal(data, sentinel), "%s: the old output changed", label)
	}
	_audio_test_expect_no_temp_files(t, path)
}

@(private)
_audio_test_page :: proc() -> []u8 {
	// Given one Ogg page with a zero granule, a junk serial, a junk checksum,
	// one segment of four body bytes, and room for the segment table entry.
	page := make([]u8, 32, context.temp_allocator)
	copy(page[0:4], []u8{'O', 'g', 'g', 'S'})
	page[4] = 0
	page[5] = 2
	page[14] = 0xAA
	page[15] = 0xBB
	page[16] = 0xCC
	page[17] = 0xDD
	page[18] = 1
	page[22] = 0x11
	page[23] = 0x22
	page[24] = 0x33
	page[25] = 0x44
	page[26] = 1
	page[27] = 4
	copy(page[28:32], []u8{'b', 'o', 'd', 'y'})
	return page
}

@(test)
audio_synth_sfx_renders_each_kind :: proc(t: ^testing.T) {
	// Given each effect kind and the legacy duration
	kinds := []Audio_Sfx_Kind{.Click, .Pickup, .Hit, .Explosion, .Build, .Error}
	durations := []f64{0.06, 0.12, 0.08, 0.4, 0.18, 0.16}
	testing.expect_value(t, len(kinds), len(durations))

	for kind, index in kinds {
		// When the effect is synthesized
		samples, err := audio_synth_sfx(kind, AUDIO_SAMPLE_RATE)
		testing.expectf(t, err == .None, "%v gave %v", kind, err)
		if err != .None {
			continue
		}

		// Then the buffer is non-empty, has the expected length, and is audible
		expected := int(durations[index] * f64(AUDIO_SAMPLE_RATE))
		testing.expectf(t, len(samples) > 0, "%v is empty", kind)
		testing.expectf(t, len(samples) == expected, "%v gave %d samples", kind, len(samples))
		testing.expectf(t, audio_peak(samples) > 0, "%v is silent", kind)
		delete(samples)
	}
}

@(test)
audio_synth_music_matches_the_bar_count_and_repeats :: proc(t: ^testing.T) {
	// Given one short chip track
	chords := [2]Audio_Chord {
		{root = 110.0, notes = {220.0, 261.63, 329.63}},
		{root = 87.31, notes = {174.61, 220.0, 261.63}},
	}
	spec := Audio_Music_Spec {
		path   = "shared/music/test.ogg",
		style  = "chip",
		bpm    = 120,
		bars   = 1,
		seed   = 7,
		chords = chords[:],
	}
	beat := 60.0 / f64(spec.bpm)
	bar_seconds := beat * 4
	expected := int(bar_seconds * f64(spec.bars) * f64(AUDIO_SAMPLE_RATE))

	// When the track is rendered twice
	first, first_err := audio_synth_music(spec, AUDIO_SAMPLE_RATE)
	if !testing.expect_value(t, first_err, Audio_Error.None) {
		return
	}
	defer delete(first)
	second, second_err := audio_synth_music(spec, AUDIO_SAMPLE_RATE)
	if !testing.expect_value(t, second_err, Audio_Error.None) {
		return
	}
	defer delete(second)

	// Then both runs have the expected length and identical bytes
	testing.expect_value(t, len(first), expected)
	testing.expect_value(t, len(second), expected)
	testing.expect(t, slice.equal(first, second), "the second run is not bit-identical")
	testing.expect(t, audio_peak(first) > 0, "the track is silent")
	testing.expect_value(t, audio_duration(len(first), AUDIO_SAMPLE_RATE), bar_seconds)
}

@(test)
audio_normalize_sets_the_peak_and_keeps_silence :: proc(t: ^testing.T) {
	// Given a buffer whose peak is 0.5
	samples := []f32{0.25, -0.5, 0.125}

	// When it is normalized
	audio_normalize(samples)

	// Then the peak equals the target and the shape is kept
	testing.expectf(
		t,
		math.abs(audio_peak(samples) - AUDIO_NORMALIZE_PEAK) < 1e-6,
		"peak is %v",
		audio_peak(samples),
	)
	testing.expectf(
		t,
		math.abs(f64(samples[1]) + AUDIO_NORMALIZE_PEAK) < 1e-6,
		"sample is %v",
		samples[1],
	)

	// When a custom target is used
	audio_normalize(samples, 0.2)

	// Then the peak follows the target
	testing.expectf(
		t,
		math.abs(audio_peak(samples) - 0.2) < 1e-6,
		"peak is %v",
		audio_peak(samples),
	)

	// Given a silent buffer
	silence := []f32{0, 0, 0}

	// When it is normalized
	audio_normalize(silence)

	// Then every sample stays zero
	for sample in silence {
		testing.expect_value(t, sample, f32(0))
	}
}

@(test)
audio_write_wav_file_writes_pcm16_mono :: proc(t: ^testing.T) {
	// Given two mono samples and a temp path
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_audio_wav_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path := _audio_test_temp_path(t, directory, "click.wav")
	if path == "" {
		return
	}

	// When the samples are written
	ok, err := audio_write_wav_file(path, []f32{0.5, -0.5}, 22050)
	testing.expect(t, ok, "audio_write_wav_file failed")
	testing.expect_value(t, err, Audio_Error.None)

	// Then the file is a 16-bit mono WAV at the requested rate
	data := _audio_test_read_file(t, path)
	if data == nil {
		return
	}
	testing.expect_value(t, len(data), 48)
	testing.expect(t, _audio_test_has_text(data, 0, "RIFF"), "missing RIFF")
	testing.expect(t, _audio_test_has_text(data, 8, "WAVE"), "missing WAVE")
	testing.expect(t, _audio_test_has_text(data, 12, "fmt "), "missing fmt chunk")
	testing.expect(t, _audio_test_has_text(data, 36, "data"), "missing data chunk")
	testing.expect_value(t, _audio_test_u16le(data, 20), u16(1))
	testing.expect_value(t, _audio_test_u16le(data, 22), u16(1))
	testing.expect_value(t, _audio_test_u32le(data, 24), u32(22050))
	testing.expect_value(t, _audio_test_u32le(data, 28), u32(44100))
	testing.expect_value(t, _audio_test_u16le(data, 32), u16(2))
	testing.expect_value(t, _audio_test_u16le(data, 34), u16(16))
	testing.expect_value(t, _audio_test_u32le(data, 40), u32(4))
	testing.expect_value(t, _audio_test_i16le(data, 44), i16(16383))
	testing.expect_value(t, _audio_test_i16le(data, 46), i16(-16383))
}

@(test)
audio_write_wav_file_rejects_a_bad_sample_rate :: proc(t: ^testing.T) {
	// Given a temp path and one sample
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_audio_wav_bad_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path := _audio_test_temp_path(t, directory, "bad.wav")
	if path == "" {
		return
	}

	// When the sample rate is zero
	ok, err := audio_write_wav_file(path, []f32{0.0}, 0)

	// Then the write fails and leaves no file
	testing.expect(t, !ok)
	testing.expect_value(t, err, Audio_Error.Invalid_Sample_Rate)
	testing.expect(t, !os.exists(path))
}

@(test)
audio_ogg_crc_matches_a_known_value :: proc(t: ^testing.T) {
	// Given the standard nine-byte check string
	known := []u8{'1', '2', '3', '4', '5', '6', '7', '8', '9'}

	// When the Ogg CRC is computed
	checksum := _audio_ogg_crc(known)

	// Then it matches the value from the reference implementation
	testing.expect_value(t, checksum, u32(0x89A1897F))
}

@(test)
audio_ogg_normalize_sets_the_serial_and_crc :: proc(t: ^testing.T) {
	// Given a synthetic Ogg page with junk serial and checksum bytes
	page := _audio_test_page()

	// When the stream is normalized
	err := _audio_ogg_normalize(page)

	// Then the serial is fixed and the checksum covers the whole page
	testing.expect_value(t, err, Audio_Error.None)
	testing.expect_value(t, _audio_test_u32le(page, 14), AUDIO_OGG_SERIAL)
	stored := _audio_test_u32le(page, 22)
	testing.expect(t, stored != 0, "the checksum was not written")
	for index in 22 ..< 26 {
		page[index] = 0
	}
	testing.expect_value(t, stored, _audio_ogg_crc(page))
}

@(test)
audio_ogg_normalize_rejects_a_bad_page :: proc(t: ^testing.T) {
	// Given a page without the capture pattern
	bad_magic := []u8{'N', 'O', 'P', 'E'}

	// When it is normalized
	magic_err := _audio_ogg_normalize(bad_magic)

	// Then the page is rejected
	testing.expect_value(t, magic_err, Audio_Error.Invalid_Ogg)

	// Given a page whose segment table runs past the data
	short_table := make([]u8, 28, context.temp_allocator)
	copy(short_table[0:4], []u8{'O', 'g', 'g', 'S'})
	short_table[26] = 4
	short_table[27] = 1

	// When it is normalized
	table_err := _audio_ogg_normalize(short_table)

	// Then the page is rejected
	testing.expect_value(t, table_err, Audio_Error.Invalid_Ogg)

	// Given a valid page followed by a trailing byte
	trailing := make([]u8, 33, context.temp_allocator)
	copy(trailing, _audio_test_page()[:32])

	// When it is normalized
	trailing_err := _audio_ogg_normalize(trailing)

	// Then the trailing byte is rejected
	testing.expect_value(t, trailing_err, Audio_Error.Invalid_Ogg)

	// Given an empty file
	empty: []u8

	// When it is normalized
	empty_err := _audio_ogg_normalize(empty)

	// Then the empty stream is rejected
	testing.expect_value(t, empty_err, Audio_Error.Invalid_Ogg)
}

@(test)
audio_write_ogg_file_replaces_the_output_only_on_success :: proc(t: ^testing.T) {
	// Given a valid Ogg fixture and a fake tool that copies it to its output
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_audio_ogg_ok_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	fixture := _audio_test_temp_path(t, directory, "fixture.ogg")
	if fixture == "" {
		return
	}
	page := _audio_test_valid_ogg(t)
	if page == nil {
		return
	}
	if !testing.expect(t, os.write_entire_file(fixture, page) == nil, "cannot write the fixture") {
		return
	}
	tool := _audio_test_write_tool(
		t,
		directory,
		"fake_ffmpeg.sh",
		fmt.tprintf(
			"#!/bin/sh\nfor arg in \"$@\"; do last=\"$arg\"; done\ncp '%s' \"$last\"\n",
			fixture,
		),
	)
	if tool == "" {
		return
	}
	path := _audio_test_temp_path(t, directory, "music/out.ogg")
	if path == "" {
		return
	}

	// When the samples are written through the fake tool
	ok, err := audio_write_ogg_file(path, []f32{0.5, -0.5}, 22050, context.allocator, tool)

	// Then the output holds the normalized fixture and no temp files remain
	testing.expect(t, ok, "the write failed")
	testing.expect_value(t, err, Audio_Error.None)
	data := _audio_test_read_file(t, path)
	if data != nil {
		testing.expect_value(t, len(data), len(page))
		testing.expect_value(t, _audio_test_u32le(data, 14), AUDIO_OGG_SERIAL)
		testing.expect(t, _audio_test_crc_is_valid(data, 0), "the page CRC is not valid")
	}
	_audio_test_expect_no_temp_files(t, path)
}

@(test)
audio_write_ogg_file_keeps_the_output_when_the_tool_fails :: proc(t: ^testing.T) {
	// Given a fake tool that exits with status 1
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_audio_ogg_exit_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	tool := _audio_test_write_tool(t, directory, "fake_ffmpeg.sh", "#!/bin/sh\nexit 1\n")
	if tool == "" {
		return
	}

	// When the write runs
	// Then the old file survives and the temp files are gone
	_audio_test_expect_ogg_failure(t, directory, "exit_one", tool, .Ffmpeg_Failed)
}

@(test)
audio_write_ogg_file_keeps_the_output_when_the_tool_writes_garbage :: proc(t: ^testing.T) {
	// Given a fake tool that exits zero but writes junk
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_audio_ogg_garbage_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	tool := _audio_test_write_tool(
		t,
		directory,
		"fake_ffmpeg.sh",
		"#!/bin/sh\nfor arg in \"$@\"; do last=\"$arg\"; done\nprintf 'garbage' > \"$last\"\n",
	)
	if tool == "" {
		return
	}

	// When the write runs
	// Then the old file survives and the temp files are gone
	_audio_test_expect_ogg_failure(t, directory, "garbage", tool, .Invalid_Ogg)
}

@(test)
audio_write_ogg_file_keeps_the_output_when_the_tool_is_missing :: proc(t: ^testing.T) {
	// Given a tool path that does not exist
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_audio_ogg_missing_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	tool := _audio_test_temp_path(t, directory, "no_such_ffmpeg")
	if tool == "" {
		return
	}

	// When the write runs
	// Then the old file survives and the temp files are gone
	_audio_test_expect_ogg_failure(t, directory, "missing", tool, .Ffmpeg_Failed)
}

@(test)
audio_names_accept_the_known_values :: proc(t: ^testing.T) {
	// Given the known effect names
	kinds := []struct {
		name: string,
		kind: Audio_Sfx_Kind,
	} {
		{"click", .Click},
		{"pickup", .Pickup},
		{"hit", .Hit},
		{"explosion", .Explosion},
		{"build", .Build},
		{"error", .Error},
	}

	// When each name is looked up
	for entry in kinds {
		kind, found := audio_sfx_kind_from_string(entry.name)

		// Then the enum value matches
		testing.expectf(t, found, "%s was not found", entry.name)
		testing.expect_value(t, kind, entry.kind)
	}

	// When an unknown name is looked up
	_, unknown_found := audio_sfx_kind_from_string("boom")

	// Then the lookup fails
	testing.expect(t, !unknown_found, "an unknown effect name was accepted")

	// Given the known style names
	styles := []string{"ambient", "pluck", "pastoral", "march", "drive", "rock", "chip"}

	// When each style is checked
	for style in styles {
		// Then it is known
		testing.expectf(t, audio_style_is_known(style), "%s was not found", style)
	}

	// When an unknown style is checked
	testing.expect(t, !audio_style_is_known("jazz"), "an unknown style was accepted")
}
