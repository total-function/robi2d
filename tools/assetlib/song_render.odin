package assetlib

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

// SONG_SAMPLE_RATE is the render rate for every song in hertz.
SONG_SAMPLE_RATE :: 44100

// SONG_CHANNELS is the render channel count. Songs are always stereo.
SONG_CHANNELS :: 2

// SONG_RENDER_VELOCITY is the note-on velocity for a sampled voice.
//
// M5 has no velocity column, so every note plays at this velocity.
SONG_RENDER_VELOCITY :: 100

// SONG_RENDER_MAX_VOICES_PER_NOTE is the largest number of sampled voices that
// one note may start.
SONG_RENDER_MAX_VOICES_PER_NOTE :: 8

// Song_Render_Error names a recoverable song render or write failure.
Song_Render_Error :: enum {
	None,
	Invalid_Sample_Rate,
	Invalid_Song,
	Invalid_Instrument,
	Invalid_Soundfont,
	Missing_Preset,
	Allocation_Failed,
}

// song_render_error_string returns a short message for a song render error.
song_render_error_string :: proc(err: Song_Render_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Sample_Rate:
		return "sample rate must be greater than zero"
	case .Invalid_Song:
		return "song is invalid"
	case .Invalid_Instrument:
		return "song instrument is invalid"
	case .Invalid_Soundfont:
		return "soundfont is invalid"
	case .Missing_Preset:
		return "soundfont has no preset for a song instrument"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown song render error"
}

// Song_Render is one rendered song.
//
// samples holds interleaved stereo float samples, left then right. frames is
// the number of stereo frames, so len(samples) is frames * 2. channel_peaks and
// channel_rms hold one value per song channel, taken from the mono channel bus.
// note_counts holds one note count per song channel. The caller owns every
// slice and frees them with song_render_destroy.
Song_Render :: struct {
	samples:       []f32,
	sample_rate:   int,
	frames:        int,
	channel_peaks: []f64,
	channel_rms:   []f64,
	note_counts:   []int,
	allocator:     runtime.Allocator, // owns every slice above
}

@(private = "file")
_SONG_RENDER_NOISE_SEED :: 0x534F4E47

@(private = "file")
_Song_Render_Event_Kind :: enum {
	Note,
	Off,
	Cut,
}

@(private = "file")
_Song_Render_Event :: struct {
	frame:         int,
	sequence:      int,
	kind:          _Song_Render_Event_Kind,
	note:          int,
	instrument:    int, // 0-based
	column_volume: int,
	effect_volume: int,
	pan:           f64,
	channel_pan:   f64, // (pan - 64) / 64, -1 to 1
}

@(private = "file")
_Song_Render_State :: struct {
	instrument:    int, // 1-based
	column_volume: int,
	effect_volume: int,
	pan:           int, // 0 to 64
}

@(private)
_Song_Render_Voice_Kind :: enum {
	Oscillator,
	Sf2,
}

@(private)
_Song_Render_Voice :: struct {
	kind:          _Song_Render_Voice_Kind,
	wave:          Song_Wave,
	frequency:     f64,
	gain:          f64,
	pan:           f64,
	phase:         f64,
	start_frame:   int,
	release_frame: int,
	releasing:     bool,
	release_level: f64,
	attack:        f64,
	hold:          f64,
	decay:         f64,
	sustain:       f64,
	release:       f64,
	// The fields below are used when kind is .Sf2. sample is a view into the
	// font PCM data. The caller owns the font for the whole render.
	sample:        []i16,
	sample_frame:  f64,
	increment:     f64, // sample frames per output frame
	sample_start:  int,
	sample_end:    int,
	loop_start:    int,
	loop_end:      int,
	loop_mode:     int, // 0 no loop, 1 continuous, 3 until release
}

