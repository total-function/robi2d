package assetlib

import "base:runtime"
import "core:mem"
import "core:os"
import "core:testing"

// _SF2_TEST_MAX_PRESETS is the largest preset count in a test font.
@(private)
_SF2_TEST_MAX_PRESETS :: 4

// _SF2_TEST_MAX_BAGS is the largest bag count in a test font.
@(private)
_SF2_TEST_MAX_BAGS :: 8

// _SF2_TEST_MAX_MODULATORS is the largest modulator count in a test font.
@(private)
_SF2_TEST_MAX_MODULATORS :: 4

// _SF2_TEST_MAX_GENERATORS is the largest generator count in a test font.
@(private)
_SF2_TEST_MAX_GENERATORS :: 32

// _SF2_TEST_MAX_INSTRUMENTS is the largest instrument count in a test font.
@(private)
_SF2_TEST_MAX_INSTRUMENTS :: 4

// _SF2_TEST_MAX_SAMPLES is the largest sample count in a test font.
@(private)
_SF2_TEST_MAX_SAMPLES :: 4

// _SF2_TEST_PCM_DATA is the PCM ramp that the default test font uses.
@(private)
_SF2_TEST_PCM_DATA := [12]i16{0, 100, 200, 300, 400, 500, 600, 700, 800, 900, 1000, 1100}

// _Sf2_Test_Generator is one generator record in a test font.
@(private)
_Sf2_Test_Generator :: struct {
	oper:   u16,
	amount: u16,
}

// _Sf2_Test_Bag is one bag record in a test font.
@(private)
_Sf2_Test_Bag :: struct {
	gen: u16,
	mod: u16,
}

// _Sf2_Test_Modulator is one modulator record in a test font.
@(private)
_Sf2_Test_Modulator :: struct {
	src:        u16,
	dest:       u16,
	amount:     u16,
	amount_src: u16,
	transform:  u16,
}

// _Sf2_Test_Preset is one preset header in a test font.
@(private)
_Sf2_Test_Preset :: struct {
	name:    string,
	program: u16,
	bank:    u16,
	bag:     u16,
}

// _Sf2_Test_Instrument is one instrument header in a test font.
@(private)
_Sf2_Test_Instrument :: struct {
	name: string,
	bag:  u16,
}

// _Sf2_Test_Sample is one sample header in a test font.
@(private)
_Sf2_Test_Sample :: struct {
	name:             string,
	start:            u32,
	end:              u32,
	loop_start:       u32,
	loop_end:         u32,
	sample_rate:      u32,
	original_pitch:   u8,
	pitch_correction: i8,
	sample_link:      u16,
	sample_type:      u16,
}

// _Sf2_Test_Font describes a synthetic SoundFont. The fixed arrays keep a
// copy of the description safe to edit in one test.
//
// The builder appends the terminal generator and modulator records that SF2
// requires, so the bag terminators written from the counts point at them.
@(private)
_Sf2_Test_Font :: struct {
	info_name:                 string,
	form:                      string,
	presets:                   [_SF2_TEST_MAX_PRESETS]_Sf2_Test_Preset,
	preset_count:              int,
	pbag:                      [_SF2_TEST_MAX_BAGS]_Sf2_Test_Bag,
	pbag_count:                int,
	pmod:                      [_SF2_TEST_MAX_MODULATORS]_Sf2_Test_Modulator,
	pmod_count:                int,
	pgen:                      [_SF2_TEST_MAX_GENERATORS]_Sf2_Test_Generator,
	pgen_count:                int,
	instruments:               [_SF2_TEST_MAX_INSTRUMENTS]_Sf2_Test_Instrument,
	instrument_count:          int,
	ibag:                      [_SF2_TEST_MAX_BAGS]_Sf2_Test_Bag,
	ibag_count:                int,
	imod:                      [_SF2_TEST_MAX_MODULATORS]_Sf2_Test_Modulator,
	imod_count:                int,
	igen:                      [_SF2_TEST_MAX_GENERATORS]_Sf2_Test_Generator,
	igen_count:                int,
	samples:                   [_SF2_TEST_MAX_SAMPLES]_Sf2_Test_Sample,
	sample_count:              int,
	pcm:                       []i16,
	skip_info:                 bool,
	skip_sdta:                 bool,
	skip_pdta:                 bool,
	skip_smpl:                 bool,
	riff_size_delta:           int,
	phdr_extra:                int,
	preset_terminator:         string,
	instrument_terminator:     string,
	sample_terminator:         string,
	// pbag_terminator_gen_delta offsets the generator count written in the
	// final pbag record. The zero value writes the true count.
	pbag_terminator_gen_delta: int,
	// pbag_terminator_mod_delta offsets the modulator count written in the
	// final pbag record. The zero value writes the true count.
	pbag_terminator_mod_delta: int,
	// ibag_terminator_gen_delta offsets the generator count written in the
	// final ibag record. The zero value writes the true count.
	ibag_terminator_gen_delta: int,
	// ibag_terminator_mod_delta offsets the modulator count written in the
	// final ibag record. The zero value writes the true count.
	ibag_terminator_mod_delta: int,
}

// _Sf2_Test_Buffer builds a byte stream with a dynamic array.
@(private)
_Sf2_Test_Buffer :: struct {
	data: [dynamic]u8,
}

// _Sf2_Test_Limited_Allocator fails every allocation after a fixed count.
@(private)
_Sf2_Test_Limited_Allocator :: struct {
	backing: runtime.Allocator,
	limit:   int,
	count:   int,
}

@(private)
_sf2_test_amount :: proc(value: i16) -> u16 {
	return u16(value)
}

@(private)
_sf2_test_put_u8 :: proc(buffer: ^_Sf2_Test_Buffer, value: u8) {
	_, append_err := append(&buffer.data, value)
	assert(append_err == nil, "the test fixture buffer could not grow")
}

