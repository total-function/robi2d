package assetlib

import "core:math"
import "core:os"
import "core:strings"

// AUDIO_SAMPLE_RATE is the default and test synth rate in hertz.
//
// The pack build uses the sample_rate from audio.json, not this value.
AUDIO_SAMPLE_RATE :: 22050

// AUDIO_NORMALIZE_PEAK is the peak that audio_normalize targets for a
// synthesized effect or track before it is written.
AUDIO_NORMALIZE_PEAK :: f64(0.6)

// AUDIO_TOLERANCE_WAV is the duration tolerance in seconds for a WAV file.
AUDIO_TOLERANCE_WAV :: f64(0.01)

// AUDIO_TOLERANCE_OGG is the duration tolerance in seconds for an Ogg file.
AUDIO_TOLERANCE_OGG :: f64(0.1)

// AUDIO_PEAK_LOW is the lowest valid decoded peak for a written file.
AUDIO_PEAK_LOW :: f64(0.5)

// AUDIO_PEAK_HIGH is the highest valid decoded peak for a written file.
AUDIO_PEAK_HIGH :: f64(0.8)

// AUDIO_OGG_SERIAL is the fixed Ogg stream serial.
//
// A fixed value makes the checked-in Ogg bytes reproducible. The bytes also
// depend on the ffmpeg and libvorbis versions, so another encoder version
// changes the payload. Every page CRC is recomputed after the serial is set.
AUDIO_OGG_SERIAL :: u32(0x524F4249)

// Audio_Error names a recoverable audio synth or write failure.
Audio_Error :: enum {
	None,
	Invalid_Sample_Rate,
	Invalid_Spec,
	Invalid_Sample,
	Invalid_Style,
	Invalid_Ogg,
	Allocation_Failed,
	File_Write_Failed,
	Ffmpeg_Failed,
}

// audio_error_string returns a short message for an audio error.
audio_error_string :: proc(err: Audio_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Sample_Rate:
		return "sample rate must be greater than zero"
	case .Invalid_Spec:
		return "audio specification is invalid"
	case .Invalid_Sample:
		return "float sample is not finite"
	case .Invalid_Style:
		return "music style is unknown"
	case .Invalid_Ogg:
		return "Ogg stream is invalid"
	case .Allocation_Failed:
		return "allocation failed"
	case .File_Write_Failed:
		return "file write failed"
	case .Ffmpeg_Failed:
		return "ffmpeg failed"
	}
	return "unknown audio error"
}

// audio_sfx_kind_from_string maps an audio.json kind name to its enum value.
//
// The known names are the lowercase enum names. The second result is false when
// the text is not a known kind.
audio_sfx_kind_from_string :: proc(text: string) -> (kind: Audio_Sfx_Kind, ok: bool) {
	switch text {
	case "click":
		return .Click, true
	case "pickup":
		return .Pickup, true
	case "hit":
		return .Hit, true
	case "explosion":
		return .Explosion, true
	case "build":
		return .Build, true
	case "error":
		return .Error, true
	}
	return .Click, false
}

// audio_style_is_known reports whether style names a built-in music style.
audio_style_is_known :: proc(style: string) -> bool {
	for entry in _AUDIO_MUSIC_STYLES {
		if entry.name == style {
			return true
		}
	}
	return false
}

