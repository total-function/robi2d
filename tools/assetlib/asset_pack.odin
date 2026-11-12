package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

// ASSET_PACK_MAX_ATLAS_SIZE is the largest atlas width or height a pack may ask
// for.
ASSET_PACK_MAX_ATLAS_SIZE :: 16384

// ASSET_PACK_SCHEMA_VERSION is the version pack.json must declare.
ASSET_PACK_SCHEMA_VERSION :: 1

// ASSET_PACK_FILE is the pack manifest name inside a pack root.
ASSET_PACK_FILE :: "pack.json"

// Atlas_Config is the atlas settings from pack.json.
//
// image and descriptor are pack-relative output paths. max_width and
// max_height bound the atlas image. padding is the gap in pixels between packed
// parts.
Atlas_Config :: struct {
	image:      string,
	descriptor: string,
	max_width:  int,
	max_height: int,
	padding:    int,
}

// AUDIO_SCHEMA_VERSION is the version audio.json must declare.
//
// It is separate from ASSET_PACK_SCHEMA_VERSION so the audio source can change
// on its own schedule.
AUDIO_SCHEMA_VERSION :: 1

// Audio_Sfx_Kind names one built-in sound effect from audio.json.
Audio_Sfx_Kind :: enum {
	Click,
	Pickup,
	Hit,
	Explosion,
	Build,
	Error,
}

// Audio_Chord is one music chord.
//
// root is the bass frequency in hertz. notes holds the three triad frequencies
// in hertz. Every value is positive and finite.
Audio_Chord :: struct {
	root:  f64,
	notes: [3]f64,
}

// Audio_Sfx_Spec is one effect entry from audio.json.
//
// path is a pack-relative output path that ends in .wav. kind selects the synth
// recipe.
Audio_Sfx_Spec :: struct {
	path: string,
	kind: Audio_Sfx_Kind,
}

// Audio_Music_Spec is one music entry from audio.json.
//
// path is a pack-relative output path that ends in .ogg. style is a built-in
// music style. bpm is 1 to 1000. bars is 1 to 64. seed is 0 or greater. chords
// holds 1 to 8 progressions in playback order.
Audio_Music_Spec :: struct {
	path:   string,
	style:  string,
	bpm:    int,
	bars:   int,
	seed:   int,
	chords: []Audio_Chord,
}

// Audio_Config is the parsed audio source.
//
// sample_rate is the render rate in hertz, from 8000 to 192000. sfx and music
// hold the entries in source order. A pack without an audio key holds an empty
// config.
Audio_Config :: struct {
	sample_rate: int,
	sfx:         []Audio_Sfx_Spec,
	music:       []Audio_Music_Spec,
}

// Asset_Pack_Source is a loaded source pack.
//
// palette_path is the path written in pack.json. palette holds the parsed
// colors. atlas holds the atlas settings. sheet_paths keeps the sheet paths in
// load order, and sheets holds the parsed documents in the same order.
// audio_path is the audio source path from pack.json, or "" when the pack has no
// audio key. audio holds the parsed audio source. source_dir is the directory
// pack.json was read from. allocator owns every string, slice, sheet, rig, audio
// entry, and the palette; free the pack with asset_pack_destroy.
Asset_Pack_Source :: struct {
	version:      int,
	name:         string,
	palette_path: string,
	palette:      Palette,
	atlas:        Atlas_Config,
	sheet_paths:  []string,
	sheets:       []Vector_Sheet,
	// rig_paths holds the rig source paths from pack.json, in load order.
	rig_paths:    []string,
	// rigs holds the parsed rig sources in the same order as rig_paths.
	rigs:         []Rig_Source,
	// audio_path holds the audio source path from pack.json, or "" when there
	// is no audio key.
	audio_path:   string,
	// audio holds the parsed audio source. All slices are empty when the pack
	// has no audio key.
	audio:        Audio_Config,
	source_dir:   string,
	allocator:    runtime.Allocator,
}

// Asset_Pack_Error names a recoverable pack load failure.
Asset_Pack_Error :: enum {
	None,
	Read_Failed,
	Invalid_JSON,
	Missing_Field,
	Invalid_Field,
	Unsupported_Version,
	Palette_Failed,
	Vector_Failed,
	Duplicate_Sheet,
	Duplicate_Part,
	Duplicate_Output,
	Duplicate_Rig,
	Path_Outside_Root,
	Invalid_Atlas,
	Invalid_Output,
	Invalid_Rig,
	Audio_Failed,
	Allocation_Failed,
}

// asset_pack_error_string returns a short message for a pack error.
asset_pack_error_string :: proc(err: Asset_Pack_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Read_Failed:
		return "pack file read failed"
	case .Invalid_JSON:
		return "pack file is not valid JSON"
	case .Missing_Field:
		return "pack field is missing"
	case .Invalid_Field:
		return "pack field has the wrong type or value"
	case .Unsupported_Version:
		return "unsupported pack schema version"
	case .Palette_Failed:
		return "pack palette could not be loaded"
	case .Vector_Failed:
		return "pack sheet could not be loaded"
	case .Duplicate_Sheet:
		return "sheet name appears more than once"
	case .Duplicate_Part:
		return "part name appears in more than one atlas sheet"
	case .Duplicate_Output:
		return "output path is used by more than one sheet"
	case .Duplicate_Rig:
		return "rig name or output appears more than once"
	case .Path_Outside_Root:
		return "a pack path is absolute or leaves the pack root"
	case .Invalid_Atlas:
		return "atlas settings are invalid"
	case .Invalid_Output:
		return "a sheet output is unusable or collides with an input"
	case .Invalid_Rig:
		return "a rig could not be loaded or is unusable"
	case .Audio_Failed:
		return "the audio source could not be loaded or is unusable"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown pack error"
}

// asset_pack_load reads and validates a source pack.
//
// source_dir holds pack.json, the palette file, every sheet, optional rig files,
// and an optional audio source. Every relative path is resolved against
// source_dir. The call checks that sheet names are unique, that part names are
// unique across atlas sheets, that output paths stay inside the pack root, and
// that the atlas settings are usable. It also loads every rig, checks that rig
// names and outputs are unique, and checks that each rig art path names an atlas
// sheet. Each slot part must exist in that sheet. A rig output must not collide
// with another input or output. A pack with rigs needs an atlas sheet. The call
// does not build an atlas or write a file.
//
// An output sheet must have exactly one part. An output path must not repeat
// across sheets, and it must not equal pack.json, the palette path, the atlas
// image, the atlas descriptor, or any sheet source path. A repeated output is
// .Duplicate_Output. Any other bad output is .Invalid_Output. A repeated rig
// name or output is .Duplicate_Rig. Any other bad rig is .Invalid_Rig.
//
// The optional audio key names a strict JSON audio source at version 1. It is
// parsed after the rigs, so every audio path can be checked against every rig
// path and output. An effect path ends in .wav, a music path ends in .ogg, and
// both stay inside the pack root. A repeated audio path, or one that collides
// with pack.json, the palette, the atlas, a sheet, or a rig, is .Audio_Failed.
// A missing audio file is .Read_Failed. An unsupported audio version is
// .Unsupported_Version.
//
// The report receives every error and warning found. The caller owns the report
// and frees it with report_destroy. Free a successful pack with
// asset_pack_destroy, using the same allocator.
asset_pack_load :: proc(
	source_dir: string,
	allocator := context.allocator,
) -> (
	pack: Asset_Pack_Source,
	report: Report,
	err: Asset_Pack_Error,
) {
	report = report_init(allocator)
	loader := _Asset_Pack_Loader {
		source_dir = source_dir,
		report     = &report,
		allocator  = allocator,
	}

	pack_path, join_err := os.join_path({source_dir, ASSET_PACK_FILE}, context.temp_allocator)
	if join_err != nil {
		_asset_pack_loader_error(
			&loader,
			.Read_Failed,
			source_dir,
			"",
			"cannot build the pack.json path",
		)
		return {}, report, loader.err
	}
	data, read_err := os.read_entire_file(pack_path, allocator)
	if read_err != nil {
		_asset_pack_loader_error(&loader, .Read_Failed, pack_path, "", "cannot read pack.json")
		return {}, report, loader.err
	}
	defer delete(data, allocator)

	pack, err = _asset_pack_parse(data, pack_path, source_dir, &report, allocator)
	return pack, report, err
}