@(private = "file")
_song_render_validate :: proc(song: ^Song, sample_rate: int) -> Song_Render_Error {
	if sample_rate <= 0 {
		return .Invalid_Sample_Rate
	}
	if song == nil {
		return .Invalid_Song
	}
	if song.bpm < 1 || song.bpm > 1000 {
		return .Invalid_Song
	}
	if song.rows_per_beat < 1 || song.rows_per_beat > 16 {
		return .Invalid_Song
	}
	if len(song.channels) < 1 || len(song.channels) > 16 {
		return .Invalid_Song
	}
	if len(song.instruments) < 1 || len(song.instruments) > 64 {
		return .Invalid_Song
	}
	if len(song.orders) < 1 || len(song.orders) > 1024 {
		return .Invalid_Song
	}
	if len(song.patterns) < 1 || len(song.patterns) > 128 {
		return .Invalid_Song
	}
	for order in song.orders {
		if order < 0 || order >= len(song.patterns) {
			return .Invalid_Song
		}
	}
	for pattern in song.patterns {
		if len(pattern.rows) < 1 || len(pattern.rows) > 256 {
			return .Invalid_Song
		}
		for row in pattern.rows {
			if len(row.cells) != len(song.channels) {
				return .Invalid_Song
			}
			for cell in row.cells {
				if cell.note < SONG_NOTE_OFF || cell.note > 127 {
					return .Invalid_Song
				}
				if cell.instrument < 0 || cell.instrument > len(song.instruments) {
					return .Invalid_Song
				}
				if cell.volume < -1 || cell.volume > 64 {
					return .Invalid_Song
				}
				switch cell.effect.kind {
				case .None:
				case .Set_Volume:
					if cell.effect.value < 0 || cell.effect.value > 64 {
						return .Invalid_Song
					}
				case .Set_Pan:
					if cell.effect.value < 0 || cell.effect.value > 99 {
						return .Invalid_Song
					}
				case .Note_Cut:
					if cell.effect.value < 0 || cell.effect.value > 99 {
						return .Invalid_Song
					}
				case .Note_Delay:
					if cell.effect.value < 0 || cell.effect.value > 15 {
						return .Invalid_Song
					}
				}
			}
		}
	}
	for channel in song.channels {
		if channel.instrument < 1 || channel.instrument > len(song.instruments) {
			return .Invalid_Instrument
		}
	}
	for instrument in song.instruments {
		switch instrument.kind {
		case .Oscillator, .Sf2:
		case:
			return .Invalid_Instrument
		}
		switch instrument.wave {
		case .Sine, .Square, .Triangle, .Saw, .Noise:
		case:
			return .Invalid_Instrument
		}
		if !_geom_is_finite(instrument.attack) || instrument.attack < 0 || instrument.attack > 10 {
			return .Invalid_Instrument
		}
		if !_geom_is_finite(instrument.decay) || instrument.decay < 0 || instrument.decay > 10 {
			return .Invalid_Instrument
		}
		if !_geom_is_finite(instrument.sustain) ||
		   instrument.sustain < 0 ||
		   instrument.sustain > 1 {
			return .Invalid_Instrument
		}
		if !_geom_is_finite(instrument.release) ||
		   instrument.release < 0 ||
		   instrument.release > 10 {
			return .Invalid_Instrument
		}
		if !_geom_is_finite(instrument.volume) || instrument.volume < 0 || instrument.volume > 1 {
			return .Invalid_Instrument
		}
		if !_geom_is_finite(instrument.pan) || instrument.pan < -1 || instrument.pan > 1 {
			return .Invalid_Instrument
		}
		if instrument.kind == .Sf2 {
			if instrument.bank < 0 || instrument.bank > 128 {
				return .Invalid_Instrument
			}
			if instrument.program < 0 || instrument.program > 127 {
				return .Invalid_Instrument
			}
		}
	}
	return .None
}

@(private = "file")
_song_render_row_frame :: proc(row: int, seconds_per_row, rate: f64) -> int {
	return int(math.round(f64(row) * seconds_per_row * rate))
}

// _song_render_font_valid reports whether a font can be read as PCM data.
//
// A nil font is valid: the render then falls back to the oscillator. The check
// covers the PCM window, so a hand-built font cannot read past its bytes.
@(private = "file")
_song_render_font_valid :: proc(font: ^Sf2_Font) -> bool {
	if font == nil {
		return true
	}
	if font.pcm_offset < 0 || font.pcm_frames < 0 {
		return false
	}
	if font.pcm_offset + font.pcm_frames * 2 > len(font.data) {
		return false
	}
	return true
}

// _song_render_resolve_presets maps each song instrument to a font preset.
//
// The result holds one index per song instrument. An oscillator instrument and
// a nil font hold -1. A missing preset is .Missing_Preset. The caller frees the
// slice with allocator.
@(private = "file")
_song_render_resolve_presets :: proc(
	song: ^Song,
	font: ^Sf2_Font,
	allocator: runtime.Allocator,
) -> (
	presets: []int,
	err: Song_Render_Error,
) {
	allocated, make_err := make([]int, len(song.instruments), allocator)
	if make_err != nil {
		return nil, .Allocation_Failed
	}
	presets = allocated
	for &preset in presets {
		preset = -1
	}
	if font == nil {
		return presets, .None
	}
	for instrument, index in song.instruments {
		if instrument.kind != .Sf2 {
			continue
		}
		preset_index, found := sf2_find_preset(font, instrument.bank, instrument.program)
		if !found {
			delete(presets, allocator)
			return nil, .Missing_Preset
		}
		presets[index] = preset_index
	}
	return presets, .None
}

