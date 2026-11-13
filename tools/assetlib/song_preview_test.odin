package assetlib

import "core:fmt"
import "core:image"
import "core:image/png"
import "core:os"
import "core:slice"
import "core:testing"

@(private)
_SONG_PREVIEW_TEST_SONG :: `{
  "version": 1,
  "bpm": 200,
  "rows_per_beat": 4,
  "channels": [
    {"name": "lead", "instrument": "lead"},
    {"name": "bass", "instrument": "bass"}
  ],
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "saw", "attack": 0, "decay": 0, "sustain": 1, "release": 0.02, "volume": 0.4, "pan": -0.5},
    {"id": "bass", "kind": "osc", "wave": "square", "attack": 0, "decay": 0, "sustain": 1, "release": 0.02, "volume": 0.3, "pan": 0.5}
  ],
  "orders": ["a", "a"],
  "patterns": {"a": [
    ["C-4 01 64", "A-1 02 64"],
    ["...", "..."],
    ["E-4 .. ..", "..."],
    ["OFF .. ..", "OFF .. .."],
    ["G-4 .. ..", "A-1 .. .."],
    ["...", "..."],
    ["OFF .. ..", "OFF .. .."],
    ["...", "..."]
  ]}
}`

@(private)
_SONG_PREVIEW_TEST_DELAY :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [["C-4 .. .. D15"]]}
}`

@(private)
_SONG_PREVIEW_TEST_DELAY_OFF :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [
    ["C-4 .. .. D04"],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["OFF .. .."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."]
  ]}
}`

@(private)
_SONG_PREVIEW_TEST_DELAY_NEXT :: `{
  "version": 1,
  "bpm": 240,
  "rows_per_beat": 4,
  "channels": [{"name": "lead", "instrument": "lead"}],
  "instruments": [{"id": "lead", "kind": "osc", "wave": "sine", "attack": 0, "decay": 0, "sustain": 1, "release": 0.01, "volume": 1, "pan": 0}],
  "orders": ["a"],
  "patterns": {"a": [
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["..."],
    ["E-4 .. .. D04"],
    ["..."],
    ["..."],
    ["..."],
    ["G-4 .. .. D10"],
    ["..."],
    ["..."],
    ["..."]
  ]}
}`

@(private)
_song_preview_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}

// _song_preview_test_color_x_range returns the first and last x column that
// holds a pixel of color.
@(private)
_song_preview_test_color_x_range :: proc(
	t: ^testing.T,
	decoded: ^image.Image,
	color: RGBA_Pixel,
	label: string,
) -> (
	first: int,
	last: int,
	ok: bool,
) {
	return _song_preview_test_color_x_range_in_rows(
		t,
		decoded,
		color,
		0,
		decoded.height - 1,
		label,
	)
}

// _song_preview_test_color_x_range_in_rows returns the first and last x column
// that holds a pixel of color on rows y_first to y_last, both inclusive.
@(private)
_song_preview_test_color_x_range_in_rows :: proc(
	t: ^testing.T,
	decoded: ^image.Image,
	color: RGBA_Pixel,
	y_first, y_last: int,
	label: string,
) -> (
	first: int,
	last: int,
	ok: bool,
) {
	first = decoded.width
	last = -1
	for y in max(0, y_first) ..= min(decoded.height - 1, y_last) {
		for x in 0 ..< decoded.width {
			offset := (y * decoded.width + x) * 4
			if decoded.pixels.buf[offset] != color[0] ||
			   decoded.pixels.buf[offset + 1] != color[1] ||
			   decoded.pixels.buf[offset + 2] != color[2] ||
			   decoded.pixels.buf[offset + 3] != color[3] {
				continue
			}
			first = min(first, x)
			last = max(last, x)
			ok = true
		}
	}
	if !testing.expectf(t, ok, "%s has no %v pixels", label, color) {
		return 0, 0, false
	}
	return first, last, true
}

