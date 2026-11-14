package assetlib

import "base:runtime"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// Sf2_Error names a recoverable SoundFont parse failure.
Sf2_Error :: enum {
	None,
	Read_Failed,
	Invalid_File,
	Invalid_Structure,
	Unsupported,
	Missing_Sample,
	Allocation_Failed,
}

// sf2_error_string returns a short message for a SoundFont error.
sf2_error_string :: proc(err: Sf2_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Read_Failed:
		return "soundfont file read failed"
	case .Invalid_File:
		return "soundfont file is not a RIFF SoundFont"
	case .Invalid_Structure:
		return "soundfont structure is invalid"
	case .Unsupported:
		return "soundfont version is not supported"
	case .Missing_Sample:
		return "a soundfont sample is missing"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown soundfont error"
}

// Sf2_Zone is one preset or instrument zone with its generators resolved.
//
// A global zone is merged into each local zone, so a zone in a parsed font
// always holds the effective values. Ranges are inclusive and 0 to 127.
// Additive fields sum a preset zone with an instrument zone at render time.
Sf2_Zone :: struct {
	key_low:           int,
	key_high:          int,
	vel_low:           int,
	vel_high:          int,
	// instrument is an index into Sf2_Font.instruments. It is -1 on an
	// instrument zone.
	instrument:        int,
	// sample is an index into Sf2_Font.samples. It is -1 on a preset zone.
	sample:            int,
	// pan is -1 to 1 and additive.
	pan:               f64,
	// attenuation is in centibels and additive.
	attenuation:       f64,
	// coarse_tune is in semitones and additive.
	coarse_tune:       f64,
	// fine_tune is in cents and additive.
	fine_tune:         f64,
	// scale_tuning is in cents per key. The default is 100.
	scale_tuning:      f64,
	// root_key is -1 when the zone does not override the sample pitch.
	root_key:          int,
	// sample_modes is 0 for no loop, 1 for a continuous loop, and 3 for a
	// loop that ends at note release.
	sample_modes:      int,
	// attack_tc, hold_tc, decay_tc, and release_tc are volume envelope
	// timecents.
	attack_tc:         f64,
	hold_tc:           f64,
	decay_tc:          f64,
	release_tc:        f64,
	// sustain_cb is the volume envelope sustain level in centibels.
	sustain_cb:        f64,
	// keynum and velocity force a value. They are -1 when unset.
	keynum:            int,
	velocity:          int,
	// exclusive_class is stored and not enforced.
	exclusive_class:   int,
	// keynum_to_hold and keynum_to_decay are timecents per key. They scale
	// the hold and decay times at render time.
	keynum_to_hold:    f64,
	keynum_to_decay:   f64,
	// The offsets are in frames. They already include the coarse generators.
	start_offset:      int,
	end_offset:        int,
	loop_start_offset: int,
	loop_end_offset:   int,
}

// Sf2_Preset is one preset with its local zones.
//
// zones holds only local zones. A global zone is merged into each local zone,
// so it does not appear here. bank and program are the SF2 lookup values; GM
// drums use bank 128 and program 0.
Sf2_Preset :: struct {
	name:    string,
	bank:    int,
	program: int,
	zones:   []Sf2_Zone,
}

// Sf2_Instrument is one instrument with its local zones.
//
// zones holds only local zones. A global zone is merged into each local zone,
// so it does not appear here.
Sf2_Instrument :: struct {
	name:  string,
	zones: []Sf2_Zone,
}

// Sf2_Sample is one sample header.
//
// start, end, loop_start, and loop_end are frame indices from the start of the
// PCM data. pitch_correction is in cents.
Sf2_Sample :: struct {
	name:             string,
	start:            int,
	end:              int,
	loop_start:       int,
	loop_end:         int,
	sample_rate:      int,
	original_pitch:   int,
	pitch_correction: int,
	sample_link:      int,
	sample_type:      int,
}

// Sf2_Font is one parsed SoundFont.
//
// data is the whole file. sf2_parse stores the caller's slice and does not
// copy it. sf2_load_file reads the file. sf2_destroy frees data, every string,
// and every zone slice with allocator.
Sf2_Font :: struct {
	info_name:   string,
	presets:     []Sf2_Preset,
	instruments: []Sf2_Instrument,
	samples:     []Sf2_Sample,
	// data is the whole file, owned by the font after a successful parse.
	data:        []byte,
	// pcm_offset is the byte offset of the smpl payload in data.
	pcm_offset:  int,
	// pcm_frames is the number of signed 16-bit frames in the smpl payload.
	pcm_frames:  int,
	// allocator owns every string, slice, and data. sf2_destroy uses it.
	allocator:   runtime.Allocator,
}

// sf2_load_file reads and parses a SoundFont file.
//
// The font owns the file bytes and frees them with sf2_destroy. A failed load
// returns a zero font and adds one diagnostic to report. report may be nil.
sf2_load_file :: proc(
	path: string,
	report: ^Report,
	allocator := context.allocator,
) -> (
	font: Sf2_Font,
	err: Sf2_Error,
) {
	data, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		if report != nil {
			report_add_error(report, path, "", "font file could not be read")
		}
		return {}, .Read_Failed
	}
	font, err = sf2_parse(data, path, report, allocator)
	if err != .None {
		delete(data, allocator)
		return {}, err
	}
	return font, err
}

// sf2_parse parses a SoundFont from memory.
//
// The font stores data and does not copy it. On success the font owns data and
// sf2_destroy frees it with the stored allocator. On failure the caller still
// owns data and the result is a zero font. report may be nil.
sf2_parse :: proc(
	data: []byte,
	file: string,
	report: ^Report,
	allocator := context.allocator,
) -> (
	font: Sf2_Font,
	err: Sf2_Error,
) {
	font, err = _sf2_parse_into(data, file, report, allocator)
	return font, err
}

// sf2_destroy frees the font data, every string, and every zone slice.
//
// The font's stored allocator wins over the parameter. It is safe to call more
// than once, and safe on a zero font.
sf2_destroy :: proc(font: ^Sf2_Font, allocator := context.allocator) {
	if font == nil {
		return
	}
	free_allocator := font.allocator
	if free_allocator.procedure == nil {
		free_allocator = allocator
	}
	for &preset in font.presets {
		delete(preset.name, free_allocator)
		delete(preset.zones, free_allocator)
	}
	delete(font.presets, free_allocator)
	for &instrument in font.instruments {
		delete(instrument.name, free_allocator)
		delete(instrument.zones, free_allocator)
	}
	delete(font.instruments, free_allocator)
	for &sample in font.samples {
		delete(sample.name, free_allocator)
	}
	delete(font.samples, free_allocator)
	delete(font.info_name, free_allocator)
	delete(font.data, free_allocator)
	font^ = {}
}

// sf2_find_preset finds a preset by bank and program.
//
// It returns the first match and -1 when no preset matches.
sf2_find_preset :: proc(font: ^Sf2_Font, bank, program: int) -> (index: int, found: bool) {
	if font == nil {
		return -1, false
	}
	for &preset, preset_index in font.presets {
		if preset.bank == bank && preset.program == program {
			return preset_index, true
		}
	}
	return -1, false
}