// _song_render_timecents_seconds converts SF2 timecents to seconds.
//
// The result is clamped to 0 to 30 seconds. A value of -32768 means an instant
// stage.
@(private = "file")
_song_render_timecents_seconds :: proc(timecents: f64) -> f64 {
	if timecents <= -32768 {
		return 0
	}
	return clamp(math.pow(2.0, timecents / 1200.0), 0, 30)
}

// _song_render_preset_timecents returns the offset a preset zone adds.
//
// The parser stores an unset preset generator as the SF2 default, so a default
// value adds nothing. Any other value offsets the instrument value.
@(private = "file")
_song_render_preset_timecents :: proc(value: f64) -> f64 {
	if value == -12000 {
		return 0
	}
	return value
}

// _song_render_preset_scale_tuning returns the offset a preset zone adds.
//
// SF2 adds a preset generator to the instrument generator. The parser stores an
// unset preset generator as the SF2 default 100, so 100 is a sentinel that adds
// nothing. Any other value, positive or negative, adds its exact amount.
@(private = "file")
_song_render_preset_scale_tuning :: proc(value: f64) -> f64 {
	if value == 100 {
		return 0
	}
	return value
}

// _song_render_sf2_voice builds one sampled voice from a preset zone and an
// instrument zone.
//
// The two zones add their non-structural generators. The sample header start,
// end, and loop points are absolute frame numbers, so the zone offsets add to
// them and the result is clamped to the PCM view. A zone that names no usable
// sample returns false.
@(private = "file")
_song_render_sf2_voice :: proc(
	font: ^Sf2_Font,
	preset_zone, zone: ^Sf2_Zone,
	instrument: Song_Instrument,
	note: int,
	channel_pan: f64,
	column_volume, effect_volume, start_frame: int,
	output_rate: f64,
) -> (
	voice: _Song_Render_Voice,
	ok: bool,
) {
	if zone.sample < 0 || zone.sample >= len(font.samples) {
		return {}, false
	}
	sample := &font.samples[zone.sample]
	pcm := sf2_sample_pcm(font, zone.sample)
	if len(pcm) == 0 || sample.sample_rate <= 0 {
		return {}, false
	}
	limit := len(pcm)
	sample_start := clamp(sample.start + preset_zone.start_offset + zone.start_offset, 0, limit)
	sample_end := clamp(sample.end + preset_zone.end_offset + zone.end_offset, 0, limit)
	if sample_end <= sample_start {
		return {}, false
	}
	loop_start := clamp(
		sample.loop_start + preset_zone.loop_start_offset + zone.loop_start_offset,
		0,
		limit,
	)
	loop_end := clamp(
		sample.loop_end + preset_zone.loop_end_offset + zone.loop_end_offset,
		0,
		limit,
	)
	loop_mode := zone.sample_modes
	if loop_mode != 1 && loop_mode != 3 {
		loop_mode = 0
	}
	if loop_start >= loop_end || loop_end > sample_end {
		loop_mode = 0
		loop_start = 0
		loop_end = 0
	}

	key := note
	if zone.keynum >= 0 {
		key = zone.keynum
	}
	root := sample.original_pitch
	if root == 255 {
		root = 60
	}
	if zone.root_key >= 0 {
		root = zone.root_key
	}
	coarse := preset_zone.coarse_tune + zone.coarse_tune
	fine := preset_zone.fine_tune + zone.fine_tune + f64(sample.pitch_correction)
	// SF2 adds the preset generator to the instrument generator. A preset value
	// of 100 is the SF2 default sentinel and adds nothing; any other value adds
	// its exact amount, so a negative preset value lowers the tracking.
	scale_tuning := zone.scale_tuning + _song_render_preset_scale_tuning(preset_zone.scale_tuning)
	semitones := (f64(key) - f64(root)) * scale_tuning / 100.0 + coarse
	increment :=
		(f64(sample.sample_rate) / output_rate) * math.pow(2.0, semitones / 12.0 + fine / 1200.0)

	attenuation := preset_zone.attenuation + zone.attenuation
	gain :=
		instrument.volume *
		(f64(column_volume) / 64.0) *
		(f64(effect_volume) / 64.0) *
		math.pow(10.0, -attenuation / 200.0)
	pan := clamp(instrument.pan + preset_zone.pan + zone.pan + channel_pan, -1.0, 1.0)

	hold_timecents :=
		zone.hold_tc +
		_song_render_preset_timecents(preset_zone.hold_tc) +
		(zone.keynum_to_hold + preset_zone.keynum_to_hold) * f64(60 - key)
	decay_timecents :=
		zone.decay_tc +
		_song_render_preset_timecents(preset_zone.decay_tc) +
		(zone.keynum_to_decay + preset_zone.keynum_to_decay) * f64(60 - key)
	sustain_cb := preset_zone.sustain_cb + zone.sustain_cb

	return _Song_Render_Voice {
			kind = .Sf2,
			gain = gain,
			pan = pan,
			start_frame = start_frame,
			attack = _song_render_timecents_seconds(
				zone.attack_tc + _song_render_preset_timecents(preset_zone.attack_tc),
			),
			hold = _song_render_timecents_seconds(hold_timecents),
			decay = _song_render_timecents_seconds(decay_timecents),
			sustain = math.pow(10.0, -sustain_cb / 200.0),
			release = _song_render_timecents_seconds(
				zone.release_tc + _song_render_preset_timecents(preset_zone.release_tc),
			),
			sample = pcm,
			sample_frame = f64(sample_start),
			increment = increment,
			sample_start = sample_start,
			sample_end = sample_end,
			loop_start = loop_start,
			loop_end = loop_end,
			loop_mode = loop_mode,
		},
		true
}

