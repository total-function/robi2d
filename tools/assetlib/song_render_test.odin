package assetlib

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"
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

// _SONG_RENDER_TEST_SF2 holds one note on a sampled instrument. Each row lasts
// 2756 frames at 240 bpm, so the render is 11025 frames.
@(private)
_SONG_RENDER_TEST_SF2 :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "sf2", "bank": 0, "program": 0, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [["C-4 01 64"], ["..."], ["..."], ["..."]]}
}`

// _SONG_RENDER_TEST_SF2_RELEASE releases the sampled note on row 1.
@(private)
_SONG_RENDER_TEST_SF2_RELEASE :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "sf2", "bank": 0, "program": 0, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [["C-4 01 64"], ["OFF .. .."], ["..."], ["..."]]}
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

// _song_render_test_font builds a one-preset font whose instrument zone plays
// one sample. The sample has no key or velocity limit.
@(private)
_song_render_test_font :: proc(
	pcm: []i16,
	start, end, loop_start, loop_end, mode: int,
) -> _Sf2_Test_Font {
	font := _Sf2_Test_Font {
		info_name        = "Render Font",
		preset_count     = 1,
		pbag_count       = 1,
		pgen_count       = 1,
		instrument_count = 1,
		ibag_count       = 1,
		igen_count       = 2,
		sample_count     = 1,
		pcm              = pcm,
	}
	font.presets[0] = _Sf2_Test_Preset {
		name    = "Test",
		program = 0,
		bank    = 0,
		bag     = 0,
	}
	font.pbag[0] = _Sf2_Test_Bag {
		gen = 0,
		mod = 0,
	}
	font.pgen[0] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	font.instruments[0] = _Sf2_Test_Instrument {
		name = "Test",
		bag  = 0,
	}
	font.ibag[0] = _Sf2_Test_Bag {
		gen = 0,
		mod = 0,
	}
	font.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	font.igen[1] = _Sf2_Test_Generator {
		oper   = 54,
		amount = u16(mode),
	}
	font.samples[0] = _Sf2_Test_Sample {
		name             = "Test",
		start            = u32(start),
		end              = u32(end),
		loop_start       = u32(loop_start),
		loop_end         = u32(loop_end),
		sample_rate      = 44100,
		original_pitch   = 60,
		pitch_correction = 0,
		sample_link      = 0,
		sample_type      = 1,
	}
	return font
}

// _song_render_test_font_parse builds and parses a test font.
@(private)
_song_render_test_font_parse :: proc(
	t: ^testing.T,
	spec: ^_Sf2_Test_Font,
) -> (
	font: Sf2_Font,
	ok: bool,
) {
	parsed, report, err := _sf2_test_parse(t, spec)
	report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return {}, false
	}
	return parsed, true
}

// _song_render_test_sf2_render parses a song and renders it with a font.
@(private)
_song_render_test_sf2_render :: proc(
	t: ^testing.T,
	text: string,
	font: ^Sf2_Font,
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
	rendered, err := song_render_sf2(&parsed, font, sample_rate, context.allocator)
	if !testing.expect_value(t, err, Song_Render_Error.None) {
		song_destroy(&parsed)
		return {}, {}, false
	}
	return parsed, rendered, true
}

@(private)
_song_render_test_fill_ramp :: proc(values: []i16, first, step: i16) {
	for &value, index in values {
		value = first + i16(index) * step
	}
}

@(private)
_song_render_test_fill_constant :: proc(values: []i16, value: i16) {
	for &item in values {
		item = value
	}
}

// _song_render_test_last_audible returns the last frame that is not exactly
// zero on one side, or -1 when the side is silent.
@(private)
_song_render_test_last_audible :: proc(result: ^Song_Render, channel: int) -> int {
	for frame := result.frames - 1; frame >= 0; frame -= 1 {
		if result.samples[frame * SONG_CHANNELS + channel] != 0 {
			return frame
		}
	}
	return -1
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

@(test)
song_render_sf2_renders_audible_stereo :: proc(t: ^testing.T) {
	// Given a one-note sf2 song and a font with a 200 frame looped sample
	pcm: [200]i16
	_song_render_test_fill_ramp(pcm[:], 100, 100)
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}

	// When it is rendered
	song, result, ok := _song_render_test_sf2_render(t, _SONG_RENDER_TEST_SF2, &font)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// Then the note is counted once and both sides carry sound
	testing.expect_value(t, result.note_counts[0], 1)
	testing.expect_value(t, result.frames, 11025)
	testing.expect(t, result.channel_peaks[0] > 0, "the mono bus is silent")
	testing.expect(
		t,
		_song_render_test_channel_peak(&result, 0, 500, 2700) > 0,
		"the left side is silent",
	)
	testing.expect(
		t,
		_song_render_test_channel_peak(&result, 1, 500, 2700) > 0,
		"the right side is silent",
	)
}

@(test)
song_render_sf2_finds_a_drum_preset :: proc(t: ^testing.T) {
	// Given a font with a melodic preset and a bank 128 drum preset
	pcm: [200]i16
	_song_render_test_fill_constant(pcm[:], 8000)
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	spec.preset_count = 2
	spec.presets[1] = _Sf2_Test_Preset {
		name    = "Drums",
		program = 0,
		bank    = 128,
		bag     = 1,
	}
	spec.pbag_count = 2
	spec.pbag[1] = _Sf2_Test_Bag {
		gen = 1,
		mod = 0,
	}
	spec.pgen_count = 2
	spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}
	text := _song_test_replace(_SONG_RENDER_TEST_SF2, `"bank": 0`, `"bank": 128`)
	text = _song_test_replace(text, `"C-4 01 64"`, `"C-2 01 64"`)

	// When the drum note is rendered
	song, result, ok := _song_render_test_sf2_render(t, text, &font)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// Then the drum preset resolves and the note sounds
	testing.expect(t, song_render_font_check(&song, &font, nil), "the drum preset is missing")
	testing.expect_value(t, result.note_counts[0], 1)
	testing.expect(t, result.channel_peaks[0] > 0, "the drum note is silent")
}

@(test)
song_render_sf2_key_and_velocity_ranges_select_zones :: proc(t: ^testing.T) {
	// Given a font whose three zones differ by key and velocity range
	pcm: [200]i16
	for &value, index in pcm {
		value = index < 100 ? 1000 : 3000
	}
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	spec.samples[0].end = 100
	spec.samples[0].loop_end = 100
	spec.sample_count = 2
	spec.samples[1] = spec.samples[0]
	spec.samples[1].name = "Loud"
	spec.samples[1].start = 100
	spec.samples[1].end = 200
	spec.samples[1].loop_start = 100
	spec.samples[1].loop_end = 200
	spec.ibag_count = 3
	spec.ibag[1] = _Sf2_Test_Bag {
		gen = 3,
		mod = 0,
	}
	spec.ibag[2] = _Sf2_Test_Bag {
		gen = 7,
		mod = 0,
	}
	spec.igen_count = 11
	// Zone 0: keys 0 to 59, sample 0
	spec.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[1] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x3B00,
	}
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 54,
		amount = 1,
	}
	// Zone 1: keys 60 to 127, velocities 0 to 99, sample 0
	spec.igen[3] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[4] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x7F3C,
	}
	spec.igen[5] = _Sf2_Test_Generator {
		oper   = 44,
		amount = 0x6300,
	}
	spec.igen[6] = _Sf2_Test_Generator {
		oper   = 54,
		amount = 1,
	}
	// Zone 2: keys 60 to 127, velocities 100 to 127, sample 1
	spec.igen[7] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 1,
	}
	spec.igen[8] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x7F3C,
	}
	spec.igen[9] = _Sf2_Test_Generator {
		oper   = 44,
		amount = 0x7F64,
	}
	spec.igen[10] = _Sf2_Test_Generator {
		oper   = 54,
		amount = 1,
	}
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}

	// When C-4 and C-3 are rendered at velocity 100
	loud_song, loud, loud_ok := _song_render_test_sf2_render(t, _SONG_RENDER_TEST_SF2, &font)
	defer song_destroy(&loud_song)
	defer song_render_destroy(&loud)
	quiet_text := _song_test_replace(_SONG_RENDER_TEST_SF2, `"C-4 01 64"`, `"C-3 01 64"`)
	quiet_song, quiet, quiet_ok := _song_render_test_sf2_render(t, quiet_text, &font)
	defer song_destroy(&quiet_song)
	defer song_render_destroy(&quiet)
	if !loud_ok || !quiet_ok {
		return
	}

	// Then C-4 picks the loud zone at velocity 100 and C-3 picks the quiet one
	testing.expect(t, quiet.channel_peaks[0] > 0, "the quiet zone is silent")
	testing.expect(
		t,
		loud.channel_peaks[0] > quiet.channel_peaks[0],
		"the loud zone is not louder",
	)
	ratio := loud.channel_peaks[0] / quiet.channel_peaks[0]
	testing.expectf(t, math.abs(ratio - 3.0) < 0.05, "the zone level ratio is %v", ratio)
}

@(test)
song_render_sf2_sums_matching_zones :: proc(t: ^testing.T) {
	// Given a font whose two instrument zones both match the note
	pcm: [200]i16
	for &value, index in pcm {
		value = index < 100 ? 1000 : 2000
	}
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	spec.samples[0].end = 100
	spec.samples[0].loop_end = 100
	spec.sample_count = 2
	spec.samples[1] = spec.samples[0]
	spec.samples[1].name = "Second"
	spec.samples[1].start = 100
	spec.samples[1].end = 200
	spec.samples[1].loop_start = 100
	spec.samples[1].loop_end = 200
	spec.ibag_count = 2
	spec.ibag[1] = _Sf2_Test_Bag {
		gen = 1,
		mod = 0,
	}
	spec.igen_count = 2
	spec.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[1] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 1,
	}
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}
	control_spec := _song_render_test_font(pcm[:], 0, 100, 0, 100, 1)
	control_font, control_ok := _song_render_test_font_parse(t, &control_spec)
	defer sf2_destroy(&control_font)
	if !control_ok {
		return
	}

	// When both songs are rendered
	song, layered, layered_ok := _song_render_test_sf2_render(t, _SONG_RENDER_TEST_SF2, &font)
	defer song_destroy(&song)
	defer song_render_destroy(&layered)
	control_song, control, control_ok_render := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&control_font,
	)
	defer song_destroy(&control_song)
	defer song_render_destroy(&control)
	if !layered_ok || !control_ok_render {
		return
	}

	// Then the two zones add their samples
	testing.expect(t, control.channel_peaks[0] > 0, "the single zone is silent")
	ratio := layered.channel_peaks[0] / control.channel_peaks[0]
	testing.expectf(t, math.abs(ratio - 3.0) < 0.05, "the layered level ratio is %v", ratio)
}

@(test)
song_render_sf2_limits_voices_per_note :: proc(t: ^testing.T) {
	// Given a font with ten matching zones and one with eight
	pcm: [200]i16
	_song_render_test_fill_constant(pcm[:], 4000)
	many_spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	many_spec.pbag_count = 2
	many_spec.pbag[1] = _Sf2_Test_Bag {
		gen = 1,
		mod = 0,
	}
	many_spec.pgen_count = 2
	many_spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	many_spec.ibag_count = 5
	many_spec.igen_count = 5
	for index in 0 ..< 5 {
		many_spec.ibag[index] = _Sf2_Test_Bag {
			gen = u16(index),
			mod = 0,
		}
		many_spec.igen[index] = _Sf2_Test_Generator {
			oper   = 53,
			amount = 0,
		}
	}
	many_font, many_ok := _song_render_test_font_parse(t, &many_spec)
	defer sf2_destroy(&many_font)
	if !many_ok {
		return
	}
	limit_spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	limit_spec.pbag_count = 2
	limit_spec.pbag[1] = _Sf2_Test_Bag {
		gen = 1,
		mod = 0,
	}
	limit_spec.pgen_count = 2
	limit_spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	limit_spec.ibag_count = 4
	limit_spec.igen_count = 4
	for index in 0 ..< 4 {
		limit_spec.ibag[index] = _Sf2_Test_Bag {
			gen = u16(index),
			mod = 0,
		}
		limit_spec.igen[index] = _Sf2_Test_Generator {
			oper   = 53,
			amount = 0,
		}
	}
	limit_font, limit_ok := _song_render_test_font_parse(t, &limit_spec)
	defer sf2_destroy(&limit_font)
	if !limit_ok {
		return
	}

	// When both are rendered
	many_song, many, many_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&many_font,
	)
	defer song_destroy(&many_song)
	defer song_render_destroy(&many)
	limit_song, limit, limit_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&limit_font,
	)
	defer song_destroy(&limit_song)
	defer song_render_destroy(&limit)
	if !many_rendered || !limit_rendered {
		return
	}

	// Then the ten-zone note stops at eight voices
	testing.expect(t, limit.channel_peaks[0] > 0, "the eight-zone note is silent")
	testing.expectf(
		t,
		math.abs(many.channel_peaks[0] - limit.channel_peaks[0]) < 1e-9,
		"ten zones peak %v differs from eight zones peak %v",
		many.channel_peaks[0],
		limit.channel_peaks[0],
	)
}

@(test)
song_render_sf2_root_and_tuning_change_pitch :: proc(t: ^testing.T) {
	// Given a 100 frame ramp with no loop
	pcm: [100]i16
	_song_render_test_fill_ramp(pcm[:], 300, 300)

	// When the same note plays at the sample root, an octave above it, and with
	// a coarse and a fine tune of one octave
	base_spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	octave_spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	octave_spec.samples[0].original_pitch = 72
	coarse_spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	coarse_spec.igen_count = 3
	coarse_spec.igen[2] = _Sf2_Test_Generator {
		oper   = 51,
		amount = 12,
	}
	fine_spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	fine_spec.igen_count = 3
	fine_spec.igen[2] = _Sf2_Test_Generator {
		oper   = 52,
		amount = 1200,
	}

	base_font, base_ok := _song_render_test_font_parse(t, &base_spec)
	defer sf2_destroy(&base_font)
	octave_font, octave_ok := _song_render_test_font_parse(t, &octave_spec)
	defer sf2_destroy(&octave_font)
	coarse_font, coarse_ok := _song_render_test_font_parse(t, &coarse_spec)
	defer sf2_destroy(&coarse_font)
	fine_font, fine_ok := _song_render_test_font_parse(t, &fine_spec)
	defer sf2_destroy(&fine_font)
	if !base_ok || !octave_ok || !coarse_ok || !fine_ok {
		return
	}
	base_song, base, base_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&base_font,
	)
	defer song_destroy(&base_song)
	defer song_render_destroy(&base)
	octave_song, octave, octave_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&octave_font,
	)
	defer song_destroy(&octave_song)
	defer song_render_destroy(&octave)
	coarse_song, coarse, coarse_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&coarse_font,
	)
	defer song_destroy(&coarse_song)
	defer song_render_destroy(&coarse)
	fine_song, fine, fine_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&fine_font,
	)
	defer song_destroy(&fine_song)
	defer song_render_destroy(&fine)
	if !base_rendered || !octave_rendered || !coarse_rendered || !fine_rendered {
		return
	}

	// Then the sample lasts 100 frames at the root, 200 one octave up, and 50
	// when a coarse or fine tune raises the pitch by one octave
	base_last := _song_render_test_last_audible(&base, 0)
	octave_last := _song_render_test_last_audible(&octave, 0)
	coarse_last := _song_render_test_last_audible(&coarse, 0)
	fine_last := _song_render_test_last_audible(&fine, 0)
	testing.expectf(t, base_last >= 95 && base_last <= 105, "the root lasts %d frames", base_last)
	testing.expectf(
		t,
		octave_last >= 195 && octave_last <= 205,
		"the octave root lasts %d frames",
		octave_last,
	)
	testing.expectf(
		t,
		coarse_last >= 45 && coarse_last <= 55,
		"the coarse tune lasts %d frames",
		coarse_last,
	)
	testing.expectf(
		t,
		fine_last >= 45 && fine_last <= 55,
		"the fine tune lasts %d frames",
		fine_last,
	)
}

@(test)
song_render_sf2_preset_scale_tuning_changes_pitch :: proc(t: ^testing.T) {
	// Given a 100 frame ramp whose root is an octave below C-4, plus preset
	// scale tunings of -50 and 50
	pcm: [100]i16
	_song_render_test_fill_ramp(pcm[:], 300, 300)
	plain_spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	plain_spec.samples[0].original_pitch = 48
	lower_spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	lower_spec.samples[0].original_pitch = 48
	lower_spec.pgen_count = 2
	lower_spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 56,
		amount = _sf2_test_amount(-50),
	}
	higher_spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	higher_spec.samples[0].original_pitch = 48
	higher_spec.pgen_count = 2
	higher_spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 56,
		amount = 50,
	}
	plain_font, plain_ok := _song_render_test_font_parse(t, &plain_spec)
	defer sf2_destroy(&plain_font)
	lower_font, lower_ok := _song_render_test_font_parse(t, &lower_spec)
	defer sf2_destroy(&lower_font)
	higher_font, higher_ok := _song_render_test_font_parse(t, &higher_spec)
	defer sf2_destroy(&higher_font)
	if !plain_ok || !lower_ok || !higher_ok {
		return
	}

	// When C-4 plays each font
	plain_song, plain, plain_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&plain_font,
	)
	defer song_destroy(&plain_song)
	defer song_render_destroy(&plain)
	lower_song, lower, lower_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&lower_font,
	)
	defer song_destroy(&lower_song)
	defer song_render_destroy(&lower)
	higher_song, higher, higher_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&higher_font,
	)
	defer song_destroy(&higher_song)
	defer song_render_destroy(&higher)
	if !plain_rendered || !lower_rendered || !higher_rendered {
		return
	}

	// Then the preset value adds to the instrument value. -50 gives 50, so the
	// octave lasts about 70 frames. 50 gives 150, so it lasts about 35.
	plain_last := _song_render_test_last_audible(&plain, 0)
	lower_last := _song_render_test_last_audible(&lower, 0)
	higher_last := _song_render_test_last_audible(&higher, 0)
	testing.expectf(
		t,
		plain_last >= 45 && plain_last <= 55,
		"the plain octave lasts %d frames",
		plain_last,
	)
	testing.expectf(
		t,
		lower_last >= 66 && lower_last <= 75,
		"the lower preset scale tuning lasts %d frames",
		lower_last,
	)
	testing.expectf(
		t,
		higher_last >= 30 && higher_last <= 40,
		"the higher preset scale tuning lasts %d frames",
		higher_last,
	)
}

@(test)
song_render_sf2_interpolates_between_sample_frames :: proc(t: ^testing.T) {
	// Given a voice halfway between two sample frames
	pcm := [2]i16{0, 2000}
	voice := _Song_Render_Voice {
		kind         = .Sf2,
		sample       = pcm[:],
		sample_frame = 0.5,
		increment    = 0.5,
		sample_start = 0,
		sample_end   = 2,
	}

	// When one frame is read
	first, first_finished := _song_render_sample(&voice)

	// Then it is the midpoint of the two frames
	testing.expect(t, !first_finished, "the sample ended early")
	testing.expectf(
		t,
		math.abs(first - 1000.0 / 32768.0) < 1e-9,
		"the interpolated value is %v",
		first,
	)

	// And a position halfway into the last frame clamps to the last frame
	voice.sample_frame = 1.5
	second, second_finished := _song_render_sample(&voice)
	testing.expect(t, !second_finished, "the last frame ended early")
	testing.expectf(
		t,
		math.abs(second - 2000.0 / 32768.0) < 1e-9,
		"the clamped value is %v",
		second,
	)

	// And a position at the sample end stops the voice
	voice.sample_frame = 2
	_, ended := _song_render_sample(&voice)
	testing.expect(t, ended, "the sample end did not stop the voice")
}

@(test)
song_render_sf2_loop_modes_stop_and_loop :: proc(t: ^testing.T) {
	// Given a four frame looped sample and a note released on row 1
	pcm := [4]i16{4000, 6000, 8000, 10000}
	no_loop_spec := _song_render_test_font(pcm[:], 0, 4, 0, 4, 0)
	loop_spec := _song_render_test_font(pcm[:], 0, 4, 0, 4, 1)
	loop_spec.igen_count = 3
	loop_spec.igen[2] = _Sf2_Test_Generator {
		oper   = 38,
		amount = 0,
	}
	release_spec := _song_render_test_font(pcm[:], 0, 4, 0, 4, 3)
	release_spec.igen_count = 3
	release_spec.igen[2] = _Sf2_Test_Generator {
		oper   = 38,
		amount = 0,
	}

	no_loop_font, no_loop_ok := _song_render_test_font_parse(t, &no_loop_spec)
	defer sf2_destroy(&no_loop_font)
	loop_font, loop_ok := _song_render_test_font_parse(t, &loop_spec)
	defer sf2_destroy(&loop_font)
	release_font, release_ok := _song_render_test_font_parse(t, &release_spec)
	defer sf2_destroy(&release_font)
	if !no_loop_ok || !loop_ok || !release_ok {
		return
	}

	// When mode 0, mode 1, and mode 3 are rendered
	no_loop_song, no_loop, no_loop_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&no_loop_font,
	)
	defer song_destroy(&no_loop_song)
	defer song_render_destroy(&no_loop)
	loop_song, loop, loop_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2_RELEASE,
		&loop_font,
	)
	defer song_destroy(&loop_song)
	defer song_render_destroy(&loop)
	release_song, release, release_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2_RELEASE,
		&release_font,
	)
	defer song_destroy(&release_song)
	defer song_render_destroy(&release)
	if !no_loop_rendered || !loop_rendered || !release_rendered {
		return
	}

	// Then mode 0 stops at the sample end
	testing.expect(
		t,
		_song_render_test_channel_peak(&no_loop, 0, 0, 4) > 0,
		"the mode 0 sample start is silent",
	)
	testing.expect_value(t, _song_render_test_last_audible(&no_loop, 0), 3)

	// And mode 1 keeps looping during the one second release
	testing.expectf(
		t,
		_song_render_test_last_audible(&loop, 0) > 10000,
		"mode 1 stopped at frame %d",
		_song_render_test_last_audible(&loop, 0),
	)

	// And mode 3 plays the tail after the note off and stops
	release_last := _song_render_test_last_audible(&release, 0)
	testing.expectf(
		t,
		release_last >= 2700 && release_last <= 2800,
		"mode 3 stopped at frame %d",
		release_last,
	)
}

@(test)
song_render_sf2_sample_end_stops_the_voice :: proc(t: ^testing.T) {
	// Given a 100 frame sample with no loop
	pcm: [100]i16
	_song_render_test_fill_ramp(pcm[:], 300, 300)
	spec := _song_render_test_font(pcm[:], 0, 100, 0, 0, 0)
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}

	// When a note is held for four rows
	song, result, ok := _song_render_test_sf2_render(t, _SONG_RENDER_TEST_SF2, &font)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// Then the sound stops at the sample end even though the envelope is active
	testing.expect(
		t,
		_song_render_test_channel_peak(&result, 0, 0, 200) > 0,
		"the sample start is silent",
	)
	testing.expect_value(t, _song_render_test_channel_peak(&result, 0, 200, 2000), f64(0))
}

@(test)
song_render_sf2_envelope_has_attack_hold_decay_and_release :: proc(t: ^testing.T) {
	// Given a voice with a 100 ms attack, hold, decay, and release and a 0.5
	// sustain level at 1000 frames per second
	voice := _Song_Render_Voice {
		start_frame = 0,
		attack      = 0.1,
		hold        = 0.1,
		decay       = 0.1,
		sustain     = 0.5,
		release     = 0.1,
	}

	// When the level is read inside each stage
	attack, _ := _song_render_voice_envelope(&voice, 50, 1000)
	hold_start, _ := _song_render_voice_envelope(&voice, 100, 1000)
	hold, _ := _song_render_voice_envelope(&voice, 150, 1000)
	decay_start, _ := _song_render_voice_envelope(&voice, 200, 1000)
	decay, _ := _song_render_voice_envelope(&voice, 250, 1000)
	sustain, _ := _song_render_voice_envelope(&voice, 300, 1000)

	// Then the attack rises, the hold stays at one, and the decay falls to the
	// sustain level
	testing.expectf(t, math.abs(attack - 0.5) < 1e-9, "the attack level is %v", attack)
	testing.expectf(t, math.abs(hold_start - 1.0) < 1e-9, "the hold start is %v", hold_start)
	testing.expectf(t, math.abs(hold - 1.0) < 1e-9, "the hold level is %v", hold)
	testing.expectf(t, math.abs(decay_start - 1.0) < 1e-9, "the decay start is %v", decay_start)
	testing.expectf(t, math.abs(decay - 0.75) < 1e-9, "the decay level is %v", decay)
	testing.expectf(t, math.abs(sustain - 0.5) < 1e-9, "the sustain level is %v", sustain)

	// And the release falls from the current level to zero
	voice.releasing = true
	voice.release_frame = 400
	voice.release_level = 0.5
	release, _ := _song_render_voice_envelope(&voice, 450, 1000)
	after, finished := _song_render_voice_envelope(&voice, 500, 1000)
	testing.expectf(t, math.abs(release - 0.25) < 1e-9, "the release level is %v", release)
	testing.expect(t, finished, "the release did not finish")
	testing.expect_value(t, after, f64(0))
}

@(test)
song_render_sf2_pan_and_attenuation_move_energy :: proc(t: ^testing.T) {
	// Given a constant sample panned hard right and a second font with 60
	// centibels of attenuation
	pcm: [200]i16
	_song_render_test_fill_constant(pcm[:], 12000)
	pan_spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	pan_spec.igen_count = 3
	pan_spec.igen[2] = _Sf2_Test_Generator {
		oper   = 17,
		amount = 500,
	}
	quiet_spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	quiet_spec.igen_count = 3
	quiet_spec.igen[2] = _Sf2_Test_Generator {
		oper   = 48,
		amount = 60,
	}
	plain_spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)

	pan_font, pan_ok := _song_render_test_font_parse(t, &pan_spec)
	defer sf2_destroy(&pan_font)
	quiet_font, quiet_ok := _song_render_test_font_parse(t, &quiet_spec)
	defer sf2_destroy(&quiet_font)
	plain_font, plain_ok := _song_render_test_font_parse(t, &plain_spec)
	defer sf2_destroy(&plain_font)
	if !pan_ok || !quiet_ok || !plain_ok {
		return
	}

	// When each is rendered
	pan_song, pan, pan_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&pan_font,
	)
	defer song_destroy(&pan_song)
	defer song_render_destroy(&pan)
	quiet_song, quiet, quiet_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&quiet_font,
	)
	defer song_destroy(&quiet_song)
	defer song_render_destroy(&quiet)
	plain_song, plain, plain_rendered := _song_render_test_sf2_render(
		t,
		_SONG_RENDER_TEST_SF2,
		&plain_font,
	)
	defer song_destroy(&plain_song)
	defer song_render_destroy(&plain)
	if !pan_rendered || !quiet_rendered || !plain_rendered {
		return
	}

	// Then the pan moves the energy to the right side
	testing.expect(
		t,
		_song_render_test_channel_peak(&pan, 1, 500, 2700) > 0,
		"the right side is silent",
	)
	testing.expect_value(t, _song_render_test_channel_peak(&pan, 0, 500, 2700), f64(0))

	// And the attenuation halves the level
	testing.expect(t, plain.channel_peaks[0] > 0, "the plain note is silent")
	ratio := quiet.channel_peaks[0] / plain.channel_peaks[0]
	testing.expectf(t, math.abs(ratio - 0.501) < 0.02, "the attenuation ratio is %v", ratio)
}

@(test)
song_render_sf2_silent_when_no_zone_matches :: proc(t: ^testing.T) {
	// Given a font whose only zone covers keys 0 to 59
	pcm: [200]i16
	_song_render_test_fill_constant(pcm[:], 8000)
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	spec.igen_count = 3
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x3B00,
	}
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}

	// When C-4 is rendered
	song, result, ok := _song_render_test_sf2_render(t, _SONG_RENDER_TEST_SF2, &font)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// Then the note is counted and the output is silent
	testing.expect_value(t, result.note_counts[0], 1)
	testing.expect_value(t, audio_peak(result.samples), f64(0))
	testing.expect_value(t, result.channel_peaks[0], f64(0))
}

@(test)
song_render_sf2_reports_a_missing_preset :: proc(t: ^testing.T) {
	// Given a song at program 5 and a font with only bank 0 program 0
	pcm: [200]i16
	_song_render_test_fill_constant(pcm[:], 8000)
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}
	text := _song_test_replace(_SONG_RENDER_TEST_SF2, `"program": 0`, `"program": 5`)
	song, ok := _song_render_test_parse(t, text)
	defer song_destroy(&song)
	if !ok {
		return
	}

	// When it is rendered
	result, err := song_render_sf2(&song, &font, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&result)

	// Then the missing preset is an error and nothing is allocated
	testing.expect_value(t, err, Song_Render_Error.Missing_Preset)
	testing.expect(t, result.samples == nil, "the failed render allocated samples")

	// And the font check names the instrument, bank, and program
	report := report_init(context.allocator)
	defer report_destroy(&report)
	testing.expect(t, !song_render_font_check(&song, &font, &report), "the font check passed")
	testing.expect_value(t, report_error_count(&report), 1)
	found := false
	for diagnostic in report.diagnostics {
		if strings.contains(diagnostic.message, `"lead"`) &&
		   strings.contains(diagnostic.message, "bank 0 program 5") {
			found = true
		}
	}
	testing.expect(t, found, "the diagnostic does not name the instrument, bank, and program")
}

@(test)
song_render_sf2_nil_font_uses_the_oscillator :: proc(t: ^testing.T) {
	// Given an sf2 song and no font
	song, ok := _song_render_test_parse(t, _SONG_RENDER_TEST_SF2)
	defer song_destroy(&song)
	if !ok {
		return
	}

	// When it is rendered with a nil font and with song_render
	fallback, fallback_err := song_render_sf2(&song, nil, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&fallback)
	if !testing.expect_value(t, fallback_err, Song_Render_Error.None) {
		return
	}
	control, control_err := song_render(&song, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&control)
	if !testing.expect_value(t, control_err, Song_Render_Error.None) {
		return
	}

	// Then the render matches the oscillator path and is audible
	testing.expect(t, slice.equal(fallback.samples, control.samples), "the fallback differs")
	testing.expect(t, audio_peak(fallback.samples) > 0, "the fallback is silent")
	testing.expect_value(t, fallback.note_counts[0], 1)
}

@(test)
song_render_sf2_keeps_an_osc_instrument :: proc(t: ^testing.T) {
	// Given an osc song and a font
	pcm: [200]i16
	_song_render_test_fill_constant(pcm[:], 8000)
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}

	// When it is rendered with the font
	song, result, ok := _song_render_test_sf2_render(t, _SONG_RENDER_TEST_SIMPLE, &font)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	control, control_err := song_render(&song, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&control)
	if !testing.expect_value(t, control_err, Song_Render_Error.None) {
		return
	}

	// Then the osc voice is unchanged and the font check passes
	testing.expect(t, slice.equal(result.samples, control.samples), "the osc voice changed")
	testing.expect(t, audio_peak(result.samples) > 0, "the osc render is silent")
	testing.expect(t, song_render_font_check(&song, &font, nil), "the osc song needs a preset")
}

@(test)
song_render_sf2_rejects_a_broken_font :: proc(t: ^testing.T) {
	// Given a song and a font whose PCM window is past its data
	song, ok := _song_render_test_parse(t, _SONG_RENDER_TEST_SF2)
	defer song_destroy(&song)
	if !ok {
		return
	}
	broken := Sf2_Font {
		pcm_offset = 8,
		pcm_frames = 16,
	}

	// When it is rendered
	result, err := song_render_sf2(&song, &broken, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&result)

	// Then the font is rejected and nothing is allocated
	testing.expect_value(t, err, Song_Render_Error.Invalid_Soundfont)
	testing.expect(t, result.samples == nil, "the rejected render allocated samples")
}

@(test)
song_render_sf2_is_deterministic :: proc(t: ^testing.T) {
	// Given an sf2 song and a font
	pcm: [200]i16
	_song_render_test_fill_ramp(pcm[:], 100, 100)
	spec := _song_render_test_font(pcm[:], 0, 200, 0, 200, 1)
	font, font_ok := _song_render_test_font_parse(t, &spec)
	defer sf2_destroy(&font)
	if !font_ok {
		return
	}
	song, first, ok := _song_render_test_sf2_render(t, _SONG_RENDER_TEST_SF2, &font)
	defer song_destroy(&song)
	defer song_render_destroy(&first)
	if !ok {
		return
	}

	// When it is rendered a second time
	second, second_err := song_render_sf2(&song, &font, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&second)
	if !testing.expect_value(t, second_err, Song_Render_Error.None) {
		return
	}

	// Then the bytes and the statistics match
	testing.expect(t, audio_peak(first.samples) > 0, "the render is silent")
	testing.expect(t, slice.equal(first.samples, second.samples), "the samples differ")
	testing.expect(t, slice.equal(first.channel_peaks, second.channel_peaks), "the peaks differ")
	testing.expect(t, slice.equal(first.channel_rms, second.channel_rms), "the RMS values differ")
	testing.expect(t, slice.equal(first.note_counts, second.note_counts), "the note counts differ")
}