// audio_synth_sfx renders one effect as mono float samples.
//
// The caller owns the result and frees it with the same allocator. The buffer
// holds int(sample_rate * duration) samples and is not normalized. The buffer is
// empty only when the call fails.
audio_synth_sfx :: proc(
	kind: Audio_Sfx_Kind,
	sample_rate: int,
	allocator := context.allocator,
) -> (
	samples: []f32,
	err: Audio_Error,
) {
	if sample_rate <= 0 {
		return nil, .Invalid_Sample_Rate
	}
	duration := _audio_sfx_duration(kind)
	count := int(duration * f64(sample_rate))
	if count <= 0 {
		return nil, .Invalid_Spec
	}
	result, alloc_err := make([]f32, count, allocator)
	if alloc_err != nil {
		return nil, .Allocation_Failed
	}
	rate := f64(sample_rate)
	rng := _audio_rng_init(1234)
	switch kind {
	case .Click:
		for index in 0 ..< count {
			t := f64(index) / rate
			wave := _audio_waveform(.Square, 2 * math.PI * 880 * t)
			result[index] = f32(wave * math.exp(-t * 60) * 0.7)
		}
	case .Pickup:
		for index in 0 ..< count {
			t := f64(index) / rate
			frequency := 660 + (1320 - 660) * (t / duration)
			result[index] = f32(math.sin(2 * math.PI * frequency * t) * math.exp(-t * 22))
		}
	case .Hit:
		for index in 0 ..< count {
			t := f64(index) / rate
			noise := _audio_rng_sample(&rng)
			wave := _audio_waveform(.Square, 2 * math.PI * 200 * t)
			result[index] = f32((0.6 * wave + 0.4 * noise) * math.exp(-t * 45))
		}
	case .Explosion:
		low := 0.0
		for index in 0 ..< count {
			t := f64(index) / rate
			low += (_audio_rng_sample(&rng) - low) * 0.12
			value := low * 0.9 + 0.3 * math.sin(2 * math.PI * 55 * t)
			result[index] = f32(value * math.exp(-t * 8))
		}
	case .Build:
		for index in 0 ..< count {
			t := f64(index) / rate
			frequency := 440.0 if t < 0.08 else 660.0
			envelope := min(t / 0.01, 1.0) * math.exp(-max(t - 0.08, 0.0) * 30)
			wave := _audio_waveform(.Square, 2 * math.PI * frequency * t)
			result[index] = f32(0.6 * wave * envelope)
		}
	case .Error:
		for index in 0 ..< count {
			t := f64(index) / rate
			frequency := 330 - (330 - 165) * (t / duration)
			wave := _audio_waveform(.Square, 2 * math.PI * frequency * t)
			result[index] = f32(0.6 * wave * math.exp(-t * 12))
		}
	}
	return result, .None
}

