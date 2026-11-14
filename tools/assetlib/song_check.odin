package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"

// SONG_CHECK_CLIP_LEVEL is the absolute sample value that counts as clipped.
SONG_CHECK_CLIP_LEVEL :: f64(0.999)

// SONG_CHECK_SILENCE_PEAK is the peak below which a render is silent.
SONG_CHECK_SILENCE_PEAK :: f64(0.001)

// SONG_CHECK_SILENCE_RMS is the RMS below which a render is silent.
SONG_CHECK_SILENCE_RMS :: f64(0.0005)

// SONG_CHECK_DC_LIMIT is the largest absolute DC offset a render may hold.
SONG_CHECK_DC_LIMIT :: f64(0.02)

// Song_Check_Channel holds the measured values for one song channel.
//
// name is a clone owned by the report. notes, peak, and rms come from the
// render's per-channel counts and mono channel bus.
Song_Check_Channel :: struct {
	name:  string,
	notes: int,
	peak:  f64,
	rms:   f64,
}

// Song_Check_Report holds the analysis of one rendered song.
//
// duration is frames / sample_rate in seconds. It is the render length, which
// can exceed song_duration when a row uses Dnn. peak, rms, and dc_offset come
// from the stereo samples. per_channel holds one entry per song channel.
// soundfont and soundfont_sha256 are empty unless the caller sets them with
// song_check_report_set_soundfont. The caller owns the report and frees it with
// song_check_report_destroy.
Song_Check_Report :: struct {
	sample_rate:      int,
	channels:         int, // channel count
	frames:           int,
	duration:         f64,
	peak:             f64,
	rms:              f64,
	dc_offset:        f64,
	clipped_samples:  int,
	silent:           bool,
	note_count:       int,
	per_channel:      []Song_Check_Channel,
	soundfont:        string, // font base name, owned
	soundfont_sha256: string, // font file hash, owned
	allocator:        runtime.Allocator, // owns per_channel, its names, and the font strings
}

// Song_Check_Error names a recoverable song analysis failure.
//
// Clipping wins over silence, and silence wins over a DC offset.
Song_Check_Error :: enum {
	None,
	Silent,
	Clipping,
	Dc_Offset,
	Invalid_Source,
	Allocation_Failed,
}

// song_check_error_string returns a short message for a song check error.
song_check_error_string :: proc(err: Song_Check_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Silent:
		return "song is silent"
	case .Clipping:
		return "song clips"
	case .Dc_Offset:
		return "song has a DC offset"
	case .Invalid_Source:
		return "song or render is invalid"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown song check error"
}

// song_check_analyze measures one rendered song and reports the first failure.
//
// The report is filled even when the result is .Silent, .Clipping, or
// .Dc_Offset, so the caller can print it. The caller owns the report and frees
// it with song_check_report_destroy. A source or allocation failure returns a
// zero report.
song_check_analyze :: proc(
	song: ^Song,
	result: ^Song_Render,
	allocator := context.allocator,
) -> (
	report: Song_Check_Report,
	err: Song_Check_Error,
) {
	if !_song_check_source_is_valid(song, result) {
		return {}, .Invalid_Source
	}

	per_channel, channels_err := make([]Song_Check_Channel, len(song.channels), allocator)
	if channels_err != nil {
		return {}, .Allocation_Failed
	}
	names_cloned := 0
	for channel, index in song.channels {
		name, name_err := strings.clone(channel.name, allocator)
		if name_err != nil {
			_song_check_free_channels(per_channel[:names_cloned], allocator)
			delete(per_channel, allocator)
			return {}, .Allocation_Failed
		}
		names_cloned += 1
		per_channel[index] = Song_Check_Channel {
			name  = name,
			notes = result.note_counts[index],
			peak  = result.channel_peaks[index],
			rms   = result.channel_rms[index],
		}
	}

	peak := 0.0
	sum_sq := 0.0
	sum := 0.0
	clipped := 0
	for sample in result.samples {
		value := f64(sample)
		absolute := math.abs(value)
		if absolute > peak {
			peak = absolute
		}
		if absolute >= SONG_CHECK_CLIP_LEVEL {
			clipped += 1
		}
		sum_sq += value * value
		sum += value
	}

	rms := 0.0
	dc_offset := 0.0
	if len(result.samples) > 0 {
		count := f64(len(result.samples))
		rms = math.sqrt(sum_sq / count)
		dc_offset = sum / count
	}
	silent := peak < SONG_CHECK_SILENCE_PEAK || rms < SONG_CHECK_SILENCE_RMS
	duration := 0.0
	if result.sample_rate > 0 {
		duration = f64(result.frames) / f64(result.sample_rate)
	}

	report = Song_Check_Report {
		sample_rate     = result.sample_rate,
		channels        = len(song.channels),
		frames          = result.frames,
		duration        = duration,
		peak            = peak,
		rms             = rms,
		dc_offset       = dc_offset,
		clipped_samples = clipped,
		silent          = silent,
		note_count      = song_note_count(song),
		per_channel     = per_channel,
		allocator       = allocator,
	}
	err = _song_check_error(clipped, silent, dc_offset)
	return report, err
}