// _song_render_sf2_voices starts the sampled voices for one note.
//
// It walks the preset zones and their instrument zones in font order, so the
// same font and note start the same voices every run. It stops after
// SONG_RENDER_MAX_VOICES_PER_NOTE voices.
@(private = "file")
_song_render_sf2_voices :: proc(
	font: ^Sf2_Font,
	preset: ^Sf2_Preset,
	instrument: Song_Instrument,
	note, velocity: int,
	channel_pan: f64,
	column_volume, effect_volume, start_frame: int,
	output_rate: f64,
	voices: ^[dynamic]_Song_Render_Voice,
) -> (
	added: int,
	err: Song_Render_Error,
) {
	for &preset_zone in preset.zones {
		if note < preset_zone.key_low || note > preset_zone.key_high {
			continue
		}
		if velocity < preset_zone.vel_low || velocity > preset_zone.vel_high {
			continue
		}
		instrument_index := preset_zone.instrument
		if instrument_index < 0 || instrument_index >= len(font.instruments) {
			continue
		}
		for &zone in font.instruments[instrument_index].zones {
			if added >= SONG_RENDER_MAX_VOICES_PER_NOTE {
				return added, .None
			}
			if note < zone.key_low || note > zone.key_high {
				continue
			}
			if velocity < zone.vel_low || velocity > zone.vel_high {
				continue
			}
			voice, voice_ok := _song_render_sf2_voice(
				font,
				&preset_zone,
				&zone,
				instrument,
				note,
				channel_pan,
				column_volume,
				effect_volume,
				start_frame,
				output_rate,
			)
			if !voice_ok {
				continue
			}
			if _, append_err := append(voices, voice); append_err != nil {
				return added, .Allocation_Failed
			}
			added += 1
		}
	}
	return added, .None
}

// _song_render_sample reads one interpolated frame from a sampled voice.
//
// It advances the sample frame by the voice increment and reports when the
// sample end is reached. Mode 1 loops while the note sounds. Mode 3 loops until
// the note is released, then plays to the sample end. Mode 0 plays once.
@(private)
_song_render_sample :: proc(voice: ^_Song_Render_Voice) -> (value: f64, finished: bool) {
	looping := voice.loop_mode == 1 || (voice.loop_mode == 3 && !voice.releasing)
	loop_length := voice.loop_end - voice.loop_start
	if looping && loop_length > 0 && voice.sample_frame >= f64(voice.loop_end) {
		offset := voice.sample_frame - f64(voice.loop_end)
		voice.sample_frame = f64(voice.loop_start) + math.mod(offset, f64(loop_length))
	}
	position := int(math.floor(voice.sample_frame))
	if position < 0 || position >= voice.sample_end {
		return 0, true
	}
	next := position + 1
	if looping && loop_length > 0 && next >= voice.loop_end {
		next = voice.loop_start
	} else if next >= voice.sample_end {
		next = voice.sample_end - 1
	}
	fraction := voice.sample_frame - math.floor(voice.sample_frame)
	first := f64(voice.sample[position]) / 32768.0
	second := f64(voice.sample[next]) / 32768.0
	voice.sample_frame += voice.increment
	return first + (second - first) * fraction, false
}

@(private = "file")
_song_render_release_current :: proc(voices: ^[dynamic]_Song_Render_Voice, frame: int, rate: f64) {
	for &voice in voices^ {
		if voice.releasing {
			continue
		}
		level, _ := _song_render_voice_envelope(&voice, frame, rate)
		voice.releasing = true
		voice.release_frame = frame
		voice.release_level = level
	}
}