// sf2_sample_pcm returns a view of the font PCM data as signed 16-bit frames.
//
// The view covers the whole smpl payload, so index it with the sample header
// start, end, and loop points. The caller must not free it. A bad sample index
// returns an empty slice.
sf2_sample_pcm :: proc(font: ^Sf2_Font, sample: int) -> []i16 {
	if font == nil || sample < 0 || sample >= len(font.samples) {
		return nil
	}
	if font.pcm_offset < 0 || font.pcm_frames <= 0 {
		return nil
	}
	byte_count := font.pcm_frames * 2
	if font.pcm_offset + byte_count > len(font.data) {
		return nil
	}
	bytes := font.data[font.pcm_offset:font.pcm_offset + byte_count]
	// The view may start at an odd address when the caller's allocator does not
	// align byte slices. x86-64 and ARM64 allow unaligned 16-bit loads, so the
	// view is safe on the supported desktop targets.
	return slice.reinterpret([]i16, bytes)
}

// _SF2_NAME_SIZE is the fixed name field length in bytes.
@(private)
_SF2_NAME_SIZE :: 20

// _SF2_PHDR_SIZE is the preset header record size in bytes.
@(private)
_SF2_PHDR_SIZE :: 38

// _SF2_PBAG_SIZE is the preset bag record size in bytes.
@(private)
_SF2_PBAG_SIZE :: 4

// _SF2_PMOD_SIZE is the preset modulator record size in bytes.
@(private)
_SF2_PMOD_SIZE :: 10

// _SF2_PGEN_SIZE is the preset generator record size in bytes.
@(private)
_SF2_PGEN_SIZE :: 4

// _SF2_INST_SIZE is the instrument record size in bytes.
@(private)
_SF2_INST_SIZE :: 22

// _SF2_IBAG_SIZE is the instrument bag record size in bytes.
@(private)
_SF2_IBAG_SIZE :: 4

// _SF2_IMOD_SIZE is the instrument modulator record size in bytes.
@(private)
_SF2_IMOD_SIZE :: 10

// _SF2_IGEN_SIZE is the instrument generator record size in bytes.
@(private)
_SF2_IGEN_SIZE :: 4

// _SF2_SHDR_SIZE is the sample header record size in bytes.
@(private)
_SF2_SHDR_SIZE :: 46

// _SF2_GENERATOR_OPERATOR_COUNT is the number of u16 generator operators.
//
// A generator record stores its operator as u16, so this is the whole operator
// space. The parser tracks every operator, not only the ones it reads.
@(private)
_SF2_GENERATOR_OPERATOR_COUNT :: 1 << 16

// _SF2_GENERATOR_SET_WORDS is the number of u64 words in one generator set.
@(private)
_SF2_GENERATOR_SET_WORDS :: _SF2_GENERATOR_OPERATOR_COUNT / 64

// _Sf2_Generator_Set records which generator operators a zone holds.
//
// It holds one bit per u16 operator, so a duplicate above operator 63 is
// detected too. The parser uses it for duplicate and presence checks.
@(private)
_Sf2_Generator_Set :: [_SF2_GENERATOR_SET_WORDS]u64

// _SF2_SAMPLE_TYPE_STEREO_MASK selects the right, left, and linked sample type
// bits.
@(private)
_SF2_SAMPLE_TYPE_STEREO_MASK :: 0x000E

// _Sf2_Generator is one SoundFont generator operator.
@(private)
_Sf2_Generator :: enum u16 {
	Start_Addrs_Offset             = 0,
	End_Addrs_Offset               = 1,
	Start_Loop_Addrs_Offset        = 2,
	End_Loop_Addrs_Offset          = 3,
	Start_Addrs_Coarse_Offset      = 4,
	End_Addrs_Coarse_Offset        = 12,
	Pan                            = 17,
	Delay_Vol_Env                  = 33,
	Attack_Vol_Env                 = 34,
	Hold_Vol_Env                   = 35,
	Decay_Vol_Env                  = 36,
	Sustain_Vol_Env                = 37,
	Release_Vol_Env                = 38,
	Keynum_To_Vol_Env_Hold         = 39,
	Keynum_To_Vol_Env_Decay        = 40,
	Instrument                     = 41,
	Key_Range                      = 43,
	Vel_Range                      = 44,
	Start_Loop_Addrs_Coarse_Offset = 45,
	Keynum                         = 46,
	Velocity                       = 47,
	Initial_Attenuation            = 48,
	End_Loop_Addrs_Coarse_Offset   = 50,
	Coarse_Tune                    = 51,
	Fine_Tune                      = 52,
	Sample_ID                      = 53,
	Sample_Modes                   = 54,
	Scale_Tuning                   = 56,
	Exclusive_Class                = 57,
	Overriding_Root_Key            = 58,
}

// _Sf2_Context carries the parse state shared by the private helpers.
@(private)
_Sf2_Context :: struct {
	file:      string,
	report:    ^Report,
	allocator: runtime.Allocator,
	err:       Sf2_Error,
}

// _Sf2_Chunk is one chunk payload inside a list.
@(private)
_Sf2_Chunk :: struct {
	offset: int,
	size:   int,
}

// _Sf2_Pdta holds the nine pdta chunks and which ones were seen.
@(private)
_Sf2_Pdta :: struct {
	phdr: _Sf2_Chunk,
	pbag: _Sf2_Chunk,
	pmod: _Sf2_Chunk,
	pgen: _Sf2_Chunk,
	inst: _Sf2_Chunk,
	ibag: _Sf2_Chunk,
	imod: _Sf2_Chunk,
	igen: _Sf2_Chunk,
	shdr: _Sf2_Chunk,
	seen: [9]bool,
}

// _Sf2_Raw_Zone is one zone before a global zone is merged into it.
//
// set records every generator operator the zone holds, for every u16 operator.
// It serves duplicate detection and the presence checks the merge uses. It also
// tells an unset generator from an explicit one.
@(private)
_Sf2_Raw_Zone :: struct {
	zone: Sf2_Zone,
	set:  _Sf2_Generator_Set,
}

// _sf2_generator_set_add marks one operator and reports whether it was new.
@(private)
_sf2_generator_set_add :: proc(set: ^_Sf2_Generator_Set, oper: u16) -> bool {
	word := int(oper) / 64
	mask := u64(1) << (uint(oper) & 63)
	if set[word] & mask != 0 {
		return false
	}
	set[word] |= mask
	return true
}

// _sf2_generator_set_has reports whether one operator is marked.
@(private)
_sf2_generator_set_has :: proc(set: ^_Sf2_Generator_Set, oper: u16) -> bool {
	return set[int(oper) / 64] & (u64(1) << (uint(oper) & 63)) != 0
}

// _sf2_zone_sets reports whether a raw zone holds one generator operator.
@(private)
_sf2_zone_sets :: proc(raw: ^_Sf2_Raw_Zone, oper: _Sf2_Generator) -> bool {
	return _sf2_generator_set_has(&raw.set, u16(oper))
}