// asset_pack_destroy frees every sheet, path, atlas string, and the palette.
//
// It frees with the allocator stored in the pack, so no argument is needed. The
// allocator argument is a fallback for a zero pack that asset_pack_load did not
// produce.
asset_pack_destroy :: proc(pack: ^Asset_Pack_Source, allocator := context.allocator) {
	if pack == nil {
		return
	}
	used := pack.allocator
	if used.procedure == nil {
		used = allocator
	}
	_asset_pack_free(pack, used)
}

@(private)
_Asset_Pack_Loader :: struct {
	source_dir: string,
	report:     ^Report,
	allocator:  runtime.Allocator,
	err:        Asset_Pack_Error,
}

@(private)
_asset_pack_loader_error :: proc(
	loader: ^_Asset_Pack_Loader,
	kind: Asset_Pack_Error,
	file, field, message: string,
	expected := Report_Value{},
	actual := Report_Value{},
) -> bool {
	if loader.err == .None {
		loader.err = kind
	}
	report_add_error(loader.report, file, field, message, expected, actual)
	return false
}

@(private)
_asset_pack_loader_field :: proc(prefix, member: string) -> string {
	if prefix == "" {
		return member
	}
	return strings.concatenate({prefix, ".", member}, context.temp_allocator)
}

@(private)
_asset_pack_check_fields :: proc(
	loader: ^_Asset_Pack_Loader,
	record: json.Object,
	pack_path, field: string,
	allowed: []string,
) -> bool {
	keys, keys_err := make([]string, len(record), context.temp_allocator)
	if keys_err != nil {
		return _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			field,
			"allocation failed",
		)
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
			return _asset_pack_loader_error(
				loader,
				.Invalid_Field,
				pack_path,
				_asset_pack_loader_field(field, key),
				fmt.tprintf("unknown field %q", key),
				report_value("a documented field"),
				report_value(key),
			)
		}
	}
	return true
}

@(private)
_asset_pack_parse :: proc(
	data: []byte,
	pack_path: string,
	source_dir: string,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	pack: Asset_Pack_Source,
	err: Asset_Pack_Error,
) {
	loader := _Asset_Pack_Loader {
		source_dir = source_dir,
		report     = report,
		allocator  = allocator,
	}
	parsed: Asset_Pack_Source
	defer if err != .None {
		_asset_pack_free(&parsed, allocator)
	}

	if _asset_pack_is_null_root(data) {
		_asset_pack_loader_error(&loader, .Invalid_JSON, pack_path, "", "pack document is null")
		err = loader.err
		return {}, err
	}
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		_asset_pack_loader_error(
			&loader,
			.Invalid_JSON,
			pack_path,
			"",
			"pack document is not valid JSON",
		)
		err = loader.err
		return {}, err
	}
	if !_asset_pack_check_fields(
		&loader,
		json.Object(fields),
		pack_path,
		"",
		[]string{"version", "name", "palette", "atlas", "sheets", "rigs", "audio"},
	) {
		err = loader.err
		return {}, err
	}

	version_value, version_found := fields["version"]
	if !version_found {
		_asset_pack_loader_error(
			&loader,
			.Missing_Field,
			pack_path,
			"version",
			"pack needs version",
		)
		err = loader.err
		return {}, err
	}
	version, version_ok := _asset_pack_json_int(version_value)
	if !version_ok {
		_asset_pack_loader_error(
			&loader,
			.Invalid_Field,
			pack_path,
			"version",
			"version must be an integer",
		)
		err = loader.err
		return {}, err
	}
	if version != ASSET_PACK_SCHEMA_VERSION {
		_asset_pack_loader_error(
			&loader,
			.Unsupported_Version,
			pack_path,
			"version",
			"unsupported pack schema version",
			report_value(fmt.tprintf("%d", ASSET_PACK_SCHEMA_VERSION)),
			report_value(fmt.tprintf("%d", version)),
		)
		err = loader.err
		return {}, err
	}
	parsed.version = version

	name_value, name_found := fields["name"]
	if !name_found {
		_asset_pack_loader_error(&loader, .Missing_Field, pack_path, "name", "pack needs a name")
		err = loader.err
		return {}, err
	}
	name_text, name_ok := _asset_pack_json_string(name_value)
	if !name_ok || name_text == "" {
		_asset_pack_loader_error(
			&loader,
			.Invalid_Field,
			pack_path,
			"name",
			"pack name must be a non-empty string",
		)
		err = loader.err
		return {}, err
	}
	parsed.name, err = _asset_pack_clone(name_text, allocator)
	if err != .None {
		return {}, err
	}

	parsed.source_dir, err = _asset_pack_clone(source_dir, allocator)
	if err != .None {
		return {}, err
	}
	parsed.allocator = allocator

	palette_path_value, palette_found := fields["palette"]
	if !palette_found {
		_asset_pack_loader_error(
			&loader,
			.Missing_Field,
			pack_path,
			"palette",
			"pack needs a palette path",
		)
		err = loader.err
		return {}, err
	}
	palette_path_text, palette_path_ok := _asset_pack_json_string(palette_path_value)
	if !palette_path_ok || palette_path_text == "" {
		_asset_pack_loader_error(
			&loader,
			.Invalid_Field,
			pack_path,
			"palette",
			"palette must be a non-empty string",
		)
		err = loader.err
		return {}, err
	}
	parsed.palette_path, err = _asset_pack_clone(palette_path_text, allocator)
	if err != .None {
		return {}, err
	}
	palette_full_path, palette_path_valid := _asset_pack_resolve(
		&loader,
		pack_path,
		"palette",
		palette_path_text,
	)
	if !palette_path_valid {
		err = loader.err
		return {}, err
	}
	palette_info: Palette_Error_Info
	palette, palette_err := palette_load_file_with_info(
		palette_full_path,
		&palette_info,
		allocator,
	)
	if palette_err != .None {
		message := palette_error_string(palette_err)
		if palette_info.index >= 0 {
			message = fmt.tprintf("%s at color entry %d", message, palette_info.index)
		}
		_asset_pack_loader_error(&loader, .Palette_Failed, palette_full_path, "palette", message)
		err = loader.err
		return {}, err
	}
	parsed.palette = palette

	atlas_value, atlas_found := fields["atlas"]
	if !atlas_found {
		_asset_pack_loader_error(
			&loader,
			.Missing_Field,
			pack_path,
			"atlas",
			"pack needs atlas settings",
		)
		err = loader.err
		return {}, err
	}
	atlas, atlas_ok := _asset_pack_parse_atlas(&loader, pack_path, atlas_value)
	if !atlas_ok {
		err = loader.err
		return {}, err
	}
	parsed.atlas = atlas

	sheets_value, sheets_found := fields["sheets"]
	if !sheets_found {
		_asset_pack_loader_error(
			&loader,
			.Missing_Field,
			pack_path,
			"sheets",
			"pack needs a sheets array",
		)
		err = loader.err
		return {}, err
	}
	sheets_array, sheets_ok := sheets_value.(json.Array)
	if !sheets_ok {
		_asset_pack_loader_error(
			&loader,
			.Invalid_Field,
			pack_path,
			"sheets",
			"sheets must be an array",
		)
		err = loader.err
		return {}, err
	}
	if len(sheets_array) == 0 {
		_asset_pack_loader_error(
			&loader,
			.Invalid_Field,
			pack_path,
			"sheets",
			"pack needs at least one sheet",
		)
		err = loader.err
		return {}, err
	}

	parsed.sheet_paths, err = _asset_pack_parse_sheet_paths(
		&loader,
		pack_path,
		sheets_array,
		allocator,
	)
	if err != .None {
		return {}, err
	}
	parsed.sheets, err = _asset_pack_load_sheets(
		&loader,
		pack_path,
		parsed.sheet_paths,
		&parsed.palette,
		allocator,
	)
	if err != .None {
		return {}, err
	}
	if !_asset_pack_check_sheet_names(&loader, pack_path, parsed.sheets) {
		err = loader.err
		return {}, err
	}
	if !_asset_pack_check_part_names(&loader, pack_path, parsed.sheets) {
		err = loader.err
		return {}, err
	}
	if !_asset_pack_check_outputs(
		&loader,
		pack_path,
		parsed.sheets,
		parsed.palette_path,
		parsed.atlas,
		parsed.sheet_paths,
	) {
		err = loader.err
		return {}, err
	}

	if rigs_value, rigs_found := fields["rigs"]; rigs_found {
		rigs_array, rigs_ok := rigs_value.(json.Array)
		if !rigs_ok {
			_asset_pack_loader_error(
				&loader,
				.Invalid_Field,
				pack_path,
				"rigs",
				"rigs must be an array",
			)
			err = loader.err
			return {}, err
		}
		parsed.rig_paths, err = _asset_pack_parse_rig_paths(
			&loader,
			pack_path,
			rigs_array,
			allocator,
		)
		if err != .None {
			return {}, err
		}
		parsed.rigs, err = _asset_pack_load_rigs(&loader, pack_path, parsed.rig_paths, allocator)
		if err != .None {
			return {}, err
		}
		if len(parsed.rigs) > 0 {
			if !_asset_pack_has_atlas(parsed.sheets) {
				_asset_pack_loader_error(
					&loader,
					.Invalid_Rig,
					pack_path,
					"rigs",
					"a pack with rigs needs an atlas sheet",
				)
				err = loader.err
				return {}, err
			}
			if !_asset_pack_check_rigs(
				&loader,
				pack_path,
				parsed.rigs,
				parsed.rig_paths,
				parsed.sheets,
				parsed.sheet_paths,
				parsed.palette_path,
				parsed.atlas,
			) {
				err = loader.err
				return {}, err
			}
		}
	}

	if audio_field, audio_found := fields["audio"]; audio_found {
		audio_text, audio_ok := _asset_pack_json_string(audio_field)
		if !audio_ok || audio_text == "" {
			_asset_pack_loader_error(
				&loader,
				.Invalid_Field,
				pack_path,
				"audio",
				"audio must be a non-empty path string",
			)
			err = loader.err
			return {}, err
		}
		parsed.audio_path, err = _asset_pack_clone(audio_text, allocator)
		if err != .None {
			return {}, err
		}
		audio_full_path, audio_path_valid := _asset_pack_resolve(
			&loader,
			pack_path,
			"audio",
			audio_text,
		)
		if !audio_path_valid {
			err = loader.err
			return {}, err
		}
		audio_data, audio_read_err := os.read_entire_file(audio_full_path, allocator)
		if audio_read_err != nil {
			_asset_pack_loader_error(
				&loader,
				.Read_Failed,
				audio_full_path,
				"audio",
				"cannot read the audio source file",
			)
			err = loader.err
			return {}, err
		}
		parsed.audio, err = _asset_pack_parse_audio(
			&loader,
			audio_full_path,
			audio_data,
			allocator,
		)
		delete(audio_data, allocator)
		if err != .None {
			return {}, err
		}
		if !_asset_pack_check_audio_collisions(
			&loader,
			pack_path,
			parsed.audio,
			parsed.palette_path,
			parsed.atlas,
			parsed.sheet_paths,
			parsed.sheets,
			parsed.rig_paths,
			parsed.rigs,
		) {
			err = loader.err
			return {}, err
		}
	}

	pack = parsed
	return pack, .None
}

