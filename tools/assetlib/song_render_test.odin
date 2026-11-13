package assetlib

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:testing"

@(private)
_SONG_RENDER_TEST_SIMPLE :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {
    "a": [
      ["C-4 01 64"],
      ["OFF .. .."],
      ["..."],
      ["..."],
      ["..."],
      ["..."],
      ["..."],
      ["..."]
    ]
  }
}`

@(private)
_SONG_RENDER_TEST_FRAMES :: `{
  "version": 1,
  "bpm": 120,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc"}],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64"],
    ["..."],
    ["..."],
    ["..."]
  ]}
}`

@(private)
_SONG_RENDER_TEST_COUNTS :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"},
    {"name": "bass", "instrument": "bass"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc"},
    {"id": "bass", "kind": "osc", "wave": "triangle"}
  ],
  "orders": ["a", "a"],
  "patterns": {"a": [
    ["C-4 01 64", "A-0 02 64"],
    ["D-4 .. ..", "..."],
    ["...", "A-0 02 64"],
    ["...", "..."]
  ]}
}`

@(private)
_SONG_RENDER_TEST_VOLUME :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [
    ["..."],
    ["..."],
    ["C-4 01 64"],
    ["OFF .. .."]
  ]}
}`

@(private)
_SONG_RENDER_TEST_PAN :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64"],
    ["OFF .. .. P00"],
    ["C-4 01 64"],
    ["OFF .. .."]
  ]}
}`

@(private)
_SONG_RENDER_TEST_QUIET :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 0.05, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [["C-4 01 64"], ["..."], ["..."], ["..."]]}
}`

// _SONG_RENDER_TEST_ENVELOPE holds one note with a visible attack, decay,
// sustain, and release. Each row lasts 2756 frames at 240 bpm.
@(private)
_SONG_RENDER_TEST_ENVELOPE :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "wave": "sine", "attack": 0.05, "decay": 0.05, "sustain": 0.25, "release": 0.05, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64"],
    ["..."],
    ["OFF .. .."],
    ["..."]
  ]}
}`

// _SONG_RENDER_TEST_DELAY_TAIL holds one row whose only note starts 15 rows
// after the musical end.
@(private)
_SONG_RENDER_TEST_DELAY_TAIL :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [["C-4 01 64 D15"]]}
}`

// _SONG_RENDER_TEST_EMPTY_DELAY holds two rows. The D15 sits on an empty cell,
// so it must not extend the render.
@(private)
_SONG_RENDER_TEST_EMPTY_DELAY :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [["C-4 01 64"], ["... .. .. D15"]]}
}`

@(private)
_song_render_test_parse :: proc(t: ^testing.T, text: string) -> (song: Song, ok: bool) {
	report := report_init(context.allocator)
	defer report_destroy(&report)
	parsed, err := song_parse(_song_test_bytes(text), "test.song.json", &report, context.allocator)
	if !testing.expect_value(t, err, Song_Error.None) {
		song_destroy(&parsed)
		return {}, false
	}
	return parsed, true
}

@(private)
_song_render_test_render :: proc(
	t: ^testing.T,
	text: string,
	sample_rate := SONG_SAMPLE_RATE,
) -> (
	song: Song,
	result: Song_Render,
	ok: bool,
) {
	parsed, parse_ok := _song_render_test_parse(t, text)
	if !parse_ok {
		return {}, {}, false
	}
	rendered, err := song_render(&parsed, sample_rate, context.allocator)
	if !testing.expect_value(t, err, Song_Render_Error.None) {
		song_destroy(&parsed)
		return {}, {}, false
	}
	return parsed, rendered, true
}

@(private)
_song_render_test_channel_peak :: proc(result: ^Song_Render, channel, first, last: int) -> f64 {
	peak := 0.0
	for frame in first ..< last {
		value := math.abs(f64(result.samples[frame * SONG_CHANNELS + channel]))
		if value > peak {
			peak = value
		}
	}
	return peak
}

@(test)
song_render_matches_the_frame_count_and_duration :: proc(t: ^testing.T) {
	// Given a four-row song at 120 bpm and four rows per beat
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_FRAMES)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When it is rendered at 44100 Hz
	// Then the frame count follows the row time and the output is stereo
	testing.expect_value(t, result.sample_rate, 44100)
	testing.expect_value(t, result.frames, 22050)
	testing.expect_value(t, len(result.samples), 22050 * 2)
	testing.expect_value(t, song_duration(&song), f64(0.5))
	testing.expect(t, audio_peak(result.samples) > 0, "the render is silent")
}