// _Sf2_Zone_List names the records that one preset or instrument zone list
// reads.
@(private)
_Sf2_Zone_List :: struct {
	bags:       _Sf2_Chunk,
	gen_count:  int,
	gens:       _Sf2_Chunk,
	mod_count:  int,
	bag_start:  int,
	bag_end:    int,
	structural: _Sf2_Generator,
	field:      string,
}

@(private)
_sf2_fail :: proc(ctx: ^_Sf2_Context, kind: Sf2_Error, field, message: string) -> bool {
	if ctx.err == .None {
		ctx.err = kind
	}
	if ctx.report != nil {
		if report_add_error(ctx.report, ctx.file, field, message) != .None {
			if ctx.err == .None {
				ctx.err = .Allocation_Failed
			}
		}
	}
	return false
}

@(private)
_sf2_tag_is :: proc(data: []byte, offset: int, tag: string) -> bool {
	if offset < 0 || offset + 4 > len(data) {
		return false
	}
	return(
		data[offset] == tag[0] &&
		data[offset + 1] == tag[1] &&
		data[offset + 2] == tag[2] &&
		data[offset + 3] == tag[3] \
	)
}

@(private)
_sf2_u16 :: proc(data: []byte, offset: int) -> u16 {
	return u16(data[offset]) | u16(data[offset + 1]) << 8
}

@(private)
_sf2_u32 :: proc(data: []byte, offset: int) -> u32 {
	return(
		u32(data[offset]) |
		u32(data[offset + 1]) << 8 |
		u32(data[offset + 2]) << 16 |
		u32(data[offset + 3]) << 24 \
	)
}

@(private)
_sf2_i16 :: proc(data: []byte, offset: int) -> i16 {
	return i16(_sf2_u16(data, offset))
}