@(private)
_asset_pack_has_atlas :: proc(sheets: []Vector_Sheet) -> bool {
	for sheet in sheets {
		if sheet.output == "" {
			return true
		}
	}
	return false
}

@(private)
_asset_pack_parse_rig_paths :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	rigs: json.Array,
	allocator: runtime.Allocator,
) -> (
	paths: []string,
	err: Asset_Pack_Error,
) {
	result, result_err := make([]string, len(rigs), allocator)
	if result_err != nil {
		_asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"rigs",
			"allocation failed",
		)
		return nil, loader.err
	}
	for element, index in rigs {
		field := _asset_pack_index_field("rigs", index)
		text, text_ok := _asset_pack_json_string(element)
		if !text_ok || text == "" {
			for done in result[:index] {
				delete(done, allocator)
			}
			delete(result, allocator)
			_asset_pack_loader_error(
				loader,
				.Invalid_Field,
				pack_path,
				field,
				"rig path must be a non-empty string",
			)
			return nil, loader.err
		}
		if !vector_path_is_pack_relative(text) {
			for done in result[:index] {
				delete(done, allocator)
			}
			delete(result, allocator)
			_asset_pack_loader_error(
				loader,
				.Path_Outside_Root,
				pack_path,
				field,
				"rig path must be relative and stay inside the pack root",
				report_value("a relative path"),
				report_value(text),
			)
			return nil, loader.err
		}
		cloned, clone_err := _asset_pack_clone(text, allocator)
		if clone_err != .None {
			for done in result[:index] {
				delete(done, allocator)
			}
			delete(result, allocator)
			return nil, clone_err
		}
		result[index] = cloned
	}
	return result, .None
}

@(private)
_asset_pack_load_rigs :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	paths: []string,
	allocator: runtime.Allocator,
) -> (
	rigs: []Rig_Source,
	err: Asset_Pack_Error,
) {
	result, result_err := make([]Rig_Source, len(paths), allocator)
	if result_err != nil {
		_asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"rigs",
			"allocation failed",
		)
		return nil, loader.err
	}
	for path, index in paths {
		full_path, path_valid := _asset_pack_resolve(
			loader,
			pack_path,
			_asset_pack_index_field("rigs", index),
			path,
		)
		if !path_valid {
			_asset_pack_free_rig_prefix(result[:index], allocator)
			delete(result, allocator)
			return nil, loader.err
		}
		data, read_err := os.read_entire_file(full_path, allocator)
		if read_err != nil {
			_asset_pack_free_rig_prefix(result[:index], allocator)
			delete(result, allocator)
			_asset_pack_loader_error(
				loader,
				.Read_Failed,
				full_path,
				_asset_pack_index_field("rigs", index),
				"cannot read the rig file",
			)
			return nil, loader.err
		}
		rig, rig_err := _rig_parse_json_into(data, full_path, loader.report, allocator)
		delete(data, allocator)
		if rig_err != .None {
			_asset_pack_free_rig_prefix(result[:index], allocator)
			delete(result, allocator)
			if loader.err == .None {
				loader.err = .Invalid_Rig
			}
			return nil, loader.err
		}
		result[index] = rig
	}
	return result, .None
}

