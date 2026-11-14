package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

// SONG_SCHEMA_VERSION is the version a .song.json document must declare.
SONG_SCHEMA_VERSION :: 1

// SONG_NOTE_EMPTY marks a cell that holds no note.
SONG_NOTE_EMPTY :: -1

// SONG_NOTE_OFF marks a cell that releases the channel voice.
SONG_NOTE_OFF :: -2

// Song_Error names a recoverable .song.json parse failure.
Song_Error :: enum {
	None,
	Read_Failed,
	Invalid_JSON,
	Missing_Field,
	Invalid_Field,
	Unsupported_Version,
	Duplicate_Key,
	Unknown_Instrument,
	Unknown_Pattern,
	Allocation_Failed,
}

// song_error_string returns a short message for a song parse error.
song_error_string :: proc(err: Song_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Read_Failed:
		return "song file read failed"
	case .Invalid_JSON:
		return "song file is not valid JSON"
	case .Missing_Field:
		return "song field is missing"
	case .Invalid_Field:
		return "song field has the wrong type or value"
	case .Unsupported_Version:
		return "unsupported song schema version"
	case .Duplicate_Key:
		return "a JSON key appears more than once"
	case .Unknown_Instrument:
		return "an instrument does not exist"
	case .Unknown_Pattern:
		return "an order pattern does not exist"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown song error"
}

// Song_Instrument_Kind selects the instrument source.
//
// Sf2 renders sampled voices when a SoundFont is given. Without a font it uses
// the oscillator fallback fields.
Song_Instrument_Kind :: enum {
	Oscillator,
	Sf2,
}

// Song_Wave names one oscillator shape.
Song_Wave :: enum {
	Sine,
	Square,
	Triangle,
	Saw,
	Noise,
}

// Song_Effect_Kind names one row effect.
Song_Effect_Kind :: enum {
	None,
	Set_Volume,
	Set_Pan,
	Note_Cut,
	Note_Delay,
}

// Song_Effect is one optional row effect.
//
// value is the two-digit decimal field from the cell. Its range depends on
// kind: volume 0 to 64, pan 0 to 99, cut 0 to 99, delay 0 to 15.
Song_Effect :: struct {
	kind:  Song_Effect_Kind,
	value: int,
}

// Song_Cell is one cell in a pattern row.
//
// note is a MIDI note, SONG_NOTE_EMPTY, or SONG_NOTE_OFF. instrument is 0 to
// keep the current instrument, else a 1-based instrument position. volume is
// -1 to keep the current volume, else 0 to 64.
Song_Cell :: struct {
	note:       int,
	instrument: int,
	volume:     int,
	effect:     Song_Effect,
}

// Song_Row is one row of cells, one cell per channel.
Song_Row :: struct {
	cells: []Song_Cell,
}

// Song_Pattern is one named pattern. rows holds 1 to 256 rows.
Song_Pattern :: struct {
	name: string,
	rows: []Song_Row,
}

// Song_Channel is one playback channel.
//
// instrument is the 1-based position of the channel instrument.
Song_Channel :: struct {
	name:       string,
	instrument: int,
}

// Song_Instrument is one oscillator or sf2 instrument.
//
// attack, decay, and release are seconds. sustain, volume, and pan are unit
// ranges, with pan from -1 (left) to 1 (right). bank and program are set only
// for an sf2 instrument; bank is 0 to 128 and program is 0 to 127. The drum
// bank is 128. oscillator_fallback is true for an sf2 instrument, because the
// oscillator fields are used when no font is given.
Song_Instrument :: struct {
	id:                  string,
	kind:                Song_Instrument_Kind,
	wave:                Song_Wave,
	attack:              f64,
	decay:               f64,
	sustain:             f64,
	release:             f64,
	volume:              f64,
	pan:                 f64,
	bank:                int,
	program:             int,
	oscillator_fallback: bool,
}

// Song is one parsed .song.json document.
//
// The struct owns every string and slice. The caller frees them with
// song_destroy. orders holds resolved pattern indexes in playback order.
// source is the source path used in diagnostics.
Song :: struct {
	version:       int,
	name:          string,
	bpm:           int,
	rows_per_beat: int,
	channels:      []Song_Channel,
	instruments:   []Song_Instrument,
	orders:        []int,
	patterns:      []Song_Pattern,
	source:        string, // source path, cloned, used in diagnostics
	allocator:     runtime.Allocator, // owns every string and slice above
}

@(private = "file")
_Song_Context :: struct {
	file:      string,
	report:    ^Report,
	allocator: runtime.Allocator,
	err:       Song_Error,
}

@(private = "file")
_song_fail :: proc(ctx: ^_Song_Context, kind: Song_Error, field, message: string) -> bool {
	if ctx.err == .None {
		ctx.err = kind
	}
	if report_add_error(ctx.report, ctx.file, field, message) != .None {
		if ctx.err == .None {
			ctx.err = .Allocation_Failed
		}
	}
	return false
}

@(private = "file")
_song_field :: proc(prefix, member: string) -> string {
	if prefix == "" {
		return member
	}
	return strings.concatenate({prefix, ".", member}, context.temp_allocator)
}