@(test)
song_render_is_deterministic :: proc(t: ^testing.T) {
	// Given one song
	song, first, ok := _song_render_test_render(t, _SONG_RENDER_TEST_SIMPLE)
	defer song_destroy(&song)
	defer song_render_destroy(&first)
	if !ok {
		return
	}

	// When it is rendered a second time
	second, second_err := song_render(&song, SONG_SAMPLE_RATE, context.allocator)
	if !testing.expect_value(t, second_err, Song_Render_Error.None) {
		return
	}
	defer song_render_destroy(&second)

	// Then the bytes and the statistics match
	testing.expect(t, slice.equal(first.samples, second.samples), "the samples differ")
	testing.expect(t, slice.equal(first.channel_peaks, second.channel_peaks), "the peaks differ")
	testing.expect(t, slice.equal(first.channel_rms, second.channel_rms), "the RMS values differ")
	testing.expect(t, slice.equal(first.note_counts, second.note_counts), "the note counts differ")
}

@(test)
song_render_counts_notes_per_channel :: proc(t: ^testing.T) {
	// Given a two-channel song whose order repeats twice
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_COUNTS)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When it is rendered
	// Then each channel counts its own notes, including the repeated order
	testing.expect_value(t, len(result.note_counts), 2)
	testing.expect_value(t, result.note_counts[0], 4)
	testing.expect_value(t, result.note_counts[1], 4)
	testing.expect_value(t, song_note_count(&song), 8)
	testing.expect(t, result.channel_peaks[0] > 0, "the lead channel is silent")
	testing.expect(t, result.channel_peaks[1] > 0, "the bass channel is silent")
}

@(test)
song_render_note_off_ends_the_sound :: proc(t: ^testing.T) {
	// Given a note released on row 1 of eight rows
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_SIMPLE)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When the song is rendered
	// Then the sound is present early and gone before the fade out
	testing.expect(t, result.samples[1000 * SONG_CHANNELS] != 0, "the note is silent")
	testing.expect_value(t, result.samples[8000 * SONG_CHANNELS], f32(0))
	testing.expect_value(t, result.samples[8000 * SONG_CHANNELS + 1], f32(0))
}

@(test)
song_render_note_cut_stops_the_note :: proc(t: ^testing.T) {
	// Given a note with a one-row cut and no note off
	text := _song_test_replace(_SONG_RENDER_TEST_SIMPLE, `["C-4 01 64"]`, `["C-4 01 64 C01"]`)
	text = _song_test_replace(text, `["OFF .. .."]`, `["..."]`)
	song, result, ok := _song_render_test_render(t, text)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When the song is rendered
	// Then the cut ends the note before the end
	testing.expect(t, result.samples[1000 * SONG_CHANNELS] != 0, "the note is silent")
	testing.expect_value(t, result.samples[8000 * SONG_CHANNELS], f32(0))
	testing.expect_value(t, result.note_counts[0], 1)
}

@(test)
song_render_note_delay_moves_the_start :: proc(t: ^testing.T) {
	// Given a note delayed by two rows and no note off
	text := _song_test_replace(_SONG_RENDER_TEST_SIMPLE, `["C-4 01 64"]`, `["C-4 01 64 D02"]`)
	text = _song_test_replace(text, `["OFF .. .."]`, `["..."]`)
	song, result, ok := _song_render_test_render(t, text)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When the song is rendered
	// Then the note starts at row 2 instead of row 0
	testing.expect_value(t, result.samples[3000 * SONG_CHANNELS], f32(0))
	testing.expect(t, result.samples[7000 * SONG_CHANNELS] != 0, "the delayed note is silent")
	testing.expect_value(t, result.note_counts[0], 1)
}

@(test)
song_render_volume_effect_changes_later_rows :: proc(t: ^testing.T) {
	// Given two songs that differ only by a V32 effect on row 1
	effect_text := _song_test_replace(
		_SONG_RENDER_TEST_VOLUME,
		`["..."],
    ["..."],
    ["C-4 01 64"]`,
		`["..."],
    ["... .. .. V32"],
    ["C-4 01 64"]`,
	)
	control_song, control, control_ok := _song_render_test_render(t, _SONG_RENDER_TEST_VOLUME)
	defer song_destroy(&control_song)
	defer song_render_destroy(&control)
	effect_song, effect, effect_ok := _song_render_test_render(t, effect_text)
	defer song_destroy(&effect_song)
	defer song_render_destroy(&effect)
	if !control_ok || !effect_ok {
		return
	}

	// When both are rendered
	// Then the later note in the effect song is quieter
	testing.expect(t, control.channel_peaks[0] > 0, "the control song is silent")
	testing.expectf(
		t,
		control.channel_peaks[0] > effect.channel_peaks[0] * 1.5,
		"control peak %v is not above effect peak %v",
		control.channel_peaks[0],
		effect.channel_peaks[0],
	)
}