@(private)
_song_render_voice_envelope :: proc(
	voice: ^_Song_Render_Voice,
	frame: int,
	rate: f64,
) -> (
	level: f64,
	finished: bool,
) {
	if voice.releasing {
		release_frames := voice.release * rate
		age := f64(frame - voice.release_frame)
		if release_frames <= 0 || age >= release_frames {
			return 0, true
		}
		return voice.release_level * (1.0 - age / release_frames), false
	}
	age := f64(frame - voice.start_frame) / rate
	if age <= 0 {
		return 0, false
	}
	if voice.attack > 0 {
		if age < voice.attack {
			return age / voice.attack, false
		}
		age -= voice.attack
	}
	if voice.hold > 0 {
		if age < voice.hold {
			return 1.0, false
		}
		age -= voice.hold
	}
	if voice.decay > 0 && age < voice.decay {
		return 1.0 + (voice.sustain - 1.0) * (age / voice.decay), false
	}
	return voice.sustain, false
}

@(private = "file")
_song_render_wave :: proc(voice: ^_Song_Render_Voice, rng: ^_Audio_Rng) -> f64 {
	switch voice.wave {
	case .Sine:
		return math.sin(voice.phase)
	case .Square:
		return 1.0 if voice.phase < math.PI else -1.0
	case .Triangle:
		return 2.0 / math.PI * math.asin(math.sin(voice.phase))
	case .Saw:
		return 2.0 * (voice.phase / (2.0 * math.PI)) - 1.0
	case .Noise:
		return _audio_rng_sample(rng)
	}
	return 0
}

@(private = "file")
_song_render_advance_phase :: proc(voice: ^_Song_Render_Voice, rate: f64) {
	voice.phase += 2.0 * math.PI * voice.frequency / rate
	if voice.phase >= 2.0 * math.PI {
		voice.phase -= 2.0 * math.PI * math.floor(voice.phase / (2.0 * math.PI))
	}
}

@(private = "file")
_song_render_fade :: proc(result: ^Song_Render) {
	fade_frames := int(f64(result.sample_rate) * 0.010)
	fade_frames = min(fade_frames, result.frames / 2)
	if fade_frames <= 0 {
		return
	}
	for index in 0 ..< fade_frames {
		gain := f32(f64(index) / f64(fade_frames))
		first := index * SONG_CHANNELS
		last := (result.frames - 1 - index) * SONG_CHANNELS
		result.samples[first] *= gain
		result.samples[first + 1] *= gain
		result.samples[last] *= gain
		result.samples[last + 1] *= gain
	}
}