// _sf2_clone_name clones a fixed 20-byte name field. It stops at the first
// NUL byte.
@(private)
_sf2_clone_name :: proc(
	ctx: ^_Sf2_Context,
	data: []byte,
	offset: int,
	field: string,
) -> (
	name: string,
	ok: bool,
) {
	start := offset
	end := offset
	limit := offset + _SF2_NAME_SIZE
	for end < limit && data[end] != 0 {
		end += 1
	}
	if end == start {
		return "", true
	}
	cloned, clone_err := strings.clone(string(data[start:end]), ctx.allocator)
	if clone_err != nil {
		return "", _sf2_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	return cloned, true
}

// _sf2_record_count checks that a chunk holds whole records and returns the
// record count. min_count is 1 for a list that must hold a record and 0 for a
// generator or modulator list, whose terminal record the bag terminator check
// requires.
@(private)
_sf2_record_count :: proc(
	ctx: ^_Sf2_Context,
	chunk: _Sf2_Chunk,
	record_size: int,
	min_count: int,
	field: string,
) -> (
	count: int,
	ok: bool,
) {
	if chunk.size % record_size != 0 {
		return 0, _sf2_fail(
			ctx,
			.Invalid_Structure,
			field,
			fmt.tprintf("chunk size %d is not a multiple of %d", chunk.size, record_size),
		)
	}
	count = chunk.size / record_size
	if count < min_count {
		return 0, _sf2_fail(ctx, .Invalid_Structure, field, "chunk has no records")
	}
	return count, true
}

// _sf2_parse_into parses the font and frees every partial allocation on
// failure. It assigns font.data only on success.
@(private)
_sf2_parse_into :: proc(
	data: []byte,
	file: string,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	font: Sf2_Font,
	err: Sf2_Error,
) {
	ctx := _Sf2_Context {
		file      = file,
		report    = report,
		allocator = allocator,
	}
	parsed := Sf2_Font {
		allocator = allocator,
	}
	defer if err != .None {
		sf2_destroy(&parsed, allocator)
	}

	if len(data) < 12 {
		_sf2_fail(&ctx, .Invalid_File, "", "file is shorter than a RIFF header")
		err = ctx.err
		return {}, err
	}
	if !_sf2_tag_is(data, 0, "RIFF") {
		_sf2_fail(&ctx, .Invalid_File, "", "file does not start with RIFF")
		err = ctx.err
		return {}, err
	}
	riff_size := int(_sf2_u32(data, 4))
	if riff_size < 4 {
		_sf2_fail(&ctx, .Invalid_File, "", "RIFF size is too small")
		err = ctx.err
		return {}, err
	}
	if 8 + riff_size > len(data) {
		_sf2_fail(&ctx, .Invalid_File, "", "RIFF size is past the end of the file")
		err = ctx.err
		return {}, err
	}
	if !_sf2_tag_is(data, 8, "sfbk") {
		_sf2_fail(&ctx, .Invalid_File, "", "form type is not sfbk")
		err = ctx.err
		return {}, err
	}
	end := 8 + riff_size

	info: _Sf2_Chunk
	sdta: _Sf2_Chunk
	pdta: _Sf2_Chunk
	have_info := false
	have_sdta := false
	have_pdta := false
	offset := 12
	for offset < end {
		if offset + 8 > end {
			_sf2_fail(
				&ctx,
				.Invalid_Structure,
				"",
				"chunk header is past the end of the RIFF data",
			)
			err = ctx.err
			return {}, err
		}
		size := int(_sf2_u32(data, offset + 4))
		payload := offset + 8
		if payload + size > end {
			_sf2_fail(&ctx, .Invalid_Structure, "", "chunk size is past the end of the RIFF data")
			err = ctx.err
			return {}, err
		}
		if _sf2_tag_is(data, offset, "LIST") {
			if size < 4 {
				_sf2_fail(&ctx, .Invalid_Structure, "", "LIST chunk is shorter than its type")
				err = ctx.err
				return {}, err
			}
			switch {
			case _sf2_tag_is(data, payload, "INFO"):
				if have_info {
					_sf2_fail(&ctx, .Invalid_Structure, "INFO", "font has two INFO lists")
					err = ctx.err
					return {}, err
				}
				info = _Sf2_Chunk {
					offset = payload + 4,
					size   = size - 4,
				}
				have_info = true
			case _sf2_tag_is(data, payload, "sdta"):
				if have_sdta {
					_sf2_fail(&ctx, .Invalid_Structure, "sdta", "font has two sdta lists")
					err = ctx.err
					return {}, err
				}
				sdta = _Sf2_Chunk {
					offset = payload + 4,
					size   = size - 4,
				}
				have_sdta = true
			case _sf2_tag_is(data, payload, "pdta"):
				if have_pdta {
					_sf2_fail(&ctx, .Invalid_Structure, "pdta", "font has two pdta lists")
					err = ctx.err
					return {}, err
				}
				pdta = _Sf2_Chunk {
					offset = payload + 4,
					size   = size - 4,
				}
				have_pdta = true
			}
		}
		offset = payload + size
		if offset % 2 != 0 {
			offset += 1
		}
	}
	if !have_info {
		_sf2_fail(&ctx, .Invalid_Structure, "INFO", "font has no INFO list")
		err = ctx.err
		return {}, err
	}
	if !have_sdta {
		_sf2_fail(&ctx, .Invalid_Structure, "sdta", "font has no sdta list")
		err = ctx.err
		return {}, err
	}
	if !have_pdta {
		_sf2_fail(&ctx, .Invalid_Structure, "pdta", "font has no pdta list")
		err = ctx.err
		return {}, err
	}

	info_name, info_ok := _sf2_parse_info(&ctx, data, info)
	if !info_ok {
		err = ctx.err
		return {}, err
	}
	parsed.info_name = info_name

	smpl: _Sf2_Chunk
	have_smpl := false
	sdta_end := sdta.offset + sdta.size
	offset = sdta.offset
	for offset < sdta_end {
		if offset + 8 > sdta_end {
			_sf2_fail(
				&ctx,
				.Invalid_Structure,
				"sdta",
				"chunk header is past the end of the sdta list",
			)
			err = ctx.err
			return {}, err
		}
		size := int(_sf2_u32(data, offset + 4))
		payload := offset + 8
		if payload + size > sdta_end {
			_sf2_fail(
				&ctx,
				.Invalid_Structure,
				"sdta",
				"chunk size is past the end of the sdta list",
			)
			err = ctx.err
			return {}, err
		}
		if _sf2_tag_is(data, offset, "smpl") {
			if have_smpl {
				_sf2_fail(&ctx, .Invalid_Structure, "sdta.smpl", "font has two smpl chunks")
				err = ctx.err
				return {}, err
			}
			if size % 2 != 0 {
				_sf2_fail(
					&ctx,
					.Invalid_Structure,
					"sdta.smpl",
					"smpl size is not a whole frame count",
				)
				err = ctx.err
				return {}, err
			}
			smpl = _Sf2_Chunk {
				offset = payload,
				size   = size,
			}
			have_smpl = true
		}
		offset = payload + size
		if offset % 2 != 0 {
			offset += 1
		}
	}
	if !have_smpl {
		_sf2_fail(&ctx, .Missing_Sample, "sdta.smpl", "font has no smpl chunk")
		err = ctx.err
		return {}, err
	}
	parsed.pcm_offset = smpl.offset
	parsed.pcm_frames = smpl.size / 2

	chunks, pdta_ok := _sf2_scan_pdta(&ctx, data, pdta)
	if !pdta_ok {
		err = ctx.err
		return {}, err
	}

	shdr_count, shdr_ok := _sf2_record_count(&ctx, chunks.shdr, _SF2_SHDR_SIZE, 1, "shdr")
	if !shdr_ok {
		err = ctx.err
		return {}, err
	}
	if _sf2_name_at(data, chunks.shdr.offset + (shdr_count - 1) * _SF2_SHDR_SIZE) != "EOS" {
		_sf2_fail(&ctx, .Invalid_Structure, "shdr", "sample header list has no EOS terminator")
		err = ctx.err
		return {}, err
	}
	sample_count := shdr_count - 1
	samples, samples_err := make([]Sf2_Sample, sample_count, allocator)
	if samples_err != nil {
		_sf2_fail(&ctx, .Allocation_Failed, "shdr", "allocation failed")
		err = ctx.err
		return {}, err
	}
	parsed.samples = samples
	for index in 0 ..< sample_count {
		if !_sf2_parse_sample(
			&ctx,
			data,
			chunks.shdr,
			index,
			parsed.pcm_frames,
			&parsed.samples[index],
		) {
			err = ctx.err
			return {}, err
		}
	}

	inst_count, inst_ok := _sf2_record_count(&ctx, chunks.inst, _SF2_INST_SIZE, 1, "inst")
	if !inst_ok {
		err = ctx.err
		return {}, err
	}
	if _sf2_name_at(data, chunks.inst.offset + (inst_count - 1) * _SF2_INST_SIZE) != "EOI" {
		_sf2_fail(&ctx, .Invalid_Structure, "inst", "instrument list has no EOI terminator")
		err = ctx.err
		return {}, err
	}
	ibag_count, ibag_ok := _sf2_record_count(&ctx, chunks.ibag, _SF2_IBAG_SIZE, 1, "ibag")
	if !ibag_ok {
		err = ctx.err
		return {}, err
	}
	igen_count, igen_ok := _sf2_record_count(&ctx, chunks.igen, _SF2_IGEN_SIZE, 0, "igen")
	if !igen_ok {
		err = ctx.err
		return {}, err
	}
	imod_count, imod_ok := _sf2_record_count(&ctx, chunks.imod, _SF2_IMOD_SIZE, 0, "imod")
	if !imod_ok {
		err = ctx.err
		return {}, err
	}
	// The igen and imod lists each end with a terminal record, so the final
	// ibag record points at those two records.
	ibag_terminal := chunks.ibag.offset + (ibag_count - 1) * _SF2_IBAG_SIZE
	if int(_sf2_u16(data, ibag_terminal)) != igen_count - 1 ||
	   int(_sf2_u16(data, ibag_terminal + 2)) != imod_count - 1 {
		_sf2_fail(
			&ctx,
			.Invalid_Structure,
			"ibag",
			"final ibag record does not hold the terminal generator and modulator indices",
		)
		err = ctx.err
		return {}, err
	}

	instrument_count := inst_count - 1
	instruments, instruments_err := make([]Sf2_Instrument, instrument_count, allocator)
	if instruments_err != nil {
		_sf2_fail(&ctx, .Allocation_Failed, "inst", "allocation failed")
		err = ctx.err
		return {}, err
	}
	parsed.instruments = instruments
	for index in 0 ..< instrument_count {
		base := chunks.inst.offset + index * _SF2_INST_SIZE
		name, name_ok := _sf2_clone_name(&ctx, data, base, fmt.tprintf("inst[%d].name", index))
		if !name_ok {
			err = ctx.err
			return {}, err
		}
		parsed.instruments[index].name = name
		bag_start := int(_sf2_u16(data, base + _SF2_NAME_SIZE))
		bag_end := int(_sf2_u16(data, base + _SF2_NAME_SIZE + _SF2_INST_SIZE))
		if bag_start > bag_end || bag_end > ibag_count - 1 {
			_sf2_fail(
				&ctx,
				.Invalid_Structure,
				fmt.tprintf("inst[%d]", index),
				"instrument bag index is out of range",
			)
			err = ctx.err
			return {}, err
		}
		list := _Sf2_Zone_List {
			bags       = chunks.ibag,
			gen_count  = igen_count,
			gens       = chunks.igen,
			mod_count  = imod_count,
			bag_start  = bag_start,
			bag_end    = bag_end,
			structural = .Sample_ID,
			field      = fmt.tprintf("inst[%d]", index),
		}
		zones, zones_ok := _sf2_build_zones(&ctx, data, list)
		if !zones_ok {
			err = ctx.err
			return {}, err
		}
		parsed.instruments[index].zones = zones
		for &zone in parsed.instruments[index].zones {
			if zone.sample < 0 || zone.sample >= len(parsed.samples) {
				_sf2_fail(
					&ctx,
					.Missing_Sample,
					fmt.tprintf("inst[%d]", index),
					"instrument zone sample index is out of range",
				)
				err = ctx.err
				return {}, err
			}
			if !_sf2_check_zone_sample(
				&ctx,
				&zone,
				&parsed.samples[zone.sample],
				parsed.pcm_frames,
				index,
			) {
				err = ctx.err
				return {}, err
			}
		}
	}

	phdr_count, phdr_ok := _sf2_record_count(&ctx, chunks.phdr, _SF2_PHDR_SIZE, 1, "phdr")
	if !phdr_ok {
		err = ctx.err
		return {}, err
	}
	if _sf2_name_at(data, chunks.phdr.offset + (phdr_count - 1) * _SF2_PHDR_SIZE) != "EOP" {
		_sf2_fail(&ctx, .Invalid_Structure, "phdr", "preset list has no EOP terminator")
		err = ctx.err
		return {}, err
	}
	pbag_count, pbag_ok := _sf2_record_count(&ctx, chunks.pbag, _SF2_PBAG_SIZE, 1, "pbag")
	if !pbag_ok {
		err = ctx.err
		return {}, err
	}
	pgen_count, pgen_ok := _sf2_record_count(&ctx, chunks.pgen, _SF2_PGEN_SIZE, 0, "pgen")
	if !pgen_ok {
		err = ctx.err
		return {}, err
	}
	pmod_count, pmod_ok := _sf2_record_count(&ctx, chunks.pmod, _SF2_PMOD_SIZE, 0, "pmod")
	if !pmod_ok {
		err = ctx.err
		return {}, err
	}
	// The pgen and pmod lists each end with a terminal record, so the final
	// pbag record points at those two records.
	pbag_terminal := chunks.pbag.offset + (pbag_count - 1) * _SF2_PBAG_SIZE
	if int(_sf2_u16(data, pbag_terminal)) != pgen_count - 1 ||
	   int(_sf2_u16(data, pbag_terminal + 2)) != pmod_count - 1 {
		_sf2_fail(
			&ctx,
			.Invalid_Structure,
			"pbag",
			"final pbag record does not hold the terminal generator and modulator indices",
		)
		err = ctx.err
		return {}, err
	}

	preset_count := phdr_count - 1
	presets, presets_err := make([]Sf2_Preset, preset_count, allocator)
	if presets_err != nil {
		_sf2_fail(&ctx, .Allocation_Failed, "phdr", "allocation failed")
		err = ctx.err
		return {}, err
	}
	parsed.presets = presets
	for index in 0 ..< preset_count {
		base := chunks.phdr.offset + index * _SF2_PHDR_SIZE
		name, name_ok := _sf2_clone_name(&ctx, data, base, fmt.tprintf("phdr[%d].name", index))
		if !name_ok {
			err = ctx.err
			return {}, err
		}
		parsed.presets[index].name = name
		parsed.presets[index].program = int(_sf2_u16(data, base + _SF2_NAME_SIZE))
		parsed.presets[index].bank = int(_sf2_u16(data, base + _SF2_NAME_SIZE + 2))
		bag_start := int(_sf2_u16(data, base + _SF2_NAME_SIZE + 4))
		bag_end := int(_sf2_u16(data, base + _SF2_NAME_SIZE + 4 + _SF2_PHDR_SIZE))
		if bag_start > bag_end || bag_end > pbag_count - 1 {
			_sf2_fail(
				&ctx,
				.Invalid_Structure,
				fmt.tprintf("phdr[%d]", index),
				"preset bag index is out of range",
			)
			err = ctx.err
			return {}, err
		}
		list := _Sf2_Zone_List {
			bags       = chunks.pbag,
			gen_count  = pgen_count,
			gens       = chunks.pgen,
			mod_count  = pmod_count,
			bag_start  = bag_start,
			bag_end    = bag_end,
			structural = .Instrument,
			field      = fmt.tprintf("phdr[%d]", index),
		}
		zones, zones_ok := _sf2_build_zones(&ctx, data, list)
		if !zones_ok {
			err = ctx.err
			return {}, err
		}
		parsed.presets[index].zones = zones
		for &zone in parsed.presets[index].zones {
			if zone.instrument < 0 || zone.instrument >= len(parsed.instruments) {
				_sf2_fail(
					&ctx,
					.Invalid_Structure,
					fmt.tprintf("phdr[%d]", index),
					"preset zone instrument index is out of range",
				)
				err = ctx.err
				return {}, err
			}
		}
	}

	// Each modulator list holds one terminal record, so more than one record
	// means the font carries real modulators.
	if pmod_count > 1 || imod_count > 1 {
		if report != nil {
			report_add_warning(
				report,
				file,
				"pdta",
				"font uses modulators, which the parser ignores",
			)
		}
	}
	uses_linked := false
	for &sample in parsed.samples {
		if sample.sample_type & _SF2_SAMPLE_TYPE_STEREO_MASK != 0 || sample.sample_link != 0 {
			uses_linked = true
			break
		}
	}
	if uses_linked {
		if report != nil {
			report_add_warning(
				report,
				file,
				"shdr",
				"font has stereo-linked samples, which play as mono",
			)
		}
	}

	parsed.data = data
	err = .None
	return parsed, err
}

// _sf2_parse_info reads the INFO name and checks the SoundFont version.
@(private)
_sf2_parse_info :: proc(
	ctx: ^_Sf2_Context,
	data: []byte,
	list: _Sf2_Chunk,
) -> (
	name: string,
	ok: bool,
) {
	offset := list.offset
	end := list.offset + list.size
	have_name := false
	for offset < end {
		if offset + 8 > end {
			return "", _sf2_fail(
				ctx,
				.Invalid_Structure,
				"INFO",
				"chunk header is past the end of the INFO list",
			)
		}
		size := int(_sf2_u32(data, offset + 4))
		payload := offset + 8
		if payload + size > end {
			return "", _sf2_fail(
				ctx,
				.Invalid_Structure,
				"INFO",
				"chunk size is past the end of the INFO list",
			)
		}
		switch {
		case _sf2_tag_is(data, offset, "ifil"):
			if size < 4 {
				return "", _sf2_fail(
					ctx,
					.Invalid_Structure,
					"INFO.ifil",
					"ifil chunk is too short",
				)
			}
			if _sf2_u16(data, payload) != 2 {
				return "", _sf2_fail(ctx, .Unsupported, "INFO.ifil", "SoundFont version is not 2")
			}
		case _sf2_tag_is(data, offset, "INAM"):
			if have_name {
				return "", _sf2_fail(
					ctx,
					.Invalid_Structure,
					"INFO.INAM",
					"font has two INAM chunks",
				)
			}
			name_end := payload
			limit := payload + size
			for name_end < limit && data[name_end] != 0 {
				name_end += 1
			}
			if name_end > payload {
				cloned, clone_err := strings.clone(string(data[payload:name_end]), ctx.allocator)
				if clone_err != nil {
					return "", _sf2_fail(ctx, .Allocation_Failed, "INFO.INAM", "allocation failed")
				}
				name = cloned
			}
			have_name = true
		}
		offset = payload + size
		if offset % 2 != 0 {
			offset += 1
		}
	}
	return name, true
}

// _sf2_scan_pdta finds the nine pdta chunks.
@(private)
_sf2_scan_pdta :: proc(
	ctx: ^_Sf2_Context,
	data: []byte,
	list: _Sf2_Chunk,
) -> (
	pdta: _Sf2_Pdta,
	ok: bool,
) {
	offset := list.offset
	end := list.offset + list.size
	for offset < end {
		if offset + 8 > end {
			return pdta, _sf2_fail(
				ctx,
				.Invalid_Structure,
				"pdta",
				"chunk header is past the end of the pdta list",
			)
		}
		size := int(_sf2_u32(data, offset + 4))
		payload := offset + 8
		if payload + size > end {
			return pdta, _sf2_fail(
				ctx,
				.Invalid_Structure,
				"pdta",
				"chunk size is past the end of the pdta list",
			)
		}
		chunk := _Sf2_Chunk {
			offset = payload,
			size   = size,
		}
		switch {
		case _sf2_tag_is(data, offset, "phdr"):
			if pdta.seen[0] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "phdr", "font has two phdr chunks")
			}
			pdta.phdr = chunk
			pdta.seen[0] = true
		case _sf2_tag_is(data, offset, "pbag"):
			if pdta.seen[1] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "pbag", "font has two pbag chunks")
			}
			pdta.pbag = chunk
			pdta.seen[1] = true
		case _sf2_tag_is(data, offset, "pmod"):
			if pdta.seen[2] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "pmod", "font has two pmod chunks")
			}
			pdta.pmod = chunk
			pdta.seen[2] = true
		case _sf2_tag_is(data, offset, "pgen"):
			if pdta.seen[3] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "pgen", "font has two pgen chunks")
			}
			pdta.pgen = chunk
			pdta.seen[3] = true
		case _sf2_tag_is(data, offset, "inst"):
			if pdta.seen[4] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "inst", "font has two inst chunks")
			}
			pdta.inst = chunk
			pdta.seen[4] = true
		case _sf2_tag_is(data, offset, "ibag"):
			if pdta.seen[5] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "ibag", "font has two ibag chunks")
			}
			pdta.ibag = chunk
			pdta.seen[5] = true
		case _sf2_tag_is(data, offset, "imod"):
			if pdta.seen[6] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "imod", "font has two imod chunks")
			}
			pdta.imod = chunk
			pdta.seen[6] = true
		case _sf2_tag_is(data, offset, "igen"):
			if pdta.seen[7] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "igen", "font has two igen chunks")
			}
			pdta.igen = chunk
			pdta.seen[7] = true
		case _sf2_tag_is(data, offset, "shdr"):
			if pdta.seen[8] {
				return pdta, _sf2_fail(ctx, .Invalid_Structure, "shdr", "font has two shdr chunks")
			}
			pdta.shdr = chunk
			pdta.seen[8] = true
		}
		offset = payload + size
		if offset % 2 != 0 {
			offset += 1
		}
	}
	names := [9]string{"phdr", "pbag", "pmod", "pgen", "inst", "ibag", "imod", "igen", "shdr"}
	for seen, index in pdta.seen {
		if !seen {
			return pdta, _sf2_fail(
				ctx,
				.Invalid_Structure,
				"pdta",
				fmt.tprintf("font has no %s chunk", names[index]),
			)
		}
	}
	return pdta, true
}

