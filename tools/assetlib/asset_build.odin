package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

// ASSET_BUILD_SCHEMA_VERSION is the manifest version asset_build writes.
//
// Version 2 adds a sha256 field to every asset and an optional top-level atlas
// object. The version 1 fields keep their meaning. asset_check accepts both 1
// and 2.
ASSET_BUILD_SCHEMA_VERSION :: 2

// ASSET_BUILD_MANIFEST_FILE is the manifest name inside an output pack.
ASSET_BUILD_MANIFEST_FILE :: "manifest.json"

// ASSET_BUILD_REPORT_FILE is the build and check report name.
//
// The manifest does not list it, and asset_check ignores it.
ASSET_BUILD_REPORT_FILE :: "report.json"

// ASSET_BUILD_PALETTE_FILE is the default palette name in an output pack.
//
// asset_build copies the source palette to its base name, which is usually this
// name, when Asset_Build_Options.copy_palette is true.
ASSET_BUILD_PALETTE_FILE :: "palette.json"

// ASSET_BUILD_README_FILE is the pack README name.
//
// A build copies an existing README from the output directory into the new pack
// and leaves it out of the manifest.
ASSET_BUILD_README_FILE :: "README.md"

// Asset_Build_Options controls one pack build.
//
// out_dir is the output pack directory. copy_palette copies the source palette
// into out_dir so the pack is self-contained. preview reads it from the manifest
// palette path. root is the manifest root field. When root is empty, the build
// derives it from out_dir relative to the working directory. A non-empty root
// must be pack-relative and is written unchanged. soundfont_path loads one
// SoundFont for sf2 instruments and records its name and hash in the manifest.
// soundfont_license is the manifest license label. fallback_osc renders sf2
// instruments with their oscillator fields and ignores soundfont_path.
Asset_Build_Options :: struct {
	out_dir:           string,
	copy_palette:      bool,
	root:              string,
	soundfont_path:    string,
	soundfont_license: string,
	fallback_osc:      bool,
}

// Asset_Build_Error names a recoverable pack build failure.
Asset_Build_Error :: enum {
	None,
	Invalid_Options,
	Invalid_Pack,
	Read_Failed,
	Render_Failed,
	Atlas_Failed,
	Rig_Failed,
	Audio_Failed,
	Write_Failed,
	Duplicate_Output,
	Allocation_Failed,
}

// asset_build_error_string returns a short message for a build error.
asset_build_error_string :: proc(err: Asset_Build_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Options:
		return "build options are invalid"
	case .Invalid_Pack:
		return "the loaded pack is not usable for a build"
	case .Read_Failed:
		return "a source file could not be read"
	case .Render_Failed:
		return "a part could not be rendered"
	case .Atlas_Failed:
		return "the atlas could not be packed or composed"
	case .Rig_Failed:
		return "a rig could not be compiled"
	case .Audio_Failed:
		return "an audio file could not be synthesized or written"
	case .Write_Failed:
		return "an output file could not be written"
	case .Duplicate_Output:
		return "an output path is used more than once or is reserved"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown build error"
}

@(private)
_Asset_Build_Asset :: struct {
	path:        string,
	kind:        string,
	sha256:      string,
	width:       int,
	height:      int,
	alpha:       bool,
	max_colors:  int,
	has_size:    bool,
	sample_rate: int,
	channels:    int,
	duration:    f64,
	tolerance:   f64,
	peak:        [2]f64,
	has_audio:   bool,
}

@(private)
_Asset_Build_Atlas_Part :: struct {
	name:  string,
	pivot: Vec2,
	scale: int,
	image: RGBA_Image,
}

@(private)
_Asset_Build_Context :: struct {
	report:            ^Report,
	assets:            ^[dynamic]_Asset_Build_Asset,
	rig_tiles:         ^[dynamic]Rig_Atlas_Tile,
	allocator:         runtime.Allocator,
	err:               Asset_Build_Error,
	soundfont:         ^Sf2_Font,
	soundfont_name:    string,
	soundfont_sha256:  string,
	soundfont_license: string,
}

@(private)
_Asset_Build_Tile :: struct {
	name:   string,
	source: [4]int,
	origin: [2]f64,
}

@(private)
_Asset_Build_Descriptor :: struct {
	tiles:      []_Asset_Build_Tile,
	animations: []json.Value,
}