@(private = "file")
_song_render_channel :: proc(
	song: ^Song,
	font: ^Sf2_Font,
	presets: []int,
	result: ^Song_Render,
	channel_index: int,
	seconds_per_row: f64,
	rng: ^_Audio_Rng,
) -> Song_Render_Error {
	rate := f64(result.sample_rate)
	events, events_err := make(
		[dynamic]_Song_Render_Event,
		0,
		song_total_rows(song),
		result.allocator,
	)
	if events_err != nil {
		return .Allocation_Failed
	}
	defer delete(events)

	state := _Song_Render_State {
		instrument    = song.channels[channel_index].instrument,
		column_volume = 64,
		effect_volume = 64,
		pan           = 64,
	}
	row_number := 0
	sequence := 0
	for order in song.orders {
		pattern := song.patterns[order]
		for row in pattern.rows {
			cell := row.cells[channel_index]
			if cell.instrument != 0 {
				state.instrument = cell.instrument
			}
			if cell.volume >= 0 {
				state.column_volume = cell.volume
			}
			if state.instrument < 1 || state.instrument > len(song.instruments) {
				return .Invalid_Instrument
			}
			instrument := song.instruments[state.instrument - 1]
			channel_pan := (f64(state.pan) - 64.0) / 64.0
			pan := clamp(instrument.pan + channel_pan, -1.0, 1.0)
			delay := 0
			if cell.effect.kind == .Note_Delay {
				delay = cell.effect.value
			}
			if cell.note == SONG_NOTE_OFF {
				if _, append_err := append(
					&events,
					_Song_Render_Event {
						frame = _song_render_row_frame(row_number, seconds_per_row, rate),
						sequence = sequence,
						kind = .Off,
					},
				); append_err != nil {
					return .Allocation_Failed
				}
				sequence += 1
			} else if cell.note >= 0 {
				if _, append_err := append(
					&events,
					_Song_Render_Event {
						frame = _song_render_row_frame(row_number + delay, seconds_per_row, rate),
						sequence = sequence,
						kind = .Note,
						note = cell.note,
						instrument = state.instrument - 1,
						column_volume = state.column_volume,
						effect_volume = state.effect_volume,
						pan = pan,
						channel_pan = channel_pan,
					},
				); append_err != nil {
					return .Allocation_Failed
				}
				sequence += 1
			}
			switch cell.effect.kind {
			case .None, .Note_Delay:
			case .Set_Volume:
				state.effect_volume = cell.effect.value
			case .Set_Pan:
				state.pan = cell.effect.value
			case .Note_Cut:
				if _, append_err := append(
					&events,
					_Song_Render_Event {
						frame = _song_render_row_frame(
							row_number + cell.effect.value,
							seconds_per_row,
							rate,
						),
						sequence = sequence,
						kind = .Cut,
					},
				); append_err != nil {
					return .Allocation_Failed
				}
				sequence += 1
			}
			row_number += 1
		}
	}

	slice.stable_sort_by(events[:], proc(left, right: _Song_Render_Event) -> bool {
		if left.frame != right.frame {
			return left.frame < right.frame
		}
		return left.sequence < right.sequence
	})

	voices, voices_err := make([dynamic]_Song_Render_Voice, 0, len(events), result.allocator)
	if voices_err != nil {
		return .Allocation_Failed
	}
	defer delete(voices)

	peak := 0.0
	sum_sq := 0.0
	event_index := 0
	for frame in 0 ..< result.frames {
		for event_index < len(events) && events[event_index].frame <= frame {
			event := events[event_index]
			event_index += 1
			switch event.kind {
			case .Note:
				_song_render_release_current(&voices, frame, rate)
				instrument := song.instruments[event.instrument]
				if instrument.kind == .Sf2 && font != nil {
					preset_index := presets[event.instrument]
					if preset_index < 0 || preset_index >= len(font.presets) {
						return .Missing_Preset
					}
					_, voice_err := _song_render_sf2_voices(
						font,
						&font.presets[preset_index],
						instrument,
						event.note,
						SONG_RENDER_VELOCITY,
						event.channel_pan,
						event.column_volume,
						event.effect_volume,
						frame,
						rate,
						&voices,
					)
					if voice_err != .None {
						return voice_err
					}
				} else {
					voice := _Song_Render_Voice {
						wave        = instrument.wave,
						frequency   = song_note_frequency(event.note),
						gain        = instrument.volume * (f64(event.column_volume) / 64.0) * (f64(event.effect_volume) / 64.0),
						pan         = event.pan,
						start_frame = frame,
						attack      = instrument.attack,
						decay       = instrument.decay,
						sustain     = instrument.sustain,
						release     = instrument.release,
					}
					if _, append_err := append(&voices, voice); append_err != nil {
						return .Allocation_Failed
					}
				}
				result.note_counts[channel_index] += 1
			case .Off, .Cut:
				_song_render_release_current(&voices, frame, rate)
			}
		}

		mono := 0.0
		write := 0
		for voice_index in 0 ..< len(voices) {
			voice := &voices[voice_index]
			level, finished := _song_render_voice_envelope(voice, frame, rate)
			if finished {
				continue
			}
			value: f64
			switch voice.kind {
			case .Oscillator:
				value = _song_render_wave(voice, rng) * level * voice.gain
				_song_render_advance_phase(voice, rate)
			case .Sf2:
				sample_value, sample_finished := _song_render_sample(voice)
				if sample_finished {
					continue
				}
				value = sample_value * level * voice.gain
			}
			mono += value
			left_gain := math.sqrt((1.0 - voice.pan) / 2.0)
			right_gain := math.sqrt((1.0 + voice.pan) / 2.0)
			result.samples[frame * SONG_CHANNELS] += f32(value * left_gain)
			result.samples[frame * SONG_CHANNELS + 1] += f32(value * right_gain)
			voices[write] = voice^
			write += 1
		}
		resize(&voices, write)

		absolute := math.abs(mono)
		if absolute > peak {
			peak = absolute
		}
		sum_sq += mono * mono
	}

	result.channel_peaks[channel_index] = peak
	result.channel_rms[channel_index] = math.sqrt(sum_sq / f64(result.frames))
	return .None
}

// song_render renders one parsed song as interleaved stereo float samples.
//
// Rows play in order order, then pattern row. Channels are monophonic: a new
// note releases the current voice, and the release tail keeps sounding. Every
// instrument plays the oscillator fallback, including an sf2 instrument. The
// render is not normalized and not clipped. The same song and sample rate
// produce the same samples on every run. The render can be longer than
// song_duration when a note cell uses Dnn: it adds the largest delay in rows
// after the musical length. The caller owns the result and frees it with
// song_render_destroy.
song_render :: proc(
	song: ^Song,
	sample_rate := SONG_SAMPLE_RATE,
	allocator := context.allocator,
) -> (
	result: Song_Render,
	err: Song_Render_Error,
) {
	result, err = _song_render_run(song, nil, sample_rate, allocator)
	return result, err
}

