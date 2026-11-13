package assetlib

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"

// SONG_PREVIEW_WAVE_SUFFIX is the suffix of the waveform preview file.
SONG_PREVIEW_WAVE_SUFFIX :: ".wave.png"

// SONG_PREVIEW_PIANO_SUFFIX is the suffix of the piano roll preview file.
SONG_PREVIEW_PIANO_SUFFIX :: ".piano.png"

// SONG_PREVIEW_WIDTH is the width of both preview images in pixels.
SONG_PREVIEW_WIDTH :: 640

// SONG_PREVIEW_HEIGHT is the height of both preview images in pixels.
SONG_PREVIEW_HEIGHT :: 128

// SONG_PREVIEW_PITCH_COUNT is the MIDI pitch range drawn by the piano roll.
SONG_PREVIEW_PITCH_COUNT :: 128

// Song_Preview_Error names a recoverable song preview failure.
Song_Preview_Error :: enum {
	None,
	Invalid_Argument,
	Write_Failed,
	Allocation_Failed,
}

// song_preview_error_string returns a short message for a song preview error.
song_preview_error_string :: proc(err: Song_Preview_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Argument:
		return "invalid preview argument"
	case .Write_Failed:
		return "preview file write failed"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown song preview error"
}

// _Song_Preview_Note is one note drawn in the piano roll.
//
// end_row is the render row where the note stops. It is the OFF row, the next
// note's start row with that note's delay, or the render end for the last note.
// It is not the cell row of the next event.
@(private)
_Song_Preview_Note :: struct {
	start_row: int,
	end_row:   int,
	note:      int,
	channel:   int,
	delay:     int, // rows the start cell delays the note, from its Dnn effect
}

@(private)
_SONG_PREVIEW_BACKGROUND :: RGBA_Pixel{12, 12, 18, 255}

@(private)
_SONG_PREVIEW_GRID :: RGBA_Pixel{40, 40, 54, 255}

@(private)
_SONG_PREVIEW_WAVE :: RGBA_Pixel{200, 220, 255, 255}

@(private)
_SONG_PREVIEW_CHANNEL_COLORS := [16]RGBA_Pixel {
	{230, 120, 90, 255},
	{110, 190, 250, 255},
	{140, 220, 120, 255},
	{240, 200, 100, 255},
	{200, 140, 240, 255},
	{100, 220, 210, 255},
	{250, 150, 190, 255},
	{180, 180, 250, 255},
	{220, 180, 130, 255},
	{150, 240, 170, 255},
	{250, 160, 120, 255},
	{130, 160, 240, 255},
	{220, 220, 140, 255},
	{190, 130, 200, 255},
	{120, 200, 160, 255},
	{240, 170, 170, 255},
}

// song_preview_write writes the waveform and piano roll previews for a song.
//
// The call creates out_dir when it is missing. name must be a non-empty file
// stem with no path separator. It writes <name>.wave.png and <name>.piano.png,
// both 640x128 and deterministic for the same song and render. A failed write
// adds an error diagnostic to the returned report and sets the error. The
// caller owns the report and frees it with report_destroy.
song_preview_write :: proc(
	song: ^Song,
	result: ^Song_Render,
	out_dir, name: string,
	allocator := context.allocator,
) -> (
	report: Report,
	err: Song_Preview_Error,
) {
	report = report_init(allocator)
	if !_song_preview_source_is_valid(song, result) {
		report_add_error(&report, "", "song", "song or render is invalid")
		return report, .Invalid_Argument
	}
	if !_song_preview_name_is_safe(name) {
		report_add_error(
			&report,
			"",
			"name",
			fmt.tprintf("preview name %q cannot be used in a file path", name),
		)
		return report, .Invalid_Argument
	}
	if out_dir == "" {
		report_add_error(&report, "", "out_dir", "preview output directory is empty")
		return report, .Invalid_Argument
	}
	if !_asset_build_ensure_dir(out_dir) {
		report_add_error(&report, out_dir, "out_dir", "cannot create the preview directory")
		return report, .Write_Failed
	}

	wave, wave_err := _song_preview_draw_wave(result, allocator)
	if wave_err != .None {
		report_add_error(&report, "", "wave", song_preview_error_string(wave_err))
		return report, wave_err
	}
	defer png_write_image_destroy(&wave, allocator)

	notes, notes_ok := _song_preview_collect_notes(song, allocator)
	if !notes_ok {
		report_add_error(&report, "", "piano", song_preview_error_string(.Allocation_Failed))
		return report, .Allocation_Failed
	}
	defer delete(notes, allocator)

	piano, piano_err := _song_preview_draw_piano(song, notes, allocator)
	if piano_err != .None {
		report_add_error(&report, "", "piano", song_preview_error_string(piano_err))
		return report, piano_err
	}
	defer png_write_image_destroy(&piano, allocator)

	wave_path, wave_path_ok := _song_preview_output_path(
		out_dir,
		name,
		SONG_PREVIEW_WAVE_SUFFIX,
		&report,
	)
	if !wave_path_ok {
		return report, .Invalid_Argument
	}
	piano_path, piano_path_ok := _song_preview_output_path(
		out_dir,
		name,
		SONG_PREVIEW_PIANO_SUFFIX,
		&report,
	)
	if !piano_path_ok {
		return report, .Invalid_Argument
	}

	wave_written, wave_write_err := png_write_file(wave_path, wave, allocator)
	if !wave_written {
		report_add_error(&report, wave_path, "path", png_write_error_string(wave_write_err))
		return report, .Write_Failed
	}
	piano_written, piano_write_err := png_write_file(piano_path, piano, allocator)
	if !piano_written {
		report_add_error(&report, piano_path, "path", png_write_error_string(piano_write_err))
		return report, .Write_Failed
	}
	return report, .None
}