// audio_synth_music renders one music specification as mono float samples.
//
// The spec must hold a known style, a tempo from 1 to 1000, 1 to 64 bars, a
// seed of 0 or greater, and 1 to 8 chords. The buffer holds
// int(bar_seconds * bars * sample_rate) samples and is not normalized. The same
// spec renders the same bytes on every run. The caller owns the result and frees
// it with the same allocator.
audio_synth_music :: proc(
	spec: Audio_Music_Spec,
	sample_rate: int,
	allocator := context.allocator,
) -> (
	samples: []f32,
	err: Audio_Error,
) {
	if sample_rate <= 0 {
		return nil, .Invalid_Sample_Rate
	}
	if spec.bpm < 1 || spec.bpm > 1000 {
		return nil, .Invalid_Spec
	}
	if spec.bars < 1 || spec.bars > 64 {
		return nil, .Invalid_Spec
	}
	if spec.seed < 0 {
		return nil, .Invalid_Spec
	}
	if len(spec.chords) < 1 || len(spec.chords) > 8 {
		return nil, .Invalid_Spec
	}
	for chord in spec.chords {
		if !_audio_chord_is_valid(chord) {
			return nil, .Invalid_Spec
		}
	}
	style, style_found := _audio_music_style(spec.style)
	if !style_found {
		return nil, .Invalid_Style
	}

	rate := f64(sample_rate)
	beat := 60.0 / f64(spec.bpm)
	bar_seconds := beat * 4
	total := int(bar_seconds * f64(spec.bars) * rate)
	if total <= 0 {
		return nil, .Invalid_Spec
	}
	result, alloc_err := make([]f32, total, allocator)
	if alloc_err != nil {
		return nil, .Allocation_Failed
	}

	rng := _audio_rng_init(spec.seed)
	for bar in 0 ..< spec.bars {
		start := int(f64(bar) * bar_seconds * rate)
		chord := spec.chords[bar % len(spec.chords)]
		triad := chord.notes[:]
		_audio_add_pad(result, sample_rate, start, bar_seconds, triad, style.pad)

		for step in 0 ..< style.steps * 4 {
			step_seconds := beat / f64(style.steps)
			step_start := start + int(f64(step) * step_seconds * rate)
			note := triad[step % 3]
			if style.octave == 2 && step % 4 == 2 {
				note *= 2
			}
			tone_seconds := step_seconds
			if spec.style == "ambient" {
				tone_seconds *= 2
			}
			_audio_add_tone(
				result,
				sample_rate,
				step_start,
				tone_seconds,
				note,
				style.arp,
				style.wave,
				style.arp_decay,
			)
			if style.hat > 0 && step % 2 == 1 {
				_audio_add_noise(result, sample_rate, step_start, 0.03, style.hat, 80, &rng)
			}
		}

		for beat_index in 0 ..< 4 {
			beat_start := start + int(f64(beat_index) * beat * rate)
			_audio_add_tone(
				result,
				sample_rate,
				beat_start,
				beat * 0.9,
				chord.root / 2,
				style.bass,
				.Sine,
				4.0,
			)
			if style.kick && (beat_index % 2 == 0 || spec.style == "chip") {
				_audio_add_kick(result, sample_rate, beat_start, 0.35)
			}
			if style.snare && (beat_index == 1 || beat_index == 3) {
				_audio_add_noise(result, sample_rate, beat_start, 0.09, 0.12, 35, &rng)
			}
		}
	}

	_audio_fade_edges(result, sample_rate, 0.01)
	return result, .None
}

// audio_normalize scales samples in place so the peak equals target_peak.
//
// A silent buffer is left unchanged. The write helpers do not normalize, so the
// caller calls this once before writing.
audio_normalize :: proc(samples: []f32, target_peak: f32 = f32(AUDIO_NORMALIZE_PEAK)) {
	peak := audio_peak(samples)
	if peak <= 0 {
		return
	}
	scale := f64(target_peak) / peak
	for &sample in samples {
		sample = f32(f64(sample) * scale)
	}
}

// audio_peak returns the largest absolute sample value, or 0 for an empty buffer.
audio_peak :: proc(samples: []f32) -> f64 {
	peak := 0.0
	for sample in samples {
		value := math.abs(f64(sample))
		if value > peak {
			peak = value
		}
	}
	return peak
}

// audio_write_wav_file writes mono float samples as a PCM16 WAV file.
//
// The samples are clamped to -1.0 to 1.0 by the WAV writer. The call does not
// normalize, so call audio_normalize first when the file needs a known peak. A
// missing parent directory is created. The caller owns the file.
audio_write_wav_file :: proc(
	path: string,
	samples: []f32,
	sample_rate: int,
	allocator := context.allocator,
) -> (
	ok: bool,
	err: Audio_Error,
) {
	if !_audio_ensure_parent(path) {
		return false, .File_Write_Failed
	}
	written, write_err := wav_write_float(path, samples, sample_rate, 1, allocator)
	if !written {
		return false, _audio_wav_write_error(write_err)
	}
	return true, .None
}