@(private)
_asset_pack_check_rigs :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	rigs: []Rig_Source,
	rig_paths: []string,
	sheets: []Vector_Sheet,
	sheet_paths: []string,
	palette_path: string,
	atlas: Atlas_Config,
) -> bool {
	names, names_err := make(map[string]bool, len(rigs), loader.allocator)
	if names_err != nil {
		return _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"rigs",
			"allocation failed",
		)
	}
	defer delete(names)
	outputs, outputs_err := make(map[string]bool, len(rigs), loader.allocator)
	if outputs_err != nil {
		return _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"rigs",
			"allocation failed",
		)
	}
	defer delete(outputs)

	for rig, index in rigs {
		field := _asset_pack_index_field("rigs", index)
		if names[rig.name] {
			return _asset_pack_loader_error(
				loader,
				.Duplicate_Rig,
				pack_path,
				_rig_field(field, "name"),
				"rig name appears more than once",
				report_value("a unique rig name"),
				report_value(rig.name),
			)
		}
		names[rig.name] = true
		if outputs[rig.output] {
			return _asset_pack_loader_error(
				loader,
				.Duplicate_Rig,
				pack_path,
				_rig_field(field, "output"),
				"rig output appears more than once",
				report_value("a unique output path"),
				report_value(rig.output),
			)
		}
		outputs[rig.output] = true

		collision := _asset_pack_output_collision(rig.output, palette_path, atlas, sheet_paths)
		if collision == "" {
			for sheet in sheets {
				if sheet.output != "" && rig.output == sheet.output {
					collision = "a sheet output"
					break
				}
			}
		}
		if collision == "" {
			for path in rig_paths {
				// A rig source and its compiled output share one pack-relative
				// name. The source lives in the source pack and the output lives
				// in the built pack, so this is not a collision.
				if path == rig_paths[index] {
					continue
				}
				if rig.output == path {
					collision = "a rig source path"
					break
				}
			}
		}
		if collision != "" {
			return _asset_pack_loader_error(
				loader,
				.Invalid_Rig,
				pack_path,
				_rig_field(field, "output"),
				fmt.tprintf("rig output path collides with %s", collision),
				report_value("a path that is not an input"),
				report_value(rig.output),
			)
		}

		art_index := -1
		for path, sheet_index in sheet_paths {
			if path == rig.art {
				art_index = sheet_index
				break
			}
		}
		if art_index < 0 {
			return _asset_pack_loader_error(
				loader,
				.Invalid_Rig,
				pack_path,
				_rig_field(field, "art"),
				fmt.tprintf("art sheet %q is not in the pack", rig.art),
				report_value("a loaded sheet path"),
				report_value(rig.art),
			)
		}
		art_sheet := sheets[art_index]
		if art_sheet.output != "" {
			return _asset_pack_loader_error(
				loader,
				.Invalid_Rig,
				pack_path,
				_rig_field(field, "art"),
				fmt.tprintf(
					"art sheet %q writes its own image, so it has no atlas tiles",
					rig.art,
				),
				report_value("an atlas sheet"),
				report_value(rig.art),
			)
		}
		parts, parts_err := make(map[string]bool, len(art_sheet.parts), loader.allocator)
		if parts_err != nil {
			return _asset_pack_loader_error(
				loader,
				.Allocation_Failed,
				pack_path,
				field,
				"allocation failed",
			)
		}
		for part in art_sheet.parts {
			parts[part.name] = true
		}
		for slot, slot_index in rig.slots {
			if !parts[slot.part] {
				delete(parts)
				return _asset_pack_loader_error(
					loader,
					.Invalid_Rig,
					pack_path,
					_rig_field(_rig_field(field, _rig_index_field("slots", slot_index)), "part"),
					fmt.tprintf("slot part %q is not in the art sheet", slot.part),
					report_value("a part in the art sheet"),
					report_value(slot.part),
				)
			}
		}
		delete(parts)
	}
	return true
}

@(private)
_asset_pack_free_rig_prefix :: proc(rigs: []Rig_Source, allocator: runtime.Allocator) {
	for &rig in rigs {
		rig_source_destroy(&rig, allocator)
	}
}

@(private)
_asset_pack_parse_audio :: proc(
	loader: ^_Asset_Pack_Loader,
	file: string,
	data: []byte,
	allocator: runtime.Allocator,
) -> (
	config: Audio_Config,
	err: Asset_Pack_Error,
) {
	parsed: Audio_Config
	defer if err != .None {
		_asset_pack_audio_destroy(&parsed, allocator)
	}

	if _asset_pack_is_null_root(data) {
		_asset_pack_audio_fail(loader, file, "", "audio document is null")
		return {}, loader.err
	}
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		_asset_pack_audio_fail(loader, file, "", "audio document is not valid JSON")
		return {}, loader.err
	}
	if duplicate, duplicate_found := _rig_json_duplicate_key(data, allocator); duplicate_found {
		_asset_pack_audio_fail(
			loader,
			file,
			duplicate,
			fmt.tprintf("key %q appears more than once", duplicate),
		)
		delete(duplicate, allocator)
		return {}, loader.err
	}
	if !_asset_pack_audio_check_fields(
		loader,
		json.Object(fields),
		file,
		"",
		[]string{"version", "sample_rate", "sfx", "music"},
	) {
		return {}, loader.err
	}

	version_value, version_found := fields["version"]
	if !version_found {
		_asset_pack_audio_fail(loader, file, "version", "audio source needs a version")
		return {}, loader.err
	}
	version, version_ok := _asset_pack_json_int(version_value)
	if !version_ok {
		_asset_pack_audio_fail(loader, file, "version", "version must be an integer")
		return {}, loader.err
	}
	if version != AUDIO_SCHEMA_VERSION {
		_asset_pack_loader_error(
			loader,
			.Unsupported_Version,
			file,
			"version",
			"unsupported audio source version",
			report_value(fmt.tprintf("%d", AUDIO_SCHEMA_VERSION)),
			report_value(fmt.tprintf("%d", version)),
		)
		return {}, loader.err
	}

	sample_rate_value, sample_rate_found := fields["sample_rate"]
	if !sample_rate_found {
		_asset_pack_audio_fail(loader, file, "sample_rate", "audio source needs a sample rate")
		return {}, loader.err
	}
	sample_rate, sample_rate_ok := _asset_pack_json_int(sample_rate_value)
	if !sample_rate_ok || sample_rate < 8000 || sample_rate > 192000 {
		_asset_pack_audio_fail(
			loader,
			file,
			"sample_rate",
			"sample_rate must be an integer from 8000 to 192000",
			report_value("8000 to 192000"),
			report_value(fmt.tprintf("%v", sample_rate_value)),
		)
		return {}, loader.err
	}
	parsed.sample_rate = sample_rate

	if sfx_value, sfx_found := fields["sfx"]; sfx_found {
		sfx_ok: bool
		parsed.sfx, sfx_ok = _asset_pack_parse_audio_sfx(loader, file, sfx_value, allocator)
		if !sfx_ok {
			return {}, loader.err
		}
	}
	if music_value, music_found := fields["music"]; music_found {
		music_ok: bool
		parsed.music, music_ok = _asset_pack_parse_audio_music(
			loader,
			file,
			music_value,
			allocator,
		)
		if !music_ok {
			return {}, loader.err
		}
	}
	if !_asset_pack_check_audio_paths_unique(loader, file, parsed) {
		return {}, loader.err
	}

	config = parsed
	return config, .None
}

@(private)
_asset_pack_parse_audio_sfx :: proc(
	loader: ^_Asset_Pack_Loader,
	file: string,
	value: json.Value,
	allocator: runtime.Allocator,
) -> (
	specs: []Audio_Sfx_Spec,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _asset_pack_audio_fail(loader, file, "sfx", "sfx must be an array")
	}
	result, result_err := make([]Audio_Sfx_Spec, len(array), allocator)
	if result_err != nil {
		return nil, _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			file,
			"sfx",
			"allocation failed",
		)
	}
	defer if !ok {
		_asset_pack_audio_free_sfx(result, allocator)
		delete(result, allocator)
	}

	for element, index in array {
		field := _asset_pack_index_field("sfx", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			return nil, _asset_pack_audio_fail(loader, file, field, "sfx entry must be an object")
		}
		if !_asset_pack_audio_check_fields(loader, record, file, field, []string{"path", "kind"}) {
			return nil, false
		}
		path, path_ok := _asset_pack_parse_audio_path(
			loader,
			record,
			file,
			field,
			".wav",
			allocator,
		)
		if !path_ok {
			return nil, false
		}
		kind_value, kind_found := record["kind"]
		if !kind_found {
			delete(path, allocator)
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, "kind"),
				"kind is missing",
			)
		}
		kind_text, kind_text_ok := _asset_pack_json_string(kind_value)
		if !kind_text_ok {
			delete(path, allocator)
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, "kind"),
				"kind must be a string",
			)
		}
		kind, kind_known := audio_sfx_kind_from_string(kind_text)
		if !kind_known {
			delete(path, allocator)
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, "kind"),
				"kind must be one of click, pickup, hit, explosion, build, error",
				report_value("a known kind"),
				report_value(kind_text),
			)
		}
		result[index] = Audio_Sfx_Spec {
			path = path,
			kind = kind,
		}
	}

	ok = true
	return result, true
}