// _sf2_name_at returns a fixed 20-byte name field as a string view.
@(private)
_sf2_name_at :: proc(data: []byte, offset: int) -> string {
	end := offset
	limit := offset + _SF2_NAME_SIZE
	for end < limit && data[end] != 0 {
		end += 1
	}
	return string(data[offset:end])
}

// _sf2_parse_sample reads one sample header record.
@(private)
_sf2_parse_sample :: proc(
	ctx: ^_Sf2_Context,
	data: []byte,
	shdr: _Sf2_Chunk,
	index, pcm_frames: int,
	sample: ^Sf2_Sample,
) -> bool {
	base := shdr.offset + index * _SF2_SHDR_SIZE
	name, name_ok := _sf2_clone_name(ctx, data, base, fmt.tprintf("shdr[%d].name", index))
	if !name_ok {
		return false
	}
	sample.name = name
	sample.start = int(_sf2_u32(data, base + _SF2_NAME_SIZE))
	sample.end = int(_sf2_u32(data, base + _SF2_NAME_SIZE + 4))
	sample.loop_start = int(_sf2_u32(data, base + _SF2_NAME_SIZE + 8))
	sample.loop_end = int(_sf2_u32(data, base + _SF2_NAME_SIZE + 12))
	sample.sample_rate = int(_sf2_u32(data, base + _SF2_NAME_SIZE + 16))
	sample.original_pitch = int(data[base + _SF2_NAME_SIZE + 20])
	sample.pitch_correction = int(i8(data[base + _SF2_NAME_SIZE + 21]))
	sample.sample_link = int(_sf2_u16(data, base + _SF2_NAME_SIZE + 22))
	sample.sample_type = int(_sf2_u16(data, base + _SF2_NAME_SIZE + 24))
	field := fmt.tprintf("shdr[%d]", index)
	if sample.start > sample.end {
		return _sf2_fail(ctx, .Invalid_Structure, field, "sample start is after its end")
	}
	if sample.end > pcm_frames {
		return _sf2_fail(ctx, .Invalid_Structure, field, "sample end is past the PCM data")
	}
	if sample.loop_start > sample.loop_end {
		return _sf2_fail(ctx, .Invalid_Structure, field, "sample loop start is after its loop end")
	}
	if sample.loop_end > sample.end {
		return _sf2_fail(ctx, .Invalid_Structure, field, "sample loop end is past its sample end")
	}
	if sample.sample_rate == 0 {
		return _sf2_fail(ctx, .Invalid_Structure, field, "sample rate is zero")
	}
	return true
}