// _song_preview_test_first_wave_x returns the first x column whose waveform
// pixel is off the center line. A silent column draws only the center line.
@(private)
_song_preview_test_first_wave_x :: proc(
	t: ^testing.T,
	decoded: ^image.Image,
) -> (
	first: int,
	ok: bool,
) {
	center := SONG_PREVIEW_HEIGHT / 2
	for x in 0 ..< decoded.width {
		for y in 0 ..< decoded.height {
			if y == center {
				continue
			}
			offset := (y * decoded.width + x) * 4
			if decoded.pixels.buf[offset] != _SONG_PREVIEW_WAVE[0] ||
			   decoded.pixels.buf[offset + 1] != _SONG_PREVIEW_WAVE[1] ||
			   decoded.pixels.buf[offset + 2] != _SONG_PREVIEW_WAVE[2] ||
			   decoded.pixels.buf[offset + 3] != _SONG_PREVIEW_WAVE[3] {
				continue
			}
			return x, true
		}
	}
	testing.expect(t, false, "the waveform has no energy")
	return 0, false
}

@(private)
_song_preview_test_render :: proc(t: ^testing.T) -> (song: Song, result: Song_Render, ok: bool) {
	return _song_preview_test_render_text(t, _SONG_PREVIEW_TEST_SONG, "test.song.json")
}