@(private)
_asset_pack_parse_audio_music :: proc(
	loader: ^_Asset_Pack_Loader,
	file: string,
	value: json.Value,
	allocator: runtime.Allocator,
) -> (
	specs: []Audio_Music_Spec,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _asset_pack_audio_fail(loader, file, "music", "music must be an array")
	}
	result, result_err := make([]Audio_Music_Spec, len(array), allocator)
	if result_err != nil {
		return nil, _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			file,
			"music",
			"allocation failed",
		)
	}
	defer if !ok {
		_asset_pack_audio_free_music(result, allocator)
		delete(result, allocator)
	}

	for element, index in array {
		field := _asset_pack_index_field("music", index)
		record, record_ok := element.(json.Object)
		if !record_ok {
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				field,
				"music entry must be an object",
			)
		}
		if !_asset_pack_audio_check_fields(
			loader,
			record,
			file,
			field,
			[]string{"path", "style", "bpm", "bars", "seed", "chords"},
		) {
			return nil, false
		}
		spec: Audio_Music_Spec
		entry_ok := false
		spec.path, entry_ok = _asset_pack_parse_audio_path(
			loader,
			record,
			file,
			field,
			".ogg",
			allocator,
		)
		if !entry_ok {
			return nil, false
		}
		spec.style, entry_ok = _asset_pack_parse_audio_style(
			loader,
			record,
			file,
			field,
			allocator,
		)
		if !entry_ok {
			delete(spec.path, allocator)
			return nil, false
		}
		spec.bpm, entry_ok = _asset_pack_audio_int_field(loader, record, file, field, "bpm")
		if !entry_ok {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, false
		}
		if spec.bpm < 1 || spec.bpm > 1000 {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, "bpm"),
				"bpm must be an integer from 1 to 1000",
				report_value("1 to 1000"),
				report_value(fmt.tprintf("%d", spec.bpm)),
			)
		}
		spec.bars, entry_ok = _asset_pack_audio_int_field(loader, record, file, field, "bars")
		if !entry_ok {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, false
		}
		if spec.bars < 1 || spec.bars > 64 {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, "bars"),
				"bars must be an integer from 1 to 64",
				report_value("1 to 64"),
				report_value(fmt.tprintf("%d", spec.bars)),
			)
		}
		spec.seed, entry_ok = _asset_pack_audio_int_field(loader, record, file, field, "seed")
		if !entry_ok {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, false
		}
		if spec.seed < 0 {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, "seed"),
				"seed must be an integer of 0 or greater",
				report_value("0 or greater"),
				report_value(fmt.tprintf("%d", spec.seed)),
			)
		}
		chords_value, chords_found := record["chords"]
		if !chords_found {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, "chords"),
				"chords is missing",
			)
		}
		spec.chords, entry_ok = _asset_pack_parse_audio_chords(
			loader,
			file,
			chords_value,
			_asset_pack_loader_field(field, "chords"),
			allocator,
		)
		if !entry_ok {
			_asset_pack_audio_destroy_music(&spec, allocator)
			return nil, false
		}
		result[index] = spec
	}

	ok = true
	return result, true
}

@(private)
_asset_pack_parse_audio_chords :: proc(
	loader: ^_Asset_Pack_Loader,
	file: string,
	value: json.Value,
	field: string,
	allocator: runtime.Allocator,
) -> (
	chords: []Audio_Chord,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		return nil, _asset_pack_audio_fail(loader, file, field, "chords must be an array")
	}
	if len(array) < 1 || len(array) > 8 {
		return nil, _asset_pack_audio_fail(
			loader,
			file,
			field,
			"chords must hold 1 to 8 progressions",
			report_value("1 to 8 progressions"),
			report_value(fmt.tprintf("%d progressions", len(array))),
		)
	}
	result, result_err := make([]Audio_Chord, len(array), allocator)
	if result_err != nil {
		return nil, _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			file,
			field,
			"allocation failed",
		)
	}
	defer if !ok {
		delete(result, allocator)
	}

	for element, index in array {
		chord_field := _asset_pack_index_field(field, index)
		pair, pair_ok := element.(json.Array)
		if !pair_ok || len(pair) != 2 {
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				chord_field,
				"chord must hold a root and three notes",
			)
		}
		root, root_ok := _asset_pack_audio_json_float(pair[0])
		if !root_ok || root <= 0 {
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				chord_field,
				"chord root must be a finite positive frequency",
			)
		}
		notes_value, notes_ok := pair[1].(json.Array)
		if !notes_ok || len(notes_value) != 3 {
			return nil, _asset_pack_audio_fail(
				loader,
				file,
				chord_field,
				"chord notes must hold exactly three frequencies",
			)
		}
		chord := Audio_Chord {
			root = root,
		}
		for note_value, note_index in notes_value {
			note, note_ok := _asset_pack_audio_json_float(note_value)
			if !note_ok || note <= 0 {
				return nil, _asset_pack_audio_fail(
					loader,
					file,
					chord_field,
					"chord notes must be finite positive frequencies",
				)
			}
			chord.notes[note_index] = note
		}
		result[index] = chord
	}

	ok = true
	return result, true
}

@(private)
_asset_pack_parse_audio_path :: proc(
	loader: ^_Asset_Pack_Loader,
	record: json.Object,
	file, prefix, suffix: string,
	allocator: runtime.Allocator,
) -> (
	path: string,
	ok: bool,
) {
	field := _asset_pack_loader_field(prefix, "path")
	value, found := record["path"]
	if !found {
		return "", _asset_pack_audio_fail(loader, file, field, "path is missing")
	}
	text, text_ok := _asset_pack_json_string(value)
	if !text_ok || text == "" {
		return "", _asset_pack_audio_fail(loader, file, field, "path must be a non-empty string")
	}
	if !vector_path_is_pack_relative(text) {
		return "", _asset_pack_audio_fail(
			loader,
			file,
			field,
			"path must be relative and stay inside the pack root",
			report_value("a relative path"),
			report_value(text),
		)
	}
	if !strings.has_suffix(text, suffix) {
		return "", _asset_pack_audio_fail(
			loader,
			file,
			field,
			fmt.tprintf("path must end in %s", suffix),
			report_value(suffix),
			report_value(text),
		)
	}
	cloned, clone_err := strings.clone(text, allocator)
	if clone_err != nil {
		_asset_pack_loader_error(loader, .Allocation_Failed, file, field, "allocation failed")
		return "", false
	}
	return cloned, true
}