// _sf2_check_zone_sample checks that a zone's offsets stay inside the PCM data.
@(private)
_sf2_check_zone_sample :: proc(
	ctx: ^_Sf2_Context,
	zone: ^Sf2_Zone,
	sample: ^Sf2_Sample,
	pcm_frames, instrument_index: int,
) -> bool {
	field := fmt.tprintf("inst[%d]", instrument_index)
	start := sample.start + zone.start_offset
	end := sample.end + zone.end_offset
	if start < 0 || start > end || end > pcm_frames {
		return _sf2_fail(ctx, .Invalid_Structure, field, "sample offset is outside the PCM data")
	}
	if zone.sample_modes == 1 || zone.sample_modes == 3 {
		loop_start := sample.loop_start + zone.loop_start_offset
		loop_end := sample.loop_end + zone.loop_end_offset
		if loop_start < 0 || loop_start > loop_end || loop_end > end {
			return _sf2_fail(ctx, .Invalid_Structure, field, "loop offset is outside the sample")
		}
		if loop_start < start {
			return _sf2_fail(
				ctx,
				.Invalid_Structure,
				field,
				"sample loop starts before the sample start",
			)
		}
	}
	return true
}

// _sf2_zone_defaults returns the SF2 default values for one zone.
@(private)
_sf2_zone_defaults :: proc() -> Sf2_Zone {
	return Sf2_Zone {
		key_low = 0,
		key_high = 127,
		vel_low = 0,
		vel_high = 127,
		instrument = -1,
		sample = -1,
		pan = 0,
		attenuation = 0,
		coarse_tune = 0,
		fine_tune = 0,
		scale_tuning = 100,
		root_key = -1,
		sample_modes = 0,
		attack_tc = -12000,
		hold_tc = -12000,
		decay_tc = -12000,
		release_tc = -12000,
		sustain_cb = 0,
		keynum = -1,
		velocity = -1,
		exclusive_class = 0,
		keynum_to_hold = 0,
		keynum_to_decay = 0,
		start_offset = 0,
		end_offset = 0,
		loop_start_offset = 0,
		loop_end_offset = 0,
	}
}