@(test)
song_render_pan_effect_changes_later_rows :: proc(t: ^testing.T) {
	// Given a note on row 2 after a P00 effect on row 1
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_PAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When the later rows are measured
	left := _song_render_test_channel_peak(&result, 0, 6000, 8000)
	right := _song_render_test_channel_peak(&result, 1, 6000, 8000)

	// Then the later note is on the left
	testing.expect(t, left > 0, "the left channel is silent")
	testing.expectf(t, right < left * 0.01, "right peak %v is not below left peak %v", right, left)
}

@(test)
song_render_does_not_normalize :: proc(t: ^testing.T) {
	// Given a song whose instrument volume is 0.05
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_QUIET)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When it is rendered
	peak := audio_peak(result.samples)

	// Then the peak stays quiet and no sample is clipped
	testing.expect(t, peak > 0, "the render is silent")
	testing.expectf(t, peak < 0.5, "the peak was normalized to %v", peak)
	for sample in result.samples {
		testing.expectf(t, math.abs(f64(sample)) <= 1.0, "sample %v is clipped", sample)
	}
}

@(test)
song_render_fade_in_starts_at_zero :: proc(t: ^testing.T) {
	// Given a song that starts with a note
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_SIMPLE)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When it is rendered
	// Then the first stereo frame is zero and the next frame is audible
	testing.expect_value(t, result.samples[0], f32(0))
	testing.expect_value(t, result.samples[1], f32(0))
	testing.expect(t, result.samples[2] > 0, "the fade in did not rise")
}

@(test)
song_render_rejects_a_zero_sample_rate :: proc(t: ^testing.T) {
	// Given a parsed song
	song, ok := _song_render_test_parse(t, _SONG_RENDER_TEST_SIMPLE)
	defer song_destroy(&song)
	if !ok {
		return
	}

	// When it is rendered at zero hertz
	result, err := song_render(&song, 0, context.allocator)

	// Then the rate is rejected and nothing is allocated
	testing.expect_value(t, err, Song_Render_Error.Invalid_Sample_Rate)
	testing.expect_value(t, result.frames, 0)
	testing.expect(t, result.samples == nil, "the failed render allocated samples")
	song_render_destroy(&result)
}

@(test)
song_render_write_wav_writes_stereo :: proc(t: ^testing.T) {
	// Given a rendered song and a temp path with a missing parent
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_FRAMES)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_song_wav_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path := _audio_test_temp_path(t, directory, "music/out.wav")
	if path == "" {
		return
	}

	// When the render is written
	written, err := song_render_write_wav(path, &result, context.allocator)

	// Then the parent directory is created and the header is stereo
	testing.expect(t, written, "the WAV write failed")
	testing.expect_value(t, err, Audio_Error.None)
	data := _audio_test_read_file(t, path)
	if data == nil {
		return
	}
	data_size := result.frames * SONG_CHANNELS * 2
	testing.expect_value(t, len(data), 44 + data_size)
	testing.expect(t, _audio_test_has_text(data, 0, "RIFF"), "missing RIFF")
	testing.expect(t, _audio_test_has_text(data, 8, "WAVE"), "missing WAVE")
	testing.expect(t, _audio_test_has_text(data, 36, "data"), "missing data chunk")
	testing.expect_value(t, _audio_test_u32le(data, 4), u32(36 + data_size))
	testing.expect_value(t, _audio_test_u16le(data, 22), u16(2))
	testing.expect_value(t, _audio_test_u32le(data, 24), u32(44100))
	testing.expect_value(t, _audio_test_u32le(data, 28), u32(44100 * 4))
	testing.expect_value(t, _audio_test_u16le(data, 32), u16(4))
	testing.expect_value(t, _audio_test_u16le(data, 34), u16(16))
	testing.expect_value(t, _audio_test_u32le(data, 40), u32(data_size))
}