@(private)
_asset_pack_parse_audio_style :: proc(
	loader: ^_Asset_Pack_Loader,
	record: json.Object,
	file, prefix: string,
	allocator: runtime.Allocator,
) -> (
	style: string,
	ok: bool,
) {
	field := _asset_pack_loader_field(prefix, "style")
	value, found := record["style"]
	if !found {
		return "", _asset_pack_audio_fail(loader, file, field, "style is missing")
	}
	text, text_ok := _asset_pack_json_string(value)
	if !text_ok || text == "" {
		return "", _asset_pack_audio_fail(loader, file, field, "style must be a non-empty string")
	}
	if !audio_style_is_known(text) {
		return "", _asset_pack_audio_fail(
			loader,
			file,
			field,
			"style must be ambient, pluck, pastoral, march, drive, rock, or chip",
			report_value("a known style"),
			report_value(text),
		)
	}
	cloned, clone_err := strings.clone(text, allocator)
	if clone_err != nil {
		_asset_pack_loader_error(loader, .Allocation_Failed, file, field, "allocation failed")
		return "", false
	}
	return cloned, true
}

@(private)
_asset_pack_audio_int_field :: proc(
	loader: ^_Asset_Pack_Loader,
	record: json.Object,
	file, prefix, member: string,
) -> (
	value: int,
	ok: bool,
) {
	field := _asset_pack_loader_field(prefix, member)
	raw, found := record[member]
	if !found {
		return 0, _asset_pack_audio_fail(loader, file, field, fmt.tprintf("%s is missing", member))
	}
	number, number_ok := _asset_pack_json_int(raw)
	if !number_ok {
		return 0, _asset_pack_audio_fail(
			loader,
			file,
			field,
			fmt.tprintf("%s must be an integer", member),
		)
	}
	return number, true
}

@(private)
_asset_pack_audio_json_float :: proc(value: json.Value) -> (result: f64, ok: bool) {
	switch variant in value {
	case json.Integer:
		return f64(variant), true
	case json.Float:
		number := f64(variant)
		if !_geom_is_finite(number) {
			return 0, false
		}
		return number, true
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	return 0, false
}

@(private)
_asset_pack_audio_check_fields :: proc(
	loader: ^_Asset_Pack_Loader,
	record: json.Object,
	file, field: string,
	allowed: []string,
) -> bool {
	keys, keys_err := make([]string, len(record), context.temp_allocator)
	if keys_err != nil {
		return _asset_pack_audio_fail(loader, file, field, "allocation failed")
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
			return _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(field, key),
				fmt.tprintf("unknown field %q", key),
				report_value("a documented field"),
				report_value(key),
			)
		}
	}
	return true
}

@(private)
_asset_pack_audio_fail :: proc(
	loader: ^_Asset_Pack_Loader,
	file, field, message: string,
	expected := Report_Value{},
	actual := Report_Value{},
) -> bool {
	return _asset_pack_loader_error(loader, .Audio_Failed, file, field, message, expected, actual)
}

@(private)
_asset_pack_check_audio_paths_unique :: proc(
	loader: ^_Asset_Pack_Loader,
	file: string,
	config: Audio_Config,
) -> bool {
	owners, owners_err := make(
		map[string]bool,
		len(config.sfx) + len(config.music),
		loader.allocator,
	)
	if owners_err != nil {
		return _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			file,
			"audio",
			"allocation failed",
		)
	}
	defer delete(owners)
	for spec, index in config.sfx {
		if owners[spec.path] {
			return _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(_asset_pack_index_field("sfx", index), "path"),
				"audio path appears more than once",
				report_value("a unique audio path"),
				report_value(spec.path),
			)
		}
		owners[spec.path] = true
	}
	for spec, index in config.music {
		if owners[spec.path] {
			return _asset_pack_audio_fail(
				loader,
				file,
				_asset_pack_loader_field(_asset_pack_index_field("music", index), "path"),
				"audio path appears more than once",
				report_value("a unique audio path"),
				report_value(spec.path),
			)
		}
		owners[spec.path] = true
	}
	return true
}

@(private)
_asset_pack_check_audio_collisions :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	config: Audio_Config,
	palette_path: string,
	atlas: Atlas_Config,
	sheet_paths: []string,
	sheets: []Vector_Sheet,
	rig_paths: []string,
	rigs: []Rig_Source,
) -> bool {
	for spec, index in config.sfx {
		field := _asset_pack_loader_field(_asset_pack_index_field("sfx", index), "path")
		collision := _asset_pack_audio_collision(
			spec.path,
			palette_path,
			atlas,
			sheet_paths,
			sheets,
			rig_paths,
			rigs,
		)
		if collision != "" {
			return _asset_pack_audio_fail(
				loader,
				pack_path,
				field,
				fmt.tprintf("audio path collides with %s", collision),
				report_value("a path that is not an input or another output"),
				report_value(spec.path),
			)
		}
	}
	for spec, index in config.music {
		field := _asset_pack_loader_field(_asset_pack_index_field("music", index), "path")
		collision := _asset_pack_audio_collision(
			spec.path,
			palette_path,
			atlas,
			sheet_paths,
			sheets,
			rig_paths,
			rigs,
		)
		if collision != "" {
			return _asset_pack_audio_fail(
				loader,
				pack_path,
				field,
				fmt.tprintf("audio path collides with %s", collision),
				report_value("a path that is not an input or another output"),
				report_value(spec.path),
			)
		}
	}
	return true
}

@(private)
_asset_pack_audio_collision :: proc(
	path, palette_path: string,
	atlas: Atlas_Config,
	sheet_paths: []string,
	sheets: []Vector_Sheet,
	rig_paths: []string,
	rigs: []Rig_Source,
) -> string {
	collision := _asset_pack_output_collision(path, palette_path, atlas, sheet_paths)
	if collision != "" {
		return collision
	}
	for sheet in sheets {
		if sheet.output != "" && path == sheet.output {
			return "a sheet output"
		}
	}
	for source in rig_paths {
		if path == source {
			return "a rig source path"
		}
	}
	for rig in rigs {
		if path == rig.output {
			return "a rig output"
		}
	}
	return ""
}

@(private)
_asset_pack_audio_free_sfx :: proc(specs: []Audio_Sfx_Spec, allocator: runtime.Allocator) {
	for spec in specs {
		delete(spec.path, allocator)
	}
}

@(private)
_asset_pack_audio_free_music :: proc(specs: []Audio_Music_Spec, allocator: runtime.Allocator) {
	for spec in specs {
		delete(spec.path, allocator)
		delete(spec.style, allocator)
		delete(spec.chords, allocator)
	}
}

@(private)
_asset_pack_audio_destroy_music :: proc(spec: ^Audio_Music_Spec, allocator: runtime.Allocator) {
	if spec == nil {
		return
	}
	delete(spec.path, allocator)
	delete(spec.style, allocator)
	delete(spec.chords, allocator)
	spec^ = {}
}

@(private)
_asset_pack_audio_destroy :: proc(config: ^Audio_Config, allocator: runtime.Allocator) {
	if config == nil {
		return
	}
	_asset_pack_audio_free_sfx(config.sfx, allocator)
	delete(config.sfx, allocator)
	_asset_pack_audio_free_music(config.music, allocator)
	delete(config.music, allocator)
	config^ = {}
}