@(private)
_sf2_test_put_tag :: proc(buffer: ^_Sf2_Test_Buffer, tag: string) {
	assert(len(tag) == 4, "a chunk tag holds four bytes")
	for index in 0 ..< 4 {
		_sf2_test_put_u8(buffer, tag[index])
	}
}

@(private)
_sf2_test_put_u16 :: proc(buffer: ^_Sf2_Test_Buffer, value: u16) {
	_sf2_test_put_u8(buffer, u8(value))
	_sf2_test_put_u8(buffer, u8(value >> 8))
}

@(private)
_sf2_test_put_u32 :: proc(buffer: ^_Sf2_Test_Buffer, value: u32) {
	_sf2_test_put_u8(buffer, u8(value))
	_sf2_test_put_u8(buffer, u8(value >> 8))
	_sf2_test_put_u8(buffer, u8(value >> 16))
	_sf2_test_put_u8(buffer, u8(value >> 24))
}

@(private)
_sf2_test_put_i16 :: proc(buffer: ^_Sf2_Test_Buffer, value: i16) {
	_sf2_test_put_u16(buffer, u16(value))
}

@(private)
_sf2_test_put_text :: proc(buffer: ^_Sf2_Test_Buffer, text: string) {
	for index in 0 ..< len(text) {
		_sf2_test_put_u8(buffer, text[index])
	}
}

@(private)
_sf2_test_put_name :: proc(buffer: ^_Sf2_Test_Buffer, name: string) {
	assert(len(name) <= _SF2_NAME_SIZE, "a test name is at most 20 bytes")
	_sf2_test_put_text(buffer, name)
	for _ in len(name) ..< _SF2_NAME_SIZE {
		_sf2_test_put_u8(buffer, 0)
	}
}

@(private)
_sf2_test_store_u32 :: proc(buffer: ^_Sf2_Test_Buffer, offset: int, value: u32) {
	buffer.data[offset] = u8(value)
	buffer.data[offset + 1] = u8(value >> 8)
	buffer.data[offset + 2] = u8(value >> 16)
	buffer.data[offset + 3] = u8(value >> 24)
}

@(private)
_sf2_test_begin_chunk :: proc(buffer: ^_Sf2_Test_Buffer, id: string) -> int {
	_sf2_test_put_tag(buffer, id)
	size_offset := len(buffer.data)
	_sf2_test_put_u32(buffer, 0)
	return size_offset
}

@(private)
_sf2_test_end_chunk :: proc(buffer: ^_Sf2_Test_Buffer, size_offset: int) {
	size := len(buffer.data) - (size_offset + 4)
	_sf2_test_store_u32(buffer, size_offset, u32(size))
	if size % 2 != 0 {
		_sf2_test_put_u8(buffer, 0)
	}
}

@(private)
_sf2_test_put_preset_header :: proc(buffer: ^_Sf2_Test_Buffer, preset: _Sf2_Test_Preset) {
	_sf2_test_put_name(buffer, preset.name)
	_sf2_test_put_u16(buffer, preset.program)
	_sf2_test_put_u16(buffer, preset.bank)
	_sf2_test_put_u16(buffer, preset.bag)
	_sf2_test_put_u32(buffer, 0)
	_sf2_test_put_u32(buffer, 0)
	_sf2_test_put_u32(buffer, 0)
}

@(private)
_sf2_test_put_instrument_header :: proc(
	buffer: ^_Sf2_Test_Buffer,
	instrument: _Sf2_Test_Instrument,
) {
	_sf2_test_put_name(buffer, instrument.name)
	_sf2_test_put_u16(buffer, instrument.bag)
}

@(private)
_sf2_test_put_sample_header :: proc(buffer: ^_Sf2_Test_Buffer, sample: _Sf2_Test_Sample) {
	_sf2_test_put_name(buffer, sample.name)
	_sf2_test_put_u32(buffer, sample.start)
	_sf2_test_put_u32(buffer, sample.end)
	_sf2_test_put_u32(buffer, sample.loop_start)
	_sf2_test_put_u32(buffer, sample.loop_end)
	_sf2_test_put_u32(buffer, sample.sample_rate)
	_sf2_test_put_u8(buffer, sample.original_pitch)
	_sf2_test_put_u8(buffer, u8(sample.pitch_correction))
	_sf2_test_put_u16(buffer, sample.sample_link)
	_sf2_test_put_u16(buffer, sample.sample_type)
}