@(test)
song_render_write_ogg_replaces_the_output_on_success :: proc(t: ^testing.T) {
	// Given a valid Ogg fixture and a fake tool that copies it to its output
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_SIMPLE)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_song_ogg_ok_*")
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
	path := _audio_test_temp_path(t, directory, "out.ogg")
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

	// When the render is written through the fake tool
	written, err := song_render_write_ogg(path, &result, context.allocator, tool)

	// Then the old output is replaced by the normalized fixture
	testing.expect(t, written, "the OGG write failed")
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
song_render_write_ogg_keeps_the_output_when_the_tool_fails :: proc(t: ^testing.T) {
	// Given a fake tool that exits with status 1 and an existing output
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_SIMPLE)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_song_ogg_fail_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	tool := _audio_test_write_tool(t, directory, "fake_ffmpeg.sh", "#!/bin/sh\nexit 1\n")
	if tool == "" {
		return
	}
	path := _audio_test_temp_path(t, directory, "out.ogg")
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

	// When the write runs
	written, err := song_render_write_ogg(path, &result, context.allocator, tool)

	// Then the failure is reported, the old output survives, and no temp files remain
	testing.expect(t, !written, "the write was accepted")
	testing.expect_value(t, err, Audio_Error.Ffmpeg_Failed)
	data := _audio_test_read_file(t, path)
	if data != nil {
		testing.expect(t, slice.equal(data, sentinel), "the old output changed")
	}
	_audio_test_expect_no_temp_files(t, path)
}

@(test)
song_render_write_ogg_rejects_a_bad_tool_output :: proc(t: ^testing.T) {
	// Given a fake tool that exits zero but writes junk
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_SIMPLE)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_song_ogg_bad_*")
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
	path := _audio_test_temp_path(t, directory, "out.ogg")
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

	// When the write runs
	written, err := song_render_write_ogg(path, &result, context.allocator, tool)

	// Then the bad stream is rejected and the old output survives
	testing.expect(t, !written, "the bad stream was accepted")
	testing.expect_value(t, err, Audio_Error.Invalid_Ogg)
	data := _audio_test_read_file(t, path)
	if data != nil {
		testing.expect(t, slice.equal(data, sentinel), "the old output changed")
	}
	_audio_test_expect_no_temp_files(t, path)
}

@(test)
song_render_noise_is_sample_identical :: proc(t: ^testing.T) {
	// Given a song whose instrument uses the noise wave
	text := _song_test_replace(_SONG_RENDER_TEST_SIMPLE, `"wave": "sine"`, `"wave": "noise"`)
	song, first, ok := _song_render_test_render(t, text)
	defer song_destroy(&song)
	defer song_render_destroy(&first)
	if !ok {
		return
	}

	// When it is rendered a second time
	second, second_err := song_render(&song, SONG_SAMPLE_RATE, context.allocator)
	if !testing.expect_value(t, second_err, Song_Render_Error.None) {
		return
	}
	defer song_render_destroy(&second)

	// Then every sample matches
	testing.expect(t, audio_peak(first.samples) > 0, "the noise render is silent")
	testing.expect(t, slice.equal(first.samples, second.samples), "the noise samples differ")
}

@(test)
song_render_envelope_shapes_the_note :: proc(t: ^testing.T) {
	// Given a note with a 50 ms attack, 50 ms decay, 0.25 sustain, and 50 ms
	// release, released on row 2 of four rows
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_ENVELOPE)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When the envelope is measured in windows inside each stage
	attack_peak := _song_render_test_channel_peak(&result, 0, 0, 1100)
	sustain_peak := _song_render_test_channel_peak(&result, 0, 5000, 5512)
	release_peak := _song_render_test_channel_peak(&result, 0, 5512, 5800)
	after_peak := _song_render_test_channel_peak(&result, 0, 8000, 10000)

	// Then the attack is below full scale, the level falls to sustain, and the
	// release drops the sound to zero
	testing.expectf(t, attack_peak > 0 && attack_peak < 0.6, "attack peak is %v", attack_peak)
	testing.expectf(
		t,
		sustain_peak > 0.15 && sustain_peak < 0.35,
		"sustain peak is %v",
		sustain_peak,
	)
	testing.expectf(
		t,
		sustain_peak < attack_peak,
		"sustain peak %v is not below attack peak %v",
		sustain_peak,
		attack_peak,
	)
	testing.expectf(
		t,
		release_peak > 0 && release_peak < sustain_peak,
		"release peak %v is not below sustain peak %v",
		release_peak,
		sustain_peak,
	)
	testing.expect_value(t, after_peak, f64(0))
}