@(private)
_song_preview_test_render_text :: proc(
	t: ^testing.T,
	text, path: string,
) -> (
	song: Song,
	result: Song_Render,
	ok: bool,
) {
	report := report_init(context.allocator)
	defer report_destroy(&report)
	parsed, parse_err := song_parse(
		_song_preview_test_bytes(text),
		path,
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

// _song_preview_test_piano_roll writes and decodes the piano roll preview for
// one song source. The caller destroys the image with image.destroy.
@(private)
_song_preview_test_piano_roll :: proc(
	t: ^testing.T,
	text, name, temp_pattern: string,
) -> (
	piano: ^image.Image,
	ok: bool,
) {
	song, result, render_ok := _song_preview_test_render_text(
		t,
		text,
		fmt.aprintf("%s.song.json", name, allocator = context.temp_allocator),
	)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !render_ok {
		return nil, false
	}
	root := _asset_build_test_temp(t, temp_pattern)
	if root == "" {
		return nil, false
	}
	defer os.remove_all(root)
	out_dir := _asset_build_test_join(t, root, "out")
	if out_dir == "" {
		return nil, false
	}
	report, err := song_preview_write(&song, &result, out_dir, name, context.allocator)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Song_Preview_Error.None) {
		return nil, false
	}
	piano_name := fmt.aprintf(
		"%s%s",
		name,
		SONG_PREVIEW_PIANO_SUFFIX,
		allocator = context.temp_allocator,
	)
	piano_bytes := _asset_build_test_bytes(t, _asset_build_test_join(t, out_dir, piano_name))
	if piano_bytes == nil {
		return nil, false
	}
	decoded, decode_err := png.load_from_bytes(
		piano_bytes,
		{.alpha_add_if_missing},
		context.allocator,
	)
	if !testing.expectf(t, decode_err == nil, "the piano roll cannot be decoded: %v", decode_err) {
		return nil, false
	}
	return decoded, true
}

@(private)
_song_preview_test_u32be :: proc(data: []byte, offset: int) -> u32 {
	return(
		u32(data[offset]) << 24 |
		u32(data[offset + 1]) << 16 |
		u32(data[offset + 2]) << 8 |
		u32(data[offset + 3]) \
	)
}

@(private)
_song_preview_test_is_png :: proc(t: ^testing.T, data: []byte, path: string) -> bool {
	signature := []u8{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'}
	if !testing.expectf(t, len(data) > 24, "%s is too short for a PNG", path) {
		return false
	}
	if !testing.expectf(t, slice.equal(data[:8], signature), "%s has no PNG signature", path) {
		return false
	}
	if !testing.expectf(
		t,
		slice.equal(data[12:16], []u8{'I', 'H', 'D', 'R'}),
		"%s has no IHDR chunk",
		path,
	) {
		return false
	}
	width := _song_preview_test_u32be(data, 16)
	height := _song_preview_test_u32be(data, 20)
	testing.expectf(
		t,
		width == SONG_PREVIEW_WIDTH && height == SONG_PREVIEW_HEIGHT,
		"%s is %dx%d",
		path,
		width,
		height,
	)
	return true
}

@(test)
song_preview_writes_two_deterministic_pngs :: proc(t: ^testing.T) {
	// Given a rendered song and two missing output directories
	song, result, ok := _song_preview_test_render(t)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	root := _asset_build_test_temp(t, "robi2d_assetlib_song_preview_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	first_dir := _asset_build_test_join(t, root, "first/out")
	second_dir := _asset_build_test_join(t, root, "second/out")
	if first_dir == "" || second_dir == "" {
		return
	}

	// When both previews are written to each directory
	first_report, first_err := song_preview_write(
		&song,
		&result,
		first_dir,
		"demo",
		context.allocator,
	)
	defer report_destroy(&first_report)
	if !testing.expect_value(t, first_err, Song_Preview_Error.None) {
		return
	}
	testing.expect(t, !report_has_errors(&first_report), "the first preview reported an error")
	second_report, second_err := song_preview_write(
		&song,
		&result,
		second_dir,
		"demo",
		context.allocator,
	)
	defer report_destroy(&second_report)
	if !testing.expect_value(t, second_err, Song_Preview_Error.None) {
		return
	}
	testing.expect(t, !report_has_errors(&second_report), "the second preview reported an error")

	// Then both output directories exist and hold both PNGs
	testing.expect(t, os.is_directory(first_dir), "the preview directory was not created")
	testing.expect(t, os.is_directory(second_dir), "the second preview directory was not created")
	wave_path := _asset_build_test_join(t, first_dir, "demo.wave.png")
	piano_path := _asset_build_test_join(t, first_dir, "demo.piano.png")
	if wave_path == "" || piano_path == "" {
		return
	}
	if !testing.expect(t, os.is_file(wave_path), "the waveform file is missing") {
		return
	}
	if !testing.expect(t, os.is_file(piano_path), "the piano roll file is missing") {
		return
	}

	// And each file is a 640x128 PNG
	first_wave := _asset_build_test_bytes(t, wave_path)
	first_piano := _asset_build_test_bytes(t, piano_path)
	if first_wave == nil || first_piano == nil {
		return
	}
	if !testing.expect(t, len(first_wave) > 0, "the waveform file is empty") {
		return
	}
	if !testing.expect(t, len(first_piano) > 0, "the piano roll file is empty") {
		return
	}
	_song_preview_test_is_png(t, first_wave, wave_path)
	_song_preview_test_is_png(t, first_piano, piano_path)

	// And a second write produces the same bytes
	second_wave := _asset_build_test_bytes(
		t,
		_asset_build_test_join(t, second_dir, "demo.wave.png"),
	)
	second_piano := _asset_build_test_bytes(
		t,
		_asset_build_test_join(t, second_dir, "demo.piano.png"),
	)
	if second_wave == nil || second_piano == nil {
		return
	}
	testing.expect(t, slice.equal(first_wave, second_wave), "the waveform bytes differ")
	testing.expect(t, slice.equal(first_piano, second_piano), "the piano roll bytes differ")
}

@(test)
song_preview_rejects_a_name_with_a_path_separator :: proc(t: ^testing.T) {
	// Given a rendered song and a name that holds a separator
	song, result, ok := _song_preview_test_render(t)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	root := _asset_build_test_temp(t, "robi2d_assetlib_song_preview_name_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	out_dir := _asset_build_test_join(t, root, "out")
	if out_dir == "" {
		return
	}

	// When the preview is written
	report, err := song_preview_write(&song, &result, out_dir, "bad/name", context.allocator)
	defer report_destroy(&report)

	// Then the name is rejected and reported, and nothing is written
	testing.expect_value(t, err, Song_Preview_Error.Invalid_Argument)
	testing.expect(t, report_has_errors(&report), "the unsafe name was not reported")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, root, "name.wave.png")),
		"a preview escaped the output directory",
	)
}

@(test)
song_preview_reports_a_failed_write :: proc(t: ^testing.T) {
	// Given an output path that is a directory
	song, result, ok := _song_preview_test_render(t)
	defer song_destroy(&song)
	defer song_render_destroy(&result)
	if !ok {
		return
	}
	root := _asset_build_test_temp(t, "robi2d_assetlib_song_preview_fail_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	out_dir := _asset_build_test_join(t, root, "out")
	blocked := _asset_build_test_join(t, out_dir, "demo.wave.png")
	if out_dir == "" || blocked == "" {
		return
	}
	if !testing.expect(
		t,
		os.make_directory_all(blocked) == nil,
		"cannot create the blocking directory",
	) {
		return
	}

	// When the preview is written
	report, err := song_preview_write(&song, &result, out_dir, "demo", context.allocator)
	defer report_destroy(&report)

	// Then the write failure is a report error, not a crash
	testing.expect_value(t, err, Song_Preview_Error.Write_Failed)
	testing.expect(t, report_has_errors(&report), "the failed write was not reported")
}

@(test)
song_preview_puts_a_delayed_note_on_the_delay_tail :: proc(t: ^testing.T) {
	// Given a one-row song whose only note is delayed by 15 rows
	report := report_init(context.allocator)
	defer report_destroy(&report)
	song, parse_err := song_parse(
		_song_preview_test_bytes(_SONG_PREVIEW_TEST_DELAY),
		"delay.song.json",
		&report,
		context.allocator,
	)
	defer song_destroy(&song)
	if !testing.expect_value(t, parse_err, Song_Error.None) {
		return
	}
	result, render_err := song_render(&song, SONG_SAMPLE_RATE, context.allocator)
	defer song_render_destroy(&result)
	if !testing.expect_value(t, render_err, Song_Render_Error.None) {
		return
	}
	root := _asset_build_test_temp(t, "robi2d_assetlib_song_preview_delay_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	first_dir := _asset_build_test_join(t, root, "first/out")
	second_dir := _asset_build_test_join(t, root, "second/out")
	if first_dir == "" || second_dir == "" {
		return
	}

	// When both previews are written to each directory
	first_report, first_err := song_preview_write(
		&song,
		&result,
		first_dir,
		"delay",
		context.allocator,
	)
	defer report_destroy(&first_report)
	if !testing.expect_value(t, first_err, Song_Preview_Error.None) {
		return
	}
	second_report, second_err := song_preview_write(
		&song,
		&result,
		second_dir,
		"delay",
		context.allocator,
	)
	defer report_destroy(&second_report)
	if !testing.expect_value(t, second_err, Song_Preview_Error.None) {
		return
	}
	first_wave := _asset_build_test_bytes(
		t,
		_asset_build_test_join(t, first_dir, "delay.wave.png"),
	)
	first_piano := _asset_build_test_bytes(
		t,
		_asset_build_test_join(t, first_dir, "delay.piano.png"),
	)
	second_wave := _asset_build_test_bytes(
		t,
		_asset_build_test_join(t, second_dir, "delay.wave.png"),
	)
	second_piano := _asset_build_test_bytes(
		t,
		_asset_build_test_join(t, second_dir, "delay.piano.png"),
	)
	if first_wave == nil || first_piano == nil || second_wave == nil || second_piano == nil {
		return
	}

	// Then each image is deterministic
	testing.expect(t, slice.equal(first_wave, second_wave), "the waveform bytes differ")
	testing.expect(t, slice.equal(first_piano, second_piano), "the piano roll bytes differ")

	// And the row helper maps the left edge and the delayed row to their columns
	testing.expect_value(t, _song_preview_row_x(0, 16), 0)
	testing.expect_value(t, _song_preview_row_x(15, 16), 600)

	// And the piano roll draws the note on the right side, not at column 0
	piano, piano_decode_err := png.load_from_bytes(
		first_piano,
		{.alpha_add_if_missing},
		context.allocator,
	)
	if !testing.expectf(
		t,
		piano_decode_err == nil,
		"the piano roll cannot be decoded: %v",
		piano_decode_err,
	) {
		return
	}
	defer image.destroy(piano, context.allocator)
	note_first, note_last, note_ok := _song_preview_test_color_x_range(
		t,
		piano,
		_SONG_PREVIEW_CHANNEL_COLORS[0],
		"the piano roll",
	)
	if !note_ok {
		return
	}
	testing.expect_value(t, note_first, 600)
	testing.expect_value(t, note_last, SONG_PREVIEW_WIDTH - 1)

	// And the waveform energy starts at the same column
	wave, wave_decode_err := png.load_from_bytes(
		first_wave,
		{.alpha_add_if_missing},
		context.allocator,
	)
	if !testing.expectf(
		t,
		wave_decode_err == nil,
		"the waveform cannot be decoded: %v",
		wave_decode_err,
	) {
		return
	}
	defer image.destroy(wave, context.allocator)
	wave_first, wave_ok := _song_preview_test_first_wave_x(t, wave)
	if !wave_ok {
		return
	}
	testing.expectf(
		t,
		abs(wave_first - note_first) <= 1,
		"the waveform starts at column %d and the note at column %d",
		wave_first,
		note_first,
	)
}

@(test)
song_preview_ends_a_delayed_note_at_the_off_row :: proc(t: ^testing.T) {
	// Given a song with a delayed note that an OFF row ends
	piano, ok := _song_preview_test_piano_roll(
		t,
		_SONG_PREVIEW_TEST_DELAY_OFF,
		"delay_off",
		"robi2d_assetlib_song_preview_delay_off_*",
	)
	if !ok {
		return
	}
	defer image.destroy(piano, context.allocator)

	// When the piano roll is read
	first, last, range_ok := _song_preview_test_color_x_range(
		t,
		piano,
		_SONG_PREVIEW_CHANNEL_COLORS[0],
		"the piano roll",
	)
	if !range_ok {
		return
	}

	// Then the note starts after its 4-row delay and stops at the OFF row
	// 8 of the 20 rendered rows, not at the OFF row plus the delay
	testing.expect_value(t, first, 128)
	testing.expect_value(t, last, 255)
}

@(test)
song_preview_ends_a_delayed_note_at_the_next_note :: proc(t: ^testing.T) {
	// Given a song with a delayed note followed by a later note with a larger delay
	piano, ok := _song_preview_test_piano_roll(
		t,
		_SONG_PREVIEW_TEST_DELAY_NEXT,
		"delay_next",
		"robi2d_assetlib_song_preview_delay_next_*",
	)
	if !ok {
		return
	}
	defer image.destroy(piano, context.allocator)

	// When the piano roll is read on the rows of each note. Both notes are in
	// the C-4 octave, so the roll spans low note 60 with a span of 11: E-4 draws
	// near y 81 and G-4 near y 47.
	note_a_y := _song_preview_pitch_y(64, 60, 11)
	note_a_first, note_a_last, note_a_ok := _song_preview_test_color_x_range_in_rows(
		t,
		piano,
		_SONG_PREVIEW_CHANNEL_COLORS[0],
		note_a_y - 20,
		note_a_y + 20,
		"the first note",
	)
	if !note_a_ok {
		return
	}
	note_b_y := _song_preview_pitch_y(67, 60, 11)
	note_b_first, note_b_last, note_b_ok := _song_preview_test_color_x_range_in_rows(
		t,
		piano,
		_SONG_PREVIEW_CHANNEL_COLORS[0],
		note_b_y - 20,
		note_b_y + 20,
		"the second note",
	)
	if !note_b_ok {
		return
	}

	// Then the first note starts after its 4-row delay and stops at the start
	// of the second note: row 22 of the 26 rendered rows, not row 16
	testing.expect_value(t, note_a_first, 295)
	testing.expect_value(t, note_a_last, 540)
	// And the second note starts at row 22 and runs to the render end
	testing.expect_value(t, note_b_first, 541)
	testing.expect_value(t, note_b_last, SONG_PREVIEW_WIDTH - 1)
}