@(private)
_song_preview_source_is_valid :: proc(song: ^Song, result: ^Song_Render) -> bool {
	if song == nil || result == nil {
		return false
	}
	if len(song.channels) < 1 || len(song.channels) > 16 {
		return false
	}
	if len(song.orders) < 1 {
		return false
	}
	if song_total_rows(song) < 1 {
		return false
	}
	if result.sample_rate <= 0 || result.frames <= 0 {
		return false
	}
	if len(result.samples) != result.frames * SONG_CHANNELS {
		return false
	}
	return true
}

@(private)
_song_preview_name_is_safe :: proc(name: string) -> bool {
	if name == "" || name == "." || name == ".." {
		return false
	}
	if os.is_absolute_path(name) {
		return false
	}
	if strings.contains(name, "/") || strings.contains(name, "\\") {
		return false
	}
	return true
}

@(private)
_song_preview_output_path :: proc(
	out_dir, name, suffix: string,
	report: ^Report,
) -> (
	path: string,
	ok: bool,
) {
	file_name := fmt.aprintf("%s%s", name, suffix, allocator = context.temp_allocator)
	joined, join_err := os.join_path({out_dir, file_name}, context.temp_allocator)
	if join_err != nil {
		report_add_error(report, out_dir, "path", "cannot build the preview path")
		return "", false
	}
	return joined, true
}

@(private)
_song_preview_draw_wave :: proc(
	result: ^Song_Render,
	allocator: runtime.Allocator,
) -> (
	image: RGBA_Image,
	err: Song_Preview_Error,
) {
	created, create_err := png_write_image_create(
		SONG_PREVIEW_WIDTH,
		SONG_PREVIEW_HEIGHT,
		allocator,
	)
	if create_err != .None {
		if create_err == .Allocation_Failed {
			return {}, .Allocation_Failed
		}
		return {}, .Invalid_Argument
	}
	preview_fill(&created, _SONG_PREVIEW_BACKGROUND)
	center := SONG_PREVIEW_HEIGHT / 2
	preview_rect(&created, 0, center, SONG_PREVIEW_WIDTH, 1, _SONG_PREVIEW_GRID)

	for x in 0 ..< SONG_PREVIEW_WIDTH {
		first := x * result.frames / SONG_PREVIEW_WIDTH
		last := (x + 1) * result.frames / SONG_PREVIEW_WIDTH
		if last <= first {
			last = first + 1
		}
		if last > result.frames {
			last = result.frames
		}
		minimum := 0.0
		maximum := 0.0
		found := false
		for frame in first ..< last {
			for channel in 0 ..< SONG_CHANNELS {
				value := f64(result.samples[frame * SONG_CHANNELS + channel])
				if !found {
					minimum = value
					maximum = value
					found = true
					continue
				}
				minimum = min(minimum, value)
				maximum = max(maximum, value)
			}
		}
		if !found {
			continue
		}
		top := _song_preview_wave_y(maximum)
		bottom := _song_preview_wave_y(minimum)
		if top > bottom {
			top, bottom = bottom, top
		}
		preview_rect(&created, x, top, 1, bottom - top + 1, _SONG_PREVIEW_WAVE)
	}
	return created, .None
}

@(private)
_song_preview_wave_y :: proc(value: f64) -> int {
	clamped := clamp(value, -1.0, 1.0)
	center := f64(SONG_PREVIEW_HEIGHT) / 2
	y := int(math.round(center - clamped * center))
	return clamp(y, 0, SONG_PREVIEW_HEIGHT - 1)
}

// _song_preview_render_rows returns the number of rows both previews span.
//
// It adds the largest Dnn delay to the played rows, the same way song_render
// extends its render length, so a delayed note stays inside the image.
@(private)
_song_preview_render_rows :: proc(song: ^Song) -> int {
	return max(1, song_total_rows(song) + _song_max_note_delay(song))
}