// song_check_report_set_soundfont records the font used for the render.
//
// It clones name and sha256 with the report allocator and frees any previous
// values. An empty name clears both fields. It returns false when the report is
// nil or an allocation fails.
song_check_report_set_soundfont :: proc(report: ^Song_Check_Report, name, sha256: string) -> bool {
	if report == nil {
		return false
	}
	use := report.allocator
	if use.procedure == nil {
		use = context.allocator
	}
	cloned_name, name_err := strings.clone(name, use)
	if name_err != nil {
		return false
	}
	cloned_sha256, sha256_err := strings.clone(sha256, use)
	if sha256_err != nil {
		delete(cloned_name, use)
		return false
	}
	delete(report.soundfont, use)
	delete(report.soundfont_sha256, use)
	report.soundfont = cloned_name
	report.soundfont_sha256 = cloned_sha256
	return true
}

// song_check_report_destroy frees the per-channel entries, their names, and the
// soundfont strings.
//
// It uses the allocator stored in the report and is safe to call twice.
song_check_report_destroy :: proc(report: ^Song_Check_Report, allocator := context.allocator) {
	if report == nil {
		return
	}
	use := allocator
	if report.allocator.procedure != nil {
		use = report.allocator
	}
	_song_check_free_channels(report.per_channel, use)
	delete(report.per_channel, use)
	delete(report.soundfont, use)
	delete(report.soundfont_sha256, use)
	report^ = {}
}

// song_check_report_json returns the report as pretty JSON.
//
// The document uses two-space indent, sorted keys, and one trailing newline.
// The same report produces the same bytes. The caller owns the data and frees
// it with the same allocator. A failed call returns nil and false.
song_check_report_json :: proc(
	report: ^Song_Check_Report,
	allocator := context.allocator,
) -> (
	data: []byte,
	ok: bool,
) {
	if report == nil {
		return nil, false
	}
	entries, entries_err := make([]_Song_Check_JSON_Channel, len(report.per_channel), allocator)
	if entries_err != nil {
		return nil, false
	}
	defer delete(entries, allocator)
	for channel, index in report.per_channel {
		entries[index] = _Song_Check_JSON_Channel {
			name  = channel.name,
			notes = channel.notes,
			peak  = channel.peak,
			rms   = channel.rms,
		}
	}
	document := _Song_Check_JSON {
		channels         = report.channels,
		clipped_samples  = report.clipped_samples,
		dc_offset        = report.dc_offset,
		duration         = report.duration,
		frames           = report.frames,
		note_count       = report.note_count,
		peak             = report.peak,
		per_channel      = entries,
		rms              = report.rms,
		sample_rate      = report.sample_rate,
		silent           = report.silent,
		soundfont        = report.soundfont,
		soundfont_sha256 = report.soundfont_sha256,
	}
	options := json.Marshal_Options {
		spec             = .JSON,
		pretty           = true,
		use_spaces       = true,
		spaces           = 2,
		sort_maps_by_key = true,
	}
	encoded, marshal_err := json.marshal(document, options, allocator)
	if marshal_err != nil {
		return nil, false
	}
	with_newline, newline_err := make([]u8, len(encoded) + 1, allocator)
	if newline_err != nil {
		delete(encoded, allocator)
		return nil, false
	}
	copy(with_newline, encoded)
	with_newline[len(encoded)] = '\n'
	delete(encoded, allocator)
	return with_newline, true
}