@(private = "file")
_song_index_field :: proc(prefix: string, index: int) -> string {
	return fmt.aprintf("%s.%d", prefix, index, allocator = context.temp_allocator)
}

@(private = "file")
_song_clone :: proc(ctx: ^_Song_Context, text, field: string) -> (cloned: string, ok: bool) {
	result, clone_err := strings.clone(text, ctx.allocator)
	if clone_err != nil {
		return "", _song_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	return result, true
}

// _song_json_duplicate_key returns the first JSON object key that appears more
// than once.
//
// The scope stack is indexed in place. Reading a map value into a local copy
// would leave the stored map length at zero, so a large object would never
// grow and the insert would fail. The caller frees a returned name with the
// same allocator.
@(private = "file")
_song_json_duplicate_key :: proc(
	data: []byte,
	allocator: runtime.Allocator,
) -> (
	name: string,
	found: bool,
) {
	tokenizer := json.make_tokenizer(string(data))
	scopes, scopes_err := make([dynamic]map[string]bool, 0, 8, allocator)
	if scopes_err != nil {
		return "", false
	}
	defer {
		for scope in scopes {
			delete(scope)
		}
		delete(scopes)
	}
	pending := false
	pending_key := ""
	for {
		token, token_err := json.get_token(&tokenizer)
		if token_err != nil || token.kind == .EOF {
			break
		}
		if pending {
			pending = false
			if token.kind == .Colon && len(scopes) > 0 {
				index := len(scopes) - 1
				if scopes[index][pending_key] {
					cloned, clone_err := strings.clone(pending_key, allocator)
					if clone_err != nil {
						return "", false
					}
					return cloned, true
				}
				scopes[index][pending_key] = true
			}
		}
		switch token.kind {
		case .Open_Brace:
			scope, scope_err := make(map[string]bool, 8, allocator)
			if scope_err != nil {
				return "", false
			}
			if _, append_err := append(&scopes, scope); append_err != nil {
				delete(scope)
				return "", false
			}
		case .Close_Brace:
			if len(scopes) > 0 {
				delete(scopes[len(scopes) - 1])
				resize(&scopes, len(scopes) - 1)
			}
		case .String:
			key, key_err := json.unquote_string(token, .JSON, context.temp_allocator)
			if key_err != nil {
				continue
			}
			pending = true
			pending_key = key
		case .Null,
		     .False,
		     .True,
		     .Infinity,
		     .NaN,
		     .Ident,
		     .Integer,
		     .Float,
		     .Colon,
		     .Comma,
		     .Open_Bracket,
		     .Close_Bracket,
		     .Invalid,
		     .EOF:
		}
	}
	return "", false
}

@(private = "file")
_song_check_fields :: proc(
	ctx: ^_Song_Context,
	record: json.Object,
	field: string,
	allowed: []string,
) -> bool {
	keys, keys_err := make([]string, len(record), context.temp_allocator)
	if keys_err != nil {
		return _song_fail(ctx, .Allocation_Failed, field, "allocation failed")
	}
	defer delete(keys, context.temp_allocator)
	index := 0
	for key in record {
		keys[index] = key
		index += 1
	}
	slice.stable_sort_by(keys, proc(left, right: string) -> bool {
		return left < right
	})
	for key in keys {
		known := false
		for name in allowed {
			if key == name {
				known = true
				break
			}
		}
		if !known {
			return _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, key),
				fmt.tprintf("unknown field %q", key),
			)
		}
	}
	return true
}

@(private = "file")
_song_parse_f64_field :: proc(
	ctx: ^_Song_Context,
	record: json.Object,
	prefix, member: string,
	default, minimum, maximum: f64,
) -> (
	f64,
	bool,
) {
	value, found := record[member]
	if !found {
		return default, true
	}
	number, number_ok := _rig_json_float(value)
	if !number_ok {
		return 0, _song_fail(
			ctx,
			.Invalid_Field,
			_song_field(prefix, member),
			"field must be a finite number",
		)
	}
	if number < minimum || number > maximum {
		return 0, _song_fail(
			ctx,
			.Invalid_Field,
			_song_field(prefix, member),
			fmt.tprintf("field must be from %v to %v", minimum, maximum),
		)
	}
	return number, true
}

@(private = "file")
_song_parse_decimal :: proc(text: string, digits: int) -> (value: int, ok: bool) {
	if len(text) != digits {
		return 0, false
	}
	result := 0
	for index in 0 ..< len(text) {
		if text[index] < '0' || text[index] > '9' {
			return 0, false
		}
		result = result * 10 + int(text[index] - '0')
	}
	return result, true
}