// _sf2_test_build writes the synthetic font. The caller owns the bytes.
@(private)
_sf2_test_build :: proc(spec: ^_Sf2_Test_Font, allocator: runtime.Allocator) -> []u8 {
	buffer := _Sf2_Test_Buffer{}
	buffer.data.allocator = allocator
	defer delete(buffer.data)

	form := spec.form
	if form == "" {
		form = "sfbk"
	}
	preset_terminator := spec.preset_terminator
	if preset_terminator == "" {
		preset_terminator = "EOP"
	}
	instrument_terminator := spec.instrument_terminator
	if instrument_terminator == "" {
		instrument_terminator = "EOI"
	}
	sample_terminator := spec.sample_terminator
	if sample_terminator == "" {
		sample_terminator = "EOS"
	}

	_sf2_test_put_tag(&buffer, "RIFF")
	riff_size_offset := len(buffer.data)
	_sf2_test_put_u32(&buffer, 0)
	_sf2_test_put_tag(&buffer, form)

	if !spec.skip_info {
		list_size := _sf2_test_begin_chunk(&buffer, "LIST")
		_sf2_test_put_tag(&buffer, "INFO")
		ifil_size := _sf2_test_begin_chunk(&buffer, "ifil")
		_sf2_test_put_u16(&buffer, 2)
		_sf2_test_put_u16(&buffer, 1)
		_sf2_test_end_chunk(&buffer, ifil_size)
		if spec.info_name != "" {
			inam_size := _sf2_test_begin_chunk(&buffer, "INAM")
			_sf2_test_put_text(&buffer, spec.info_name)
			_sf2_test_put_u8(&buffer, 0)
			_sf2_test_end_chunk(&buffer, inam_size)
		}
		_sf2_test_end_chunk(&buffer, list_size)
	}

	if !spec.skip_sdta {
		list_size := _sf2_test_begin_chunk(&buffer, "LIST")
		_sf2_test_put_tag(&buffer, "sdta")
		if !spec.skip_smpl {
			smpl_size := _sf2_test_begin_chunk(&buffer, "smpl")
			for value in spec.pcm {
				_sf2_test_put_i16(&buffer, value)
			}
			_sf2_test_end_chunk(&buffer, smpl_size)
		}
		_sf2_test_end_chunk(&buffer, list_size)
	}

	if !spec.skip_pdta {
		list_size := _sf2_test_begin_chunk(&buffer, "LIST")
		_sf2_test_put_tag(&buffer, "pdta")

		phdr_size := _sf2_test_begin_chunk(&buffer, "phdr")
		for index in 0 ..< spec.preset_count {
			_sf2_test_put_preset_header(&buffer, spec.presets[index])
		}
		_sf2_test_put_name(&buffer, preset_terminator)
		_sf2_test_put_u16(&buffer, 0)
		_sf2_test_put_u16(&buffer, 0)
		_sf2_test_put_u16(&buffer, u16(spec.pbag_count))
		_sf2_test_put_u32(&buffer, 0)
		_sf2_test_put_u32(&buffer, 0)
		_sf2_test_put_u32(&buffer, 0)
		for _ in 0 ..< spec.phdr_extra {
			_sf2_test_put_u8(&buffer, 0)
		}
		_sf2_test_end_chunk(&buffer, phdr_size)

		pbag_size := _sf2_test_begin_chunk(&buffer, "pbag")
		for index in 0 ..< spec.pbag_count {
			_sf2_test_put_u16(&buffer, spec.pbag[index].gen)
			_sf2_test_put_u16(&buffer, spec.pbag[index].mod)
		}
		_sf2_test_put_u16(&buffer, u16(spec.pgen_count + spec.pbag_terminator_gen_delta))
		_sf2_test_put_u16(&buffer, u16(spec.pmod_count + spec.pbag_terminator_mod_delta))
		_sf2_test_end_chunk(&buffer, pbag_size)

		pmod_size := _sf2_test_begin_chunk(&buffer, "pmod")
		for index in 0 ..< spec.pmod_count {
			modulator := spec.pmod[index]
			_sf2_test_put_u16(&buffer, modulator.src)
			_sf2_test_put_u16(&buffer, modulator.dest)
			_sf2_test_put_u16(&buffer, modulator.amount)
			_sf2_test_put_u16(&buffer, modulator.amount_src)
			_sf2_test_put_u16(&buffer, modulator.transform)
		}
		for _ in 0 ..< _SF2_PMOD_SIZE {
			_sf2_test_put_u8(&buffer, 0)
		}
		_sf2_test_end_chunk(&buffer, pmod_size)

		pgen_size := _sf2_test_begin_chunk(&buffer, "pgen")
		for index in 0 ..< spec.pgen_count {
			_sf2_test_put_u16(&buffer, spec.pgen[index].oper)
			_sf2_test_put_u16(&buffer, spec.pgen[index].amount)
		}
		for _ in 0 ..< _SF2_PGEN_SIZE {
			_sf2_test_put_u8(&buffer, 0)
		}
		_sf2_test_end_chunk(&buffer, pgen_size)

		inst_size := _sf2_test_begin_chunk(&buffer, "inst")
		for index in 0 ..< spec.instrument_count {
			_sf2_test_put_instrument_header(&buffer, spec.instruments[index])
		}
		_sf2_test_put_name(&buffer, instrument_terminator)
		_sf2_test_put_u16(&buffer, u16(spec.ibag_count))
		_sf2_test_end_chunk(&buffer, inst_size)

		ibag_size := _sf2_test_begin_chunk(&buffer, "ibag")
		for index in 0 ..< spec.ibag_count {
			_sf2_test_put_u16(&buffer, spec.ibag[index].gen)
			_sf2_test_put_u16(&buffer, spec.ibag[index].mod)
		}
		_sf2_test_put_u16(&buffer, u16(spec.igen_count + spec.ibag_terminator_gen_delta))
		_sf2_test_put_u16(&buffer, u16(spec.imod_count + spec.ibag_terminator_mod_delta))
		_sf2_test_end_chunk(&buffer, ibag_size)

		imod_size := _sf2_test_begin_chunk(&buffer, "imod")
		for index in 0 ..< spec.imod_count {
			modulator := spec.imod[index]
			_sf2_test_put_u16(&buffer, modulator.src)
			_sf2_test_put_u16(&buffer, modulator.dest)
			_sf2_test_put_u16(&buffer, modulator.amount)
			_sf2_test_put_u16(&buffer, modulator.amount_src)
			_sf2_test_put_u16(&buffer, modulator.transform)
		}
		for _ in 0 ..< _SF2_IMOD_SIZE {
			_sf2_test_put_u8(&buffer, 0)
		}
		_sf2_test_end_chunk(&buffer, imod_size)

		igen_size := _sf2_test_begin_chunk(&buffer, "igen")
		for index in 0 ..< spec.igen_count {
			_sf2_test_put_u16(&buffer, spec.igen[index].oper)
			_sf2_test_put_u16(&buffer, spec.igen[index].amount)
		}
		for _ in 0 ..< _SF2_IGEN_SIZE {
			_sf2_test_put_u8(&buffer, 0)
		}
		_sf2_test_end_chunk(&buffer, igen_size)

		shdr_size := _sf2_test_begin_chunk(&buffer, "shdr")
		for index in 0 ..< spec.sample_count {
			_sf2_test_put_sample_header(&buffer, spec.samples[index])
		}
		_sf2_test_put_name(&buffer, sample_terminator)
		for _ in 0 ..< _SF2_SHDR_SIZE - _SF2_NAME_SIZE {
			_sf2_test_put_u8(&buffer, 0)
		}
		_sf2_test_end_chunk(&buffer, shdr_size)

		_sf2_test_end_chunk(&buffer, list_size)
	}

	_sf2_test_store_u32(
		&buffer,
		riff_size_offset,
		u32(len(buffer.data) - 8 + spec.riff_size_delta),
	)

	result, make_err := make([]u8, len(buffer.data), allocator)
	assert(make_err == nil, "the test fixture could not be allocated")
	copy(result, buffer.data[:])
	return result
}