@(private)
_asset_pack_parse_atlas :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	value: json.Value,
) -> (
	Atlas_Config,
	bool,
) {
	result: Atlas_Config
	ok: bool
	defer if !ok {
		_asset_pack_atlas_destroy(&result, loader.allocator)
	}
	record, record_ok := value.(json.Object)
	if !record_ok {
		_asset_pack_loader_error(
			loader,
			.Invalid_Atlas,
			pack_path,
			"atlas",
			"atlas must be an object",
		)
		return {}, false
	}
	if !_asset_pack_check_fields(
		loader,
		record,
		pack_path,
		"atlas",
		[]string{"image", "descriptor", "max_width", "max_height", "padding"},
	) {
		return {}, false
	}

	image_value, image_found := record["image"]
	if !image_found {
		_asset_pack_loader_error(
			loader,
			.Missing_Field,
			pack_path,
			"atlas.image",
			"atlas needs an image path",
		)
		return {}, false
	}
	image_text, image_ok := _asset_pack_json_string(image_value)
	if !image_ok || image_text == "" {
		_asset_pack_loader_error(
			loader,
			.Invalid_Atlas,
			pack_path,
			"atlas.image",
			"atlas image must be a non-empty path string",
			report_value("a relative path"),
			report_value(image_text),
		)
		return {}, false
	}
	if !vector_path_is_pack_relative(image_text) {
		_asset_pack_loader_error(
			loader,
			.Path_Outside_Root,
			pack_path,
			"atlas.image",
			"atlas image must be relative and stay inside the pack root",
			report_value("a relative path"),
			report_value(image_text),
		)
		return {}, false
	}
	cloned_image, image_clone_err := _asset_pack_clone(image_text, loader.allocator)
	if image_clone_err != .None {
		_asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"atlas.image",
			"allocation failed",
		)
		return {}, false
	}
	result.image = cloned_image

	descriptor_value, descriptor_found := record["descriptor"]
	if !descriptor_found {
		_asset_pack_loader_error(
			loader,
			.Missing_Field,
			pack_path,
			"atlas.descriptor",
			"atlas needs a descriptor path",
		)
		return {}, false
	}
	descriptor_text, descriptor_ok := _asset_pack_json_string(descriptor_value)
	if !descriptor_ok || descriptor_text == "" {
		_asset_pack_loader_error(
			loader,
			.Invalid_Atlas,
			pack_path,
			"atlas.descriptor",
			"atlas descriptor must be a non-empty path string",
			report_value("a relative path"),
			report_value(descriptor_text),
		)
		return {}, false
	}
	if !vector_path_is_pack_relative(descriptor_text) {
		_asset_pack_loader_error(
			loader,
			.Path_Outside_Root,
			pack_path,
			"atlas.descriptor",
			"atlas descriptor must be relative and stay inside the pack root",
			report_value("a relative path"),
			report_value(descriptor_text),
		)
		return {}, false
	}
	cloned_descriptor, descriptor_clone_err := _asset_pack_clone(descriptor_text, loader.allocator)
	if descriptor_clone_err != .None {
		_asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"atlas.descriptor",
			"allocation failed",
		)
		return {}, false
	}
	result.descriptor = cloned_descriptor

	max_width, max_width_ok := _asset_pack_member_int(
		loader,
		record,
		pack_path,
		"atlas",
		"max_width",
	)
	if !max_width_ok {
		return {}, false
	}
	if max_width < 1 || max_width > ASSET_PACK_MAX_ATLAS_SIZE {
		_asset_pack_loader_error(
			loader,
			.Invalid_Atlas,
			pack_path,
			"atlas.max_width",
			"atlas max_width must be an integer from 1 to the atlas limit",
			report_value(fmt.tprintf("1 to %d", ASSET_PACK_MAX_ATLAS_SIZE)),
		)
		return {}, false
	}
	result.max_width = max_width

	max_height, max_height_ok := _asset_pack_member_int(
		loader,
		record,
		pack_path,
		"atlas",
		"max_height",
	)
	if !max_height_ok {
		return {}, false
	}
	if max_height < 1 || max_height > ASSET_PACK_MAX_ATLAS_SIZE {
		_asset_pack_loader_error(
			loader,
			.Invalid_Atlas,
			pack_path,
			"atlas.max_height",
			"atlas max_height must be an integer from 1 to the atlas limit",
			report_value(fmt.tprintf("1 to %d", ASSET_PACK_MAX_ATLAS_SIZE)),
		)
		return {}, false
	}
	result.max_height = max_height

	padding, padding_ok := _asset_pack_member_int(loader, record, pack_path, "atlas", "padding")
	if !padding_ok {
		return {}, false
	}
	if padding < 0 {
		_asset_pack_loader_error(
			loader,
			.Invalid_Atlas,
			pack_path,
			"atlas.padding",
			"atlas padding must be a non-negative integer",
		)
		return {}, false
	}
	result.padding = padding
	if padding > ASSET_PACK_MAX_ATLAS_SIZE || padding * 2 >= min(max_width, max_height) {
		_asset_pack_loader_error(
			loader,
			.Invalid_Atlas,
			pack_path,
			"atlas.padding",
			"atlas padding is too large for the atlas size",
			report_value("less than half the shorter side"),
		)
		return {}, false
	}

	ok = true
	return result, true
}

@(private)
_asset_pack_parse_sheet_paths :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	sheets: json.Array,
	allocator: runtime.Allocator,
) -> (
	paths: []string,
	err: Asset_Pack_Error,
) {
	result, result_err := make([]string, len(sheets), allocator)
	if result_err != nil {
		_asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"sheets",
			"allocation failed",
		)
		return nil, loader.err
	}
	for element, index in sheets {
		field := _asset_pack_index_field("sheets", index)
		text, text_ok := _asset_pack_json_string(element)
		if !text_ok || text == "" {
			for done in result[:index] {
				delete(done, allocator)
			}
			delete(result, allocator)
			_asset_pack_loader_error(
				loader,
				.Invalid_Field,
				pack_path,
				field,
				"sheet path must be a non-empty string",
			)
			return nil, loader.err
		}
		if !vector_path_is_pack_relative(text) {
			for done in result[:index] {
				delete(done, allocator)
			}
			delete(result, allocator)
			_asset_pack_loader_error(
				loader,
				.Path_Outside_Root,
				pack_path,
				field,
				"sheet path must be relative and stay inside the pack root",
				report_value("a relative path"),
				report_value(text),
			)
			return nil, loader.err
		}
		cloned, clone_err := _asset_pack_clone(text, allocator)
		if clone_err != .None {
			for done in result[:index] {
				delete(done, allocator)
			}
			delete(result, allocator)
			return nil, clone_err
		}
		result[index] = cloned
	}
	return result, .None
}

@(private)
_asset_pack_load_sheets :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	paths: []string,
	palette: ^Palette,
	allocator: runtime.Allocator,
) -> (
	sheets: []Vector_Sheet,
	err: Asset_Pack_Error,
) {
	result, result_err := make([]Vector_Sheet, len(paths), allocator)
	if result_err != nil {
		_asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"sheets",
			"allocation failed",
		)
		return nil, loader.err
	}
	for path, index in paths {
		full_path, path_valid := _asset_pack_resolve(
			loader,
			pack_path,
			_asset_pack_index_field("sheets", index),
			path,
		)
		if !path_valid {
			_asset_pack_free_sheet_prefix(result[:index], allocator)
			delete(result, allocator)
			return nil, loader.err
		}
		data, read_err := os.read_entire_file(full_path, allocator)
		if read_err != nil {
			_asset_pack_free_sheet_prefix(result[:index], allocator)
			delete(result, allocator)
			_asset_pack_loader_error(
				loader,
				.Read_Failed,
				full_path,
				_asset_pack_index_field("sheets", index),
				"cannot read the sheet file",
			)
			return nil, loader.err
		}
		sheet, sheet_err := _vector_parse_json_into(
			data,
			palette,
			full_path,
			loader.report,
			allocator,
		)
		delete(data, allocator)
		if sheet_err != .None {
			_asset_pack_free_sheet_prefix(result[:index], allocator)
			delete(result, allocator)
			if loader.err == .None {
				loader.err = .Vector_Failed
			}
			return nil, loader.err
		}
		result[index] = sheet
	}
	return result, .None
}

@(private)
_asset_pack_check_sheet_names :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	sheets: []Vector_Sheet,
) -> bool {
	names, names_err := make(map[string]bool, len(sheets), loader.allocator)
	if names_err != nil {
		return _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"sheets",
			"allocation failed",
		)
	}
	defer delete(names)
	for sheet in sheets {
		if names[sheet.name] {
			return _asset_pack_loader_error(
				loader,
				.Duplicate_Sheet,
				pack_path,
				"sheets",
				"sheet name appears more than once",
				report_value("a unique sheet name"),
				report_value(sheet.name),
			)
		}
		names[sheet.name] = true
	}
	return true
}