@(private = "file")
_song_parse_note :: proc(text: string) -> (note: int, ok: bool) {
	if text == "..." {
		return SONG_NOTE_EMPTY, true
	}
	if text == "OFF" {
		return SONG_NOTE_OFF, true
	}
	if len(text) != 3 {
		return 0, false
	}
	semitone: int
	switch text[0] {
	case 'A':
		semitone = 9
	case 'B':
		semitone = 11
	case 'C':
		semitone = 0
	case 'D':
		semitone = 2
	case 'E':
		semitone = 4
	case 'F':
		semitone = 5
	case 'G':
		semitone = 7
	case:
		return 0, false
	}
	switch text[1] {
	case '-':
	case '#':
		semitone += 1
	case:
		return 0, false
	}
	if text[2] < '0' || text[2] > '8' {
		return 0, false
	}
	octave := int(text[2] - '0')
	return (octave + 1) * 12 + semitone, true
}

@(private = "file")
_song_parse_effect :: proc(text: string) -> (effect: Song_Effect, ok: bool) {
	if text == "..." {
		return Song_Effect{kind = .None}, true
	}
	if len(text) != 3 {
		return {}, false
	}
	value, value_ok := _song_parse_decimal(text[1:3], 2)
	if !value_ok {
		return {}, false
	}
	switch text[0] {
	case 'V':
		if value > 64 {
			return {}, false
		}
		return Song_Effect{kind = .Set_Volume, value = value}, true
	case 'P':
		if value > 99 {
			return {}, false
		}
		return Song_Effect{kind = .Set_Pan, value = value}, true
	case 'C':
		if value > 99 {
			return {}, false
		}
		return Song_Effect{kind = .Note_Cut, value = value}, true
	case 'D':
		if value > 15 {
			return {}, false
		}
		return Song_Effect{kind = .Note_Delay, value = value}, true
	}
	return {}, false
}

@(private = "file")
_song_parse_cell :: proc(
	ctx: ^_Song_Context,
	text, field, pattern_name: string,
	row, channel, instrument_count: int,
) -> (
	cell: Song_Cell,
	ok: bool,
) {
	cell = Song_Cell {
		note       = SONG_NOTE_EMPTY,
		instrument = 0,
		volume     = -1,
	}
	prefix := fmt.tprintf("pattern %q row %d channel %d: ", pattern_name, row, channel)
	if text == "..." {
		return cell, true
	}

	tokens: [4]string
	count := 0
	start := 0
	for index in 0 ..= len(text) {
		if index == len(text) || text[index] == ' ' {
			if count >= 4 {
				return {}, _song_fail(ctx, .Invalid_Field, field, fmt.tprintf("%scell has too many fields", prefix))
			}
			tokens[count] = text[start:index]
			count += 1
			start = index + 1
		}
	}
	if count != 3 && count != 4 {
		return {}, _song_fail(ctx, .Invalid_Field, field, fmt.tprintf("%scell must hold three or four fields", prefix))
	}
	for token in tokens[:count] {
		if token == "" {
			return {}, _song_fail(ctx, .Invalid_Field, field, fmt.tprintf("%scell has an empty field", prefix))
		}
	}

	note, note_ok := _song_parse_note(tokens[0])
	if !note_ok {
		return {}, _song_fail(ctx, .Invalid_Field, field, fmt.tprintf("%sbad note %q", prefix, tokens[0]))
	}
	cell.note = note

	if tokens[1] != ".." {
		number, number_ok := _song_parse_decimal(tokens[1], 2)
		if !number_ok || number < 1 || number > 64 {
			return {}, _song_fail(ctx, .Invalid_Field, field, fmt.tprintf("%sinstrument must be 01 to 64", prefix))
		}
		if number > instrument_count {
			return {}, _song_fail(ctx, .Unknown_Instrument, field, fmt.tprintf("%sinstrument %d does not exist", prefix, number))
		}
		cell.instrument = number
	}

	if tokens[2] != ".." {
		number, number_ok := _song_parse_decimal(tokens[2], 2)
		if !number_ok || number > 64 {
			return {}, _song_fail(ctx, .Invalid_Field, field, fmt.tprintf("%svolume must be 00 to 64", prefix))
		}
		cell.volume = number
	}

	if count == 4 {
		effect, effect_ok := _song_parse_effect(tokens[3])
		if !effect_ok {
			return {}, _song_fail(ctx, .Invalid_Field, field, fmt.tprintf("%sbad effect %q", prefix, tokens[3]))
		}
		cell.effect = effect
	}
	return cell, true
}

@(private = "file")
_song_free_channels :: proc(channels: []Song_Channel, allocator: runtime.Allocator) {
	for &channel in channels {
		delete(channel.name, allocator)
	}
}

@(private = "file")
_song_free_instruments :: proc(instruments: []Song_Instrument, allocator: runtime.Allocator) {
	for &instrument in instruments {
		delete(instrument.id, allocator)
	}
}

@(private = "file")
_song_free_patterns :: proc(patterns: []Song_Pattern, allocator: runtime.Allocator) {
	for &pattern in patterns {
		delete(pattern.name, allocator)
		for &row in pattern.rows {
			delete(row.cells, allocator)
		}
		delete(pattern.rows, allocator)
	}
}