// _sf2_test_valid_font returns a font with one preset, one instrument, and one
// sample.
@(private)
_sf2_test_valid_font :: proc() -> _Sf2_Test_Font {
	font := _Sf2_Test_Font {
		info_name        = "Test Font",
		preset_count     = 1,
		pbag_count       = 1,
		pgen_count       = 1,
		instrument_count = 1,
		ibag_count       = 1,
		igen_count       = 2,
		sample_count     = 1,
		pcm              = _SF2_TEST_PCM_DATA[:],
	}
	font.presets[0] = _Sf2_Test_Preset {
		name    = "Piano",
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
		name = "Piano",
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
		amount = 1,
	}
	font.samples[0] = _Sf2_Test_Sample {
		name             = "Piano",
		start            = 2,
		end              = 10,
		loop_start       = 4,
		loop_end         = 8,
		sample_rate      = 44100,
		original_pitch   = 60,
		pitch_correction = 0,
		sample_link      = 0,
		sample_type      = 1,
	}
	return font
}

// _sf2_test_parse builds and parses a font. On success the font owns the
// bytes; on failure the bytes are freed here.
@(private)
_sf2_test_parse :: proc(
	t: ^testing.T,
	spec: ^_Sf2_Test_Font,
	allocator := context.allocator,
) -> (
	font: Sf2_Font,
	report: Report,
	err: Sf2_Error,
) {
	data := _sf2_test_build(spec, allocator)
	report = report_init()
	font, err = sf2_parse(data, "test.sf2", &report, allocator)
	if err != .None {
		delete(data, allocator)
	}
	return font, report, err
}

// _sf2_test_expect_error parses a font, expects one error, and checks that the
// report names it.
@(private)
_sf2_test_expect_error :: proc(t: ^testing.T, spec: ^_Sf2_Test_Font, expected: Sf2_Error) {
	font, report, err := _sf2_test_parse(t, spec)
	defer report_destroy(&report)
	if err == .None {
		sf2_destroy(&font)
	}
	if !testing.expectf(
		t,
		err == expected,
		"got %v, want %v",
		sf2_error_string(err),
		sf2_error_string(expected),
	) {
		return
	}
	testing.expectf(t, report_error_count(&report) > 0, "the parse added no diagnostic")
}

@(private)
_sf2_test_limited_alloc :: proc(
	allocator_data: rawptr,
	mode: runtime.Allocator_Mode,
	size, alignment: int,
	old_memory: rawptr,
	old_size: int,
	location := #caller_location,
) -> (
	[]byte,
	runtime.Allocator_Error,
) {
	state := cast(^_Sf2_Test_Limited_Allocator)allocator_data
	if mode == .Alloc || mode == .Alloc_Non_Zeroed {
		if state.count >= state.limit {
			return nil, .Out_Of_Memory
		}
		state.count += 1
	}
	return state.backing.procedure(
		state.backing.data,
		mode,
		size,
		alignment,
		old_memory,
		old_size,
		location,
	)
}

@(test)
sf2_parse_reads_a_minimal_font :: proc(t: ^testing.T) {
	// Given a minimal font with one preset, one instrument, and one sample
	spec := _sf2_test_valid_font()

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then the name, counts, and names match the fixture
	testing.expect_value(t, font.info_name, "Test Font")
	testing.expect_value(t, len(font.presets), 1)
	testing.expect_value(t, len(font.instruments), 1)
	testing.expect_value(t, len(font.samples), 1)
	testing.expect_value(t, font.presets[0].name, "Piano")
	testing.expect_value(t, font.presets[0].bank, 0)
	testing.expect_value(t, font.presets[0].program, 0)
	testing.expect_value(t, len(font.presets[0].zones), 1)
	testing.expect_value(t, len(font.instruments[0].zones), 1)
	testing.expect_value(t, font.samples[0].name, "Piano")
	testing.expect_value(t, font.pcm_frames, len(spec.pcm))
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 0)

	// And the zone fields hold the SF2 defaults
	zone := font.instruments[0].zones[0]
	testing.expect_value(t, zone.sample, 0)
	testing.expect_value(t, zone.instrument, -1)
	testing.expect_value(t, zone.key_low, 0)
	testing.expect_value(t, zone.key_high, 127)
	testing.expect_value(t, zone.vel_low, 0)
	testing.expect_value(t, zone.vel_high, 127)
	testing.expect_value(t, zone.pan, 0)
	testing.expect_value(t, zone.attenuation, 0)
	testing.expect_value(t, zone.coarse_tune, 0)
	testing.expect_value(t, zone.fine_tune, 0)
	testing.expect_value(t, zone.scale_tuning, 100)
	testing.expect_value(t, zone.root_key, -1)
	testing.expect_value(t, zone.sample_modes, 1)
	testing.expect_value(t, zone.attack_tc, -12000)
	testing.expect_value(t, zone.hold_tc, -12000)
	testing.expect_value(t, zone.decay_tc, -12000)
	testing.expect_value(t, zone.release_tc, -12000)
	testing.expect_value(t, zone.sustain_cb, 0)
	testing.expect_value(t, zone.keynum, -1)
	testing.expect_value(t, zone.velocity, -1)
	testing.expect_value(t, zone.exclusive_class, 0)
	testing.expect_value(t, zone.start_offset, 0)
	testing.expect_value(t, zone.end_offset, 0)
	testing.expect_value(t, zone.loop_start_offset, 0)
	testing.expect_value(t, zone.loop_end_offset, 0)

	// And preset 0:0 is found while preset 1:0 is not
	index, found := sf2_find_preset(&font, 0, 0)
	if testing.expect(t, found, "preset 0:0 is missing") {
		testing.expect_value(t, index, 0)
	}
	_, missing := sf2_find_preset(&font, 1, 0)
	testing.expect(t, !missing, "preset 1:0 was found")
}