@(test)
song_render_instrument_pan_moves_energy :: proc(t: ^testing.T) {
	// Given one song panned hard left and one panned hard right
	left_text := _song_test_replace(_SONG_RENDER_TEST_SIMPLE, `"pan": 0`, `"pan": -1`)
	right_text := _song_test_replace(_SONG_RENDER_TEST_SIMPLE, `"pan": 0`, `"pan": 1`)
	left_song, left, left_ok := _song_render_test_render(t, left_text)
	defer song_destroy(&left_song)
	defer song_render_destroy(&left)
	right_song, right, right_ok := _song_render_test_render(t, right_text)
	defer song_destroy(&right_song)
	defer song_render_destroy(&right)
	if !left_ok || !right_ok {
		return
	}

	// When the energy on each side is measured
	left_song_left := _song_render_test_channel_peak(&left, 0, 500, 2700)
	left_song_right := _song_render_test_channel_peak(&left, 1, 500, 2700)
	right_song_left := _song_render_test_channel_peak(&right, 0, 500, 2700)
	right_song_right := _song_render_test_channel_peak(&right, 1, 500, 2700)

	// Then each pan moves the energy to its own side
	testing.expect(t, left_song_left > 0, "the left-panned note is silent on the left")
	testing.expect_value(t, left_song_right, f64(0))
	testing.expect(t, right_song_right > 0, "the right-panned note is silent on the right")
	testing.expect_value(t, right_song_left, f64(0))
}

@(test)
song_render_keeps_a_delayed_note_at_the_end :: proc(t: ^testing.T) {
	// Given a one-row song whose note is delayed by 15 rows
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_DELAY_TAIL)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When it is rendered
	// Then the note is stored and the render holds the delay tail
	testing.expect_value(t, result.note_counts[0], 1)
	testing.expect_value(t, _song_max_note_delay(&song), 15)
	testing.expect(t, result.frames > 2756, "the render holds no delay tail")
	testing.expect_value(t, result.frames, 44100)
	testing.expect_value(t, song_duration(&song), f64(0.0625))

	// And the sound starts at row 15, not before it
	testing.expect_value(t, _song_render_test_channel_peak(&result, 0, 0, 40000), f64(0))
	testing.expect(
		t,
		_song_render_test_channel_peak(&result, 0, 41400, 43800) > 0,
		"the delayed note is silent",
	)
}

@(test)
song_render_ignores_a_delay_on_an_empty_cell :: proc(t: ^testing.T) {
	// Given a two-row song with a note on row 0 and D15 on an empty row 1
	song, result, ok := _song_render_test_render(t, _SONG_RENDER_TEST_EMPTY_DELAY)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When it is rendered
	// Then the empty delay adds no tail and the render stays two rows long
	testing.expect_value(t, _song_max_note_delay(&song), 0)
	testing.expect_value(t, song_total_rows(&song), 2)
	testing.expect_value(t, result.frames, 5513)
}

@(test)
song_render_accepts_the_largest_pan_and_cut_and_rejects_a_larger_one :: proc(t: ^testing.T) {
	// Given a song whose cells use the largest pan and cut values
	text := _song_test_replace(_SONG_RENDER_TEST_SIMPLE, `["C-4 01 64"]`, `["C-4 01 64 C99"]`)
	text = _song_test_replace(text, `["OFF .. .."]`, `["OFF .. .. P99"]`)
	song, ok := _song_render_test_parse(t, text)
	defer song_destroy(&song)
	if !ok {
		return
	}

	// When the cells are parsed
	cut := song.patterns[0].rows[0].cells[0].effect
	pan := song.patterns[0].rows[1].cells[0].effect

	// Then the largest two-digit values are accepted
	testing.expect_value(t, cut.kind, Song_Effect_Kind.Note_Cut)
	testing.expect_value(t, cut.value, 99)
	testing.expect_value(t, pan.kind, Song_Effect_Kind.Set_Pan)
	testing.expect_value(t, pan.value, 99)

	// And a hand-built song with a value above 99 is rejected by the renderer
	channels := [1]Song_Channel{{name = "lead", instrument = 1}}
	instruments := [1]Song_Instrument {
		{
			id = "lead",
			kind = .Oscillator,
			wave = .Sine,
			attack = 0.005,
			decay = 0.08,
			sustain = 0.7,
			release = 0.12,
			volume = 0.5,
		},
	}
	cells := [1]Song_Cell {
		{
			note = 60,
			instrument = 0,
			volume = -1,
			effect = Song_Effect{kind = .Set_Pan, value = 100},
		},
	}
	rows := [1]Song_Row{{cells = cells[:]}}
	patterns := [1]Song_Pattern{{name = "a", rows = rows[:]}}
	orders := [1]int{0}
	built := Song {
		version       = SONG_SCHEMA_VERSION,
		bpm           = 120,
		rows_per_beat = 4,
		channels      = channels[:],
		instruments   = instruments[:],
		orders        = orders[:],
		patterns      = patterns[:],
	}
	rendered, render_err := song_render(&built, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&rendered)

	testing.expect_value(t, render_err, Song_Render_Error.Invalid_Song)
	testing.expect(t, rendered.samples == nil, "the rejected song allocated samples")
}