// audio_write_ogg_file writes mono float samples as an Ogg Vorbis file.
//
// The call writes <path>.tmp.wav, runs ffmpeg to write <path>.tmp.ogg, sets the
// fixed serial, and corrects every page CRC in that file. It then renames the
// temporary Ogg file to <path>. The rename is the last step, so a failure leaves
// an existing <path> unchanged. The call removes <path>.tmp.wav and
// <path>.tmp.ogg on success and on every failure. The samples are not
// normalized, so call audio_normalize first. ffmpeg defaults to the tool named
// "ffmpeg" on PATH. The bytes are reproducible only when ffmpeg and libvorbis
// match the versions used to write the checked-in pack; another encoder version
// changes the Ogg payload.
audio_write_ogg_file :: proc(
	path: string,
	samples: []f32,
	sample_rate: int,
	allocator := context.allocator,
	ffmpeg := "ffmpeg",
) -> (
	ok: bool,
	err: Audio_Error,
) {
	if !_audio_ensure_parent(path) {
		return false, .File_Write_Failed
	}
	tmp_wav := strings.concatenate({path, ".tmp.wav"}, context.temp_allocator)
	defer os.remove(tmp_wav)
	tmp_ogg := strings.concatenate({path, ".tmp.ogg"}, context.temp_allocator)
	defer os.remove(tmp_ogg)

	written, write_err := wav_write_float(tmp_wav, samples, sample_rate, 1, allocator)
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

// audio_duration returns the length in seconds of sample_count mono samples.
//
// A sample rate of zero or less returns 0.
audio_duration :: proc(sample_count, sample_rate: int) -> f64 {
	if sample_rate <= 0 {
		return 0
	}
	return f64(sample_count) / f64(sample_rate)
}

// _Audio_Wave names one oscillator shape.
@(private)
_Audio_Wave :: enum {
	Sine,
	Square,
	Triangle,
	Saw,
}

// _Audio_Music_Style holds the synth settings for one music style.
@(private)
_Audio_Music_Style :: struct {
	name:      string,
	arp:       f64,
	bass:      f64,
	pad:       f64,
	wave:      _Audio_Wave,
	arp_decay: f64,
	steps:     int,
	kick:      bool,
	snare:     bool,
	hat:       f64,
	octave:    int,
}

// _AUDIO_MUSIC_STYLES holds the built-in music style table.
//
// Each row names one style and its synth settings. The order is stable, so a
// style keeps the same settings across releases.
@(private)
_AUDIO_MUSIC_STYLES := [7]_Audio_Music_Style {
	{"ambient", 0.10, 0.10, 0.16, .Sine, 5.0, 2, false, false, 0.0, 1},
	{"pluck", 0.14, 0.14, 0.07, .Triangle, 10.0, 2, false, false, 0.0, 1},
	{"pastoral", 0.11, 0.09, 0.18, .Triangle, 6.0, 3, false, false, 0.0, 1},
	{"march", 0.10, 0.22, 0.04, .Square, 12.0, 2, true, true, 0.025, 2},
	{"drive", 0.12, 0.20, 0.04, .Square, 14.0, 2, true, false, 0.035, 2},
	{"rock", 0.10, 0.24, 0.03, .Saw, 9.0, 2, true, true, 0.03, 1},
	{"chip", 0.12, 0.16, 0.025, .Square, 26.0, 4, true, false, 0.03, 2},
}

// _Audio_Rng is a deterministic xorshift64* generator. The seed stream does not
// match the legacy Mersenne Twister, so the noise differs from the old pack.
@(private)
_Audio_Rng :: struct {
	state: u64,
}

@(private)
_audio_rng_init :: proc(seed: int) -> _Audio_Rng {
	state := u64(seed) * 0x9E3779B97F4A7C15 + 0x2545F4914F6CDD1D
	if state == 0 {
		state = 1
	}
	return _Audio_Rng{state = state}
}

@(private)
_audio_rng_next :: proc(rng: ^_Audio_Rng) -> u64 {
	value := rng.state
	value ~= value >> 12
	value ~= value << 25
	value ~= value >> 27
	rng.state = value
	return value * 0x2545F4914F6CDD1D
}

@(private)
_audio_rng_sample :: proc(rng: ^_Audio_Rng) -> f64 {
	bits := _audio_rng_next(rng) >> 11
	unit := f64(bits) * (1.0 / 9007199254740992.0)
	return unit * 2.0 - 1.0
}

@(private)
_audio_music_style :: proc(style: string) -> (entry: _Audio_Music_Style, found: bool) {
	for candidate in _AUDIO_MUSIC_STYLES {
		if candidate.name == style {
			return candidate, true
		}
	}
	return {}, false
}

@(private)
_audio_chord_is_valid :: proc(chord: Audio_Chord) -> bool {
	if !_audio_frequency_is_valid(chord.root) {
		return false
	}
	for note in chord.notes {
		if !_audio_frequency_is_valid(note) {
			return false
		}
	}
	return true
}

@(private)
_audio_frequency_is_valid :: proc(frequency: f64) -> bool {
	return frequency > 0 && !math.is_nan(frequency) && !math.is_inf(frequency)
}

@(private)
_audio_sfx_duration :: proc(kind: Audio_Sfx_Kind) -> f64 {
	switch kind {
	case .Click:
		return 0.06
	case .Pickup:
		return 0.12
	case .Hit:
		return 0.08
	case .Explosion:
		return 0.4
	case .Build:
		return 0.18
	case .Error:
		return 0.16
	}
	return 0
}

@(private)
_audio_waveform :: proc(wave: _Audio_Wave, phase: f64) -> f64 {
	switch wave {
	case .Sine:
		return math.sin(phase)
	case .Square:
		return 1.0 if math.sin(phase) >= 0 else -1.0
	case .Triangle:
		return 2.0 / math.PI * math.asin(math.sin(phase))
	case .Saw:
		cycle := phase / (2 * math.PI)
		cycle -= math.floor(cycle)
		return 2.0 * cycle - 1.0
	}
	return 0
}

@(private)
_audio_add_tone :: proc(
	samples: []f32,
	sample_rate, start: int,
	duration, frequency, amplitude: f64,
	wave: _Audio_Wave,
	decay: f64,
) {
	if start < 0 || start >= len(samples) {
		return
	}
	count := min(int(duration * f64(sample_rate)), len(samples) - start)
	for index in 0 ..< count {
		t := f64(index) / f64(sample_rate)
		attack := min(t / 0.006, 1.0)
		envelope := attack * math.exp(-t * decay)
		value := _audio_waveform(wave, 2 * math.PI * frequency * t) * envelope * amplitude
		samples[start + index] += f32(value)
	}
}

@(private)
_audio_add_pad :: proc(
	samples: []f32,
	sample_rate, start: int,
	duration: f64,
	frequencies: []f64,
	amplitude: f64,
) {
	if start < 0 || start >= len(samples) || len(frequencies) == 0 {
		return
	}
	count := min(int(duration * f64(sample_rate)), len(samples) - start)
	for index in 0 ..< count {
		t := f64(index) / f64(sample_rate)
		attack := min(t / 0.08, 1.0)
		release := min((duration - t) / 0.08, 1.0)
		total := 0.0
		for frequency in frequencies {
			total += math.sin(2 * math.PI * frequency * t)
		}
		value := total / f64(len(frequencies)) * attack * release * amplitude
		samples[start + index] += f32(value)
	}
}

@(private)
_audio_add_kick :: proc(samples: []f32, sample_rate, start: int, amplitude: f64) {
	if start < 0 || start >= len(samples) {
		return
	}
	duration := 0.12
	count := min(int(duration * f64(sample_rate)), len(samples) - start)
	for index in 0 ..< count {
		t := f64(index) / f64(sample_rate)
		frequency := 115 - 70 * (t / duration)
		value := math.sin(2 * math.PI * frequency * t) * math.exp(-t * 18) * amplitude
		samples[start + index] += f32(value)
	}
}

@(private)
_audio_add_noise :: proc(
	samples: []f32,
	sample_rate, start: int,
	duration, amplitude, decay: f64,
	rng: ^_Audio_Rng,
) {
	if start < 0 || start >= len(samples) {
		return
	}
	count := min(int(duration * f64(sample_rate)), len(samples) - start)
	for index in 0 ..< count {
		t := f64(index) / f64(sample_rate)
		value := _audio_rng_sample(rng) * math.exp(-t * decay) * amplitude
		samples[start + index] += f32(value)
	}
}

@(private)
_audio_fade_edges :: proc(samples: []f32, sample_rate: int, seconds: f64) {
	count := min(int(f64(sample_rate) * seconds), len(samples) / 2)
	for index in 0 ..< count {
		gain := f32(f64(index) / f64(count))
		samples[index] *= gain
		samples[len(samples) - 1 - index] *= gain
	}
}

@(private)
_audio_wav_write_error :: proc(err: Wav_Write_Error) -> Audio_Error {
	switch err {
	case .None:
		return .None
	case .Invalid_Sample_Rate:
		return .Invalid_Sample_Rate
	case .Invalid_Sample:
		return .Invalid_Sample
	case .Allocation_Failed:
		return .Allocation_Failed
	case .File_Write_Failed:
		return .File_Write_Failed
	case .Invalid_Channels, .Invalid_Sample_Count:
		return .Invalid_Spec
	}
	return .File_Write_Failed
}

@(private)
_audio_ensure_parent :: proc(path: string) -> bool {
	parent := os.dir(path)
	if parent == "" || parent == "." {
		return true
	}
	if os.is_directory(parent) {
		return true
	}
	return os.make_directory_all(parent) == nil
}

// _audio_ogg_normalize sets the fixed serial and recomputes every page CRC.
//
// The data is changed in place. A page with a bad capture pattern, a short
// segment table, a body past the end, or trailing bytes returns .Invalid_Ogg.
@(private)
_audio_ogg_normalize :: proc(data: []u8) -> Audio_Error {
	if len(data) == 0 {
		return .Invalid_Ogg
	}
	offset := 0
	for offset + 27 <= len(data) {
		if data[offset] != 'O' ||
		   data[offset + 1] != 'g' ||
		   data[offset + 2] != 'g' ||
		   data[offset + 3] != 'S' {
			return .Invalid_Ogg
		}
		segment_count := int(data[offset + 26])
		table_end := offset + 27 + segment_count
		if table_end > len(data) {
			return .Invalid_Ogg
		}
		body_size := 0
		for index in offset + 27 ..< table_end {
			body_size += int(data[index])
		}
		page_end := table_end + body_size
		if page_end > len(data) {
			return .Invalid_Ogg
		}
		_audio_ogg_store_u32le(data[offset + 14:], AUDIO_OGG_SERIAL)
		_audio_ogg_store_u32le(data[offset + 22:], 0)
		checksum := _audio_ogg_crc(data[offset:page_end])
		_audio_ogg_store_u32le(data[offset + 22:], checksum)
		offset = page_end
	}
	if offset != len(data) {
		return .Invalid_Ogg
	}
	return .None
}

// _audio_ogg_crc returns the Ogg CRC-32 with polynomial 0x04C11DB7.
//
// Ogg uses an initial value of 0, no reflection, and no final xor. The checksum
// field inside the page must be zero before the call.
@(private)
_audio_ogg_crc :: proc(data: []u8) -> u32 {
	crc: u32
	for byte in data {
		crc ~= u32(byte) << 24
		for _ in 0 ..< 8 {
			if crc & 0x80000000 != 0 {
				crc = (crc << 1) ~ 0x04C11DB7
			} else {
				crc <<= 1
			}
		}
	}
	return crc
}

@(private)
_audio_ogg_store_u32le :: proc(dst: []u8, value: u32) {
	dst[0] = u8(value)
	dst[1] = u8(value >> 8)
	dst[2] = u8(value >> 16)
	dst[3] = u8(value >> 24)
}