// asset_build renders a source pack into a checked-in output pack.
//
// Each sheet with output has one part. That part is rendered at the sheet style
// and scale and written to out_dir / output. Every other sheet contributes its
// parts to one atlas. The atlas image and descriptor are written at the paths
// from pack.json, and the descriptor tiles are sorted by name.
//
// Every effect in pack.audio is synthesized at the audio source sample rate,
// normalized, and written as a mono WAV file. Every music entry is rendered from
// its parsed song at SONG_SAMPLE_RATE, normalized, and written as a stereo OGG
// file. Both lists keep their source order. An audio file adds sample_rate,
// channels, duration, tolerance, and peak to its manifest record.
//
// When options.soundfont_path is set, the font is loaded once. Every sf2
// instrument must find its preset, and music renders with song_render_sf2. The
// manifest records the font base name, file SHA-256, and license. Without a font
// and without options.fallback_osc, a song that uses sf2 is a build error.
// options.fallback_osc renders every sf2 instrument with its oscillator fields.
//
// The output manifest has version 2, a sha256 for every asset, and the atlas
// object when the pack has an atlas. The root field is options.root when that is
// not empty, and the output path relative to the current working directory
// otherwise. The derived root depends on the working directory and is "." when
// the output leaves it. options.root must be pack-relative. When
// options.copy_palette is true, the source palette is copied next to the
// manifest and listed as an asset. When it is false, the manifest has no palette
// field and the pack is not self-contained. The build also writes report.json,
// which the manifest does not list. An existing out_dir / README.md is copied
// into the new pack and left out of the manifest.
//
// The call builds into a staging directory and swaps it into place only after
// every file, including the manifest, is written. A render, atlas, rig, audio,
// or write error therefore leaves the old output pack unchanged. A successful
// rebuild replaces the whole pack, so files the new pack no longer lists are
// removed, except README.md is preserved. out_dir must not be ".", the repo
// root, the source pack directory, or a parent of it. The caller owns report and
// frees it with report_destroy.
asset_build :: proc(
	pack: ^Asset_Pack_Source,
	options: Asset_Build_Options,
	allocator := context.allocator,
) -> (
	report: Report,
	err: Asset_Build_Error,
) {
	report = report_init(allocator)
	if pack == nil {
		report_add_error(&report, "", "pack", "asset build needs a loaded pack")
		return report, .Invalid_Options
	}
	if options.out_dir == "" {
		report_add_error(&report, "", "out_dir", "asset build needs an output directory")
		return report, .Invalid_Options
	}
	if !_asset_build_output_allowed(options.out_dir) {
		report_add_error(
			&report,
			options.out_dir,
			"out_dir",
			"the output directory must not be the working directory, the repo root, or an existing file",
		)
		return report, .Invalid_Options
	}
	if _asset_build_output_covers_source(options.out_dir, pack.source_dir) {
		report_add_error(
			&report,
			options.out_dir,
			"out_dir",
			"the output directory must not be the source pack or one of its parents",
			report_value("an output directory outside the source pack"),
			report_value(options.out_dir),
		)
		return report, .Invalid_Options
	}
	if options.root != "" && !vector_path_is_pack_relative(options.root) {
		report_add_error(
			&report,
			options.root,
			"root",
			"the manifest root must be a pack-relative path",
			report_value("a relative path inside the pack"),
			report_value(options.root),
		)
		return report, .Invalid_Options
	}

	font: Sf2_Font
	font_loaded := false
	defer if font_loaded {
		sf2_destroy(&font, allocator)
	}
	soundfont_name := ""
	soundfont_sha256 := ""
	defer {
		if soundfont_name != "" {
			delete(soundfont_name, allocator)
		}
		if soundfont_sha256 != "" {
			delete(soundfont_sha256, allocator)
		}
	}
	if options.soundfont_path != "" && !options.fallback_osc {
		loaded, font_err := sf2_load_file(options.soundfont_path, &report, allocator)
		if font_err != .None {
			return report, .Read_Failed
		}
		font = loaded
		font_loaded = true
		cloned_name, clone_err := _manifest_clone(os.base(options.soundfont_path), allocator)
		if clone_err != .None {
			report_add_error(&report, options.soundfont_path, "soundfont", "allocation failed")
			return report, .Allocation_Failed
		}
		soundfont_name = cloned_name
		digest, hash_err := manifest_sha256_file(options.soundfont_path, allocator)
		if hash_err != .None {
			report_add_error(
				&report,
				options.soundfont_path,
				"soundfont",
				"cannot hash the soundfont file",
			)
			return report, .Read_Failed
		}
		soundfont_sha256 = digest
	}

	if !font_loaded && !options.fallback_osc {
		for &spec in pack.audio.music {
			if !song_uses_sf2(&spec.song) {
				continue
			}
			for instrument in spec.song.instruments {
				if instrument.kind != .Sf2 {
					continue
				}
				report_add_error(
					&report,
					spec.song_path,
					"soundfont",
					fmt.tprintf(
						"%s: needs a soundfont for instrument %q bank %d program %d; pass --soundfont or --fallback-osc",
						spec.song_path,
						instrument.id,
						instrument.bank,
						instrument.program,
					),
				)
			}
		}
		if report_has_errors(&report) {
			return report, .Invalid_Options
		}
	}

	if font_loaded {
		for &spec in pack.audio.music {
			if !song_render_font_check(&spec.song, &font, &report) {
				return report, .Audio_Failed
			}
		}
	}

	staging_dir := _asset_build_create_staging(options.out_dir, &report)
	if staging_dir == "" {
		return report, .Write_Failed
	}
	committed := false
	defer if !committed {
		_ = os.remove_all(staging_dir)
	}

	assets, assets_err := make([dynamic]_Asset_Build_Asset, allocator)
	if assets_err != nil {
		report_add_error(&report, "", "assets", "allocation failed")
		return report, .Allocation_Failed
	}
	defer delete(assets)
	rig_tiles, rig_tiles_err := make([dynamic]Rig_Atlas_Tile, allocator)
	if rig_tiles_err != nil {
		report_add_error(&report, "", "rigs", "allocation failed")
		return report, .Allocation_Failed
	}
	defer delete(rig_tiles)
	context_state := _Asset_Build_Context {
		report            = &report,
		assets            = &assets,
		rig_tiles         = &rig_tiles,
		allocator         = allocator,
		soundfont_name    = soundfont_name,
		soundfont_sha256  = soundfont_sha256,
		soundfont_license = options.soundfont_license,
	}
	if font_loaded {
		context_state.soundfont = &font
	}

	palette_out, paths_ok := _asset_build_check_paths(pack, options, &context_state)
	if !paths_ok {
		err = context_state.err
		return report, err
	}

	if options.copy_palette {
		if !_asset_build_copy_palette(pack, staging_dir, palette_out, &context_state) {
			err = context_state.err
			return report, err
		}
	}

	owned_images, owned_images_err := make([dynamic]RGBA_Image, allocator)
	if owned_images_err != nil {
		report_add_error(&report, "", "images", "allocation failed")
		return report, .Allocation_Failed
	}
	defer {
		for &image in owned_images {
			png_write_image_destroy(&image, allocator)
		}
		delete(owned_images)
	}
	atlas_parts, atlas_parts_err := make([dynamic]_Asset_Build_Atlas_Part, allocator)
	if atlas_parts_err != nil {
		report_add_error(&report, "", "atlas", "allocation failed")
		return report, .Allocation_Failed
	}
	defer delete(atlas_parts)

	for sheet, sheet_index in pack.sheets {
		sheet_file := ""
		if sheet_index < len(pack.sheet_paths) {
			sheet_file = pack.sheet_paths[sheet_index]
		}
		render_options := Vector_Render_Options {
			mode    = sheet.style.mode,
			scale   = sheet.style.scale,
			palette = &pack.palette,
			report  = &report,
		}
		if sheet.output != "" {
			if len(sheet.parts) != 1 {
				_asset_build_fail(
					&context_state,
					.Invalid_Pack,
					sheet_file,
					"parts",
					"an output sheet must have exactly one part",
				)
				err = context_state.err
				return report, err
			}
			image, render_err := vector_part_render(sheet.parts[0], render_options, allocator)
			if render_err != .None {
				_asset_build_fail(
					&context_state,
					.Render_Failed,
					sheet_file,
					"parts[0]",
					fmt.tprintf(
						"part %q could not be rendered: %s",
						sheet.parts[0].name,
						vector_error_string(render_err),
					),
				)
				err = context_state.err
				return report, err
			}
			_, append_err := append(&owned_images, image)
			if append_err != nil {
				png_write_image_destroy(&image, allocator)
				_asset_build_fail(
					&context_state,
					.Allocation_Failed,
					sheet_file,
					"",
					"allocation failed",
				)
				err = context_state.err
				return report, err
			}
			full_path := _asset_build_join(staging_dir, sheet.output)
			if full_path == "" {
				_asset_build_fail(
					&context_state,
					.Write_Failed,
					sheet.output,
					"path",
					"cannot build the output path",
				)
				err = context_state.err
				return report, err
			}
			if !_asset_build_ensure_parent(full_path) {
				_asset_build_fail(
					&context_state,
					.Write_Failed,
					sheet.output,
					"path",
					"cannot create the output directory",
				)
				err = context_state.err
				return report, err
			}
			ok, write_err := png_write_file(full_path, image, allocator)
			if !ok {
				_asset_build_fail(
					&context_state,
					.Write_Failed,
					sheet.output,
					"path",
					png_write_error_string(write_err),
				)
				err = context_state.err
				return report, err
			}
			if !_asset_build_add_png(&context_state, sheet.output, full_path, image) {
				err = context_state.err
				return report, err
			}
			continue
		}

		for part in sheet.parts {
			image, render_err := vector_part_render(part, render_options, allocator)
			if render_err != .None {
				_asset_build_fail(
					&context_state,
					.Render_Failed,
					sheet_file,
					"parts",
					fmt.tprintf(
						"part %q could not be rendered: %s",
						part.name,
						vector_error_string(render_err),
					),
				)
				err = context_state.err
				return report, err
			}
			_, append_err := append(&owned_images, image)
			if append_err != nil {
				png_write_image_destroy(&image, allocator)
				_asset_build_fail(
					&context_state,
					.Allocation_Failed,
					sheet_file,
					"parts",
					"allocation failed",
				)
				err = context_state.err
				return report, err
			}
			_, part_err := append(
				&atlas_parts,
				_Asset_Build_Atlas_Part {
					name = part.name,
					pivot = part.pivot,
					scale = sheet.style.scale,
					image = image,
				},
			)
			if part_err != nil {
				_asset_build_fail(
					&context_state,
					.Allocation_Failed,
					sheet_file,
					"parts",
					"allocation failed",
				)
				err = context_state.err
				return report, err
			}
		}
	}

	has_atlas := len(atlas_parts) > 0
	if len(pack.rigs) > 0 && !has_atlas {
		_asset_build_fail(
			&context_state,
			.Invalid_Pack,
			"rigs",
			"",
			"a pack with rigs needs at least one atlas sheet",
		)
		err = context_state.err
		return report, err
	}
	if has_atlas {
		if !_asset_build_write_atlas(
			pack,
			staging_dir,
			atlas_parts[:],
			&context_state,
			allocator,
		) {
			err = context_state.err
			return report, err
		}
	}
	if len(pack.rigs) > 0 {
		if !_asset_build_write_rigs(pack, staging_dir, &context_state, allocator) {
			err = context_state.err
			return report, err
		}
	}
	if !_asset_build_write_audio(pack, staging_dir, &context_state, allocator) {
		err = context_state.err
		return report, err
	}
	if !_asset_build_copy_readme(options.out_dir, staging_dir, &context_state, allocator) {
		err = context_state.err
		return report, err
	}

	if !_asset_build_write_report(&report, staging_dir, allocator) {
		_asset_build_fail(
			&context_state,
			.Write_Failed,
			ASSET_BUILD_REPORT_FILE,
			"path",
			"cannot write the build report",
		)
		err = context_state.err
		return report, err
	}
	root := options.root
	if root == "" {
		root = _asset_build_root(options.out_dir)
	}
	manifest_palette := palette_out
	if !options.copy_palette {
		manifest_palette = ""
	}
	ok, manifest_err := _asset_build_write_manifest(
		staging_dir,
		root,
		manifest_palette,
		pack.atlas,
		has_atlas,
		Manifest_Soundfont {
			name = context_state.soundfont_name,
			sha256 = context_state.soundfont_sha256,
			license = context_state.soundfont_license,
		},
		assets[:],
		allocator,
	)
	if !ok {
		_asset_build_fail(
			&context_state,
			manifest_err,
			ASSET_BUILD_MANIFEST_FILE,
			"path",
			"cannot write the manifest",
		)
		err = context_state.err
		return report, err
	}

	if !_asset_build_swap(staging_dir, options.out_dir, &report) {
		return report, .Write_Failed
	}
	committed = true

	err = .None
	return report, err
}

