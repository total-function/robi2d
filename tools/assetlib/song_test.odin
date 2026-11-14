package assetlib

import "core:math"
import "core:mem"
import "core:os"
import "core:strings"
import "core:testing"

@(private)
_SONG_TEST_VALID :: `{
  "version": 1,
  "name": "test",
  "bpm": 120,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"},
    {"name": "bass", "instrument": "bass"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc"},
    {"id": "bass", "kind": "sf2", "bank": 0, "program": 32}
  ],
  "orders": ["a", "b", "a"],
  "patterns": {
    "a": [
      ["C-4 01 40", "... .. .."],
      ["OFF .. ..", "... .. .."]
    ],
    "b": [
      ["C#4 .. .. V32", "A-0 02 20 P00"],
      ["... .. .. C01", "... .. .. D01"]
    ]
  }
}`

@(private)
_SONG_TEST_DEFAULTS :: `{
  "version": 1,
  "bpm": 100,
  "rows_per_beat": 2,
  "channels": [{"name": "plain", "instrument": "plain"}],
  "instruments": [
    {"id": "plain", "kind": "osc"},
    {"id": "sampled", "kind": "sf2", "bank": 1, "program": 2}
  ],
  "orders": ["a"],
  "patterns": {"a": [["..."]]}
}`

@(private)
_song_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}

@(private)
_song_test_replace :: proc(text, old, new: string) -> string {
	result, _ := strings.replace_all(text, old, new, context.temp_allocator)
	return result
}

@(private)
_song_test_parse :: proc(text, file: string) -> (song: Song, report: Report, err: Song_Error) {
	report = report_init(context.allocator)
	song, err = song_parse(_song_test_bytes(text), file, &report, context.allocator)
	return song, report, err
}

@(private)
_song_test_error :: proc(text: string) -> (err: Song_Error, errors: int, warnings: int) {
	song, report, parse_err := _song_test_parse(text, "test.song.json")
	defer song_destroy(&song)
	defer report_destroy(&report)
	return parse_err, report_error_count(&report), report_warning_count(&report)
}

@(test)
song_parse_reads_the_full_document :: proc(t: ^testing.T) {
	// Given a complete song document
	song, report, err := _song_test_parse(_SONG_TEST_VALID, "test.song.json")
	defer song_destroy(&song)
	defer report_destroy(&report)

	// When it is parsed
	// Then the top-level fields are read
	if !testing.expect_value(t, err, Song_Error.None) {
		return
	}
	testing.expect_value(t, song.version, 1)
	testing.expect_value(t, song.name, "test")
	testing.expect_value(t, song.bpm, 120)
	testing.expect_value(t, song.rows_per_beat, 4)
	testing.expect_value(t, song.source, "test.song.json")
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 0)

	// And the channels resolve their instrument ids to 1-based positions
	testing.expect_value(t, len(song.channels), 2)
	testing.expect_value(t, song.channels[0].name, "lead")
	testing.expect_value(t, song.channels[0].instrument, 1)
	testing.expect_value(t, song.channels[1].name, "bass")
	testing.expect_value(t, song.channels[1].instrument, 2)

	// And the orders resolve to pattern indexes
	testing.expect_value(t, len(song.orders), 3)
	testing.expect_value(t, song.orders[0], 0)
	testing.expect_value(t, song.orders[1], 1)
	testing.expect_value(t, song.orders[2], 0)

	// And the patterns keep sorted names and one cell per channel
	testing.expect_value(t, len(song.patterns), 2)
	testing.expect_value(t, song.patterns[0].name, "a")
	testing.expect_value(t, song.patterns[1].name, "b")
	testing.expect_value(t, len(song.patterns[0].rows), 2)
	testing.expect_value(t, len(song.patterns[0].rows[0].cells), 2)

	// And note names map to MIDI notes
	a_first := song.patterns[0].rows[0].cells[0]
	testing.expect_value(t, a_first.note, 60)
	testing.expect_value(t, a_first.instrument, 1)
	testing.expect_value(t, a_first.volume, 40)
	testing.expect_value(t, a_first.effect.kind, Song_Effect_Kind.None)
	testing.expect_value(t, song.patterns[0].rows[1].cells[0].note, SONG_NOTE_OFF)

	b_first := song.patterns[1].rows[0].cells[0]
	testing.expect_value(t, b_first.note, 61)
	testing.expect_value(t, b_first.instrument, 0)
	testing.expect_value(t, b_first.volume, -1)
	testing.expect_value(t, b_first.effect.kind, Song_Effect_Kind.Set_Volume)
	testing.expect_value(t, b_first.effect.value, 32)

	b_second := song.patterns[1].rows[0].cells[1]
	testing.expect_value(t, b_second.note, 21)
	testing.expect_value(t, b_second.instrument, 2)
	testing.expect_value(t, b_second.volume, 20)
	testing.expect_value(t, b_second.effect.kind, Song_Effect_Kind.Set_Pan)
	testing.expect_value(t, b_second.effect.value, 0)

	// And the empty cell and the remaining effects are read
	testing.expect_value(t, song.patterns[1].rows[1].cells[0].note, SONG_NOTE_EMPTY)
	testing.expect_value(
		t,
		song.patterns[1].rows[1].cells[0].effect.kind,
		Song_Effect_Kind.Note_Cut,
	)
	testing.expect_value(t, song.patterns[1].rows[1].cells[0].effect.value, 1)
	testing.expect_value(
		t,
		song.patterns[1].rows[1].cells[1].effect.kind,
		Song_Effect_Kind.Note_Delay,
	)
	testing.expect_value(t, song.patterns[1].rows[1].cells[1].effect.value, 1)
}