@(test)
sf2_parse_accepts_a_font_with_no_presets :: proc(t: ^testing.T) {
	// Given a font with no presets, instruments, or samples
	spec := _Sf2_Test_Font {
		pcm = _SF2_TEST_PCM_DATA[:],
	}

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then the lists are empty and the font still holds its PCM data
	testing.expect_value(t, len(font.presets), 0)
	testing.expect_value(t, len(font.instruments), 0)
	testing.expect_value(t, len(font.samples), 0)
	testing.expect_value(t, font.info_name, "")
	testing.expect_value(t, font.pcm_frames, len(spec.pcm))
	_, found := sf2_find_preset(&font, 0, 0)
	testing.expect(t, !found, "an empty font found a preset")
}

@(test)
sf2_zone_merges_a_global_zone :: proc(t: ^testing.T) {
	// Given a preset with a global zone and one local zone
	spec := _sf2_test_valid_font()
	spec.pgen_count = 10
	spec.pgen[0] = _Sf2_Test_Generator {
		oper   = 17,
		amount = 250,
	}
	spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 48,
		amount = 60,
	}
	spec.pgen[2] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x3C24,
	}
	spec.pgen[3] = _Sf2_Test_Generator {
		oper   = 38,
		amount = _sf2_test_amount(-600),
	}
	spec.pgen[4] = _Sf2_Test_Generator {
		oper   = 56,
		amount = 20,
	}
	spec.pgen[5] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	spec.pgen[6] = _Sf2_Test_Generator {
		oper   = 17,
		amount = 250,
	}
	spec.pgen[7] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x4020,
	}
	spec.pgen[8] = _Sf2_Test_Generator {
		oper   = 34,
		amount = _sf2_test_amount(-600),
	}
	spec.pgen[9] = _Sf2_Test_Generator {
		oper   = 56,
		amount = 50,
	}
	spec.pbag_count = 2
	spec.pbag[0] = _Sf2_Test_Bag {
		gen = 0,
		mod = 0,
	}
	spec.pbag[1] = _Sf2_Test_Bag {
		gen = 5,
		mod = 0,
	}

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then the global zone is merged and does not become a zone
	testing.expect_value(t, len(font.presets[0].zones), 1)
	zone := font.presets[0].zones[0]
	testing.expect_value(t, zone.pan, 1.0)
	testing.expect_value(t, zone.attenuation, 60)
	testing.expect_value(t, zone.key_low, 36)
	testing.expect_value(t, zone.key_high, 60)
	testing.expect_value(t, zone.release_tc, -600)
	testing.expect_value(t, zone.attack_tc, -600)
	testing.expect_value(t, zone.scale_tuning, 70)
	testing.expect_value(t, zone.hold_tc, -12000)
	testing.expect_value(t, zone.decay_tc, -12000)
}

@(test)
sf2_parse_rejects_a_global_zone_after_a_local_zone :: proc(t: ^testing.T) {
	// Given a local preset zone followed by a global zone
	spec := _sf2_test_valid_font()
	spec.pgen_count = 2
	spec.pgen[0] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 17,
		amount = 250,
	}
	spec.pbag_count = 2
	spec.pbag[0] = _Sf2_Test_Bag {
		gen = 0,
		mod = 0,
	}
	spec.pbag[1] = _Sf2_Test_Bag {
		gen = 1,
		mod = 0,
	}

	// When it is parsed
	// Then the order is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_zone_reads_the_range_bytes :: proc(t: ^testing.T) {
	// Given a key range and a velocity range with the low value in the first byte
	spec := _sf2_test_valid_font()
	spec.pgen_count = 3
	spec.pgen[0] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x3412,
	}
	spec.pgen[2] = _Sf2_Test_Generator {
		oper   = 44,
		amount = 0x2814,
	}

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then the bytes decode as low 18 to high 52 and low 20 to high 40
	zone := font.presets[0].zones[0]
	testing.expect_value(t, zone.key_low, 18)
	testing.expect_value(t, zone.key_high, 52)
	testing.expect_value(t, zone.vel_low, 20)
	testing.expect_value(t, zone.vel_high, 40)
}