@(private)
_asset_build_check_paths :: proc(
	pack: ^Asset_Pack_Source,
	options: Asset_Build_Options,
	context_state: ^_Asset_Build_Context,
) -> (
	palette_out: string,
	ok: bool,
) {
	uses_atlas := false
	for sheet in pack.sheets {
		if sheet.output == "" {
			uses_atlas = true
			break
		}
	}
	palette_out = pack.palette_path
	if options.copy_palette {
		palette_out = _asset_build_base_name(pack.palette_path)
	}

	if options.copy_palette {
		if palette_out == ASSET_BUILD_MANIFEST_FILE || palette_out == ASSET_BUILD_REPORT_FILE {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				palette_out,
				"palette",
				"the copied palette path collides with a build file",
			)
			return "", false
		}
	}
	if uses_atlas {
		if pack.atlas.image == ASSET_BUILD_MANIFEST_FILE ||
		   pack.atlas.image == ASSET_BUILD_REPORT_FILE ||
		   pack.atlas.image == palette_out {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				pack.atlas.image,
				"atlas.image",
				"the atlas image path collides with a build file",
			)
			return "", false
		}
		if pack.atlas.descriptor == ASSET_BUILD_MANIFEST_FILE ||
		   pack.atlas.descriptor == ASSET_BUILD_REPORT_FILE ||
		   pack.atlas.descriptor == palette_out {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				pack.atlas.descriptor,
				"atlas.descriptor",
				"the atlas descriptor path collides with a build file",
			)
			return "", false
		}
		if pack.atlas.image == pack.atlas.descriptor {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				pack.atlas.image,
				"atlas",
				"the atlas image and descriptor share one path",
			)
			return "", false
		}
	}
	for sheet, index in pack.sheets {
		if sheet.output == "" {
			continue
		}
		field := fmt.tprintf("sheets[%d].output", index)
		if sheet.output == ASSET_BUILD_MANIFEST_FILE ||
		   sheet.output == ASSET_BUILD_REPORT_FILE ||
		   (options.copy_palette && sheet.output == palette_out) {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				sheet.output,
				field,
				"sheet output collides with a build file",
			)
			return "", false
		}
	}
	for rig, index in pack.rigs {
		field := fmt.tprintf("rigs[%d].output", index)
		if rig.output == ASSET_BUILD_MANIFEST_FILE ||
		   rig.output == ASSET_BUILD_REPORT_FILE ||
		   (options.copy_palette && rig.output == palette_out) {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				rig.output,
				field,
				"rig output collides with a build file",
			)
			return "", false
		}
	}
	audio_count := len(pack.audio.sfx) + len(pack.audio.music)
	seen_audio, seen_audio_err := make([]string, audio_count, context.temp_allocator)
	if seen_audio_err != nil {
		_asset_build_fail(context_state, .Allocation_Failed, "", "audio", "allocation failed")
		return "", false
	}
	seen_count := 0
	for spec, index in pack.audio.sfx {
		field := fmt.tprintf("sfx[%d].path", index)
		collision := _asset_build_audio_collision(
			spec.path,
			palette_out,
			options.copy_palette,
			pack,
			seen_audio[:seen_count],
		)
		if collision != "" {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				spec.path,
				field,
				fmt.tprintf("audio output collides with %s", collision),
			)
			return "", false
		}
		seen_audio[seen_count] = spec.path
		seen_count += 1
	}
	for spec, index in pack.audio.music {
		field := fmt.tprintf("music[%d].path", index)
		collision := _asset_build_audio_collision(
			spec.path,
			palette_out,
			options.copy_palette,
			pack,
			seen_audio[:seen_count],
		)
		if collision != "" {
			_asset_build_fail(
				context_state,
				.Duplicate_Output,
				spec.path,
				field,
				fmt.tprintf("audio output collides with %s", collision),
			)
			return "", false
		}
		seen_audio[seen_count] = spec.path
		seen_count += 1
	}
	return palette_out, true
}