@(private)
_song_preview_collect_notes :: proc(
	song: ^Song,
	allocator: runtime.Allocator,
) -> (
	notes: []_Song_Preview_Note,
	ok: bool,
) {
	count := song_note_count(song)
	result, result_err := make([]_Song_Preview_Note, count, allocator)
	if result_err != nil {
		return nil, false
	}
	render_rows := _song_preview_render_rows(song)
	write := 0
	for channel_index in 0 ..< len(song.channels) {
		active := false
		start_row := 0
		note := 0
		delay := 0
		row_number := 0
		for order in song.orders {
			if order < 0 || order >= len(song.patterns) {
				continue
			}
			for row in song.patterns[order].rows {
				cell := row.cells[channel_index]
				next_delay := 0
				if cell.effect.kind == .Note_Delay {
					next_delay = cell.effect.value
				}
				if cell.note >= 0 {
					if active {
						result[write] = _Song_Preview_Note {
							start_row = start_row,
							end_row   = row_number + next_delay,
							note      = note,
							channel   = channel_index,
							delay     = delay,
						}
						write += 1
					}
					active = true
					start_row = row_number
					note = cell.note
					delay = next_delay
				} else if cell.note == SONG_NOTE_OFF && active {
					result[write] = _Song_Preview_Note {
						start_row = start_row,
						end_row   = row_number,
						note      = note,
						channel   = channel_index,
						delay     = delay,
					}
					write += 1
					active = false
				}
				row_number += 1
			}
		}
		if active {
			result[write] = _Song_Preview_Note {
				start_row = start_row,
				end_row   = render_rows,
				note      = note,
				channel   = channel_index,
				delay     = delay,
			}
			write += 1
		}
	}
	return result[:write], true
}

@(private)
_song_preview_draw_piano :: proc(
	song: ^Song,
	notes: []_Song_Preview_Note,
	allocator: runtime.Allocator,
) -> (
	image: RGBA_Image,
	err: Song_Preview_Error,
) {
	created, create_err := png_write_image_create(
		SONG_PREVIEW_WIDTH,
		SONG_PREVIEW_HEIGHT,
		allocator,
	)
	if create_err != .None {
		if create_err == .Allocation_Failed {
			return {}, .Allocation_Failed
		}
		return {}, .Invalid_Argument
	}
	preview_fill(&created, _SONG_PREVIEW_BACKGROUND)

	low_note := 48
	high_note := 72
	found := false
	lowest := 0
	highest := 0
	for note in notes {
		if note.channel < 0 || note.channel >= len(_SONG_PREVIEW_CHANNEL_COLORS) {
			continue
		}
		if !found {
			lowest = note.note
			highest = note.note
			found = true
			continue
		}
		lowest = min(lowest, note.note)
		highest = max(highest, note.note)
	}
	if found {
		low_octave := clamp(lowest, 0, SONG_PREVIEW_PITCH_COUNT - 1) / 12
		high_octave := clamp(highest, 0, SONG_PREVIEW_PITCH_COUNT - 1) / 12
		low_note = low_octave * 12
		high_note = (high_octave + 1) * 12 - 1
	}
	span := max(11, high_note - low_note)

	for octave in low_note / 12 ..= high_note / 12 + 1 {
		line_note := octave * 12
		if line_note < low_note || line_note > high_note + 1 {
			continue
		}
		y := _song_preview_pitch_y(line_note, low_note, span)
		preview_rect(&created, 0, y, SONG_PREVIEW_WIDTH, 1, _SONG_PREVIEW_GRID)
	}

	render_rows := _song_preview_render_rows(song)
	cell := max(1, (SONG_PREVIEW_HEIGHT - 1) / (span + 1))
	note_height := max(1, cell * 3 / 4)
	for note in notes {
		if note.channel < 0 || note.channel >= len(_SONG_PREVIEW_CHANNEL_COLORS) {
			continue
		}
		start_x := _song_preview_row_x(note.start_row + note.delay, render_rows)
		end_x := _song_preview_row_x(note.end_row, render_rows)
		if end_x <= start_x {
			end_x = start_x + 1
		}
		if start_x >= SONG_PREVIEW_WIDTH {
			continue
		}
		y := _song_preview_pitch_y(note.note, low_note, span)
		if y + note_height > SONG_PREVIEW_HEIGHT {
			y = SONG_PREVIEW_HEIGHT - note_height
		}
		color := _SONG_PREVIEW_CHANNEL_COLORS[note.channel]
		preview_rect(&created, start_x, y, end_x - start_x, note_height, color)
	}
	return created, .None
}

// _song_preview_row_x maps a song row to a preview x column.
//
// row 0 is the left edge and render_rows is the right edge. Both images use the
// same span, so a delayed note lines up with the waveform. The result is
// clamped to 0 and SONG_PREVIEW_WIDTH.
@(private)
_song_preview_row_x :: proc(row, render_rows: int) -> int {
	if render_rows < 1 {
		return 0
	}
	x := row * SONG_PREVIEW_WIDTH / render_rows
	return clamp(x, 0, SONG_PREVIEW_WIDTH)
}

@(private)
_song_preview_pitch_y :: proc(note, low_note, span: int) -> int {
	offset := clamp(note - low_note, 0, span)
	last := SONG_PREVIEW_HEIGHT - 1
	y := last - offset * last / span
	return clamp(y, 0, last)
}