// song_render_sf2 renders one parsed song with sampled sf2 instruments.
//
// An sf2 instrument plays the font preset named by its bank and program. An osc
// instrument keeps the oscillator. A nil font renders like song_render, so the
// sf2 instruments use their oscillator fallback fields. The font is borrowed for
// the render and is not freed. The caller owns the result and frees it with
// song_render_destroy.
song_render_sf2 :: proc(
	song: ^Song,
	font: ^Sf2_Font,
	sample_rate := SONG_SAMPLE_RATE,
	allocator := context.allocator,
) -> (
	result: Song_Render,
	err: Song_Render_Error,
) {
	result, err = _song_render_run(song, font, sample_rate, allocator)
	return result, err
}

// song_render_font_check reports whether every sf2 instrument finds its preset.
//
// It adds one error per sf2 instrument whose bank and program are missing from
// the font and returns false. A nil font reports every sf2 instrument. A song
// with no sf2 instrument returns true.
song_render_font_check :: proc(song: ^Song, font: ^Sf2_Font, report: ^Report) -> bool {
	if song == nil {
		return false
	}
	ok := true
	for instrument, index in song.instruments {
		if instrument.kind != .Sf2 {
			continue
		}
		found := false
		if font != nil {
			_, found = sf2_find_preset(font, instrument.bank, instrument.program)
		}
		if found {
			continue
		}
		ok = false
		if report != nil {
			message: string
			if font == nil {
				message = fmt.tprintf(
					"no soundfont given for song instrument %q, bank %d program %d",
					instrument.id,
					instrument.bank,
					instrument.program,
				)
			} else {
				message = fmt.tprintf(
					"soundfont has no preset for song instrument %q, bank %d program %d",
					instrument.id,
					instrument.bank,
					instrument.program,
				)
			}
			report_add_error(report, song.source, fmt.tprintf("instruments[%d]", index), message)
		}
	}
	return ok
}

// _song_render_run renders a song with an optional font.
//
// A nil font renders every instrument with the oscillator. A given font renders
// an sf2 instrument with sampled voices. Presets are resolved before any output
// is allocated, so a missing preset allocates nothing.
@(private = "file")
_song_render_run :: proc(
	song: ^Song,
	font: ^Sf2_Font,
	sample_rate: int,
	allocator: runtime.Allocator,
) -> (
	result: Song_Render,
	err: Song_Render_Error,
) {
	validation := _song_render_validate(song, sample_rate)
	if validation != .None {
		return {}, validation
	}
	if !_song_render_font_valid(font) {
		return {}, .Invalid_Soundfont
	}
	total_rows := song_total_rows(song)
	if total_rows < 1 {
		return {}, .Invalid_Song
	}
	presets, preset_err := _song_render_resolve_presets(song, font, allocator)
	if preset_err != .None {
		return {}, preset_err
	}
	defer delete(presets, allocator)

	seconds_per_row := 60.0 / (f64(song.bpm) * f64(song.rows_per_beat))
	delay_rows := _song_max_note_delay(song)
	frames := int(math.round(f64(total_rows + delay_rows) * seconds_per_row * f64(sample_rate)))
	if frames < 1 {
		frames = 1
	}

	samples, samples_err := make([]f32, frames * SONG_CHANNELS, allocator)
	if samples_err != nil {
		return {}, .Allocation_Failed
	}
	channel_peaks, peaks_err := make([]f64, len(song.channels), allocator)
	if peaks_err != nil {
		delete(samples, allocator)
		return {}, .Allocation_Failed
	}
	channel_rms, rms_err := make([]f64, len(song.channels), allocator)
	if rms_err != nil {
		delete(channel_peaks, allocator)
		delete(samples, allocator)
		return {}, .Allocation_Failed
	}
	note_counts, counts_err := make([]int, len(song.channels), allocator)
	if counts_err != nil {
		delete(channel_rms, allocator)
		delete(channel_peaks, allocator)
		delete(samples, allocator)
		return {}, .Allocation_Failed
	}

	result = Song_Render {
		samples       = samples,
		sample_rate   = sample_rate,
		frames        = frames,
		channel_peaks = channel_peaks,
		channel_rms   = channel_rms,
		note_counts   = note_counts,
		allocator     = allocator,
	}

	rng := _audio_rng_init(_SONG_RENDER_NOISE_SEED)
	for channel_index in 0 ..< len(song.channels) {
		channel_err := _song_render_channel(
			song,
			font,
			presets,
			&result,
			channel_index,
			seconds_per_row,
			&rng,
		)
		if channel_err != .None {
			song_render_destroy(&result, allocator)
			return {}, channel_err
		}
	}
	_song_render_fade(&result)
	return result, .None
}