@(test)
sf2_zone_reads_generator_values :: proc(t: ^testing.T) {
	// Given an instrument zone with every supported generator
	spec := _sf2_test_valid_font()
	spec.igen_count = 19
	spec.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[1] = _Sf2_Test_Generator {
		oper   = 17,
		amount = 500,
	}
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 48,
		amount = 100,
	}
	spec.igen[3] = _Sf2_Test_Generator {
		oper   = 51,
		amount = 2,
	}
	spec.igen[4] = _Sf2_Test_Generator {
		oper   = 52,
		amount = _sf2_test_amount(-25),
	}
	spec.igen[5] = _Sf2_Test_Generator {
		oper   = 56,
		amount = 50,
	}
	spec.igen[6] = _Sf2_Test_Generator {
		oper   = 58,
		amount = 69,
	}
	spec.igen[7] = _Sf2_Test_Generator {
		oper   = 54,
		amount = 3,
	}
	spec.igen[8] = _Sf2_Test_Generator {
		oper   = 34,
		amount = _sf2_test_amount(-600),
	}
	spec.igen[9] = _Sf2_Test_Generator {
		oper   = 35,
		amount = 0,
	}
	spec.igen[10] = _Sf2_Test_Generator {
		oper   = 36,
		amount = 1200,
	}
	spec.igen[11] = _Sf2_Test_Generator {
		oper   = 38,
		amount = _sf2_test_amount(-1200),
	}
	spec.igen[12] = _Sf2_Test_Generator {
		oper   = 37,
		amount = 100,
	}
	spec.igen[13] = _Sf2_Test_Generator {
		oper   = 46,
		amount = 64,
	}
	spec.igen[14] = _Sf2_Test_Generator {
		oper   = 47,
		amount = 100,
	}
	spec.igen[15] = _Sf2_Test_Generator {
		oper   = 0,
		amount = 1,
	}
	spec.igen[16] = _Sf2_Test_Generator {
		oper   = 1,
		amount = _sf2_test_amount(-1),
	}
	spec.igen[17] = _Sf2_Test_Generator {
		oper   = 2,
		amount = 1,
	}
	spec.igen[18] = _Sf2_Test_Generator {
		oper   = 3,
		amount = _sf2_test_amount(-1),
	}

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then every field holds the generator value
	zone := font.instruments[0].zones[0]
	testing.expect_value(t, zone.pan, 1.0)
	testing.expect_value(t, zone.attenuation, 100)
	testing.expect_value(t, zone.coarse_tune, 2)
	testing.expect_value(t, zone.fine_tune, -25)
	testing.expect_value(t, zone.scale_tuning, 50)
	testing.expect_value(t, zone.root_key, 69)
	testing.expect_value(t, zone.sample_modes, 3)
	testing.expect_value(t, zone.attack_tc, -600)
	testing.expect_value(t, zone.hold_tc, 0)
	testing.expect_value(t, zone.decay_tc, 1200)
	testing.expect_value(t, zone.release_tc, -1200)
	testing.expect_value(t, zone.sustain_cb, 100)
	testing.expect_value(t, zone.keynum, 64)
	testing.expect_value(t, zone.velocity, 100)
	testing.expect_value(t, zone.start_offset, 1)
	testing.expect_value(t, zone.end_offset, -1)
	testing.expect_value(t, zone.loop_start_offset, 1)
	testing.expect_value(t, zone.loop_end_offset, -1)
}

@(test)
sf2_zone_reads_coarse_offsets :: proc(t: ^testing.T) {
	// Given a preset zone with coarse offsets of 32768 frames
	spec := _sf2_test_valid_font()
	spec.pgen_count = 5
	spec.pgen[0] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 0,
	}
	spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 4,
		amount = 1,
	}
	spec.pgen[2] = _Sf2_Test_Generator {
		oper   = 12,
		amount = 1,
	}
	spec.pgen[3] = _Sf2_Test_Generator {
		oper   = 45,
		amount = 1,
	}
	spec.pgen[4] = _Sf2_Test_Generator {
		oper   = 50,
		amount = 1,
	}

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then each coarse offset is 32768 frames
	zone := font.presets[0].zones[0]
	testing.expect_value(t, zone.start_offset, 32768)
	testing.expect_value(t, zone.end_offset, 32768)
	testing.expect_value(t, zone.loop_start_offset, 32768)
	testing.expect_value(t, zone.loop_end_offset, 32768)
}

@(test)
sf2_sample_pcm_returns_the_loop_frames :: proc(t: ^testing.T) {
	// Given a font with one looped sample
	spec := _sf2_test_valid_font()

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then the loop points and the PCM view match the fixture
	testing.expect_value(t, font.samples[0].start, 2)
	testing.expect_value(t, font.samples[0].end, 10)
	testing.expect_value(t, font.samples[0].loop_start, 4)
	testing.expect_value(t, font.samples[0].loop_end, 8)
	pcm := sf2_sample_pcm(&font, 0)
	testing.expect_value(t, len(pcm), len(spec.pcm))
	testing.expect_value(t, pcm[2], spec.pcm[2])
	testing.expect_value(t, pcm[9], spec.pcm[9])
	testing.expect_value(t, len(sf2_sample_pcm(&font, 1)), 0)
	testing.expect_value(t, len(sf2_sample_pcm(&font, -1)), 0)
}

@(test)
sf2_find_preset_finds_a_drum_bank :: proc(t: ^testing.T) {
	// Given a font with a melodic preset and a drum preset
	spec := _sf2_test_valid_font()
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

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then bank 128 program 0 is the drum preset
	testing.expect_value(t, len(font.presets), 2)
	index, found := sf2_find_preset(&font, 128, 0)
	if testing.expect(t, found, "preset 128:0 is missing") {
		testing.expect_value(t, index, 1)
		testing.expect_value(t, font.presets[index].name, "Drums")
	}
}

@(test)
sf2_parse_warns_once_for_modulators :: proc(t: ^testing.T) {
	// Given a font with one preset modulator
	spec := _sf2_test_valid_font()
	spec.pmod_count = 1
	spec.pmod[0] = _Sf2_Test_Modulator {
		src    = 0x0502,
		dest   = 48,
		amount = 960,
	}

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then it parses with one warning
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 1)
}

@(test)
sf2_parse_warns_once_for_linked_samples :: proc(t: ^testing.T) {
	// Given a font whose sample is the right half of a stereo pair
	spec := _sf2_test_valid_font()
	spec.samples[0].sample_type = 2

	// When it is parsed
	font, report, err := _sf2_test_parse(t, &spec)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then it parses with one warning
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 1)
}