@(private = "file")
_song_parse_instruments :: proc(
	ctx: ^_Song_Context,
	value: json.Value,
) -> (
	instruments: []Song_Instrument,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _song_fail(ctx, .Invalid_Field, "instruments", "instruments must be an array")
	}
	if len(array) < 1 || len(array) > 64 {
		return nil, _song_fail(
			ctx,
			.Invalid_Field,
			"instruments",
			"instruments must hold 1 to 64 entries",
		)
	}
	result, result_err := make([]Song_Instrument, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _song_fail(ctx, .Allocation_Failed, "instruments", "allocation failed")
	}
	ids, ids_err := make(map[string]int, len(array), ctx.allocator)
	if ids_err != nil {
		delete(result, ctx.allocator)
		return nil, _song_fail(ctx, .Allocation_Failed, "instruments", "allocation failed")
	}
	defer delete(ids)

	for element, index in array {
		field := _song_index_field("instruments", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_song_free_instruments(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(ctx, .Invalid_Field, field, "instrument must be an object")
		}
		if !_song_check_fields(
			ctx,
			record,
			field,
			[]string {
				"id",
				"kind",
				"wave",
				"attack",
				"decay",
				"sustain",
				"release",
				"volume",
				"pan",
				"bank",
				"program",
			},
		) {
			_song_free_instruments(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}

		id_value, id_found := record["id"]
		if !id_found {
			_song_free_instruments(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Missing_Field,
				_song_field(field, "id"),
				"instrument needs an id",
			)
		}
		id, id_ok := _asset_pack_json_string(id_value)
		if !id_ok || id == "" {
			_song_free_instruments(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, "id"),
				"instrument id must be a non-empty string",
			)
		}
		if _, duplicate := ids[id]; duplicate {
			_song_free_instruments(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, "id"),
				fmt.tprintf("instrument id %q appears more than once", id),
			)
		}
		ids[id] = index
		cloned_id, clone_ok := _song_clone(ctx, id, _song_field(field, "id"))
		if !clone_ok {
			_song_free_instruments(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].id = cloned_id

		kind_value, kind_found := record["kind"]
		if !kind_found {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Missing_Field,
				_song_field(field, "kind"),
				"instrument needs a kind",
			)
		}
		kind_text, kind_ok := _asset_pack_json_string(kind_value)
		if !kind_ok {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, "kind"),
				"instrument kind must be osc or sf2",
			)
		}
		switch kind_text {
		case "osc":
			result[index].kind = .Oscillator
		case "sf2":
			result[index].kind = .Sf2
		case:
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, "kind"),
				"instrument kind must be osc or sf2",
			)
		}

		if wave_value, wave_found := record["wave"]; wave_found {
			wave_text, wave_ok := _asset_pack_json_string(wave_value)
			if !wave_ok {
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					_song_field(field, "wave"),
					"wave must be sine, square, triangle, saw, or noise",
				)
			}
			switch wave_text {
			case "sine":
				result[index].wave = .Sine
			case "square":
				result[index].wave = .Square
			case "triangle":
				result[index].wave = .Triangle
			case "saw":
				result[index].wave = .Saw
			case "noise":
				result[index].wave = .Noise
			case:
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					_song_field(field, "wave"),
					"wave must be sine, square, triangle, saw, or noise",
				)
			}
		} else if result[index].kind == .Sf2 {
			result[index].wave = .Triangle
		} else {
			result[index].wave = .Sine
		}

		attack, attack_ok := _song_parse_f64_field(ctx, record, field, "attack", 0.005, 0, 10)
		if !attack_ok {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].attack = attack
		decay, decay_ok := _song_parse_f64_field(ctx, record, field, "decay", 0.08, 0, 10)
		if !decay_ok {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].decay = decay
		sustain, sustain_ok := _song_parse_f64_field(ctx, record, field, "sustain", 0.7, 0, 1)
		if !sustain_ok {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].sustain = sustain
		release, release_ok := _song_parse_f64_field(ctx, record, field, "release", 0.12, 0, 10)
		if !release_ok {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].release = release
		volume, volume_ok := _song_parse_f64_field(ctx, record, field, "volume", 0.5, 0, 1)
		if !volume_ok {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].volume = volume
		pan, pan_ok := _song_parse_f64_field(ctx, record, field, "pan", 0, -1, 1)
		if !pan_ok {
			_song_free_instruments(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].pan = pan

		if result[index].kind == .Sf2 {
			bank_value, bank_found := record["bank"]
			if !bank_found {
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Missing_Field,
					_song_field(field, "bank"),
					"sf2 instrument needs a bank",
				)
			}
			bank, bank_ok := _asset_pack_json_int(bank_value)
			if !bank_ok || bank < 0 || bank > 128 {
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					_song_field(field, "bank"),
					"bank must be an integer from 0 to 128",
				)
			}
			program_value, program_found := record["program"]
			if !program_found {
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Missing_Field,
					_song_field(field, "program"),
					"sf2 instrument needs a program",
				)
			}
			program, program_ok := _asset_pack_json_int(program_value)
			if !program_ok || program < 0 || program > 127 {
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					_song_field(field, "program"),
					"program must be an integer from 0 to 127",
				)
			}
			result[index].bank = bank
			result[index].program = program
			result[index].oscillator_fallback = true
		} else {
			if _, bank_found := record["bank"]; bank_found {
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					_song_field(field, "bank"),
					"osc instrument must not set bank",
				)
			}
			if _, program_found := record["program"]; program_found {
				_song_free_instruments(result[:index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					_song_field(field, "program"),
					"osc instrument must not set program",
				)
			}
		}
	}
	return result, true
}