// _sf2_bag_range returns the generator range of one bag and checks both bag
// index pairs.
@(private)
_sf2_bag_range :: proc(
	ctx: ^_Sf2_Context,
	data: []byte,
	list: _Sf2_Zone_List,
	bag_index: int,
) -> (
	gen_start, gen_end: int,
	ok: bool,
) {
	gen_start = int(_sf2_u16(data, list.bags.offset + bag_index * 4))
	gen_end = int(_sf2_u16(data, list.bags.offset + (bag_index + 1) * 4))
	mod_start := int(_sf2_u16(data, list.bags.offset + bag_index * 4 + 2))
	mod_end := int(_sf2_u16(data, list.bags.offset + (bag_index + 1) * 4 + 2))
	if gen_start > gen_end || gen_end > list.gen_count {
		return 0, 0, _sf2_fail(
			ctx,
			.Invalid_Structure,
			list.field,
			fmt.tprintf("bag %d has a bad generator index", bag_index),
		)
	}
	if mod_start > mod_end || mod_end > list.mod_count {
		return 0, 0, _sf2_fail(
			ctx,
			.Invalid_Structure,
			list.field,
			fmt.tprintf("bag %d has a bad modulator index", bag_index),
		)
	}
	return gen_start, gen_end, true
}

// _sf2_zone_has_generator reports whether a generator range holds an operator.
@(private)
_sf2_zone_has_generator :: proc(
	data: []byte,
	gens: _Sf2_Chunk,
	gen_start, gen_end: int,
	oper: _Sf2_Generator,
) -> bool {
	for index in gen_start ..< gen_end {
		if _sf2_u16(data, gens.offset + index * 4) == u16(oper) {
			return true
		}
	}
	return false
}

// _sf2_parse_zone_generators reads one zone's generators.
@(private)
_sf2_parse_zone_generators :: proc(
	ctx: ^_Sf2_Context,
	data: []byte,
	gens: _Sf2_Chunk,
	gen_start, gen_end: int,
	field: string,
) -> (
	raw: _Sf2_Raw_Zone,
	ok: bool,
) {
	raw.zone = _sf2_zone_defaults()
	for index in gen_start ..< gen_end {
		base := gens.offset + index * 4
		oper := _sf2_u16(data, base)
		amount := _sf2_u16(data, base + 2)
		if !_sf2_generator_set_add(&raw.set, oper) {
			return raw, _sf2_fail(
				ctx,
				.Invalid_Structure,
				field,
				fmt.tprintf("generator %d appears twice in one zone", oper),
			)
		}
		signed := int(_sf2_i16(data, base + 2))
		switch _Sf2_Generator(oper) {
		case .Start_Addrs_Offset:
			raw.zone.start_offset += signed
		case .End_Addrs_Offset:
			raw.zone.end_offset += signed
		case .Start_Loop_Addrs_Offset:
			raw.zone.loop_start_offset += signed
		case .End_Loop_Addrs_Offset:
			raw.zone.loop_end_offset += signed
		case .Start_Addrs_Coarse_Offset:
			raw.zone.start_offset += signed * 32768
		case .End_Addrs_Coarse_Offset:
			raw.zone.end_offset += signed * 32768
		case .Start_Loop_Addrs_Coarse_Offset:
			raw.zone.loop_start_offset += signed * 32768
		case .End_Loop_Addrs_Coarse_Offset:
			raw.zone.loop_end_offset += signed * 32768
		case .Pan:
			raw.zone.pan = f64(signed) / 500.0
		case .Attack_Vol_Env:
			raw.zone.attack_tc = f64(signed)
		case .Hold_Vol_Env:
			raw.zone.hold_tc = f64(signed)
		case .Decay_Vol_Env:
			raw.zone.decay_tc = f64(signed)
		case .Release_Vol_Env:
			raw.zone.release_tc = f64(signed)
		case .Sustain_Vol_Env:
			raw.zone.sustain_cb = f64(signed)
		case .Keynum_To_Vol_Env_Hold:
			raw.zone.keynum_to_hold = f64(signed)
		case .Keynum_To_Vol_Env_Decay:
			raw.zone.keynum_to_decay = f64(signed)
		case .Instrument:
			raw.zone.instrument = int(amount)
		case .Key_Range:
			// The first byte holds the low value. The SF2 2.01 text says the
			// opposite, but FluidR3_GM and the reference players store the low
			// value first. Every key range in FluidR3_GM is inverted under the
			// text's order.
			raw.zone.key_low = int(amount & 0xFF)
			raw.zone.key_high = int(amount >> 8)
		case .Vel_Range:
			raw.zone.vel_low = int(amount & 0xFF)
			raw.zone.vel_high = int(amount >> 8)
		case .Keynum:
			if signed < 0 || signed > 127 {
				return raw, _sf2_fail(ctx, .Invalid_Structure, field, "forced key is not 0 to 127")
			}
			raw.zone.keynum = signed
		case .Velocity:
			if signed < 0 || signed > 127 {
				return raw, _sf2_fail(
					ctx,
					.Invalid_Structure,
					field,
					"forced velocity is not 0 to 127",
				)
			}
			raw.zone.velocity = signed
		case .Initial_Attenuation:
			raw.zone.attenuation = f64(signed)
		case .Coarse_Tune:
			raw.zone.coarse_tune = f64(signed)
		case .Fine_Tune:
			raw.zone.fine_tune = f64(signed)
		case .Sample_ID:
			raw.zone.sample = int(amount)
		case .Sample_Modes:
			if signed < 0 || signed > 3 {
				return raw, _sf2_fail(ctx, .Invalid_Structure, field, "sample mode is not 0 to 3")
			}
			raw.zone.sample_modes = signed
		case .Scale_Tuning:
			raw.zone.scale_tuning = f64(signed)
		case .Exclusive_Class:
			raw.zone.exclusive_class = int(amount)
		case .Overriding_Root_Key:
			if signed < 0 || signed > 127 {
				return raw, _sf2_fail(ctx, .Invalid_Structure, field, "root key is not 0 to 127")
			}
			raw.zone.root_key = signed
		case .Delay_Vol_Env:
		// The delay is ignored and treated as zero.
		case:
		// Unknown generators are read and ignored.
		}
	}
	if raw.zone.key_low > raw.zone.key_high {
		return raw, _sf2_fail(ctx, .Invalid_Structure, field, "key range low is above its high")
	}
	if raw.zone.vel_low > raw.zone.vel_high {
		return raw, _sf2_fail(
			ctx,
			.Invalid_Structure,
			field,
			"velocity range low is above its high",
		)
	}
	return raw, true
}