@(private)
_asset_pack_check_part_names :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	sheets: []Vector_Sheet,
) -> bool {
	owners, owners_err := make(map[string]string, 16, loader.allocator)
	if owners_err != nil {
		return _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"sheets",
			"allocation failed",
		)
	}
	defer delete(owners)
	for sheet in sheets {
		// A sheet with an output renders its own image, so its part names do
		// not compete with the atlas.
		if sheet.output != "" {
			continue
		}
		for part in sheet.parts {
			if other, found := owners[part.name]; found {
				return _asset_pack_loader_error(
					loader,
					.Duplicate_Part,
					pack_path,
					"sheets",
					fmt.tprintf("part name %q appears in more than one atlas sheet", part.name),
					report_value("a unique part name"),
					report_value(fmt.tprintf("%s and %s", other, sheet.name)),
				)
			}
			owners[part.name] = sheet.name
		}
	}
	return true
}

@(private)
_asset_pack_check_outputs :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path: string,
	sheets: []Vector_Sheet,
	palette_path: string,
	atlas: Atlas_Config,
	sheet_paths: []string,
) -> bool {
	owners, owners_err := make(map[string]string, len(sheets), loader.allocator)
	if owners_err != nil {
		return _asset_pack_loader_error(
			loader,
			.Allocation_Failed,
			pack_path,
			"sheets",
			"allocation failed",
		)
	}
	defer delete(owners)
	for sheet, index in sheets {
		if sheet.output == "" {
			continue
		}
		field := _asset_pack_loader_field(_asset_pack_index_field("sheets", index), "output")
		if len(sheet.parts) != 1 {
			return _asset_pack_loader_error(
				loader,
				.Invalid_Output,
				pack_path,
				field,
				"an output sheet must have exactly one part",
				report_value("one part"),
				report_value(fmt.tprintf("%d parts", len(sheet.parts))),
			)
		}
		if other, found := owners[sheet.output]; found {
			return _asset_pack_loader_error(
				loader,
				.Duplicate_Output,
				pack_path,
				field,
				"output path is used by more than one sheet",
				report_value("a unique output path"),
				report_value(fmt.tprintf("%s and %s", other, sheet.name)),
			)
		}
		owners[sheet.output] = sheet.name
		collision := _asset_pack_output_collision(sheet.output, palette_path, atlas, sheet_paths)
		if collision != "" {
			return _asset_pack_loader_error(
				loader,
				.Invalid_Output,
				pack_path,
				field,
				fmt.tprintf("output path collides with %s", collision),
				report_value("a path that is not an input"),
				report_value(sheet.output),
			)
		}
	}
	return true
}

@(private)
_asset_pack_output_collision :: proc(
	output, palette_path: string,
	atlas: Atlas_Config,
	sheet_paths: []string,
) -> string {
	if output == ASSET_PACK_FILE {
		return ASSET_PACK_FILE
	}
	if output == palette_path {
		return "the palette file"
	}
	if output == atlas.image {
		return "the atlas image"
	}
	if output == atlas.descriptor {
		return "the atlas descriptor"
	}
	for path in sheet_paths {
		if output == path {
			return "a sheet source path"
		}
	}
	return ""
}

@(private)
_asset_pack_resolve :: proc(
	loader: ^_Asset_Pack_Loader,
	pack_path, field, relative: string,
) -> (
	full_path: string,
	ok: bool,
) {
	if !vector_path_is_pack_relative(relative) {
		_asset_pack_loader_error(
			loader,
			.Path_Outside_Root,
			pack_path,
			field,
			"path must be relative and stay inside the pack root",
			report_value("a relative path"),
			report_value(relative),
		)
		return "", false
	}
	joined, join_err := os.join_path({loader.source_dir, relative}, context.temp_allocator)
	if join_err != nil {
		_asset_pack_loader_error(loader, .Read_Failed, pack_path, field, "cannot build the path")
		return "", false
	}
	return joined, true
}

@(private)
_asset_pack_member_int :: proc(
	loader: ^_Asset_Pack_Loader,
	record: json.Object,
	pack_path, prefix, member: string,
) -> (
	value: int,
	ok: bool,
) {
	member_value, member_found := record[member]
	if !member_found {
		_asset_pack_loader_error(
			loader,
			.Missing_Field,
			pack_path,
			_asset_pack_loader_field(prefix, member),
			"atlas field is missing",
		)
		return 0, false
	}
	number, number_ok := _asset_pack_json_int(member_value)
	if !number_ok {
		_asset_pack_loader_error(
			loader,
			.Invalid_Field,
			pack_path,
			_asset_pack_loader_field(prefix, member),
			"atlas field must be an integer",
		)
		return 0, false
	}
	return number, true
}

@(private)
_asset_pack_json_int :: proc(value: json.Value) -> (result: int, ok: bool) {
	switch variant in value {
	case json.Integer:
		if variant < i64(min(int)) || variant > i64(max(int)) {
			return 0, false
		}
		return int(variant), true
	case json.Float:
		if !_geom_is_finite(f64(variant)) {
			return 0, false
		}
		integral, fraction := math.modf(f64(variant))
		if fraction != 0 || integral < f64(min(int)) || integral > f64(max(int)) {
			return 0, false
		}
		return int(integral), true
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	return 0, false
}

@(private)
_asset_pack_json_string :: proc(value: json.Value) -> (result: string, ok: bool) {
	text, text_ok := value.(json.String)
	if !text_ok {
		return "", false
	}
	return string(text), true
}

@(private)
_asset_pack_clone :: proc(
	text: string,
	allocator: runtime.Allocator,
) -> (
	cloned: string,
	err: Asset_Pack_Error,
) {
	result, clone_err := strings.clone(text, allocator)
	if clone_err != nil {
		return "", .Allocation_Failed
	}
	return result, .None
}

@(private)
_asset_pack_free_sheet_prefix :: proc(sheets: []Vector_Sheet, allocator: runtime.Allocator) {
	for &sheet in sheets {
		vector_sheet_destroy(&sheet, allocator)
	}
}

@(private)
_asset_pack_free :: proc(pack: ^Asset_Pack_Source, allocator: runtime.Allocator) {
	if pack == nil {
		return
	}
	_asset_pack_free_sheet_prefix(pack.sheets, allocator)
	delete(pack.sheets, allocator)
	for path in pack.sheet_paths {
		delete(path, allocator)
	}
	delete(pack.sheet_paths, allocator)
	_asset_pack_free_rig_prefix(pack.rigs, allocator)
	delete(pack.rigs, allocator)
	for path in pack.rig_paths {
		delete(path, allocator)
	}
	delete(pack.rig_paths, allocator)
	_asset_pack_audio_destroy(&pack.audio, allocator)
	delete(pack.audio_path, allocator)
	_asset_pack_atlas_destroy(&pack.atlas, allocator)
	palette_destroy(&pack.palette)
	delete(pack.name, allocator)
	delete(pack.palette_path, allocator)
	delete(pack.source_dir, allocator)
	pack^ = {}
}

@(private)
_asset_pack_atlas_destroy :: proc(atlas: ^Atlas_Config, allocator: runtime.Allocator) {
	if atlas == nil {
		return
	}
	delete(atlas.image, allocator)
	delete(atlas.descriptor, allocator)
	atlas^ = {}
}

@(private)
_asset_pack_index_field :: proc(prefix: string, index: int) -> string {
	return fmt.aprintf("%s[%d]", prefix, index, allocator = context.temp_allocator)
}

@(private)
_asset_pack_is_null_root :: proc(data: []byte) -> bool {
	for byte in data {
		switch byte {
		case ' ', '\t', '\r', '\n':
			continue
		case:
			return byte == 'n'
		}
	}
	return false
}