@(test)
song_parse_applies_instrument_defaults :: proc(t: ^testing.T) {
	// Given instruments with no optional fields
	song, report, err := _song_test_parse(_SONG_TEST_DEFAULTS, "test.song.json")
	defer song_destroy(&song)
	defer report_destroy(&report)

	// When the document is parsed
	if !testing.expect_value(t, err, Song_Error.None) {
		return
	}

	// Then the oscillator keeps the documented defaults
	plain := song.instruments[0]
	testing.expect_value(t, plain.kind, Song_Instrument_Kind.Oscillator)
	testing.expect_value(t, plain.wave, Song_Wave.Sine)
	testing.expect_value(t, plain.attack, f64(0.005))
	testing.expect_value(t, plain.decay, f64(0.08))
	testing.expect_value(t, plain.sustain, f64(0.7))
	testing.expect_value(t, plain.release, f64(0.12))
	testing.expect_value(t, plain.volume, f64(0.5))
	testing.expect_value(t, plain.pan, f64(0))
	testing.expect_value(t, plain.bank, 0)
	testing.expect_value(t, plain.program, 0)
	testing.expect(t, !plain.oscillator_fallback, "the oscillator fallback is set")

	// And the sf2 instrument falls back to a triangle wave
	sampled := song.instruments[1]
	testing.expect_value(t, sampled.kind, Song_Instrument_Kind.Sf2)
	testing.expect_value(t, sampled.wave, Song_Wave.Triangle)
	testing.expect_value(t, sampled.bank, 1)
	testing.expect_value(t, sampled.program, 2)
	testing.expect(t, sampled.oscillator_fallback, "the sf2 fallback is not set")

	// And the parse is clean
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 0)
}

@(test)
song_parse_counts_rows_notes_and_duration :: proc(t: ^testing.T) {
	// Given the valid song with a repeated order
	song, report, err := _song_test_parse(_SONG_TEST_VALID, "test.song.json")
	defer song_destroy(&song)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Song_Error.None) {
		return
	}

	// When the song totals are computed
	rows := song_total_rows(&song)
	duration := song_duration(&song)
	notes := song_note_count(&song)

	// Then each order counts every time it plays
	testing.expect_value(t, rows, 6)
	testing.expect_value(t, duration, f64(0.75))
	testing.expect_value(t, notes, 4)
}

