package assetlib

import "core:bytes"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import "core:slice"
import "core:testing"

@(private)
_SONG_CHECK_TEST_SOUNDFONT_SHA256 :: "74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"

@(test)
song_check_report_json_includes_the_soundfont_fields :: proc(t: ^testing.T) {
	// Given a clean analysis
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	report, analyze_err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)
	if !testing.expect_value(t, analyze_err, Song_Check_Error.None) {
		return
	}

	// When the font is set twice
	if !testing.expect(
		t,
		song_check_report_set_soundfont(
			&report,
			"FluidR3_GM.sf2",
			_SONG_CHECK_TEST_SOUNDFONT_SHA256,
		),
		"the first soundfont set failed",
	) {
		return
	}
	if !testing.expect(
		t,
		song_check_report_set_soundfont(&report, "Other.sf2", _SONG_CHECK_TEST_SOUNDFONT_SHA256),
		"the second soundfont set failed",
	) {
		return
	}
	data, data_ok := song_check_report_json(&report, context.allocator)
	if !testing.expect(t, data_ok, "the report JSON failed") {
		return
	}
	defer delete(data, context.allocator)

	// Then the JSON names the second font and its hash
	testing.expect(t, bytes.contains(data, _song_check_test_bytes(`"soundfont": "Other.sf2"`)))
	testing.expect(
		t,
		bytes.contains(
			data,
			_song_check_test_bytes(
				`"soundfont_sha256": "74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"`,
			),
		),
	)
	testing.expect(
		t,
		!bytes.contains(data, _song_check_test_bytes(`"FluidR3_GM.sf2"`)),
		"the old font name survived the second set",
	)
}

@(test)
song_check_report_print_writes_the_soundfont_line :: proc(t: ^testing.T) {
	// Given a clean analysis with a font
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	report, analyze_err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)
	if !testing.expect_value(t, analyze_err, Song_Check_Error.None) {
		return
	}
	if !testing.expect(
		t,
		song_check_report_set_soundfont(
			&report,
			"FluidR3_GM.sf2",
			_SONG_CHECK_TEST_SOUNDFONT_SHA256,
		),
		"the soundfont set failed",
	) {
		return
	}
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_song_check_font_print_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path := _audio_test_temp_path(t, directory, "report.txt")
	if path == "" {
		return
	}
	file, open_err := os.open(path, {.Write, .Create, .Trunc})
	if !testing.expect(t, open_err == nil, "cannot open the report file") {
		return
	}

	// When the report is printed
	song_check_report_print(&report, file)
	os.close(file)

	// Then one soundfont line names the font and the hash prefix
	data := _audio_test_read_file(t, path)
	if data == nil {
		return
	}
	testing.expect(
		t,
		bytes.contains(data, _song_check_test_bytes("soundfont: FluidR3_GM.sf2")),
		"the soundfont name line is missing",
	)
	testing.expect(
		t,
		bytes.contains(data, _song_check_test_bytes("sha256 74594e8f4250")),
		"the soundfont hash prefix is missing",
	)
}

@(test)
song_check_report_set_soundfont_frees_the_old_values :: proc(t: ^testing.T) {
	// Given a tracking allocator and a clean analysis
	tracking: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracking, context.allocator)
	defer mem.tracking_allocator_destroy(&tracking)
	allocator := mem.tracking_allocator(&tracking)
	report := report_init(allocator)
	song, parse_err := song_parse(
		_song_check_test_bytes(_SONG_CHECK_TEST_CLEAN),
		"test.song.json",
		&report,
		allocator,
	)
	if !testing.expect_value(t, parse_err, Song_Error.None) {
		report_destroy(&report)
		song_destroy(&song, allocator)
		return
	}
	result, render_err := song_render(&song, SONG_SAMPLE_RATE, allocator)
	if !testing.expect_value(t, render_err, Song_Render_Error.None) {
		report_destroy(&report)
		song_destroy(&song, allocator)
		return
	}
	check, check_err := song_check_analyze(&song, &result, allocator)
	if !testing.expect_value(t, check_err, Song_Check_Error.None) {
		song_check_report_destroy(&check, allocator)
		song_render_destroy(&result, allocator)
		report_destroy(&report)
		song_destroy(&song, allocator)
		return
	}

	// When the font is set twice and the report is destroyed
	testing.expect(
		t,
		song_check_report_set_soundfont(&check, "First.sf2", _SONG_CHECK_TEST_SOUNDFONT_SHA256),
	)
	testing.expect(
		t,
		song_check_report_set_soundfont(&check, "Second.sf2", _SONG_CHECK_TEST_SOUNDFONT_SHA256),
	)
	song_check_report_destroy(&check, allocator)
	song_render_destroy(&result, allocator)
	report_destroy(&report)
	song_destroy(&song, allocator)

	// Then nothing is left allocated
	testing.expectf(
		t,
		len(tracking.allocation_map) == 0,
		"%d allocations leaked",
		len(tracking.allocation_map),
	)
}