// song_check_report_print writes one short human-readable block.
//
// The first line holds the render totals, then one line per channel. It
// writes nothing when report or file is nil.
song_check_report_print :: proc(report: ^Song_Check_Report, file: ^os.File) {
	if report == nil || file == nil {
		return
	}
	fmt.fprintf(
		file,
		"song check: %d Hz, %d channels, %d frames, %.3f s\n",
		report.sample_rate,
		report.channels,
		report.frames,
		report.duration,
	)
	if report.soundfont != "" {
		prefix := report.soundfont_sha256
		if len(prefix) > 12 {
			prefix = prefix[:12]
		}
		if prefix != "" {
			fmt.fprintf(file, "  soundfont: %s sha256 %s\n", report.soundfont, prefix)
		} else {
			fmt.fprintf(file, "  soundfont: %s\n", report.soundfont)
		}
	}
	fmt.fprintf(
		file,
		"  peak %.6f  rms %.6f  dc %.6f  clipped %d  silent %v  notes %d\n",
		report.peak,
		report.rms,
		report.dc_offset,
		report.clipped_samples,
		report.silent,
		report.note_count,
	)
	for channel in report.per_channel {
		fmt.fprintf(
			file,
			"  %s: notes %d  peak %.6f  rms %.6f\n",
			channel.name,
			channel.notes,
			channel.peak,
			channel.rms,
		)
	}
}

@(private)
_Song_Check_JSON_Channel :: struct {
	name:  string,
	notes: int,
	peak:  f64,
	rms:   f64,
}

// _Song_Check_JSON holds the JSON field order. The fields are declared in
// sorted order, because the encoder writes struct fields in declaration order.
// The soundfont fields are omitted when empty.
@(private)
_Song_Check_JSON :: struct {
	channels:         int,
	clipped_samples:  int,
	dc_offset:        f64,
	duration:         f64,
	frames:           int,
	note_count:       int,
	peak:             f64,
	per_channel:      []_Song_Check_JSON_Channel,
	rms:              f64,
	sample_rate:      int,
	silent:           bool,
	soundfont:        string `json:"soundfont,omitempty"`,
	soundfont_sha256: string `json:"soundfont_sha256,omitempty"`,
}

@(private)
_song_check_source_is_valid :: proc(song: ^Song, result: ^Song_Render) -> bool {
	if song == nil || result == nil {
		return false
	}
	if len(song.channels) < 1 || len(song.channels) > 16 {
		return false
	}
	if result.sample_rate <= 0 || result.frames <= 0 {
		return false
	}
	if len(result.samples) != result.frames * SONG_CHANNELS {
		return false
	}
	if len(result.channel_peaks) != len(song.channels) ||
	   len(result.channel_rms) != len(song.channels) ||
	   len(result.note_counts) != len(song.channels) {
		return false
	}
	return true
}

// _song_check_error applies the documented precedence: clipping, then silence,
// then a DC offset.
@(private)
_song_check_error :: proc(clipped_samples: int, silent: bool, dc_offset: f64) -> Song_Check_Error {
	if clipped_samples > 0 {
		return .Clipping
	}
	if silent {
		return .Silent
	}
	if math.abs(dc_offset) > SONG_CHECK_DC_LIMIT {
		return .Dc_Offset
	}
	return .None
}

@(private)
_song_check_free_channels :: proc(channels: []Song_Check_Channel, allocator: runtime.Allocator) {
	for channel in channels {
		delete(channel.name, allocator)
	}
}