@(test)
sf2_load_file_owns_the_file_data :: proc(t: ^testing.T) {
	// Given a font written to a temporary file
	directory, directory_err := os.make_directory_temp("", "robi2d_sf2_*", context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return
	}
	defer os.remove_all(directory)
	path, join_err := os.join_path({directory, "test.sf2"}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the temp path") {
		return
	}
	spec := _sf2_test_valid_font()
	data := _sf2_test_build(&spec, context.temp_allocator)
	if !testing.expect(t, os.write_entire_file(path, data) == nil, "cannot write the font") {
		return
	}

	// When the file is loaded
	report := report_init()
	font, err := sf2_load_file(path, &report)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		return
	}
	defer sf2_destroy(&font)

	// Then the font owns a copy of the file bytes
	testing.expect_value(t, font.info_name, "Test Font")
	testing.expect_value(t, len(font.data), len(data))

	// And a missing file is a read error
	missing_path, missing_join_err := os.join_path(
		{directory, "missing.sf2"},
		context.temp_allocator,
	)
	if !testing.expect(t, missing_join_err == nil, "cannot build the missing path") {
		return
	}
	missing_report := report_init()
	_, missing_err := sf2_load_file(missing_path, &missing_report)
	defer report_destroy(&missing_report)
	testing.expect_value(t, missing_err, Sf2_Error.Read_Failed)
	testing.expectf(
		t,
		report_error_count(&missing_report) > 0,
		"the read error added no diagnostic",
	)
}

@(test)
sf2_parse_rejects_a_bad_riff_header :: proc(t: ^testing.T) {
	// Given bytes shorter than a RIFF header
	short := []u8{'R', 'I', 'F', 'F', 0, 0}
	short_report := report_init()
	_, short_err := sf2_parse(short, "test.sf2", &short_report)
	defer report_destroy(&short_report)

	// When they are parsed
	// Then the file is invalid
	testing.expect_value(t, short_err, Sf2_Error.Invalid_File)
	testing.expectf(t, report_error_count(&short_report) > 0, "the short file added no diagnostic")

	// And a RIFF size past the end is invalid
	spec := _sf2_test_valid_font()
	spec.riff_size_delta = 100
	_sf2_test_expect_error(t, &spec, .Invalid_File)
}

@(test)
sf2_parse_rejects_a_wrong_form_type :: proc(t: ^testing.T) {
	// Given a RIFF file whose form type is not sfbk
	spec := _sf2_test_valid_font()
	spec.form = "wavi"

	// When it is parsed
	// Then the form type is invalid
	_sf2_test_expect_error(t, &spec, .Invalid_File)
}

@(test)
sf2_parse_rejects_a_missing_list :: proc(t: ^testing.T) {
	// Given a font with no sdta list
	no_sdta := _sf2_test_valid_font()
	no_sdta.skip_sdta = true

	// When it is parsed
	// Then the missing list is an error
	_sf2_test_expect_error(t, &no_sdta, .Invalid_Structure)

	// And a font with no pdta list is an error too
	no_pdta := _sf2_test_valid_font()
	no_pdta.skip_pdta = true
	_sf2_test_expect_error(t, &no_pdta, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_missing_sample_data :: proc(t: ^testing.T) {
	// Given a font with no smpl chunk
	spec := _sf2_test_valid_font()
	spec.skip_smpl = true

	// When it is parsed
	// Then the missing sample data is a missing sample error
	_sf2_test_expect_error(t, &spec, .Missing_Sample)
}

@(test)
sf2_parse_rejects_a_bad_chunk_size :: proc(t: ^testing.T) {
	// Given a phdr chunk that is not a whole number of records
	spec := _sf2_test_valid_font()
	spec.phdr_extra = 2

	// When it is parsed
	// Then the chunk size is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_missing_terminator :: proc(t: ^testing.T) {
	// Given a preset list whose last record is not EOP
	spec := _sf2_test_valid_font()
	spec.preset_terminator = "BAD"

	// When it is parsed
	// Then the missing terminator is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_preset_bag_terminator :: proc(t: ^testing.T) {
	// Given a final pbag record that holds a generator count below the true one
	spec := _sf2_test_valid_font()
	spec.pbag_terminator_gen_delta = -1

	// When it is parsed
	// Then the wrong final record is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_instrument_bag_terminator :: proc(t: ^testing.T) {
	// Given a final ibag record that holds a generator count below the true one
	spec := _sf2_test_valid_font()
	spec.ibag_terminator_gen_delta = -1

	// When it is parsed
	// Then the wrong final record is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_preset_bag_modulator_terminator :: proc(t: ^testing.T) {
	// Given a final pbag record whose modulator index skips the terminal record
	spec := _sf2_test_valid_font()
	spec.pbag_terminator_mod_delta = 1

	// When it is parsed
	// Then the wrong final record is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_instrument_bag_modulator_terminator :: proc(t: ^testing.T) {
	// Given a final ibag record whose modulator index skips the terminal record
	spec := _sf2_test_valid_font()
	spec.ibag_terminator_mod_delta = 1

	// When it is parsed
	// Then the wrong final record is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_preset_bag_index :: proc(t: ^testing.T) {
	// Given a preset whose bag index is past the bag list
	spec := _sf2_test_valid_font()
	spec.presets[0].bag = 9

	// When it is parsed
	// Then the bag index is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_generator_index :: proc(t: ^testing.T) {
	// Given a preset bag whose generator index is past the generator list
	spec := _sf2_test_valid_font()
	spec.pbag[0] = _Sf2_Test_Bag {
		gen = 99,
		mod = 0,
	}

	// When it is parsed
	// Then the generator index is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_instrument_index :: proc(t: ^testing.T) {
	// Given a preset zone that names an instrument past the instrument list
	spec := _sf2_test_valid_font()
	spec.pgen[0] = _Sf2_Test_Generator {
		oper   = 41,
		amount = 9,
	}

	// When it is parsed
	// Then the instrument index is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_bad_sample_index :: proc(t: ^testing.T) {
	// Given an instrument zone that names a sample past the sample list
	spec := _sf2_test_valid_font()
	spec.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 9,
	}

	// When it is parsed
	// Then the sample index is a missing sample error
	_sf2_test_expect_error(t, &spec, .Missing_Sample)
}

@(test)
sf2_parse_rejects_a_duplicate_generator :: proc(t: ^testing.T) {
	// Given an instrument zone with two sample generators
	spec := _sf2_test_valid_font()
	spec.igen_count = 3
	spec.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[1] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 54,
		amount = 1,
	}

	// When it is parsed
	// Then the duplicate generator is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_duplicate_generator_above_63 :: proc(t: ^testing.T) {
	// Given an instrument zone that repeats operator 64, which the parser reads
	// as an unknown operator
	spec := _sf2_test_valid_font()
	spec.igen_count = 4
	spec.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[1] = _Sf2_Test_Generator {
		oper   = 64,
		amount = 1,
	}
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 64,
		amount = 1,
	}
	spec.igen[3] = _Sf2_Test_Generator {
		oper   = 54,
		amount = 1,
	}

	// When it is parsed
	// Then the duplicate is an error even though the operator is unknown
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_duplicate_generator_at_the_top_of_u16 :: proc(t: ^testing.T) {
	// Given an instrument zone that repeats operator 65535
	spec := _sf2_test_valid_font()
	spec.igen_count = 4
	spec.igen[0] = _Sf2_Test_Generator {
		oper   = 53,
		amount = 0,
	}
	spec.igen[1] = _Sf2_Test_Generator {
		oper   = 65535,
		amount = 1,
	}
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 65535,
		amount = 1,
	}
	spec.igen[3] = _Sf2_Test_Generator {
		oper   = 54,
		amount = 1,
	}

	// When it is parsed
	// Then the duplicate at the top of the u16 space is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_an_inverted_range :: proc(t: ^testing.T) {
	// Given a key range whose low value is above its high value
	spec := _sf2_test_valid_font()
	spec.pgen_count = 2
	spec.pgen[1] = _Sf2_Test_Generator {
		oper   = 43,
		amount = 0x1234,
	}

	// When it is parsed
	// Then the inverted range is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_sample_offset_past_the_pcm :: proc(t: ^testing.T) {
	// Given an instrument zone that starts 100 frames past a 12 frame sample
	spec := _sf2_test_valid_font()
	spec.igen_count = 3
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 0,
		amount = 100,
	}

	// When it is parsed
	// Then the sample offset is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_loop_before_the_sample_start :: proc(t: ^testing.T) {
	// Given a sample whose loop starts at its start and a zone start offset
	// that moves the sample start past the loop start
	spec := _sf2_test_valid_font()
	spec.samples[0].start = 4
	spec.samples[0].loop_start = 4
	spec.igen_count = 3
	spec.igen[2] = _Sf2_Test_Generator {
		oper   = 0,
		amount = 1,
	}

	// When it is parsed
	// Then the loop that starts before the sample is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_rejects_a_zero_sample_rate :: proc(t: ^testing.T) {
	// Given a sample header with a zero rate
	spec := _sf2_test_valid_font()
	spec.samples[0].sample_rate = 0

	// When it is parsed
	// Then the zero rate is an error
	_sf2_test_expect_error(t, &spec, .Invalid_Structure)
}