@(test)
song_parse_maps_note_names_to_midi_and_hertz :: proc(t: ^testing.T) {
	// Given the notes C-4, C#4, and A-0
	notes := []struct {
		text: string,
		midi: int,
	}{{"C-4", 60}, {"C#4", 61}, {"A-0", 21}}

	// When each note is parsed through a one-cell pattern
	for entry in notes {
		replacement := strings.concatenate({`"`, entry.text, ` 01 40"`}, context.temp_allocator)
		text := _song_test_replace(_SONG_TEST_VALID, `"C-4 01 40"`, replacement)
		song, report, err := _song_test_parse(text, "test.song.json")
		if testing.expect_value(t, err, Song_Error.None) {
			testing.expect_value(t, song.patterns[0].rows[0].cells[0].note, entry.midi)
		}
		song_destroy(&song)
		report_destroy(&report)
	}

	// Then A4 is 440 Hz and middle C is close to 261.63 Hz
	testing.expect_value(t, song_note_frequency(69), f64(440))
	testing.expectf(
		t,
		math.abs(song_note_frequency(60) - 261.625565) < 1e-5,
		"C-4 is %v Hz",
		song_note_frequency(60),
	)
}

@(test)
song_parse_rejects_a_duplicate_key_in_a_large_object :: proc(t: ^testing.T) {
	// Given an instrument with more keys than one map page and a repeated volume
	text := _song_test_replace(
		_SONG_TEST_VALID,
		`{"id": "lead", "kind": "osc"}`,
		`{"id": "lead", "kind": "osc", "attack": 0, "decay": 0, "sustain": 1, "release": 0, "volume": 1, "pan": 0, "volume": 1}`,
	)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the duplicate key is rejected
	testing.expect_value(t, err, Song_Error.Duplicate_Key)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_failed_parse_leaves_nothing_allocated :: proc(t: ^testing.T) {
	// Given a tracking allocator and a document with a bad note
	tracking: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracking, context.allocator)
	defer mem.tracking_allocator_destroy(&tracking)
	allocator := mem.tracking_allocator(&tracking)
	text := _song_test_replace(_SONG_TEST_VALID, `"C-4 01 40"`, `"H-4 01 40"`)
	report := report_init(allocator)

	// When the parse fails
	song, err := song_parse(_song_test_bytes(text), "test.song.json", &report, allocator)
	report_destroy(&report)
	song_destroy(&song, allocator)

	// Then the failed parse left no allocation behind
	testing.expect_value(t, err, Song_Error.Invalid_Field)
	testing.expectf(
		t,
		len(tracking.allocation_map) == 0,
		"%d allocations leaked",
		len(tracking.allocation_map),
	)
}