// _sf2_merge_value merges one additive generator value.
//
// A global value applies when the local zone does not set the generator, and
// the two values add when both zones set it. The default applies once, when
// neither zone sets the generator.
@(private)
_sf2_merge_value :: proc(
	global_set: bool,
	global_value: f64,
	local_set: bool,
	local_value: f64,
	default: f64,
) -> f64 {
	base := default
	if global_set {
		base = global_value
	} else if local_set {
		base = 0
	}
	if local_set {
		base += local_value
	}
	return base
}

// _sf2_zone_merge merges a global zone into a local zone.
@(private)
_sf2_zone_merge :: proc(global_zone, local_zone: ^_Sf2_Raw_Zone) -> Sf2_Zone {
	result := local_zone.zone
	result.key_low = max(global_zone.zone.key_low, local_zone.zone.key_low)
	result.key_high = min(global_zone.zone.key_high, local_zone.zone.key_high)
	result.vel_low = max(global_zone.zone.vel_low, local_zone.zone.vel_low)
	result.vel_high = min(global_zone.zone.vel_high, local_zone.zone.vel_high)
	result.pan = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Pan),
		global_zone.zone.pan,
		_sf2_zone_sets(local_zone, .Pan),
		local_zone.zone.pan,
		0,
	)
	result.attenuation = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Initial_Attenuation),
		global_zone.zone.attenuation,
		_sf2_zone_sets(local_zone, .Initial_Attenuation),
		local_zone.zone.attenuation,
		0,
	)
	result.coarse_tune = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Coarse_Tune),
		global_zone.zone.coarse_tune,
		_sf2_zone_sets(local_zone, .Coarse_Tune),
		local_zone.zone.coarse_tune,
		0,
	)
	result.fine_tune = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Fine_Tune),
		global_zone.zone.fine_tune,
		_sf2_zone_sets(local_zone, .Fine_Tune),
		local_zone.zone.fine_tune,
		0,
	)
	result.scale_tuning = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Scale_Tuning),
		global_zone.zone.scale_tuning,
		_sf2_zone_sets(local_zone, .Scale_Tuning),
		local_zone.zone.scale_tuning,
		100,
	)
	result.attack_tc = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Attack_Vol_Env),
		global_zone.zone.attack_tc,
		_sf2_zone_sets(local_zone, .Attack_Vol_Env),
		local_zone.zone.attack_tc,
		-12000,
	)
	result.hold_tc = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Hold_Vol_Env),
		global_zone.zone.hold_tc,
		_sf2_zone_sets(local_zone, .Hold_Vol_Env),
		local_zone.zone.hold_tc,
		-12000,
	)
	result.decay_tc = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Decay_Vol_Env),
		global_zone.zone.decay_tc,
		_sf2_zone_sets(local_zone, .Decay_Vol_Env),
		local_zone.zone.decay_tc,
		-12000,
	)
	result.release_tc = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Release_Vol_Env),
		global_zone.zone.release_tc,
		_sf2_zone_sets(local_zone, .Release_Vol_Env),
		local_zone.zone.release_tc,
		-12000,
	)
	result.sustain_cb = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Sustain_Vol_Env),
		global_zone.zone.sustain_cb,
		_sf2_zone_sets(local_zone, .Sustain_Vol_Env),
		local_zone.zone.sustain_cb,
		0,
	)
	result.keynum_to_hold = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Keynum_To_Vol_Env_Hold),
		global_zone.zone.keynum_to_hold,
		_sf2_zone_sets(local_zone, .Keynum_To_Vol_Env_Hold),
		local_zone.zone.keynum_to_hold,
		0,
	)
	result.keynum_to_decay = _sf2_merge_value(
		_sf2_zone_sets(global_zone, .Keynum_To_Vol_Env_Decay),
		global_zone.zone.keynum_to_decay,
		_sf2_zone_sets(local_zone, .Keynum_To_Vol_Env_Decay),
		local_zone.zone.keynum_to_decay,
		0,
	)
	result.start_offset += global_zone.zone.start_offset
	result.end_offset += global_zone.zone.end_offset
	result.loop_start_offset += global_zone.zone.loop_start_offset
	result.loop_end_offset += global_zone.zone.loop_end_offset
	if !_sf2_zone_sets(local_zone, .Overriding_Root_Key) {
		result.root_key = global_zone.zone.root_key
	}
	if !_sf2_zone_sets(local_zone, .Keynum) {
		result.keynum = global_zone.zone.keynum
	}
	if !_sf2_zone_sets(local_zone, .Velocity) {
		result.velocity = global_zone.zone.velocity
	}
	if !_sf2_zone_sets(local_zone, .Sample_Modes) {
		result.sample_modes = global_zone.zone.sample_modes
	}
	if !_sf2_zone_sets(local_zone, .Exclusive_Class) {
		result.exclusive_class = global_zone.zone.exclusive_class
	}
	return result
}

// _sf2_build_zones reads one preset or instrument zone list and merges its
// global zone into every local zone.
@(private)
_sf2_build_zones :: proc(
	ctx: ^_Sf2_Context,
	data: []byte,
	list: _Sf2_Zone_List,
) -> (
	zones: []Sf2_Zone,
	ok: bool,
) {
	local_count := 0
	global_count := 0
	seen_local := false
	for bag_index in list.bag_start ..< list.bag_end {
		gen_start, gen_end, range_ok := _sf2_bag_range(ctx, data, list, bag_index)
		if !range_ok {
			return nil, false
		}
		if _sf2_zone_has_generator(data, list.gens, gen_start, gen_end, list.structural) {
			seen_local = true
			local_count += 1
		} else {
			if seen_local {
				return nil, _sf2_fail(
					ctx,
					.Invalid_Structure,
					list.field,
					"a global zone follows a local zone",
				)
			}
			global_count += 1
			if global_count > 1 {
				return nil, _sf2_fail(
					ctx,
					.Invalid_Structure,
					list.field,
					"a zone list has more than one global zone",
				)
			}
		}
	}
	if local_count == 0 {
		return nil, true
	}
	result, make_err := make([]Sf2_Zone, local_count, ctx.allocator)
	if make_err != nil {
		return nil, _sf2_fail(ctx, .Allocation_Failed, list.field, "allocation failed")
	}
	global: _Sf2_Raw_Zone
	have_global := false
	written := 0
	for bag_index in list.bag_start ..< list.bag_end {
		gen_start, gen_end, range_ok := _sf2_bag_range(ctx, data, list, bag_index)
		if !range_ok {
			delete(result, ctx.allocator)
			return nil, false
		}
		raw, raw_ok := _sf2_parse_zone_generators(
			ctx,
			data,
			list.gens,
			gen_start,
			gen_end,
			fmt.tprintf("%s.zones[%d]", list.field, bag_index),
		)
		if !raw_ok {
			delete(result, ctx.allocator)
			return nil, false
		}
		if !_sf2_zone_has_generator(data, list.gens, gen_start, gen_end, list.structural) {
			global = raw
			have_global = true
			continue
		}
		if have_global {
			result[written] = _sf2_zone_merge(&global, &raw)
		} else {
			result[written] = raw.zone
		}
		written += 1
	}
	return result, true
}