@(test)
sf2_parse_failure_frees_every_partial_allocation :: proc(t: ^testing.T) {
	// Given a valid font and a tracking allocator
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	tracker_allocator := mem.tracking_allocator(&tracker)
	spec := _sf2_test_valid_font()
	data := _sf2_test_build(&spec, context.allocator)
	defer delete(data)

	// When a full parse counts its allocations
	counting := _Sf2_Test_Limited_Allocator {
		backing = tracker_allocator,
		limit   = 1 << 30,
	}
	counting_allocator := runtime.Allocator {
		procedure = _sf2_test_limited_alloc,
		data      = &counting,
	}
	counting_data, counting_err := make([]u8, len(data), counting_allocator)
	if !testing.expect(t, counting_err == nil, "cannot copy the font bytes") {
		return
	}
	copy(counting_data, data)
	before := counting.count
	counting_report := report_init()
	counting_font, counting_parse_err := sf2_parse(
		counting_data,
		"test.sf2",
		&counting_report,
		counting_allocator,
	)
	report_destroy(&counting_report)
	if !testing.expect_value(t, counting_parse_err, Sf2_Error.None) {
		return
	}
	total := counting.count - before
	sf2_destroy(&counting_font, counting_allocator)
	testing.expect(t, total > 0, "the parse allocated nothing")

	// Then a failure at each allocation frees every partial structure
	for limit in 0 ..< total {
		limited := _Sf2_Test_Limited_Allocator {
			backing = tracker_allocator,
			limit   = limit,
		}
		allocator := runtime.Allocator {
			procedure = _sf2_test_limited_alloc,
			data      = &limited,
		}
		failure_report := report_init()
		failure_font, failure_err := sf2_parse(data, "test.sf2", &failure_report, allocator)
		report_destroy(&failure_report)
		if failure_err == .None {
			sf2_destroy(&failure_font, allocator)
		}
		testing.expectf(
			t,
			failure_err == .Allocation_Failed,
			"limit %d: got %v",
			limit,
			sf2_error_string(failure_err),
		)
		testing.expectf(t, failure_font.data == nil, "limit %d: the font owns data", limit)
		testing.expectf(
			t,
			len(tracker.allocation_map) == 0,
			"limit %d: %d allocations leaked",
			limit,
			len(tracker.allocation_map),
		)
	}
}

@(test)
sf2_destroy_frees_every_allocation :: proc(t: ^testing.T) {
	// Given a font parsed with a tracking allocator
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	spec := _sf2_test_valid_font()
	data := _sf2_test_build(&spec, allocator)
	report := report_init()
	font, err := sf2_parse(data, "test.sf2", &report, allocator)
	report_destroy(&report)
	if !testing.expect_value(t, err, Sf2_Error.None) {
		delete(data, allocator)
		return
	}
	testing.expect(t, len(tracker.allocation_map) > 0, "the parse allocated nothing")

	// When the font is destroyed twice
	sf2_destroy(&font, allocator)
	testing.expect_value(t, len(tracker.allocation_map), 0)
	sf2_destroy(&font, allocator)

	// Then every tracked byte is freed and the second call is safe
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