@(test)
song_parse_rejects_a_bad_version :: proc(t: ^testing.T) {
	// Given a version other than one
	text := _song_test_replace(_SONG_TEST_VALID, `"version": 1`, `"version": 2`)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the version is rejected with a diagnostic
	testing.expect_value(t, err, Song_Error.Unsupported_Version)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_an_unknown_field :: proc(t: ^testing.T) {
	// Given a top-level field that is not in the schema
	text := _song_test_replace(
		_SONG_TEST_VALID,
		`"name": "test",`,
		`"name": "test",
  "extra": 1,`,
	)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the unknown field is rejected
	testing.expect_value(t, err, Song_Error.Invalid_Field)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_a_duplicate_key :: proc(t: ^testing.T) {
	// Given a document with two bpm keys
	text := _song_test_replace(_SONG_TEST_VALID, `"bpm": 120,`, `"bpm": 120,
  "bpm": 120,`)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the duplicate key is rejected
	testing.expect_value(t, err, Song_Error.Duplicate_Key)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_a_missing_field :: proc(t: ^testing.T) {
	// Given a document without a bpm
	text := _song_test_replace(_SONG_TEST_VALID, `"bpm": 120,
`, "")

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the missing field is rejected
	testing.expect_value(t, err, Song_Error.Missing_Field)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_a_bad_cell_token_count :: proc(t: ^testing.T) {
	// Given a cell with two fields
	text := _song_test_replace(_SONG_TEST_VALID, `"OFF .. .."`, `"OFF .."`)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the token count is rejected
	testing.expect_value(t, err, Song_Error.Invalid_Field)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_a_wrong_row_cell_count :: proc(t: ^testing.T) {
	// Given a row with one cell in a two-channel song
	text := _song_test_replace(
		_SONG_TEST_VALID,
		`["... .. .. C01", "... .. .. D01"]`,
		`["... .. .. C01"]`,
	)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the row is rejected
	testing.expect_value(t, err, Song_Error.Invalid_Field)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_an_unknown_instrument_id :: proc(t: ^testing.T) {
	// Given a channel that names an instrument that does not exist
	text := _song_test_replace(_SONG_TEST_VALID, `"instrument": "bass"`, `"instrument": "ghost"`)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the missing instrument is rejected
	testing.expect_value(t, err, Song_Error.Unknown_Instrument)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_an_out_of_range_instrument_number :: proc(t: ^testing.T) {
	// Given a cell that selects instrument 3 in a two-instrument song
	text := _song_test_replace(_SONG_TEST_VALID, `"OFF .. .."`, `"OFF 03 .."`)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the instrument number is rejected
	testing.expect_value(t, err, Song_Error.Unknown_Instrument)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_an_unknown_order :: proc(t: ^testing.T) {
	// Given an order that names a pattern that does not exist
	text := _song_test_replace(
		_SONG_TEST_VALID,
		`"orders": ["a", "b", "a"]`,
		`"orders": ["a", "ghost", "a"]`,
	)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the missing pattern is rejected
	testing.expect_value(t, err, Song_Error.Unknown_Pattern)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_an_unreachable_pattern :: proc(t: ^testing.T) {
	// Given a pattern that no order selects
	text := _song_test_replace(
		_SONG_TEST_VALID,
		`"b": [`,
		`"c": [["... .. ..", "... .. .."]],
    "b": [`,
	)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the unreachable pattern is rejected
	testing.expect_value(t, err, Song_Error.Invalid_Field)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_a_bad_note :: proc(t: ^testing.T) {
	// Given an octave outside the documented range
	text := _song_test_replace(_SONG_TEST_VALID, `"C-4 01 40"`, `"C-9 01 40"`)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the note is rejected
	testing.expect_value(t, err, Song_Error.Invalid_Field)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_a_bad_volume :: proc(t: ^testing.T) {
	// Given a volume above 64
	text := _song_test_replace(_SONG_TEST_VALID, `"C-4 01 40"`, `"C-4 01 65"`)

	// When it is parsed
	err, errors, _ := _song_test_error(text)

	// Then the volume is rejected
	testing.expect_value(t, err, Song_Error.Invalid_Field)
	testing.expect(t, errors > 0, "no error was reported")
}

@(test)
song_parse_rejects_a_bad_effect :: proc(t: ^testing.T) {
	// Given an unknown effect letter and a delay above 15
	unknown := _song_test_replace(_SONG_TEST_VALID, `"C-4 01 40"`, `"C-4 01 40 X01"`)
	delay := _song_test_replace(_SONG_TEST_VALID, `"C-4 01 40"`, `"C-4 01 40 D16"`)
	pan := _song_test_replace(_SONG_TEST_VALID, `"A-0 02 20 P00"`, `"A-0 02 20 Pxx"`)

	// When each is parsed
	unknown_err, unknown_errors, _ := _song_test_error(unknown)
	delay_err, delay_errors, _ := _song_test_error(delay)
	pan_err, pan_errors, _ := _song_test_error(pan)

	// Then each is rejected
	testing.expect_value(t, unknown_err, Song_Error.Invalid_Field)
	testing.expect(t, unknown_errors > 0, "the unknown effect was accepted")
	testing.expect_value(t, delay_err, Song_Error.Invalid_Field)
	testing.expect(t, delay_errors > 0, "the bad delay was accepted")
	testing.expect_value(t, pan_err, Song_Error.Invalid_Field)
	testing.expect(t, pan_errors > 0, "the bad pan was accepted")
}

@(test)
song_parse_rejects_bad_instrument_fields :: proc(t: ^testing.T) {
	// Given an unknown kind, a duplicate id, and an osc bank
	bad_kind := _song_test_replace(_SONG_TEST_VALID, `"kind": "osc"`, `"kind": "piano"`)
	duplicate_id := _song_test_replace(_SONG_TEST_VALID, `"id": "bass"`, `"id": "lead"`)
	osc_bank := _song_test_replace(
		_SONG_TEST_VALID,
		`{"id": "lead", "kind": "osc"}`,
		`{"id": "lead", "kind": "osc", "bank": 0}`,
	)

	// When each is parsed
	kind_err, kind_errors, _ := _song_test_error(bad_kind)
	duplicate_err, duplicate_errors, _ := _song_test_error(duplicate_id)
	bank_err, bank_errors, _ := _song_test_error(osc_bank)

	// Then each is rejected
	testing.expect_value(t, kind_err, Song_Error.Invalid_Field)
	testing.expect(t, kind_errors > 0, "the bad kind was accepted")
	testing.expect_value(t, duplicate_err, Song_Error.Invalid_Field)
	testing.expect(t, duplicate_errors > 0, "the duplicate id was accepted")
	testing.expect_value(t, bank_err, Song_Error.Invalid_Field)
	testing.expect(t, bank_errors > 0, "the osc bank was accepted")
}

@(test)
song_parse_rejects_a_bad_channel :: proc(t: ^testing.T) {
	// Given a duplicate channel name and a channel without an instrument
	duplicate := _song_test_replace(
		_SONG_TEST_VALID,
		`{"name": "bass", "instrument": "bass"}`,
		`{"name": "lead", "instrument": "bass"}`,
	)
	missing := _song_test_replace(
		_SONG_TEST_VALID,
		`{"name": "bass", "instrument": "bass"}`,
		`{"name": "bass"}`,
	)

	// When each is parsed
	duplicate_err, duplicate_errors, _ := _song_test_error(duplicate)
	missing_err, missing_errors, _ := _song_test_error(missing)

	// Then each is rejected
	testing.expect_value(t, duplicate_err, Song_Error.Invalid_Field)
	testing.expect(t, duplicate_errors > 0, "the duplicate name was accepted")
	testing.expect_value(t, missing_err, Song_Error.Missing_Field)
	testing.expect(t, missing_errors > 0, "the missing instrument was accepted")
}

@(test)
song_parse_rejects_a_non_finite_number :: proc(t: ^testing.T) {
	// Given a bpm that is not finite
	text := _song_test_replace(_SONG_TEST_VALID, `"bpm": 120,`, `"bpm": 1e999,`)

	// When it is parsed
	err, _, _ := _song_test_error(text)

	// Then the number is rejected
	testing.expect(t, err != .None, "a non-finite number was accepted")
}

@(test)
song_parse_reports_the_source_and_field_path :: proc(t: ^testing.T) {
	// Given a bad note on the first cell of pattern a
	text := _song_test_replace(_SONG_TEST_VALID, `"C-4 01 40"`, `"H-4 01 40"`)

	// When it is parsed
	song, report, err := _song_test_parse(text, "songs/test.song.json")
	defer song_destroy(&song)
	defer report_destroy(&report)
	testing.expect_value(t, err, Song_Error.Invalid_Field)

	// Then the diagnostic names the source and the JSON field path
	found := false
	for diagnostic in report.diagnostics {
		if diagnostic.file == "songs/test.song.json" && diagnostic.field == "patterns.a.0.0" {
			found = true
		}
	}
	testing.expect(t, found, "the diagnostic does not name the source and field")
}

@(test)
song_load_file_reads_a_file_and_reports_a_missing_one :: proc(t: ^testing.T) {
	// Given a written song file
	directory := _audio_test_temp_directory(t, "robi2d_assetlib_song_load_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path := _audio_test_temp_path(t, directory, "test.song.json")
	if path == "" {
		return
	}
	if !testing.expect(
		t,
		os.write_entire_file(path, _song_test_bytes(_SONG_TEST_VALID)) == nil,
		"cannot write the song",
	) {
		return
	}

	// When the file is loaded
	report := report_init(context.allocator)
	defer report_destroy(&report)
	song, err := song_load_file(path, &report, context.allocator)

	// Then the song parses and keeps the source path
	testing.expect_value(t, err, Song_Error.None)
	testing.expect_value(t, song.source, path)
	testing.expect_value(t, song.bpm, 120)
	song_destroy(&song)

	// When a missing file is loaded
	missing := _audio_test_temp_path(t, directory, "missing.song.json")
	if missing == "" {
		return
	}
	missing_song, missing_err := song_load_file(missing, &report, context.allocator)
	defer song_destroy(&missing_song)

	// Then the read failure is reported
	testing.expect_value(t, missing_err, Song_Error.Read_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the read failure was not reported")
}

@(test)
song_uses_sf2_reports_a_sampled_song :: proc(t: ^testing.T) {
	// Given a song with one osc and one sf2 instrument
	song, report, err := _song_test_parse(_SONG_TEST_VALID, "test.song.json")
	defer song_destroy(&song)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Song_Error.None) {
		return
	}

	// When the song is asked for a soundfont
	// Then it needs one
	testing.expect(t, song_uses_sf2(&song), "the sf2 song does not need a soundfont")

	// And an osc-only song and a nil song do not
	text := _song_test_replace(
		_SONG_TEST_VALID,
		`{"id": "bass", "kind": "sf2", "bank": 0, "program": 32}`,
		`{"id": "bass", "kind": "osc"}`,
	)
	osc_song, osc_report, osc_err := _song_test_parse(text, "test.song.json")
	defer song_destroy(&osc_song)
	defer report_destroy(&osc_report)
	if !testing.expect_value(t, osc_err, Song_Error.None) {
		return
	}
	testing.expect(t, !song_uses_sf2(&osc_song), "the osc song needs a soundfont")
	testing.expect(t, !song_uses_sf2(nil), "a nil song needs a soundfont")
}

@(test)
song_parse_checks_the_sf2_bank_and_program_range :: proc(t: ^testing.T) {
	// Given an sf2 instrument at bank 128 program 0
	drum := _song_test_replace(
		_SONG_TEST_VALID,
		`{"id": "bass", "kind": "sf2", "bank": 0, "program": 32}`,
		`{"id": "bass", "kind": "sf2", "bank": 128, "program": 0}`,
	)

	// When it is parsed
	song, report, err := _song_test_parse(drum, "test.song.json")

	// Then the drum bank is accepted
	if testing.expect_value(t, err, Song_Error.None) {
		testing.expect_value(t, song.instruments[1].bank, 128)
		testing.expect_value(t, song.instruments[1].program, 0)
	}
	song_destroy(&song)
	report_destroy(&report)

	// And a bank of 129, a program of 128, and a negative value are rejected
	cases := []struct {
		text:  string,
		label: string,
	} {
		{_song_test_replace(drum, `"bank": 128`, `"bank": 129`), "bank 129"},
		{_song_test_replace(drum, `"program": 0`, `"program": 128`), "program 128"},
		{_song_test_replace(drum, `"bank": 128`, `"bank": -1`), "bank -1"},
		{_song_test_replace(drum, `"program": 0`, `"program": -1`), "program -1"},
	}
	for entry in cases {
		case_err, errors, _ := _song_test_error(entry.text)
		testing.expectf(
			t,
			case_err == Song_Error.Invalid_Field,
			"%s: got %v",
			entry.label,
			song_error_string(case_err),
		)
		testing.expectf(t, errors > 0, "%s: no error was reported", entry.label)
	}
}