@(private = "file")
_song_parse_channels :: proc(
	ctx: ^_Song_Context,
	value: json.Value,
	instruments: []Song_Instrument,
) -> (
	channels: []Song_Channel,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _song_fail(ctx, .Invalid_Field, "channels", "channels must be an array")
	}
	if len(array) < 1 || len(array) > 16 {
		return nil, _song_fail(
			ctx,
			.Invalid_Field,
			"channels",
			"channels must hold 1 to 16 entries",
		)
	}
	result, result_err := make([]Song_Channel, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _song_fail(ctx, .Allocation_Failed, "channels", "allocation failed")
	}
	by_id, by_id_err := make(map[string]int, len(instruments), ctx.allocator)
	if by_id_err != nil {
		delete(result, ctx.allocator)
		return nil, _song_fail(ctx, .Allocation_Failed, "channels", "allocation failed")
	}
	defer delete(by_id)
	for instrument, index in instruments {
		by_id[instrument.id] = index
	}
	names, names_err := make(map[string]bool, len(array), ctx.allocator)
	if names_err != nil {
		delete(result, ctx.allocator)
		return nil, _song_fail(ctx, .Allocation_Failed, "channels", "allocation failed")
	}
	defer delete(names)

	for element, index in array {
		field := _song_index_field("channels", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			_song_free_channels(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(ctx, .Invalid_Field, field, "channel must be an object")
		}
		if !_song_check_fields(ctx, record, field, []string{"name", "instrument"}) {
			_song_free_channels(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		name_value, name_found := record["name"]
		if !name_found {
			_song_free_channels(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Missing_Field,
				_song_field(field, "name"),
				"channel needs a name",
			)
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			_song_free_channels(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, "name"),
				"channel name must be a non-empty string",
			)
		}
		if names[name] {
			_song_free_channels(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, "name"),
				fmt.tprintf("channel name %q appears more than once", name),
			)
		}
		names[name] = true
		cloned_name, clone_ok := _song_clone(ctx, name, _song_field(field, "name"))
		if !clone_ok {
			_song_free_channels(result[:index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[index].name = cloned_name

		instrument_value, instrument_found := record["instrument"]
		if !instrument_found {
			_song_free_channels(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Missing_Field,
				_song_field(field, "instrument"),
				"channel needs an instrument",
			)
		}
		instrument_id, instrument_ok := _asset_pack_json_string(instrument_value)
		if !instrument_ok || instrument_id == "" {
			_song_free_channels(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				_song_field(field, "instrument"),
				"channel instrument must be a non-empty string",
			)
		}
		instrument_index, instrument_found_in_map := by_id[instrument_id]
		if !instrument_found_in_map {
			_song_free_channels(result[:index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Unknown_Instrument,
				_song_field(field, "instrument"),
				fmt.tprintf("channel instrument %q does not exist", instrument_id),
			)
		}
		result[index].instrument = instrument_index + 1
	}
	return result, true
}

@(private = "file")
_song_parse_patterns :: proc(
	ctx: ^_Song_Context,
	value: json.Value,
	channel_count, instrument_count: int,
) -> (
	patterns: []Song_Pattern,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		return nil, _song_fail(ctx, .Invalid_Field, "patterns", "patterns must be an object")
	}
	if len(record) < 1 || len(record) > 128 {
		return nil, _song_fail(
			ctx,
			.Invalid_Field,
			"patterns",
			"patterns must hold 1 to 128 entries",
		)
	}
	keys, keys_err := make([]string, len(record), context.temp_allocator)
	if keys_err != nil {
		return nil, _song_fail(ctx, .Allocation_Failed, "patterns", "allocation failed")
	}
	defer delete(keys, context.temp_allocator)
	index := 0
	for key in record {
		keys[index] = key
		index += 1
	}
	slice.stable_sort_by(keys, proc(left, right: string) -> bool {
		return left < right
	})

	result, result_err := make([]Song_Pattern, len(keys), ctx.allocator)
	if result_err != nil {
		return nil, _song_fail(ctx, .Allocation_Failed, "patterns", "allocation failed")
	}
	for name, pattern_index in keys {
		field := _song_field("patterns", name)
		if name == "" {
			_song_free_patterns(result[:pattern_index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				field,
				"pattern name must be a non-empty string",
			)
		}
		rows_value := record[name]
		rows_array, rows_ok := rows_value.(json.Array)
		if !rows_ok {
			_song_free_patterns(result[:pattern_index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(ctx, .Invalid_Field, field, "pattern must hold a row array")
		}
		if len(rows_array) < 1 || len(rows_array) > 256 {
			_song_free_patterns(result[:pattern_index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(ctx, .Invalid_Field, field, "pattern must hold 1 to 256 rows")
		}
		cloned_name, clone_ok := _song_clone(ctx, name, field)
		if !clone_ok {
			_song_free_patterns(result[:pattern_index], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, false
		}
		result[pattern_index].name = cloned_name
		rows, rows_err := make([]Song_Row, len(rows_array), ctx.allocator)
		if rows_err != nil {
			_song_free_patterns(result[:pattern_index + 1], ctx.allocator)
			delete(result, ctx.allocator)
			return nil, _song_fail(ctx, .Allocation_Failed, field, "allocation failed")
		}
		result[pattern_index].rows = rows

		for row_element, row_index in rows_array {
			row_field := _song_index_field(field, row_index)
			cells_array, cells_ok := row_element.(json.Array)
			if !cells_ok {
				_song_free_patterns(result[:pattern_index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					row_field,
					"row must hold a cell array",
				)
			}
			if len(cells_array) != channel_count {
				_song_free_patterns(result[:pattern_index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(
					ctx,
					.Invalid_Field,
					row_field,
					fmt.tprintf("row must hold %d cells", channel_count),
				)
			}
			cells, cells_err := make([]Song_Cell, len(cells_array), ctx.allocator)
			if cells_err != nil {
				_song_free_patterns(result[:pattern_index + 1], ctx.allocator)
				delete(result, ctx.allocator)
				return nil, _song_fail(ctx, .Allocation_Failed, row_field, "allocation failed")
			}
			result[pattern_index].rows[row_index].cells = cells

			for cell_element, cell_index in cells_array {
				cell_field := _song_index_field(row_field, cell_index)
				cell_text, cell_ok := _asset_pack_json_string(cell_element)
				if !cell_ok {
					_song_free_patterns(result[:pattern_index + 1], ctx.allocator)
					delete(result, ctx.allocator)
					return nil, _song_fail(
						ctx,
						.Invalid_Field,
						cell_field,
						"cell must be a string",
					)
				}
				cell, parsed_ok := _song_parse_cell(
					ctx,
					cell_text,
					cell_field,
					name,
					row_index,
					cell_index,
					instrument_count,
				)
				if !parsed_ok {
					_song_free_patterns(result[:pattern_index + 1], ctx.allocator)
					delete(result, ctx.allocator)
					return nil, false
				}
				cells[cell_index] = cell
			}
		}
	}
	return result, true
}

@(private = "file")
_song_parse_orders :: proc(
	ctx: ^_Song_Context,
	value: json.Value,
	patterns: []Song_Pattern,
) -> (
	orders: []int,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _song_fail(ctx, .Invalid_Field, "orders", "orders must be an array")
	}
	if len(array) < 1 || len(array) > 1024 {
		return nil, _song_fail(ctx, .Invalid_Field, "orders", "orders must hold 1 to 1024 entries")
	}
	by_name, by_name_err := make(map[string]int, len(patterns), ctx.allocator)
	if by_name_err != nil {
		return nil, _song_fail(ctx, .Allocation_Failed, "orders", "allocation failed")
	}
	defer delete(by_name)
	for pattern, index in patterns {
		by_name[pattern.name] = index
	}
	result, result_err := make([]int, len(array), ctx.allocator)
	if result_err != nil {
		return nil, _song_fail(ctx, .Allocation_Failed, "orders", "allocation failed")
	}
	for element, index in array {
		field := _song_index_field("orders", index)
		name, name_ok := _asset_pack_json_string(element)
		if !name_ok || name == "" {
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Invalid_Field,
				field,
				"order must be a non-empty pattern name",
			)
		}
		pattern_index, found := by_name[name]
		if !found {
			delete(result, ctx.allocator)
			return nil, _song_fail(
				ctx,
				.Unknown_Pattern,
				field,
				fmt.tprintf("order pattern %q does not exist", name),
			)
		}
		result[index] = pattern_index
	}
	return result, true
}

@(private = "file")
_song_check_reachable :: proc(
	ctx: ^_Song_Context,
	orders: []int,
	patterns: []Song_Pattern,
) -> bool {
	reachable, reachable_err := make([]bool, len(patterns), context.temp_allocator)
	if reachable_err != nil {
		return _song_fail(ctx, .Allocation_Failed, "patterns", "allocation failed")
	}
	defer delete(reachable, context.temp_allocator)
	for order in orders {
		if order >= 0 && order < len(reachable) {
			reachable[order] = true
		}
	}
	ok := true
	for pattern, index in patterns {
		if reachable[index] {
			continue
		}
		ok = false
		_song_fail(
			ctx,
			.Invalid_Field,
			_song_field("patterns", pattern.name),
			fmt.tprintf("pattern %q is not reachable from orders", pattern.name),
		)
	}
	return ok
}

// song_parse parses a .song.json document.
//
// The caller owns the report and frees it with report_destroy. A failed parse
// returns a zero Song that needs no cleanup. A successful Song is owned by the
// caller and freed with song_destroy.
song_parse :: proc(
	data: []byte,
	file: string,
	report: ^Report,
	allocator := context.allocator,
) -> (
	song: Song,
	err: Song_Error,
) {
	assert(report != nil, "song_parse needs a report")
	ctx := _Song_Context {
		file      = file,
		report    = report,
		allocator = allocator,
	}
	parsed := Song {
		allocator = allocator,
	}
	defer if err != .None {
		song_destroy(&parsed, allocator)
	}

	if _asset_pack_is_null_root(data) {
		_song_fail(&ctx, .Invalid_JSON, "", "song document is null")
		err = ctx.err
		return {}, err
	}
	if duplicate, duplicate_found := _song_json_duplicate_key(data, allocator); duplicate_found {
		_song_fail(
			&ctx,
			.Duplicate_Key,
			duplicate,
			fmt.tprintf("key %q appears more than once", duplicate),
		)
		delete(duplicate, allocator)
		err = ctx.err
		return {}, err
	}
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		switch unmarshal_err {
		case .Out_Of_Memory, .Invalid_Allocator:
			_song_fail(&ctx, .Allocation_Failed, "", "song document could not be allocated")
		case:
			_song_fail(&ctx, .Invalid_JSON, "", "song document is not valid JSON")
		}
		err = ctx.err
		return {}, err
	}
	if !_song_check_fields(
		&ctx,
		json.Object(fields),
		"",
		[]string {
			"version",
			"name",
			"bpm",
			"rows_per_beat",
			"channels",
			"instruments",
			"orders",
			"patterns",
		},
	) {
		err = ctx.err
		return {}, err
	}

	version_value, version_found := fields["version"]
	if !version_found {
		_song_fail(&ctx, .Missing_Field, "version", "song needs a version")
		err = ctx.err
		return {}, err
	}
	version, version_ok := _asset_pack_json_int(version_value)
	if !version_ok {
		_song_fail(&ctx, .Invalid_Field, "version", "version must be an integer")
		err = ctx.err
		return {}, err
	}
	if version != SONG_SCHEMA_VERSION {
		_song_fail(&ctx, .Unsupported_Version, "version", "unsupported song schema version")
		err = ctx.err
		return {}, err
	}
	parsed.version = version

	if name_value, name_found := fields["name"]; name_found {
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			_song_fail(&ctx, .Invalid_Field, "name", "song name must be a non-empty string")
			err = ctx.err
			return {}, err
		}
		name_clone_ok: bool
		parsed.name, name_clone_ok = _song_clone(&ctx, name, "name")
		if !name_clone_ok {
			err = ctx.err
			return {}, err
		}
	}

	bpm_value, bpm_found := fields["bpm"]
	if !bpm_found {
		_song_fail(&ctx, .Missing_Field, "bpm", "song needs a bpm")
		err = ctx.err
		return {}, err
	}
	bpm, bpm_ok := _asset_pack_json_int(bpm_value)
	if !bpm_ok || bpm < 1 || bpm > 1000 {
		_song_fail(&ctx, .Invalid_Field, "bpm", "bpm must be an integer from 1 to 1000")
		err = ctx.err
		return {}, err
	}
	parsed.bpm = bpm

	rows_value, rows_found := fields["rows_per_beat"]
	if !rows_found {
		_song_fail(&ctx, .Missing_Field, "rows_per_beat", "song needs rows_per_beat")
		err = ctx.err
		return {}, err
	}
	rows_per_beat, rows_ok := _asset_pack_json_int(rows_value)
	if !rows_ok || rows_per_beat < 1 || rows_per_beat > 16 {
		_song_fail(
			&ctx,
			.Invalid_Field,
			"rows_per_beat",
			"rows_per_beat must be an integer from 1 to 16",
		)
		err = ctx.err
		return {}, err
	}
	parsed.rows_per_beat = rows_per_beat

	instruments_value, instruments_found := fields["instruments"]
	if !instruments_found {
		_song_fail(&ctx, .Missing_Field, "instruments", "song needs an instruments array")
		err = ctx.err
		return {}, err
	}
	instruments_ok: bool
	parsed.instruments, instruments_ok = _song_parse_instruments(&ctx, instruments_value)
	if !instruments_ok {
		err = ctx.err
		return {}, err
	}

	channels_value, channels_found := fields["channels"]
	if !channels_found {
		_song_fail(&ctx, .Missing_Field, "channels", "song needs a channels array")
		err = ctx.err
		return {}, err
	}
	channels_ok: bool
	parsed.channels, channels_ok = _song_parse_channels(&ctx, channels_value, parsed.instruments)
	if !channels_ok {
		err = ctx.err
		return {}, err
	}

	patterns_value, patterns_found := fields["patterns"]
	if !patterns_found {
		_song_fail(&ctx, .Missing_Field, "patterns", "song needs a patterns object")
		err = ctx.err
		return {}, err
	}
	patterns_ok: bool
	parsed.patterns, patterns_ok = _song_parse_patterns(
		&ctx,
		patterns_value,
		len(parsed.channels),
		len(parsed.instruments),
	)
	if !patterns_ok {
		err = ctx.err
		return {}, err
	}

	orders_value, orders_found := fields["orders"]
	if !orders_found {
		_song_fail(&ctx, .Missing_Field, "orders", "song needs an orders array")
		err = ctx.err
		return {}, err
	}
	orders_ok: bool
	parsed.orders, orders_ok = _song_parse_orders(&ctx, orders_value, parsed.patterns)
	if !orders_ok {
		err = ctx.err
		return {}, err
	}

	if !_song_check_reachable(&ctx, parsed.orders, parsed.patterns) {
		err = ctx.err
		return {}, err
	}

	source_clone_ok: bool
	parsed.source, source_clone_ok = _song_clone(&ctx, file, "")
	if !source_clone_ok {
		err = ctx.err
		return {}, err
	}

	if ctx.err != .None {
		err = ctx.err
		return {}, err
	}

	song = parsed
	err = .None
	return song, err
}

// song_load_file reads and parses one .song.json file.
//
// The caller owns the report and frees it with report_destroy. A failed load
// returns a zero Song that needs no cleanup. A successful Song is owned by the
// caller and freed with song_destroy.
song_load_file :: proc(
	path: string,
	report: ^Report,
	allocator := context.allocator,
) -> (
	song: Song,
	err: Song_Error,
) {
	assert(report != nil, "song_load_file needs a report")
	data, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		if report_add_error(report, path, "", "song file read failed") != .None {
			return {}, .Allocation_Failed
		}
		return {}, .Read_Failed
	}
	defer delete(data, allocator)
	return song_parse(data, path, report, allocator)
}

// song_destroy frees every string and slice in a parsed song.
//
// It uses the allocator stored in the Song and is safe to call twice.
song_destroy :: proc(song: ^Song, allocator := context.allocator) {
	if song == nil {
		return
	}
	use := allocator
	if song.allocator.procedure != nil {
		use = song.allocator
	}
	_song_free_channels(song.channels, use)
	delete(song.channels, use)
	_song_free_instruments(song.instruments, use)
	delete(song.instruments, use)
	_song_free_patterns(song.patterns, use)
	delete(song.patterns, use)
	delete(song.orders, use)
	delete(song.name, use)
	delete(song.source, use)
	song^ = {}
}

// song_total_rows returns the number of rows played through the orders.
//
// A repeated order counts every time it plays.
song_total_rows :: proc(song: ^Song) -> int {
	if song == nil {
		return 0
	}
	total := 0
	for order in song.orders {
		if order >= 0 && order < len(song.patterns) {
			total += len(song.patterns[order].rows)
		}
	}
	return total
}

// song_duration returns the musical playback length in seconds, without a
// release tail or a Dnn delay tail.
//
// song_render adds the largest Dnn delay in rows after this length, so its
// render can be longer than the duration.
song_duration :: proc(song: ^Song) -> f64 {
	if song == nil || song.bpm <= 0 || song.rows_per_beat <= 0 {
		return 0
	}
	seconds_per_row := 60.0 / (f64(song.bpm) * f64(song.rows_per_beat))
	return f64(song_total_rows(song)) * seconds_per_row
}

// _song_max_note_delay returns the largest Dnn delay in rows over the played
// rows.
//
// Only a cell that starts a note counts. A Dnn on an empty cell or an OFF cell
// moves nothing, so it does not extend the render. A delay on the last row
// would otherwise start after the musical end, so song_render extends the
// render by this many rows. A repeated order counts every time it plays.
@(private)
_song_max_note_delay :: proc(song: ^Song) -> int {
	if song == nil {
		return 0
	}
	delay := 0
	for order in song.orders {
		if order < 0 || order >= len(song.patterns) {
			continue
		}
		for row in song.patterns[order].rows {
			for cell in row.cells {
				if cell.note < 0 {
					continue
				}
				if cell.effect.kind == .Note_Delay && cell.effect.value > delay {
					delay = cell.effect.value
				}
			}
		}
	}
	return delay
}

// song_note_count returns the number of note cells played through the orders.
//
// It counts note cells, not OFF cells, and counts a repeated order each time it
// plays.
song_note_count :: proc(song: ^Song) -> int {
	if song == nil {
		return 0
	}
	count := 0
	for order in song.orders {
		if order < 0 || order >= len(song.patterns) {
			continue
		}
		for row in song.patterns[order].rows {
			for cell in row.cells {
				if cell.note >= 0 {
					count += 1
				}
			}
		}
	}
	return count
}

// song_note_frequency returns the frequency in hertz for a MIDI note.
//
// A4 (MIDI note 69) is 440 Hz.
song_note_frequency :: proc(note: int) -> f64 {
	return 440.0 * math.pow(2.0, (f64(note) - 69.0) / 12.0)
}

// song_uses_sf2 reports whether any instrument needs a SoundFont.
//
// A nil song uses no soundfont.
song_uses_sf2 :: proc(song: ^Song) -> bool {
	if song == nil {
		return false
	}
	for instrument in song.instruments {
		if instrument.kind == .Sf2 {
			return true
		}
	}
	return false
}