// _asset_build_audio_collision names the build output that an audio path would
// overwrite, or "" when the path is free.
@(private)
_asset_build_audio_collision :: proc(
	path, palette_out: string,
	copy_palette: bool,
	pack: ^Asset_Pack_Source,
	seen: []string,
) -> string {
	if path == ASSET_BUILD_MANIFEST_FILE {
		return "the manifest"
	}
	if path == ASSET_BUILD_REPORT_FILE {
		return "the report"
	}
	if copy_palette && path == palette_out {
		return "the copied palette"
	}
	if path == pack.atlas.image {
		return "the atlas image"
	}
	if path == pack.atlas.descriptor {
		return "the atlas descriptor"
	}
	for sheet in pack.sheets {
		if sheet.output != "" && path == sheet.output {
			return "a sheet output"
		}
	}
	for source in pack.sheet_paths {
		if path == source {
			return "a sheet source"
		}
	}
	for source in pack.rig_paths {
		if path == source {
			return "a rig source"
		}
	}
	for rig in pack.rigs {
		if path == rig.output {
			return "a rig output"
		}
	}
	for other in seen {
		if path == other {
			return "another audio output"
		}
	}
	return ""
}

@(private)
_asset_build_copy_palette :: proc(
	pack: ^Asset_Pack_Source,
	out_dir, palette_out: string,
	context_state: ^_Asset_Build_Context,
) -> bool {
	source_path := _asset_build_join(pack.source_dir, pack.palette_path)
	if source_path == "" {
		_asset_build_fail(
			context_state,
			.Read_Failed,
			pack.palette_path,
			"palette",
			"cannot build the source palette path",
		)
		return false
	}
	data, read_err := os.read_entire_file(source_path, context.temp_allocator)
	if read_err != nil {
		_asset_build_fail(
			context_state,
			.Read_Failed,
			pack.palette_path,
			"palette",
			"cannot read the source palette",
		)
		return false
	}
	defer delete(data, context.temp_allocator)
	target_path := _asset_build_join(out_dir, palette_out)
	if target_path == "" {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			palette_out,
			"path",
			"cannot build the palette path",
		)
		return false
	}
	if !_asset_build_ensure_parent(target_path) {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			palette_out,
			"path",
			"cannot create the palette directory",
		)
		return false
	}
	if write_err := os.write_entire_file(target_path, data); write_err != nil {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			palette_out,
			"path",
			"cannot write the copied palette",
		)
		return false
	}
	return _asset_build_add_file(context_state, palette_out, "json", target_path)
}

@(private)
_asset_build_write_atlas :: proc(
	pack: ^Asset_Pack_Source,
	out_dir: string,
	parts: []_Asset_Build_Atlas_Part,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	entries, entries_err := make([]Atlas_Entry, len(parts), context.temp_allocator)
	if entries_err != nil {
		_asset_build_fail(context_state, .Allocation_Failed, "", "atlas", "allocation failed")
		return false
	}
	for part, index in parts {
		entries[index] = Atlas_Entry {
			name   = part.name,
			width  = part.image.width,
			height = part.image.height,
		}
	}

	packed, pack_err := atlas_build_pack(
		entries,
		pack.atlas.max_width,
		pack.atlas.max_height,
		pack.atlas.padding,
		allocator,
	)
	if pack_err != .None {
		_asset_build_fail(
			context_state,
			.Atlas_Failed,
			"",
			"atlas",
			fmt.tprintf("atlas pack failed: %s", atlas_build_error_string(pack_err)),
		)
		return false
	}
	defer delete(packed.placements, allocator)

	images, images_err := make([]RGBA_Image, len(parts), context.temp_allocator)
	if images_err != nil {
		_asset_build_fail(context_state, .Allocation_Failed, "", "atlas", "allocation failed")
		return false
	}
	names, names_err := make([]string, len(parts), context.temp_allocator)
	if names_err != nil {
		_asset_build_fail(context_state, .Allocation_Failed, "", "atlas", "allocation failed")
		return false
	}
	for part, index in parts {
		images[index] = part.image
		names[index] = part.name
	}
	atlas_image, compose_err := atlas_build_compose(images, names, packed, allocator)
	if compose_err != .None {
		_asset_build_fail(
			context_state,
			.Atlas_Failed,
			"",
			"atlas",
			fmt.tprintf("atlas compose failed: %s", atlas_build_error_string(compose_err)),
		)
		return false
	}
	defer png_write_image_destroy(&atlas_image, allocator)

	image_path := _asset_build_join(out_dir, pack.atlas.image)
	if image_path == "" {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			pack.atlas.image,
			"path",
			"cannot build the atlas image path",
		)
		return false
	}
	if !_asset_build_ensure_parent(image_path) {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			pack.atlas.image,
			"path",
			"cannot create the atlas directory",
		)
		return false
	}
	ok, write_err := png_write_file(image_path, atlas_image, allocator)
	if !ok {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			pack.atlas.image,
			"path",
			png_write_error_string(write_err),
		)
		return false
	}
	if !_asset_build_add_png(context_state, pack.atlas.image, image_path, atlas_image) {
		return false
	}

	descriptor_path := _asset_build_join(out_dir, pack.atlas.descriptor)
	if descriptor_path == "" {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			pack.atlas.descriptor,
			"path",
			"cannot build the atlas descriptor path",
		)
		return false
	}
	if !_asset_build_ensure_parent(descriptor_path) {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			pack.atlas.descriptor,
			"path",
			"cannot create the descriptor directory",
		)
		return false
	}
	if !_asset_build_write_descriptor(
		descriptor_path,
		pack.atlas.descriptor,
		parts,
		packed,
		context_state,
		allocator,
	) {
		return false
	}
	return _asset_build_add_file(context_state, pack.atlas.descriptor, "json", descriptor_path)
}