@(private)
_SONG_CHECK_TEST_CLEAN :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"},
    {"name": "bass", "instrument": "bass"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 0.5, "pan": 0},
    {"id": "bass", "kind": "osc", "wave": "triangle", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 0.5, "pan": 0}
  ],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 01 64", "A-1 02 64"],
    ["...", "..."],
    ["E-4 .. ..", "..."],
    ["...", "..."],
    ["G-4 .. ..", "..."],
    ["...", "..."],
    ["...", "..."],
    ["OFF .. ..", "OFF .. .."]
  ]}
}`

@(private)
_song_check_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}

@(private)
_song_check_test_render :: proc(
	t: ^testing.T,
	text: string,
) -> (
	song: Song,
	result: Song_Render,
	ok: bool,
) {
	report := report_init(context.allocator)
	defer report_destroy(&report)
	parsed, parse_err := song_parse(
		_song_check_test_bytes(text),
		"test.song.json",
		&report,
		context.allocator,
	)
	if !testing.expect_value(t, parse_err, Song_Error.None) {
		song_destroy(&parsed)
		return {}, {}, false
	}
	rendered, render_err := song_render(&parsed, SONG_SAMPLE_RATE, context.allocator)
	if !testing.expect_value(t, render_err, Song_Render_Error.None) {
		song_destroy(&parsed)
		return {}, {}, false
	}
	return parsed, rendered, true
}

@(test)
song_check_analyze_measures_a_clean_render :: proc(t: ^testing.T) {
	// Given a short two-channel render
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}

	// When the render is analyzed
	report, err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)
	if !testing.expect_value(t, err, Song_Check_Error.None) {
		return
	}

	// Then the totals come from the stereo samples
	testing.expect_value(t, report.sample_rate, SONG_SAMPLE_RATE)
	testing.expect_value(t, report.channels, 2)
	testing.expect_value(t, report.frames, 22050)
	testing.expectf(t, math.abs(report.duration - 0.5) < 1e-9, "duration is %v", report.duration)
	testing.expect(t, report.peak > 0, "the render is silent")
	testing.expect(t, report.rms > 0, "the RMS is zero")
	testing.expect(
		t,
		math.abs(report.dc_offset) <= SONG_CHECK_DC_LIMIT,
		"the clean render has a DC offset",
	)
	testing.expect_value(t, report.clipped_samples, 0)
	testing.expect(t, !report.silent, "the clean render is silent")
	testing.expect_value(t, report.note_count, song_note_count(&song))
	testing.expect_value(t, report.note_count, 4)

	// And one entry per channel carries the render statistics
	if !testing.expect_value(t, len(report.per_channel), 2) {
		return
	}
	testing.expect_value(t, report.per_channel[0].name, "lead")
	testing.expect_value(t, report.per_channel[1].name, "bass")
	testing.expect_value(t, report.per_channel[0].notes, result.note_counts[0])
	testing.expect_value(t, report.per_channel[1].notes, result.note_counts[1])
	testing.expect_value(t, report.per_channel[0].notes, 3)
	testing.expect_value(t, report.per_channel[1].notes, 1)
	testing.expect_value(t, report.per_channel[0].peak, result.channel_peaks[0])
	testing.expect_value(t, report.per_channel[1].peak, result.channel_peaks[1])
	testing.expect_value(t, report.per_channel[0].rms, result.channel_rms[0])
	testing.expect_value(t, report.per_channel[1].rms, result.channel_rms[1])
	testing.expect(t, report.per_channel[0].peak > 0, "the lead channel is silent")
	testing.expect(t, report.per_channel[1].peak > 0, "the bass channel is silent")
}

@(test)
song_check_analyze_reports_clipping :: proc(t: ^testing.T) {
	// Given a render with two samples at the clip level
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	result.samples[200] = 1.0
	result.samples[201] = -1.0

	// When the render is analyzed
	report, err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)

	// Then the clipping is reported and counted
	testing.expect_value(t, err, Song_Check_Error.Clipping)
	testing.expect_value(t, report.clipped_samples, 2)
	testing.expect(
		t,
		report.peak >= SONG_CHECK_CLIP_LEVEL,
		"the peak does not reach the clip level",
	)
	testing.expect(t, !report.silent, "the clipped render is silent")
}

@(test)
song_check_analyze_reports_silence :: proc(t: ^testing.T) {
	// Given a render whose samples are all zero
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	for &sample in result.samples {
		sample = 0
	}

	// When the render is analyzed
	report, err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)

	// Then the silence is reported
	testing.expect_value(t, err, Song_Check_Error.Silent)
	testing.expect(t, report.silent, "the silent flag is not set")
	testing.expect_value(t, report.peak, f64(0))
	testing.expect_value(t, report.rms, f64(0))
	testing.expect_value(t, report.clipped_samples, 0)
}

@(test)
song_check_analyze_reports_a_dc_offset :: proc(t: ^testing.T) {
	// Given a render with a constant offset above the limit
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	for &sample in result.samples {
		sample = 0.05
	}

	// When the render is analyzed
	report, err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)

	// Then the offset is reported, and the render is loud enough to not be silent
	testing.expect_value(t, err, Song_Check_Error.Dc_Offset)
	testing.expect(t, !report.silent, "the offset render is silent")
	testing.expectf(
		t,
		math.abs(report.dc_offset - 0.05) < 1e-6,
		"the DC offset is %v",
		report.dc_offset,
	)
	testing.expect(t, math.abs(report.dc_offset) > SONG_CHECK_DC_LIMIT, "the offset is too small")
}

@(test)
song_check_analyze_reports_clipping_before_silence :: proc(t: ^testing.T) {
	// Given a long render with one clipped sample and a very low RMS
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	frames := 2_200_000
	samples, samples_err := make([]f32, frames * SONG_CHANNELS, context.allocator)
	if !testing.expect(t, samples_err == nil, "cannot allocate the long render") {
		return
	}
	delete(result.samples, context.allocator)
	result.samples = samples
	result.frames = frames
	result.samples[0] = 1.0

	// When the render is analyzed
	report, err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)

	// Then the render is both silent and clipped, and clipping wins
	testing.expect(t, report.silent, "the long render is not silent")
	testing.expect_value(t, report.clipped_samples, 1)
	testing.expect_value(t, err, Song_Check_Error.Clipping)
}

@(test)
song_check_error_prefers_clipping_then_silence_then_dc :: proc(t: ^testing.T) {
	// Given every combination of the three check failures
	// When the check error is chosen
	// Then clipping beats silence, silence beats DC, and clean input passes
	testing.expect_value(t, _song_check_error(1, true, 0.5), Song_Check_Error.Clipping)
	testing.expect_value(t, _song_check_error(0, true, 0.5), Song_Check_Error.Silent)
	testing.expect_value(t, _song_check_error(0, false, 0.5), Song_Check_Error.Dc_Offset)
	testing.expect_value(t, _song_check_error(0, false, 0.0), Song_Check_Error.None)
}

@(test)
song_check_analyze_rejects_an_invalid_render :: proc(t: ^testing.T) {
	// Given a parsed song and an empty render
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	empty: Song_Render

	// When the empty render is analyzed
	report, err := song_check_analyze(&song, &empty, context.allocator)
	defer song_check_report_destroy(&report)

	// Then the source is rejected and nothing is allocated
	testing.expect_value(t, err, Song_Check_Error.Invalid_Source)
	testing.expect(t, report.per_channel == nil, "the rejected report allocated channels")
}

@(test)
song_check_report_json_is_valid_sorted_and_stable :: proc(t: ^testing.T) {
	// Given a clean analysis
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	report, analyze_err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)
	if !testing.expect_value(t, analyze_err, Song_Check_Error.None) {
		return
	}

	// When the report is serialized twice
	first, first_ok := song_check_report_json(&report, context.allocator)
	if !testing.expect(t, first_ok, "the report JSON failed") {
		return
	}
	defer delete(first, context.allocator)
	second, second_ok := song_check_report_json(&report, context.allocator)
	if !testing.expect(t, second_ok, "the second report JSON failed") {
		return
	}
	defer delete(second, context.allocator)

	// Then the bytes are stable and the document is valid JSON
	testing.expect(t, slice.equal(first, second), "the report JSON is not stable")
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(first, &fields, allocator = context.temp_allocator)
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	testing.expect(t, unmarshal_err == nil, "the report JSON is not valid JSON")

	// And every expected field is present
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"channels": 2`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"clipped_samples": 0`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"frames": 22050`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"note_count": 4`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"sample_rate": 44100`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"silent": false`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"per_channel": [`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"name": "lead"`)))
	testing.expect(t, bytes.contains(first, _song_check_test_bytes(`"name": "bass"`)))

	// And the top-level keys are sorted
	order := []string {
		"channels",
		"clipped_samples",
		"dc_offset",
		"duration",
		"frames",
		"note_count",
		"peak",
		"per_channel",
		"rms",
		"sample_rate",
		"silent",
	}
	previous := -1
	for key in order {
		needle := fmt.tprintf("\"%s\"", key)
		index := bytes.index(first, _song_check_test_bytes(needle))
		testing.expectf(t, index > previous, "key %q is out of order", key)
		previous = index
	}

	// And one trailing newline ends the document
	if !testing.expect(t, len(first) > 0, "the report JSON is empty") {
		return
	}
	testing.expect_value(t, first[len(first) - 1], u8('\n'))
	testing.expect(
		t,
		len(first) < 2 || first[len(first) - 2] != '\n',
		"the report JSON has more than one trailing newline",
	)
}

@(test)
song_check_report_print_writes_the_totals_and_channels :: proc(t: ^testing.T) {
	// Given a clean analysis and a temp report file
	song, result, ok := _song_check_test_render(t, _SONG_CHECK_TEST_CLEAN)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	report, analyze_err := song_check_analyze(&song, &result, context.allocator)
	defer song_check_report_destroy(&report)
	if !testing.expect_value(t, analyze_err, Song_Check_Error.None) {
		return
	}
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_song_check_print_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path := _audio_test_temp_path(t, directory, "report.txt")
	if path == "" {
		return
	}
	file, open_err := os.open(path, {.Write, .Create, .Trunc})
	if !testing.expect(t, open_err == nil, "cannot open the report file") {
		return
	}

	// When the report is printed
	song_check_report_print(&report, file)
	os.close(file)

	// Then the text is not empty and holds the peak and one line per channel
	data := _audio_test_read_file(t, path)
	if data == nil {
		return
	}
	text := string(data)
	testing.expect(t, len(text) > 0, "the report print is empty")
	testing.expect(
		t,
		bytes.contains(data, _song_check_test_bytes(fmt.tprintf("%.6f", report.peak))),
		"the print does not hold the peak",
	)
	testing.expect(
		t,
		bytes.contains(data, _song_check_test_bytes("lead")),
		"the lead line is missing",
	)
	testing.expect(
		t,
		bytes.contains(data, _song_check_test_bytes("bass")),
		"the bass line is missing",
	)
	testing.expect(
		t,
		bytes.contains(data, _song_check_test_bytes("notes 3")),
		"the lead notes are missing",
	)
}

@(test)
song_check_report_destroy_frees_cleanly :: proc(t: ^testing.T) {
	// Given a tracking allocator and a clean analysis
	tracking: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracking, context.allocator)
	defer mem.tracking_allocator_destroy(&tracking)
	allocator := mem.tracking_allocator(&tracking)
	report := report_init(allocator)
	song, parse_err := song_parse(
		_song_check_test_bytes(_SONG_CHECK_TEST_CLEAN),
		"test.song.json",
		&report,
		allocator,
	)
	if !testing.expect_value(t, parse_err, Song_Error.None) {
		report_destroy(&report)
		song_destroy(&song, allocator)
		return
	}
	result, render_err := song_render(&song, SONG_SAMPLE_RATE, allocator)
	if !testing.expect_value(t, render_err, Song_Render_Error.None) {
		report_destroy(&report)
		song_destroy(&song, allocator)
		return
	}
	check, check_err := song_check_analyze(&song, &result, allocator)
	if !testing.expect_value(t, check_err, Song_Check_Error.None) {
		song_check_report_destroy(&check, allocator)
		song_render_destroy(&result, allocator)
		report_destroy(&report)
		song_destroy(&song, allocator)
		return
	}

	// When the report is destroyed twice
	song_check_report_destroy(&check, allocator)
	song_check_report_destroy(&check, allocator)
	song_render_destroy(&result, allocator)
	report_destroy(&report)
	song_destroy(&song, allocator)

	// Then nothing is left allocated
	testing.expectf(
		t,
		len(tracking.allocation_map) == 0,
		"%d allocations leaked",
		len(tracking.allocation_map),
	)
}