// song_render_destroy frees every slice in a render result.
//
// It uses the allocator stored in the result and is safe to call twice.
song_render_destroy :: proc(result: ^Song_Render, allocator := context.allocator) {
	if result == nil {
		return
	}
	use := allocator
	if result.allocator.procedure != nil {
		use = result.allocator
	}
	delete(result.samples, use)
	delete(result.channel_peaks, use)
	delete(result.channel_rms, use)
	delete(result.note_counts, use)
	result^ = {}
}

@(private = "file")
_song_render_validate_write :: proc(result: ^Song_Render) -> Audio_Error {
	if result == nil {
		return .Invalid_Spec
	}
	if result.sample_rate <= 0 {
		return .Invalid_Sample_Rate
	}
	if result.frames < 0 {
		return .Invalid_Spec
	}
	if len(result.samples) != result.frames * SONG_CHANNELS {
		return .Invalid_Spec
	}
	return .None
}

// song_render_write_wav writes a render as a stereo PCM16 WAV file.
//
// The call creates the parent directory when it is missing. The samples are
// clamped to -1.0 to 1.0 by the WAV writer. The caller owns the file.
song_render_write_wav :: proc(
	path: string,
	result: ^Song_Render,
	allocator := context.allocator,
) -> (
	ok: bool,
	err: Audio_Error,
) {
	validation := _song_render_validate_write(result)
	if validation != .None {
		return false, validation
	}
	if !_audio_ensure_parent(path) {
		return false, .File_Write_Failed
	}
	written, write_err := wav_write_float(
		path,
		result.samples,
		result.sample_rate,
		SONG_CHANNELS,
		allocator,
	)
	if !written {
		return false, _audio_wav_write_error(write_err)
	}
	return true, .None
}

// song_render_write_ogg writes a render as a stereo Ogg Vorbis file.
//
// The call writes <path>.tmp.wav, runs ffmpeg to write <path>.tmp.ogg, sets the
// fixed serial, and corrects every page CRC in that file. It then renames the
// temporary Ogg file to <path>. The rename is the last step, so a failure leaves
// an existing <path> unchanged. The call removes both temporary files on success
// and on every failure. ffmpeg defaults to the tool named "ffmpeg" on PATH. The
// samples are not normalized, so the caller normalizes first when needed.
song_render_write_ogg :: proc(
	path: string,
	result: ^Song_Render,
	allocator := context.allocator,
	ffmpeg := "ffmpeg",
) -> (
	ok: bool,
	err: Audio_Error,
) {
	validation := _song_render_validate_write(result)
	if validation != .None {
		return false, validation
	}
	if !_audio_ensure_parent(path) {
		return false, .File_Write_Failed
	}
	tmp_wav, tmp_wav_err := strings.concatenate({path, ".tmp.wav"}, allocator)
	if tmp_wav_err != nil {
		return false, .Allocation_Failed
	}
	defer delete(tmp_wav, allocator)
	defer os.remove(tmp_wav)
	tmp_ogg, tmp_ogg_err := strings.concatenate({path, ".tmp.ogg"}, allocator)
	if tmp_ogg_err != nil {
		return false, .Allocation_Failed
	}
	defer delete(tmp_ogg, allocator)
	defer os.remove(tmp_ogg)

	written, write_err := wav_write_float(
		tmp_wav,
		result.samples,
		result.sample_rate,
		SONG_CHANNELS,
		allocator,
	)
	if !written {
		return false, _audio_wav_write_error(write_err)
	}

	command := []string {
		ffmpeg,
		"-y",
		"-loglevel",
		"error",
		"-fflags",
		"+bitexact",
		"-i",
		tmp_wav,
		"-c:a",
		"libvorbis",
		"-q:a",
		"3",
		"-flags:a",
		"+bitexact",
		"-fflags",
		"+bitexact",
		"-serial_offset",
		"1",
		tmp_ogg,
	}
	state, standard_output, standard_error, exec_err := os.process_exec(
		{command = command},
		allocator,
	)
	defer delete(standard_output, allocator)
	defer delete(standard_error, allocator)
	if exec_err != nil || !state.exited || state.exit_code != 0 {
		return false, .Ffmpeg_Failed
	}

	data, read_err := os.read_entire_file(tmp_ogg, allocator)
	if read_err != nil {
		return false, .File_Write_Failed
	}
	defer delete(data, allocator)

	normalize_err := _audio_ogg_normalize(data)
	if normalize_err != .None {
		return false, normalize_err
	}
	if os.write_entire_file(tmp_ogg, data) != nil {
		return false, .File_Write_Failed
	}
	if os.rename(tmp_ogg, path) != nil {
		return false, .File_Write_Failed
	}
	return true, .None
}