@(private)
_asset_build_write_descriptor :: proc(
	full_path, relative_path: string,
	parts: []_Asset_Build_Atlas_Part,
	packed: Atlas_Pack_Result,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	by_name, by_name_err := make(map[string]int, len(parts), context.temp_allocator)
	if by_name_err != nil {
		_asset_build_fail(
			context_state,
			.Allocation_Failed,
			relative_path,
			"tiles",
			"allocation failed",
		)
		return false
	}
	defer delete(by_name)
	for part, index in parts {
		by_name[part.name] = index
	}

	tiles, tiles_err := make([]_Asset_Build_Tile, len(packed.placements), allocator)
	if tiles_err != nil {
		_asset_build_fail(
			context_state,
			.Allocation_Failed,
			relative_path,
			"tiles",
			"allocation failed",
		)
		return false
	}
	defer delete(tiles, allocator)
	for placement, index in packed.placements {
		part_index, found := by_name[placement.name]
		if !found {
			_asset_build_fail(
				context_state,
				.Atlas_Failed,
				relative_path,
				"tiles",
				fmt.tprintf("placement %q has no part", placement.name),
			)
			return false
		}
		part := parts[part_index]
		scale := f64(part.scale)
		tiles[index] = _Asset_Build_Tile {
			name   = placement.name,
			source = {placement.x, placement.y, placement.width, placement.height},
			origin = {part.pivot.x * scale, part.pivot.y * scale},
		}
	}
	slice.stable_sort_by(tiles, proc(left, right: _Asset_Build_Tile) -> bool {
		return left.name < right.name
	})
	if context_state.rig_tiles != nil {
		for tile in tiles {
			_, append_err := append(
				context_state.rig_tiles,
				Rig_Atlas_Tile{part = tile.name, source = tile.source, origin = tile.origin},
			)
			if append_err != nil {
				_asset_build_fail(
					context_state,
					.Allocation_Failed,
					relative_path,
					"rigs",
					"allocation failed",
				)
				return false
			}
		}
	}

	animations, animations_err := make([]json.Value, 0, context.temp_allocator)
	if animations_err != nil {
		_asset_build_fail(
			context_state,
			.Allocation_Failed,
			relative_path,
			"animations",
			"allocation failed",
		)
		return false
	}
	descriptor := _Asset_Build_Descriptor {
		tiles      = tiles,
		animations = animations,
	}
	data, marshal_ok := _asset_build_marshal(descriptor, allocator)
	if !marshal_ok {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			relative_path,
			"",
			"cannot build the descriptor JSON",
		)
		return false
	}
	defer delete(data, allocator)
	if write_err := os.write_entire_file(full_path, data); write_err != nil {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			relative_path,
			"path",
			"cannot write the descriptor",
		)
		return false
	}
	return true
}

@(private)
_asset_build_add_png :: proc(
	context_state: ^_Asset_Build_Context,
	path, full_path: string,
	image: RGBA_Image,
) -> bool {
	alpha, colors, stats_ok := _asset_build_image_stats(image)
	if !stats_ok {
		_asset_build_fail(
			context_state,
			.Allocation_Failed,
			path,
			"",
			"cannot count the image colors",
		)
		return false
	}
	digest, hash_err := manifest_sha256_file(full_path, context.temp_allocator)
	if hash_err != .None {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			path,
			"sha256",
			"cannot hash the output image",
		)
		return false
	}
	_, append_err := append(
		context_state.assets,
		_Asset_Build_Asset {
			path = path,
			kind = "png",
			sha256 = digest,
			width = image.width,
			height = image.height,
			alpha = alpha,
			max_colors = colors,
			has_size = true,
		},
	)
	if append_err != nil {
		_asset_build_fail(context_state, .Allocation_Failed, path, "", "allocation failed")
		return false
	}
	return true
}

@(private)
_asset_build_add_file :: proc(
	context_state: ^_Asset_Build_Context,
	path, kind, full_path: string,
) -> bool {
	digest, hash_err := manifest_sha256_file(full_path, context.temp_allocator)
	if hash_err != .None {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			path,
			"sha256",
			"cannot hash the output file",
		)
		return false
	}
	_, append_err := append(
		context_state.assets,
		_Asset_Build_Asset{path = path, kind = kind, sha256 = digest},
	)
	if append_err != nil {
		_asset_build_fail(context_state, .Allocation_Failed, path, "", "allocation failed")
		return false
	}
	return true
}

@(private)
_asset_build_image_stats :: proc(image: RGBA_Image) -> (alpha: bool, colors: int, ok: bool) {
	if image.width <= 0 || image.height <= 0 {
		return false, 0, false
	}
	if len(image.pixels) != image.width * image.height * 4 {
		return false, 0, false
	}
	seen, seen_err := make(map[RGBA_Pixel]bool, 16, context.temp_allocator)
	if seen_err != nil {
		return false, 0, false
	}
	defer delete(seen)
	for index := 0; index + 3 < len(image.pixels); index += 4 {
		pixel := RGBA_Pixel {
			image.pixels[index + 0],
			image.pixels[index + 1],
			image.pixels[index + 2],
			image.pixels[index + 3],
		}
		if pixel[3] != 255 {
			alpha = true
		}
		if pixel[3] != 0 {
			seen[pixel] = true
		}
	}
	return alpha, len(seen), true
}

@(private)
_asset_build_write_rigs :: proc(
	pack: ^Asset_Pack_Source,
	out_dir: string,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	tiles: []Rig_Atlas_Tile
	if context_state.rig_tiles != nil {
		tiles = context_state.rig_tiles^[:]
	}
	for &rig, index in pack.rigs {
		rig_file := ""
		if index < len(pack.rig_paths) {
			rig_file = pack.rig_paths[index]
		}
		compiled, compile_err := rig_compile(
			&rig,
			pack.atlas.image,
			tiles,
			rig_file,
			context_state.report,
			allocator,
		)
		if compile_err != .None {
			if context_state.err == .None {
				context_state.err = .Rig_Failed
			}
			return false
		}
		data, json_err := rig_compiled_to_json(&compiled, allocator)
		rig_compiled_destroy(&compiled, allocator)
		if json_err != .None {
			_asset_build_fail(
				context_state,
				.Rig_Failed,
				rig_file,
				"",
				fmt.tprintf("compiled rig JSON failed: %s", rig_error_string(json_err)),
			)
			return false
		}
		full_path := _asset_build_join(out_dir, rig.output)
		if full_path == "" {
			delete(data, allocator)
			_asset_build_fail(
				context_state,
				.Write_Failed,
				rig.output,
				"path",
				"cannot build the compiled rig path",
			)
			return false
		}
		if !_asset_build_ensure_parent(full_path) {
			delete(data, allocator)
			_asset_build_fail(
				context_state,
				.Write_Failed,
				rig.output,
				"path",
				"cannot create the compiled rig directory",
			)
			return false
		}
		if write_err := os.write_entire_file(full_path, data); write_err != nil {
			delete(data, allocator)
			_asset_build_fail(
				context_state,
				.Write_Failed,
				rig.output,
				"path",
				"cannot write the compiled rig",
			)
			return false
		}
		delete(data, allocator)
		if !_asset_build_add_file(context_state, rig.output, "json", full_path) {
			return false
		}
	}
	return true
}

@(private)
_asset_build_write_audio :: proc(
	pack: ^Asset_Pack_Source,
	out_dir: string,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	for spec in pack.audio.sfx {
		if !_asset_build_write_sfx(
			pack.audio.sample_rate,
			spec,
			out_dir,
			context_state,
			allocator,
		) {
			return false
		}
	}
	for &spec in pack.audio.music {
		if !_asset_build_write_music(&spec, out_dir, context_state, allocator) {
			return false
		}
	}
	return true
}

@(private)
_asset_build_write_sfx :: proc(
	sample_rate: int,
	spec: Audio_Sfx_Spec,
	out_dir: string,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	samples, synth_err := audio_synth_sfx(spec.kind, sample_rate, allocator)
	if synth_err != .None {
		_asset_build_fail(
			context_state,
			.Audio_Failed,
			spec.path,
			"kind",
			fmt.tprintf(
				"%s: effect could not be synthesized: %s",
				spec.path,
				audio_error_string(synth_err),
			),
		)
		return false
	}
	defer delete(samples, allocator)
	audio_normalize(samples)
	return _asset_build_write_wav(
		out_dir,
		spec.path,
		samples,
		sample_rate,
		context_state,
		allocator,
	)
}

@(private)
_asset_build_write_music :: proc(
	spec: ^Audio_Music_Spec,
	out_dir: string,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	render: Song_Render
	render_err: Song_Render_Error
	if context_state.soundfont != nil {
		render, render_err = song_render_sf2(
			&spec.song,
			context_state.soundfont,
			SONG_SAMPLE_RATE,
			allocator,
		)
	} else {
		render, render_err = song_render(&spec.song, SONG_SAMPLE_RATE, allocator)
	}
	if render_err != .None {
		_asset_build_fail(
			context_state,
			.Audio_Failed,
			spec.song_path,
			"song",
			fmt.tprintf(
				"%s: song could not be rendered: %s",
				spec.song_path,
				song_render_error_string(render_err),
			),
		)
		return false
	}
	defer song_render_destroy(&render, allocator)
	audio_normalize(render.samples)

	full_path := _asset_build_join(out_dir, spec.path)
	if full_path == "" {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			spec.path,
			"path",
			"cannot build the music output path",
		)
		return false
	}
	if !_asset_build_ensure_parent(full_path) {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			spec.path,
			"path",
			"cannot create the music output directory",
		)
		return false
	}
	ok, write_err := song_render_write_ogg(full_path, &render, allocator)
	if !ok {
		_asset_build_fail(
			context_state,
			.Audio_Failed,
			spec.path,
			"path",
			fmt.tprintf("cannot write %s: %s", spec.path, audio_error_string(write_err)),
		)
		return false
	}
	return _asset_build_add_audio(
		context_state,
		spec.path,
		"ogg",
		full_path,
		render.frames,
		SONG_SAMPLE_RATE,
		SONG_CHANNELS,
		AUDIO_TOLERANCE_OGG,
	)
}

// _asset_build_write_wav writes one normalized mono effect buffer and adds its
// manifest record. The caller keeps ownership of samples.
@(private)
_asset_build_write_wav :: proc(
	out_dir, path: string,
	samples: []f32,
	sample_rate: int,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	full_path := _asset_build_join(out_dir, path)
	if full_path == "" {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			path,
			"path",
			"cannot build the audio output path",
		)
		return false
	}
	if !_asset_build_ensure_parent(full_path) {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			path,
			"path",
			"cannot create the audio output directory",
		)
		return false
	}
	ok, write_err := audio_write_wav_file(full_path, samples, sample_rate, allocator)
	if !ok {
		_asset_build_fail(
			context_state,
			.Audio_Failed,
			path,
			"path",
			fmt.tprintf("cannot write %s: %s", path, audio_error_string(write_err)),
		)
		return false
	}
	return _asset_build_add_audio(
		context_state,
		path,
		"wav",
		full_path,
		len(samples),
		sample_rate,
		1,
		AUDIO_TOLERANCE_WAV,
	)
}

// _asset_build_add_audio hashes one written audio file and appends its manifest
// record. sample_count is the number of frames in the file.
@(private)
_asset_build_add_audio :: proc(
	context_state: ^_Asset_Build_Context,
	path, kind, full_path: string,
	sample_count, sample_rate, channels: int,
	tolerance: f64,
) -> bool {
	digest, hash_err := manifest_sha256_file(full_path, context.temp_allocator)
	if hash_err != .None {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			path,
			"sha256",
			"cannot hash the output audio file",
		)
		return false
	}
	_, append_err := append(
		context_state.assets,
		_Asset_Build_Asset {
			path = path,
			kind = kind,
			sha256 = digest,
			sample_rate = sample_rate,
			channels = channels,
			duration = _asset_build_audio_duration(sample_count, sample_rate),
			tolerance = tolerance,
			peak = {AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH},
			has_audio = true,
		},
	)
	if append_err != nil {
		_asset_build_fail(context_state, .Allocation_Failed, path, "", "allocation failed")
		return false
	}
	return true
}

// _asset_build_audio_duration rounds a sample count to milliseconds.
@(private)
_asset_build_audio_duration :: proc(sample_count, sample_rate: int) -> f64 {
	return math.round(audio_duration(sample_count, sample_rate) * 1000) / 1000
}

// _asset_build_copy_readme copies an existing pack README into the staging
// directory so a rebuild keeps it.
@(private)
_asset_build_copy_readme :: proc(
	out_dir, staging_dir: string,
	context_state: ^_Asset_Build_Context,
	allocator: runtime.Allocator,
) -> bool {
	source_path := _asset_build_join(out_dir, ASSET_BUILD_README_FILE)
	if source_path == "" || !os.is_file(source_path) {
		return true
	}
	data, read_err := os.read_entire_file(source_path, allocator)
	if read_err != nil {
		_asset_build_fail(
			context_state,
			.Read_Failed,
			ASSET_BUILD_README_FILE,
			"path",
			"cannot read the existing pack README",
		)
		return false
	}
	defer delete(data, allocator)
	target_path := _asset_build_join(staging_dir, ASSET_BUILD_README_FILE)
	if target_path == "" {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			ASSET_BUILD_README_FILE,
			"path",
			"cannot build the README path",
		)
		return false
	}
	if write_err := os.write_entire_file(target_path, data); write_err != nil {
		_asset_build_fail(
			context_state,
			.Write_Failed,
			ASSET_BUILD_README_FILE,
			"path",
			"cannot copy the existing pack README",
		)
		return false
	}
	return true
}

@(private)
_asset_build_write_report :: proc(
	report: ^Report,
	out_dir: string,
	allocator: runtime.Allocator,
) -> bool {
	data, json_err := report_to_json(report, allocator)
	if json_err != .None {
		return false
	}
	defer delete(data, allocator)
	full_path := _asset_build_join(out_dir, ASSET_BUILD_REPORT_FILE)
	if full_path == "" {
		return false
	}
	if write_err := os.write_entire_file(full_path, data); write_err != nil {
		return false
	}
	return true
}

@(private)
_asset_build_write_manifest :: proc(
	out_dir, root, palette_path: string,
	atlas: Atlas_Config,
	has_atlas: bool,
	soundfont: Manifest_Soundfont,
	assets: []_Asset_Build_Asset,
	allocator: runtime.Allocator,
) -> (
	ok: bool,
	err: Asset_Build_Error,
) {
	document, document_err := make(map[string]json.Value, 6, allocator)
	if document_err != nil {
		return false, .Allocation_Failed
	}
	defer delete(document)
	atlas_document: map[string]json.Value
	defer if atlas_document != nil {
		delete(atlas_document)
	}
	soundfont_document: map[string]json.Value
	defer if soundfont_document != nil {
		delete(soundfont_document)
	}

	order, order_err := make([]^_Asset_Build_Asset, len(assets), context.temp_allocator)
	if order_err != nil {
		return false, .Allocation_Failed
	}
	defer delete(order, context.temp_allocator)
	for index in 0 ..< len(assets) {
		order[index] = &assets[index]
	}
	slice.stable_sort_by(order, proc(left, right: ^_Asset_Build_Asset) -> bool {
		return left.path < right.path
	})

	asset_values, asset_values_err := make([dynamic]json.Value, 0, len(assets), allocator)
	if asset_values_err != nil {
		return false, .Allocation_Failed
	}
	defer delete(asset_values)
	objects, objects_err := make([]map[string]json.Value, len(order), context.temp_allocator)
	if objects_err != nil {
		return false, .Allocation_Failed
	}
	defer {
		for object in objects {
			if object != nil {
				delete(object)
			}
		}
		delete(objects, context.temp_allocator)
	}
	for asset, index in order {
		object, object_err := make(map[string]json.Value, 9, allocator)
		if object_err != nil {
			return false, .Allocation_Failed
		}
		object["path"] = json.String(asset.path)
		object["type"] = json.String(asset.kind)
		object["sha256"] = json.String(asset.sha256)
		if asset.has_size {
			object["width"] = json.Integer(asset.width)
			object["height"] = json.Integer(asset.height)
			object["alpha"] = json.Boolean(asset.alpha)
			object["max_colors"] = json.Integer(asset.max_colors)
		}
		if asset.has_audio {
			object["sample_rate"] = json.Integer(asset.sample_rate)
			object["channels"] = json.Integer(asset.channels)
			object["duration"] = json.Float(asset.duration)
			object["tolerance"] = json.Float(asset.tolerance)
			peak_list, peak_list_err := make([dynamic]json.Value, 2, 2, context.temp_allocator)
			if peak_list_err != nil {
				return false, .Allocation_Failed
			}
			peak_list[0] = json.Float(asset.peak[0])
			peak_list[1] = json.Float(asset.peak[1])
			object["peak"] = json.Array(peak_list)
		}
		// A map can move its data while it grows, so store the final header
		// after every insert. Cleanup then frees the map that json.Object uses.
		objects[index] = object
		if _, append_err := append(&asset_values, json.Object(object)); append_err != nil {
			return false, .Allocation_Failed
		}
	}

	document["version"] = json.Integer(ASSET_BUILD_SCHEMA_VERSION)
	document["root"] = json.String(root)
	if palette_path != "" {
		document["palette"] = json.String(palette_path)
	}
	document["assets"] = json.Array(asset_values)
	if has_atlas {
		created_atlas, atlas_err := make(map[string]json.Value, 5, allocator)
		if atlas_err != nil {
			return false, .Allocation_Failed
		}
		atlas_document = created_atlas
		atlas_document["image"] = json.String(atlas.image)
		atlas_document["descriptor"] = json.String(atlas.descriptor)
		atlas_document["max_width"] = json.Integer(atlas.max_width)
		atlas_document["max_height"] = json.Integer(atlas.max_height)
		atlas_document["padding"] = json.Integer(atlas.padding)
		document["atlas"] = json.Object(atlas_document)
	}
	if soundfont.name != "" {
		created_soundfont, soundfont_err := make(map[string]json.Value, 3, allocator)
		if soundfont_err != nil {
			return false, .Allocation_Failed
		}
		soundfont_document = created_soundfont
		soundfont_document["name"] = json.String(soundfont.name)
		soundfont_document["sha256"] = json.String(soundfont.sha256)
		if soundfont.license != "" {
			soundfont_document["license"] = json.String(soundfont.license)
		}
		document["soundfont"] = json.Object(soundfont_document)
	}

	data, marshal_ok := _asset_build_marshal(document, allocator)
	if !marshal_ok {
		return false, .Write_Failed
	}
	defer delete(data, allocator)

	manifest_path := _asset_build_join(out_dir, ASSET_BUILD_MANIFEST_FILE)
	if manifest_path == "" {
		return false, .Write_Failed
	}
	temporary_path := fmt.aprintf("%s.tmp", manifest_path, allocator = context.temp_allocator)
	if os.is_file(temporary_path) {
		_ = os.remove(temporary_path)
	}
	if write_err := os.write_entire_file(temporary_path, data); write_err != nil {
		return false, .Write_Failed
	}
	if rename_err := os.rename(temporary_path, manifest_path); rename_err != nil {
		_ = os.remove(temporary_path)
		return false, .Write_Failed
	}
	return true, .None
}

@(private)
_asset_build_marshal :: proc(
	document: $T,
	allocator: runtime.Allocator,
) -> (
	data: []byte,
	ok: bool,
) {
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

@(private)
_asset_build_root :: proc(out_dir: string) -> string {
	working_directory, working_err := os.get_working_directory(context.temp_allocator)
	if working_err != nil {
		return "."
	}
	absolute, absolute_ok := _asset_build_absolute(out_dir)
	if !absolute_ok {
		return "."
	}
	relative, relative_err := os.get_relative_path(
		working_directory,
		absolute,
		context.temp_allocator,
	)
	if relative_err != nil || relative == "" {
		return "."
	}
	normalized, _ := strings.replace_all(relative, "\\", "/", context.temp_allocator)
	if normalized == ".." || strings.has_prefix(normalized, "../") {
		return "."
	}
	if os.is_absolute_path(normalized) {
		return "."
	}
	return normalized
}

@(private)
_asset_build_absolute :: proc(path: string) -> (absolute: string, ok: bool) {
	working_directory, working_err := os.get_working_directory(context.temp_allocator)
	if working_err != nil {
		return "", false
	}
	return _asset_build_absolute_from(path, working_directory)
}

@(private)
_asset_build_absolute_from :: proc(
	path, working_directory: string,
) -> (
	absolute: string,
	ok: bool,
) {
	if path == "" {
		return "", false
	}
	complete := path
	if !os.is_absolute_path(path) {
		if working_directory == "" {
			return "", false
		}
		joined, join_err := os.join_path({working_directory, path}, context.temp_allocator)
		if join_err != nil {
			return "", false
		}
		complete = joined
	}
	cleaned, clean_err := os.clean_path(complete, context.temp_allocator)
	if clean_err != nil {
		return "", false
	}
	return cleaned, true
}

@(private)
_asset_build_join :: proc(directory, relative: string) -> string {
	joined, join_err := os.join_path({directory, relative}, context.temp_allocator)
	if join_err != nil {
		return ""
	}
	return joined
}

@(private)
_asset_build_base_name :: proc(path: string) -> string {
	for index := len(path) - 1; index >= 0; index -= 1 {
		if os.is_path_separator(path[index]) {
			return path[index + 1:]
		}
	}
	return path
}

@(private)
_asset_build_parent :: proc(path: string) -> string {
	trimmed := path
	for len(trimmed) > 1 && os.is_path_separator(trimmed[len(trimmed) - 1]) {
		if len(trimmed) == 3 && trimmed[1] == ':' {
			return trimmed
		}
		trimmed = trimmed[:len(trimmed) - 1]
	}
	for index := len(trimmed) - 1; index >= 0; index -= 1 {
		if !os.is_path_separator(trimmed[index]) {
			continue
		}
		if index == 0 {
			return trimmed[:1]
		}
		if index == 2 && trimmed[1] == ':' {
			return trimmed[:3]
		}
		return trimmed[:index]
	}
	return ""
}

@(private)
_asset_build_ensure_dir :: proc(path: string) -> bool {
	if make_err := os.make_directory_all(path); make_err != nil && !os.is_directory(path) {
		return false
	}
	return true
}

@(private)
_asset_build_ensure_parent :: proc(path: string) -> bool {
	parent := _asset_build_parent(path)
	if parent == "" {
		return true
	}
	return _asset_build_ensure_dir(parent)
}

@(private)
_asset_build_create_staging :: proc(out_dir: string, report: ^Report) -> string {
	parent := _asset_build_parent(out_dir)
	if parent == "" {
		parent = "."
	}
	if !_asset_build_ensure_dir(parent) {
		report_add_error(report, out_dir, "out_dir", "cannot create the output directory")
		return ""
	}
	staging, staging_err := os.make_directory_temp(
		parent,
		".asset_build_staging_*",
		context.temp_allocator,
	)
	if staging_err != nil {
		report_add_error(report, out_dir, "out_dir", "cannot create the staging directory")
		return ""
	}
	return staging
}

@(private)
_asset_build_output_covers_source :: proc(out_dir, source_dir: string) -> bool {
	out_absolute, out_ok := _asset_build_absolute(out_dir)
	source_absolute, source_ok := _asset_build_absolute(source_dir)
	if !out_ok || !source_ok {
		return false
	}
	return _asset_build_path_contains(out_absolute, source_absolute)
}

@(private)
_asset_build_path_contains :: proc(parent, child: string) -> bool {
	if parent == child {
		return true
	}
	if !strings.has_prefix(child, parent) || len(child) <= len(parent) {
		return false
	}
	if parent == "/" {
		return true
	}
	if len(parent) == 3 && parent[1] == ':' && os.is_path_separator(parent[2]) {
		return true
	}
	return child[len(parent)] == os.Path_Separator
}

@(private)
_asset_build_output_allowed :: proc(out_dir: string) -> bool {
	working_directory, working_err := os.get_working_directory(context.temp_allocator)
	if working_err != nil {
		return out_dir != "." && !(os.exists(out_dir) && !os.is_directory(out_dir))
	}
	return _asset_build_output_allowed_from(out_dir, working_directory)
}

@(private)
_asset_build_output_allowed_from :: proc(out_dir, working_directory: string) -> bool {
	if out_dir == "." {
		return false
	}
	if os.exists(out_dir) && !os.is_directory(out_dir) {
		return false
	}
	absolute, absolute_ok := _asset_build_absolute_from(out_dir, working_directory)
	if !absolute_ok {
		return true
	}
	if absolute == working_directory {
		return false
	}
	repo_root := _asset_build_repo_root_from(working_directory)
	if repo_root != "" && absolute == repo_root {
		return false
	}
	return true
}

@(private)
_asset_build_repo_root :: proc() -> string {
	directory, directory_err := os.get_working_directory(context.temp_allocator)
	if directory_err != nil {
		return ""
	}
	return _asset_build_repo_root_from(directory)
}

@(private)
_asset_build_repo_root_from :: proc(directory: string) -> string {
	current := directory
	for current != "" {
		if os.exists(_asset_build_join(current, ".git")) {
			return current
		}
		parent := _asset_build_parent(current)
		if parent == "" || parent == current {
			return ""
		}
		current = parent
	}
	return ""
}

@(private)
_asset_build_swap :: proc(staging_dir, out_dir: string, report: ^Report) -> bool {
	if !os.exists(out_dir) {
		if rename_err := os.rename(staging_dir, out_dir); rename_err != nil {
			report_add_error(report, out_dir, "out_dir", "cannot move the new pack into place")
			return false
		}
		return true
	}
	if !os.is_directory(out_dir) {
		report_add_error(report, out_dir, "out_dir", "the output path is not a directory")
		return false
	}
	backup := fmt.aprintf("%s.old", staging_dir, allocator = context.temp_allocator)
	if rename_err := os.rename(out_dir, backup); rename_err != nil {
		report_add_error(report, out_dir, "out_dir", "cannot move the old pack aside")
		return false
	}
	if rename_err := os.rename(staging_dir, out_dir); rename_err != nil {
		_ = os.rename(backup, out_dir)
		report_add_error(report, out_dir, "out_dir", "cannot move the new pack into place")
		return false
	}
	_ = os.remove_all(backup)
	return true
}

@(private)
_asset_build_fail :: proc(
	context_state: ^_Asset_Build_Context,
	kind: Asset_Build_Error,
	file, field, message: string,
) {
	if context_state.err == .None {
		context_state.err = kind
	}
	report_add_error(context_state.report, file, field, message)
}
