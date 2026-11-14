package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:image"
import "core:image/png"
import "core:math"
import "core:os"
import "core:strings"

// ASSET_CHECK_MAX_ATLAS_SIZE is the largest allowed atlas width or height.
//
// It matches the pack loader limit so a pack that asset_pack_load accepts cannot
// be rejected by asset_check for its configured atlas size alone.
ASSET_CHECK_MAX_ATLAS_SIZE :: ASSET_PACK_MAX_ATLAS_SIZE

// ASSET_CHECK_MAX_PACK_BYTES is the largest total size of a checked pack.
ASSET_CHECK_MAX_PACK_BYTES :: 16 * 1024 * 1024

// ASSET_CHECK_MAX_WEB_LOAD_BYTES is the largest total size of the asset bytes a
// web build loads.
//
// The examples embed most manifest assets with #load. They include every PNG,
// every music OGG, and the compiled rig. They omit palette.json and two SFX WAV
// files. The check sums the listed png, json, wav, and ogg files as a
// conservative approximation of that set. It reads the manifest and does not
// walk the pack directory, so an unlisted file does not count.
ASSET_CHECK_MAX_WEB_LOAD_BYTES :: 4 * 1024 * 1024

// ASSET_CHECK_MAX_MUSIC_SECONDS is the longest allowed OGG asset duration.
ASSET_CHECK_MAX_MUSIC_SECONDS :: 20.0

// ASSET_CHECK_MAX_SFX_SECONDS is the longest allowed WAV asset duration.
ASSET_CHECK_MAX_SFX_SECONDS :: 1.0

// ASSET_CHECK_MANIFEST_FILE is the manifest name inside a pack directory.
ASSET_CHECK_MANIFEST_FILE :: "manifest.json"

// ASSET_CHECK_REPORT_FILE is the report name a check ignores.
ASSET_CHECK_REPORT_FILE :: "report.json"

// ASSET_CHECK_README_FILE is a documentation name a check ignores.
ASSET_CHECK_README_FILE :: "README.md"

// Asset_Check_Options controls the optional checks asset_check runs.
//
// check_audio_levels decodes each OGG asset with ffmpeg to check its peak. A
// missing ffmpeg adds one warning on the pack root and skips only that check.
// soundfont_path hashes the named font and compares it with the manifest
// soundfont hash. Without a path, a manifest soundfont hash is not verified and
// the check adds one warning.
Asset_Check_Options :: struct {
	check_audio_levels: bool,
	soundfont_path:     string,
}

// ASSET_CHECK_DEFAULT_OPTIONS runs every optional check.
ASSET_CHECK_DEFAULT_OPTIONS :: Asset_Check_Options {
	check_audio_levels = true,
}

// Asset_Check_Error names a fatal check setup failure.
//
// Pack problems go into the report. This error is for a missing, unreadable, or
// invalid manifest, or for an allocation failure.
Asset_Check_Error :: enum {
	None,
	Missing_Manifest,
	Read_Failed,
	Invalid_Manifest,
	Unsupported_Version,
	Allocation_Failed,
}

// asset_check_error_string returns a short message for a check error.
asset_check_error_string :: proc(err: Asset_Check_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Missing_Manifest:
		return "the pack has no manifest"
	case .Read_Failed:
		return "the manifest could not be read"
	case .Invalid_Manifest:
		return "the manifest is not valid"
	case .Unsupported_Version:
		return "the manifest version is not supported"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown check error"
}

@(private)
_Asset_Check_Atlas :: struct {
	present:    bool,
	image:      string,
	descriptor: string,
	max_width:  int,
	max_height: int,
}

// asset_check verifies one output pack against its manifest.
//
// The check compares the manifest and directory in both directions, hashes each
// listed file, and validates every PNG, JSON, WAV, and OGG asset. A JSON object
// with a tiles array is treated as an atlas descriptor. Its tile names must be
// unique, every tile rect must lie inside the atlas image, and every origin must
// be finite. The atlas image and descriptor must be pack-relative, listed in the
// manifest, and present on disk.
//
// A WAV entry must describe 16-bit PCM audio. The check reads the
// fmt and data chunks, compares the sample rate, channel count, and duration
// with the manifest, and compares the PCM peak with the manifest peak range.
// An OGG entry must hold a Vorbis identification header. The check reads its
// sample rate and channel count, uses the last page granule position for the
// duration, and compares both with the manifest. Every Ogg page must carry
// AUDIO_OGG_SERIAL and a CRC that matches its contents. When
// options.check_audio_levels is true and ffmpeg is available, the check decodes
// the OGG file and compares the decoded peak with the manifest peak range.
//
// It also caps an atlas side at ASSET_CHECK_MAX_ATLAS_SIZE, or at the manifest
// atlas maximum when that is smaller, and caps the total pack size at
// ASSET_CHECK_MAX_PACK_BYTES. The web load total caps at
// ASSET_CHECK_MAX_WEB_LOAD_BYTES. It sums the listed png, json, wav, and ogg
// files, which approximates the examples #load set. An OGG asset caps at
// ASSET_CHECK_MAX_MUSIC_SECONDS and a WAV asset caps at
// ASSET_CHECK_MAX_SFX_SECONDS. Both use the duration read from the file. A
// version 2 manifest needs a sha256 for every asset
// and a max_colors for every PNG. A version 2 WAV or OGG entry also needs
// sample_rate, channels, duration, tolerance, and peak. A version 1 manifest may
// omit those fields. A max_colors of 0 means no limit. A version 2 alpha flag
// means some pixel is non-opaque, and the check compares it with the PNG. A
// version 1 alpha flag means the PNG has an alpha channel, so the check does not
// compare its value. manifest.json, report.json, and README.md are not listed in
// the manifest. When the manifest has a palette field, the palette must be
// pack-relative, listed, and present. The caller owns report and frees it with
// report_destroy. Pack problems are report errors; err is .None when the check
// ran.
asset_check :: proc(
	pack_dir: string,
	options := ASSET_CHECK_DEFAULT_OPTIONS,
	allocator := context.allocator,
) -> (
	report: Report,
	err: Asset_Check_Error,
) {
	report = report_init(allocator)
	if pack_dir == "" {
		report_add_error(&report, "", "path", "asset check needs a pack directory")
		return report, .Read_Failed
	}

	manifest_path, manifest_join_err := os.join_path(
		{pack_dir, ASSET_CHECK_MANIFEST_FILE},
		context.temp_allocator,
	)
	if manifest_join_err != nil {
		report_add_error(&report, pack_dir, "path", "cannot build the manifest path")
		return report, .Read_Failed
	}
	if !os.is_file(manifest_path) {
		report_add_error(
			&report,
			ASSET_CHECK_MANIFEST_FILE,
			"path",
			"the pack has no manifest",
			report_value("present"),
			report_value("missing"),
		)
		return report, .Missing_Manifest
	}
	data, read_err := os.read_entire_file(manifest_path, context.temp_allocator)
	if read_err != nil {
		report_add_error(&report, ASSET_CHECK_MANIFEST_FILE, "path", "cannot read the manifest")
		return report, .Read_Failed
	}
	manifest, manifest_err := manifest_parse(data, allocator)
	if manifest_err != .None {
		report_add_error(
			&report,
			ASSET_CHECK_MANIFEST_FILE,
			"",
			fmt.tprintf("manifest is not valid: %s", manifest_error_string(manifest_err)),
		)
		return report, .Invalid_Manifest
	}
	defer manifest_destroy(&manifest, allocator)

	if manifest.version != 1 && manifest.version != 2 {
		report_add_error(
			&report,
			ASSET_CHECK_MANIFEST_FILE,
			"version",
			"manifest version is not supported",
			report_value("1 or 2"),
			report_value(fmt.tprintf("%d", manifest.version)),
		)
		return report, .Unsupported_Version
	}

	_asset_check_validate_palette(&manifest, pack_dir, &report)
	_asset_check_validate_soundfont(&manifest, options.soundfont_path, &report)

	atlas := _asset_check_read_atlas(data, ASSET_CHECK_MANIFEST_FILE, &report)
	if report.allocation_failed {
		return report, .Allocation_Failed
	}
	_asset_check_validate_atlas(&manifest, pack_dir, atlas, &report)

	audio := _Asset_Check_Audio {
		check_levels = options.check_audio_levels,
	}
	if audio.check_levels && _asset_check_manifest_needs_levels(&manifest) {
		if !_asset_check_ffmpeg_available() {
			report_add_warning(
				&report,
				"",
				"audio",
				"ffmpeg is not available, so the OGG peak check is skipped",
			)
			audio.check_levels = false
		}
	}

	ignored := []string {
		ASSET_CHECK_MANIFEST_FILE,
		ASSET_CHECK_REPORT_FILE,
		ASSET_CHECK_README_FILE,
	}
	safe_manifest, safe_ok := _asset_check_safe_manifest(&manifest, context.temp_allocator)
	if !safe_ok {
		report_add_error(&report, "", "assets", "allocation failed")
		return report, .Allocation_Failed
	}
	directory_report := manifest_check_directory(&safe_manifest, pack_dir, ignored, allocator)
	defer report_destroy(&directory_report)
	if directory_report.allocation_failed {
		return report, .Allocation_Failed
	}
	for diagnostic in directory_report.diagnostics {
		report_add(
			&report,
			diagnostic.severity,
			diagnostic.file,
			diagnostic.field,
			diagnostic.message,
			diagnostic.expected,
			diagnostic.actual,
		)
	}

	for &asset in manifest.assets {
		if !vector_path_is_pack_relative(asset.path) {
			report_add_error(
				&report,
				asset.path,
				"path",
				"asset path must be relative and stay inside the pack root",
			)
			continue
		}
		if manifest.version >= 2 && asset.sha256 == "" {
			report_add_error(
				&report,
				asset.path,
				"sha256",
				"manifest version 2 needs a sha256 for every asset",
				report_value("64 hex characters"),
				report_value("missing"),
			)
		}
	}

	for &asset in manifest.assets {
		// A path outside the pack must never be read or hashed.
		if !vector_path_is_pack_relative(asset.path) {
			continue
		}
		full_path, join_err := os.join_path({pack_dir, asset.path}, context.temp_allocator)
		if join_err != nil {
			report_add_error(&report, asset.path, "path", "cannot build the asset path")
			continue
		}
		switch asset.kind {
		case "png":
			_asset_check_png(
				full_path,
				&asset,
				manifest.version >= 2,
				manifest.version >= 2,
				&report,
				allocator,
			)
		case "json":
			_asset_check_json(pack_dir, full_path, &asset, atlas, &report)
		case "wav":
			_asset_check_wav(full_path, &asset, manifest.version >= 2, &report)
		case "ogg":
			_asset_check_ogg(full_path, &asset, manifest.version >= 2, &audio, &report)
		}
	}

	_asset_check_pack_size(pack_dir, &report)
	_asset_check_web_load_size(&manifest, pack_dir, &report)

	if report.allocation_failed {
		return report, .Allocation_Failed
	}
	return report, .None
}

@(private)
_asset_check_read_atlas :: proc(
	data: []byte,
	file: string,
	report: ^Report,
) -> _Asset_Check_Atlas {
	fields: map[string]json.Value
	if json.unmarshal(data, &fields, allocator = context.temp_allocator) != nil {
		return {}
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)

	atlas_value, atlas_found := fields["atlas"]
	if !atlas_found {
		return {}
	}
	atlas_object, atlas_ok := atlas_value.(json.Object)
	if !atlas_ok {
		report_add_error(report, file, "atlas", "atlas field must be an object")
		return {}
	}
	result := _Asset_Check_Atlas {
		present = true,
	}
	if image_value, found := atlas_object["image"]; found {
		image, image_ok := _asset_pack_json_string(image_value)
		if !image_ok {
			report_add_error(report, file, "atlas.image", "atlas image must be a string")
		} else {
			cloned, clone_err := strings.clone(image, context.temp_allocator)
			if clone_err != nil {
				report_add_error(report, file, "atlas.image", "allocation failed")
			} else {
				result.image = cloned
			}
		}
	}
	if descriptor_value, found := atlas_object["descriptor"]; found {
		descriptor, descriptor_ok := _asset_pack_json_string(descriptor_value)
		if !descriptor_ok {
			report_add_error(report, file, "atlas.descriptor", "atlas descriptor must be a string")
		} else {
			cloned, clone_err := strings.clone(descriptor, context.temp_allocator)
			if clone_err != nil {
				report_add_error(report, file, "atlas.descriptor", "allocation failed")
			} else {
				result.descriptor = cloned
			}
		}
	}
	if max_width_value, found := atlas_object["max_width"]; found {
		max_width, max_width_ok := _asset_pack_json_int(max_width_value)
		if !max_width_ok {
			report_add_error(report, file, "atlas.max_width", "atlas max_width must be an integer")
		} else if max_width < 1 || max_width > ASSET_CHECK_MAX_ATLAS_SIZE {
			report_add_error(
				report,
				file,
				"atlas.max_width",
				"atlas max_width must be from 1 to the atlas limit",
				report_value(fmt.tprintf("1 to %d", ASSET_CHECK_MAX_ATLAS_SIZE)),
				report_value(fmt.tprintf("%d", max_width)),
			)
		} else {
			result.max_width = max_width
		}
	}
	if max_height_value, found := atlas_object["max_height"]; found {
		max_height, max_height_ok := _asset_pack_json_int(max_height_value)
		if !max_height_ok {
			report_add_error(
				report,
				file,
				"atlas.max_height",
				"atlas max_height must be an integer",
			)
		} else if max_height < 1 || max_height > ASSET_CHECK_MAX_ATLAS_SIZE {
			report_add_error(
				report,
				file,
				"atlas.max_height",
				"atlas max_height must be from 1 to the atlas limit",
				report_value(fmt.tprintf("1 to %d", ASSET_CHECK_MAX_ATLAS_SIZE)),
				report_value(fmt.tprintf("%d", max_height)),
			)
		} else {
			result.max_height = max_height
		}
	}
	return result
}

@(private)
_asset_check_safe_manifest :: proc(
	manifest: ^Manifest,
	allocator: runtime.Allocator,
) -> (
	safe: Manifest,
	ok: bool,
) {
	safe = manifest^
	assets, assets_err := make([]Manifest_Asset, len(manifest.assets), allocator)
	if assets_err != nil {
		return {}, false
	}
	count := 0
	for asset in manifest.assets {
		if vector_path_is_pack_relative(asset.path) {
			assets[count] = asset
			count += 1
		}
	}
	safe.assets = assets[:count]
	return safe, true
}

@(private)
_asset_check_validate_palette :: proc(manifest: ^Manifest, pack_dir: string, report: ^Report) {
	if manifest.palette == "" {
		return
	}
	if !vector_path_is_pack_relative(manifest.palette) {
		report_add_error(
			report,
			manifest.palette,
			"palette",
			"the manifest palette must be relative and stay inside the pack root",
			report_value("a relative path"),
			report_value(manifest.palette),
		)
		return
	}
	if !_asset_check_manifest_has_path(manifest, manifest.palette) {
		report_add_error(
			report,
			manifest.palette,
			"palette",
			"the manifest palette is not listed in the manifest",
			report_value("a listed asset"),
			report_value("missing"),
		)
	}
	full_path, join_err := os.join_path({pack_dir, manifest.palette}, context.temp_allocator)
	if join_err != nil {
		report_add_error(report, manifest.palette, "palette", "cannot build the palette path")
		return
	}
	if !os.is_file(full_path) {
		report_add_error(
			report,
			manifest.palette,
			"palette",
			"the manifest palette is missing",
			report_value("present"),
			report_value("missing"),
		)
	}
}

@(private)
_asset_check_validate_soundfont :: proc(
	manifest: ^Manifest,
	soundfont_path: string,
	report: ^Report,
) {
	if manifest.soundfont.name == "" {
		return
	}
	if !_manifest_is_sha256(manifest.soundfont.sha256) {
		report_add_error(
			report,
			ASSET_CHECK_MANIFEST_FILE,
			"soundfont.sha256",
			"soundfont sha256 must be 64 lowercase hex characters",
			report_value("64 lowercase hex characters"),
			report_value(manifest.soundfont.sha256),
		)
		return
	}
	if soundfont_path == "" {
		report_add_warning(
			report,
			ASSET_CHECK_MANIFEST_FILE,
			"soundfont.sha256",
			"the soundfont hash was not verified; pass --soundfont to check it",
		)
		return
	}
	digest, hash_err := manifest_sha256_file(soundfont_path, context.temp_allocator)
	if hash_err != .None {
		report_add_error(report, soundfont_path, "soundfont", "cannot hash the soundfont file")
		return
	}
	if digest != manifest.soundfont.sha256 {
		report_add_error(
			report,
			soundfont_path,
			"soundfont.sha256",
			"soundfont hash does not match the manifest",
			report_value(manifest.soundfont.sha256),
			report_value(digest),
		)
	}
}

@(private)
_asset_check_validate_atlas :: proc(
	manifest: ^Manifest,
	pack_dir: string,
	atlas: _Asset_Check_Atlas,
	report: ^Report,
) {
	if !atlas.present {
		return
	}
	_asset_check_validate_atlas_file(
		manifest,
		pack_dir,
		atlas.image,
		"atlas.image",
		"image",
		report,
	)
	_asset_check_validate_atlas_file(
		manifest,
		pack_dir,
		atlas.descriptor,
		"atlas.descriptor",
		"descriptor",
		report,
	)
}

@(private)
_asset_check_validate_atlas_file :: proc(
	manifest: ^Manifest,
	pack_dir, path, field, label: string,
	report: ^Report,
) {
	if path == "" {
		article := "a"
		if label == "image" {
			article = "an"
		}
		report_add_error(
			report,
			ASSET_CHECK_MANIFEST_FILE,
			field,
			fmt.tprintf("atlas needs %s %s path", article, label),
		)
		return
	}
	if !vector_path_is_pack_relative(path) {
		report_add_error(
			report,
			path,
			field,
			fmt.tprintf("atlas %s must be relative and stay inside the pack root", label),
			report_value("a relative path"),
			report_value(path),
		)
		return
	}
	if !_asset_check_manifest_has_path(manifest, path) {
		report_add_error(
			report,
			path,
			field,
			fmt.tprintf("atlas %s is not listed in the manifest", label),
			report_value("a listed asset"),
			report_value("missing"),
		)
		return
	}
	full_path, join_err := os.join_path({pack_dir, path}, context.temp_allocator)
	if join_err != nil {
		report_add_error(report, path, field, "cannot build the atlas path")
		return
	}
	if !os.is_file(full_path) {
		report_add_error(
			report,
			path,
			"path",
			fmt.tprintf("the atlas %s is missing", label),
			report_value("present"),
			report_value("missing"),
		)
	}
}

@(private)
_asset_check_manifest_has_path :: proc(manifest: ^Manifest, path: string) -> bool {
	for asset in manifest.assets {
		if asset.path == path {
			return true
		}
	}
	return false
}

@(private)
_asset_check_png :: proc(
	full_path: string,
	asset: ^Manifest_Asset,
	require_max_colors: bool,
	compare_alpha: bool,
	report: ^Report,
	allocator: runtime.Allocator,
) {
	decoded, load_err := png.load_from_file(full_path, {.alpha_add_if_missing}, allocator)
	if load_err != nil {
		report_add_error(
			report,
			asset.path,
			"png",
			"cannot load the PNG file",
			report_value("a valid PNG"),
			report_value("unreadable"),
		)
		return
	}
	defer image.destroy(decoded, allocator)

	width, width_ok, width_present := _asset_check_field_int(asset, "width")
	if !width_present {
		report_add_error(report, asset.path, "width", "PNG entry needs a width")
	} else if !width_ok {
		report_add_error(report, asset.path, "width", "PNG width must be an integer")
	} else if width != decoded.width {
		report_add_error(
			report,
			asset.path,
			"width",
			"PNG width does not match the manifest",
			report_value(fmt.tprintf("%d", width)),
			report_value(fmt.tprintf("%d", decoded.width)),
		)
	}
	height, height_ok, height_present := _asset_check_field_int(asset, "height")
	if !height_present {
		report_add_error(report, asset.path, "height", "PNG entry needs a height")
	} else if !height_ok {
		report_add_error(report, asset.path, "height", "PNG height must be an integer")
	} else if height != decoded.height {
		report_add_error(
			report,
			asset.path,
			"height",
			"PNG height does not match the manifest",
			report_value(fmt.tprintf("%d", height)),
			report_value(fmt.tprintf("%d", decoded.height)),
		)
	}

	alpha_value, alpha_ok, alpha_present := _asset_check_field_bool(asset, "alpha")
	if !alpha_present {
		report_add_error(report, asset.path, "alpha", "PNG entry needs an alpha field")
	} else if !alpha_ok {
		report_add_error(report, asset.path, "alpha", "PNG alpha must be a boolean")
	}
	has_alpha, color_count, stats_ok := _asset_check_image_stats(decoded)
	if !stats_ok {
		report_add_error(report, asset.path, "png", "PNG pixel data does not match its dimensions")
	} else if compare_alpha && alpha_present && alpha_ok && alpha_value != has_alpha {
		report_add_error(
			report,
			asset.path,
			"alpha",
			"PNG alpha use does not match the manifest",
			report_value(alpha_value ? "true" : "false"),
			report_value(has_alpha ? "true" : "false"),
		)
	}

	max_colors, max_ok, max_present := _asset_check_field_int(asset, "max_colors")
	if !max_present {
		if require_max_colors {
			report_add_error(
				report,
				asset.path,
				"max_colors",
				"manifest version 2 needs a max_colors for every PNG asset",
				report_value("zero or greater"),
				report_value("missing"),
			)
		}
	} else {
		if !max_ok {
			report_add_error(report, asset.path, "max_colors", "max_colors must be an integer")
		} else if max_colors < 0 {
			report_add_error(
				report,
				asset.path,
				"max_colors",
				"max_colors must be zero or greater",
			)
		} else if max_colors > 0 && color_count > max_colors {
			report_add_error(
				report,
				asset.path,
				"max_colors",
				"visible color count exceeds max_colors",
				report_value(fmt.tprintf("at most %d", max_colors)),
				report_value(fmt.tprintf("%d", color_count)),
			)
		}
	}
}

@(private)
_asset_check_json :: proc(
	pack_dir: string,
	full_path: string,
	asset: ^Manifest_Asset,
	atlas: _Asset_Check_Atlas,
	report: ^Report,
) {
	data, read_err := os.read_entire_file(full_path, context.temp_allocator)
	if read_err != nil {
		report_add_error(report, asset.path, "json", "cannot read the JSON file")
		return
	}
	fields: map[string]json.Value
	if json.unmarshal(data, &fields, allocator = context.temp_allocator) != nil {
		report_add_error(report, asset.path, "json", "JSON file is not valid")
		return
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)

	_, bones_found := fields["bones"]
	_, slots_found := fields["slots"]
	if bones_found && slots_found {
		compiled, rig_err := _rig_compiled_parse_into(
			data,
			asset.path,
			report,
			context.temp_allocator,
		)
		rig_compiled_destroy(&compiled, context.temp_allocator)
		if rig_err != .None && !report_has_errors(report) {
			report_add_error(
				report,
				asset.path,
				"",
				fmt.tprintf("compiled rig is not valid: %s", rig_error_string(rig_err)),
			)
		}
		return
	}

	tiles_value, tiles_found := fields["tiles"]
	if !tiles_found {
		return
	}
	tiles, tiles_ok := tiles_value.(json.Array)
	if !tiles_ok {
		report_add_error(report, asset.path, "tiles", "tiles must be an array")
		return
	}

	image_path := ""
	if atlas.descriptor == asset.path {
		image_path = atlas.image
	}
	if image_path == "" {
		image_path = _asset_check_descriptor_image(asset.path)
	}
	if image_path == "" {
		report_add_error(report, asset.path, "tiles", "atlas descriptor has no atlas image")
		return
	}
	if !vector_path_is_pack_relative(image_path) {
		report_add_error(
			report,
			image_path,
			"atlas.image",
			"atlas image must be relative and stay inside the pack root",
		)
		return
	}
	image_path_full, join_err := os.join_path({pack_dir, image_path}, context.temp_allocator)
	if join_err != nil {
		report_add_error(report, image_path, "path", "cannot build the atlas image path")
		return
	}
	if !os.is_file(image_path_full) {
		report_add_error(
			report,
			image_path,
			"path",
			"the atlas image for the descriptor is missing",
			report_value("present"),
			report_value("missing"),
		)
		return
	}
	image_width, image_height, size_ok := _asset_check_png_dimensions(
		image_path_full,
		context.temp_allocator,
	)
	if !size_ok {
		report_add_error(report, image_path, "png", "cannot read the atlas image size")
		return
	}
	max_width := ASSET_CHECK_MAX_ATLAS_SIZE
	max_height := ASSET_CHECK_MAX_ATLAS_SIZE
	if atlas.max_width > 0 {
		max_width = min(max_width, atlas.max_width)
	}
	if atlas.max_height > 0 {
		max_height = min(max_height, atlas.max_height)
	}
	if image_width > max_width || image_height > max_height {
		report_add_error(
			report,
			image_path,
			"png",
			"atlas image exceeds the maximum atlas size",
			report_value(fmt.tprintf("%dx%d or less", max_width, max_height)),
			report_value(fmt.tprintf("%dx%d", image_width, image_height)),
		)
	}

	seen, seen_err := make(map[string]bool, len(tiles), context.temp_allocator)
	if seen_err != nil {
		report_add_error(report, asset.path, "tiles", "allocation failed")
		return
	}
	defer delete(seen)
	for tile_value, index in tiles {
		field := fmt.tprintf("tiles[%d]", index)
		record, record_ok := tile_value.(json.Object)
		if !record_ok {
			report_add_error(report, asset.path, field, "tile must be an object")
			continue
		}
		name_value, name_found := record["name"]
		if !name_found {
			report_add_error(report, asset.path, field, "tile needs a name")
			continue
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			report_add_error(report, asset.path, field, "tile name must be a non-empty string")
			continue
		}
		if seen[name] {
			report_add_error(
				report,
				asset.path,
				field,
				"tile name appears more than once",
				report_value("a unique tile name"),
				report_value(name),
			)
			continue
		}
		seen[name] = true

		source_value, source_found := record["source"]
		if !source_found {
			report_add_error(report, asset.path, field, "tile needs a source rect")
			continue
		}
		source_array, source_ok := source_value.(json.Array)
		if !source_ok || len(source_array) != 4 {
			report_add_error(report, asset.path, field, "tile source must hold four integers")
			continue
		}
		source: [4]int
		source_numbers_ok := true
		for element, source_index in source_array {
			number, number_ok := _asset_pack_json_int(element)
			if !number_ok {
				source_numbers_ok = false
				break
			}
			source[source_index] = number
		}
		if !source_numbers_ok {
			report_add_error(report, asset.path, field, "tile source must hold four integers")
			continue
		}
		if source[2] <= 0 ||
		   source[3] <= 0 ||
		   source[0] < 0 ||
		   source[1] < 0 ||
		   source[0] > image_width - source[2] ||
		   source[1] > image_height - source[3] {
			report_add_error(
				report,
				asset.path,
				field,
				"tile rect is outside the atlas image",
				report_value("a rect inside the atlas image"),
				report_value(
					fmt.tprintf(
						"[%d, %d, %d, %d] in %dx%d",
						source[0],
						source[1],
						source[2],
						source[3],
						image_width,
						image_height,
					),
				),
			)
		}

		origin_value, origin_found := record["origin"]
		if !origin_found {
			continue
		}
		origin_array, origin_ok := origin_value.(json.Array)
		if !origin_ok || len(origin_array) != 2 {
			report_add_error(report, asset.path, field, "tile origin must hold two numbers")
			continue
		}
		origin: [2]f64
		origin_numbers_ok := true
		for element, origin_index in origin_array {
			number, number_ok := _asset_check_json_float(element)
			if !number_ok {
				origin_numbers_ok = false
				break
			}
			origin[origin_index] = number
		}
		if !origin_numbers_ok {
			report_add_error(report, asset.path, field, "tile origin must hold two numbers")
			continue
		}
		if !_geom_is_finite(origin[0]) || !_geom_is_finite(origin[1]) {
			report_add_error(
				report,
				asset.path,
				field,
				"tile origin must hold finite numbers",
				report_value("finite numbers"),
				report_value(fmt.tprintf("[%g, %g]", origin[0], origin[1])),
			)
		}
	}
}

@(private)
_Asset_Check_Audio :: struct {
	check_levels: bool,
}

// _Asset_Check_Wav holds the parts of a WAV file the check reads.
//
// peak is the largest absolute PCM sample as a fraction of 32767.
@(private)
_Asset_Check_Wav :: struct {
	sample_rate: int,
	channels:    int,
	frame_count: int,
	data_offset: int,
	data_size:   int,
	peak:        f64,
}

// _Asset_Check_Ogg holds the parts of an Ogg Vorbis file the check reads.
@(private)
_Asset_Check_Ogg :: struct {
	channels:      int,
	sample_rate:   int,
	total_samples: i64,
}

@(private)
_Asset_Check_Decode :: enum {
	Ok,
	Unavailable,
	Failed,
}

@(private)
_asset_check_manifest_needs_levels :: proc(manifest: ^Manifest) -> bool {
	for asset in manifest.assets {
		if asset.kind != "ogg" {
			continue
		}
		if _, found := asset.fields["peak"]; found {
			return true
		}
	}
	return false
}

@(private)
_asset_check_ffmpeg_available :: proc() -> bool {
	state, output, errors, exec_err := os.process_exec(
		{command = []string{"ffmpeg", "-version"}},
		context.temp_allocator,
	)
	defer delete(output, context.temp_allocator)
	defer delete(errors, context.temp_allocator)
	if exec_err != nil || !state.exited || state.exit_code != 0 {
		return false
	}
	return true
}

@(private)
_asset_check_wav :: proc(
	full_path: string,
	asset: ^Manifest_Asset,
	require_fields: bool,
	report: ^Report,
) {
	data, read_err := os.read_entire_file(full_path, context.temp_allocator)
	if read_err != nil {
		report_add_error(report, asset.path, "wav", "cannot read the WAV file")
		return
	}
	wav, wav_ok := _asset_check_wav_parse(asset.path, data, report)
	if !wav_ok {
		return
	}

	sample_rate, sample_rate_ok := _asset_check_audio_int_field(
		asset,
		"sample_rate",
		require_fields,
		"WAV",
		report,
	)
	channels, channels_ok := _asset_check_audio_int_field(
		asset,
		"channels",
		require_fields,
		"WAV",
		report,
	)
	if sample_rate_ok && sample_rate != wav.sample_rate {
		report_add_error(
			report,
			asset.path,
			"sample_rate",
			"WAV sample rate does not match the manifest",
			report_value(fmt.tprintf("%d", sample_rate)),
			report_value(fmt.tprintf("%d", wav.sample_rate)),
		)
	}
	if channels_ok && channels != wav.channels {
		report_add_error(
			report,
			asset.path,
			"channels",
			"WAV channel count does not match the manifest",
			report_value(fmt.tprintf("%d", channels)),
			report_value(fmt.tprintf("%d", wav.channels)),
		)
	}

	duration := f64(wav.frame_count) / f64(wav.sample_rate)
	if duration > ASSET_CHECK_MAX_SFX_SECONDS {
		report_add_error(
			report,
			asset.path,
			"duration",
			"WAV duration exceeds the SFX limit",
			report_value(fmt.tprintf("at most %g s", ASSET_CHECK_MAX_SFX_SECONDS)),
			report_value(fmt.tprintf("%g s", duration)),
		)
	}
	_asset_check_audio_duration(asset, "WAV", duration, require_fields, report)

	low, high, peak_ok := _asset_check_audio_peak(asset, require_fields, "WAV", report)
	if peak_ok && (wav.peak < low || wav.peak > high) {
		report_add_error(
			report,
			asset.path,
			"peak",
			"WAV peak is outside the manifest range",
			report_value(fmt.tprintf("[%g, %g]", low, high)),
			report_value(fmt.tprintf("%g", wav.peak)),
		)
	}
}

@(private)
_asset_check_wav_parse :: proc(
	file: string,
	data: []byte,
	report: ^Report,
) -> (
	result: _Asset_Check_Wav,
	ok: bool,
) {
	if len(data) < 12 {
		report_add_error(report, file, "wav", "WAV file is too short to hold a RIFF header")
		return {}, false
	}
	if !_asset_check_tag(data, 0, "RIFF") {
		report_add_error(report, file, "wav", "WAV file has no RIFF tag")
		return {}, false
	}
	if !_asset_check_tag(data, 8, "WAVE") {
		report_add_error(report, file, "wav", "WAV file has no WAVE tag")
		return {}, false
	}

	offset := 12
	fmt_found := false
	data_found := false
	format_tag: u16
	bits_per_sample: u16
	for offset < len(data) {
		if len(data) - offset < 8 {
			report_add_error(report, file, "wav", "WAV chunk header is truncated")
			return {}, false
		}
		is_fmt := _asset_check_tag(data, offset, "fmt ")
		is_data := _asset_check_tag(data, offset, "data")
		chunk_size := i64(_asset_check_u32le(data[offset + 4:offset + 8]))
		body := offset + 8
		if chunk_size > i64(len(data)) - i64(body) {
			field := "wav"
			if is_fmt {
				field = "fmt"
			} else if is_data {
				field = "data"
			}
			report_add_error(report, file, field, "WAV chunk size runs past the end of the file")
			return {}, false
		}
		chunk_end := body + int(chunk_size)

		if is_fmt && !fmt_found {
			if chunk_size < 16 {
				report_add_error(report, file, "fmt", "WAV fmt chunk is too short")
				return {}, false
			}
			format_tag = _asset_check_u16le(data[body:body + 2])
			result.channels = int(_asset_check_u16le(data[body + 2:body + 4]))
			result.sample_rate = int(_asset_check_u32le(data[body + 4:body + 8]))
			bits_per_sample = _asset_check_u16le(data[body + 14:body + 16])
			fmt_found = true
		} else if is_data && !data_found {
			result.data_offset = body
			result.data_size = int(chunk_size)
			data_found = true
		}

		next := chunk_end
		if int(chunk_size) % 2 != 0 {
			next += 1
		}
		if next > len(data) {
			report_add_error(
				report,
				file,
				"wav",
				"WAV chunk padding runs past the end of the file",
			)
			return {}, false
		}
		offset = next
	}

	if !fmt_found {
		report_add_error(report, file, "fmt", "WAV file has no fmt chunk")
		return {}, false
	}
	if !data_found {
		report_add_error(report, file, "data", "WAV file has no data chunk")
		return {}, false
	}
	if format_tag != 1 {
		report_add_error(
			report,
			file,
			"fmt",
			"WAV format must be PCM",
			report_value("PCM (1)"),
			report_value(fmt.tprintf("%d", format_tag)),
		)
		return {}, false
	}
	if bits_per_sample != 16 {
		report_add_error(
			report,
			file,
			"fmt",
			"WAV samples must be 16-bit",
			report_value("16 bits"),
			report_value(fmt.tprintf("%d bits", bits_per_sample)),
		)
		return {}, false
	}
	if result.channels <= 0 {
		report_add_error(report, file, "fmt", "WAV fmt chunk has no channels")
		return {}, false
	}
	if result.sample_rate <= 0 {
		report_add_error(report, file, "fmt", "WAV fmt chunk has no sample rate")
		return {}, false
	}

	bytes_per_frame := result.channels * 2
	if result.data_size % bytes_per_frame != 0 {
		report_add_error(report, file, "data", "WAV data chunk does not hold whole frames")
		return {}, false
	}
	result.frame_count = result.data_size / bytes_per_frame
	peak, peak_ok := _asset_check_pcm16_peak(
		data[result.data_offset:result.data_offset + result.data_size],
	)
	if !peak_ok {
		report_add_error(report, file, "data", "WAV data chunk has an odd byte count")
		return {}, false
	}
	result.peak = peak
	return result, true
}

@(private)
_asset_check_ogg :: proc(
	full_path: string,
	asset: ^Manifest_Asset,
	require_fields: bool,
	audio: ^_Asset_Check_Audio,
	report: ^Report,
) {
	data, read_err := os.read_entire_file(full_path, context.temp_allocator)
	if read_err != nil {
		report_add_error(report, asset.path, "ogg", "cannot read the OGG file")
		return
	}
	ogg, ogg_ok := _asset_check_ogg_parse(asset.path, data, report)
	if !ogg_ok {
		return
	}

	sample_rate, sample_rate_ok := _asset_check_audio_int_field(
		asset,
		"sample_rate",
		require_fields,
		"OGG",
		report,
	)
	channels, channels_ok := _asset_check_audio_int_field(
		asset,
		"channels",
		require_fields,
		"OGG",
		report,
	)
	if sample_rate_ok && sample_rate != ogg.sample_rate {
		report_add_error(
			report,
			asset.path,
			"sample_rate",
			"OGG sample rate does not match the manifest",
			report_value(fmt.tprintf("%d", sample_rate)),
			report_value(fmt.tprintf("%d", ogg.sample_rate)),
		)
	}
	if channels_ok && channels != ogg.channels {
		report_add_error(
			report,
			asset.path,
			"channels",
			"OGG channel count does not match the manifest",
			report_value(fmt.tprintf("%d", channels)),
			report_value(fmt.tprintf("%d", ogg.channels)),
		)
	}

	duration := f64(ogg.total_samples) / f64(ogg.sample_rate)
	if duration > ASSET_CHECK_MAX_MUSIC_SECONDS {
		report_add_error(
			report,
			asset.path,
			"duration",
			"OGG duration exceeds the music limit",
			report_value(fmt.tprintf("at most %g s", ASSET_CHECK_MAX_MUSIC_SECONDS)),
			report_value(fmt.tprintf("%g s", duration)),
		)
	}
	_asset_check_audio_duration(asset, "OGG", duration, require_fields, report)

	low, high, peak_ok := _asset_check_audio_peak(asset, require_fields, "OGG", report)
	if !peak_ok || !audio.check_levels {
		return
	}
	peak, decode := _asset_check_decode_ogg_peak(full_path)
	switch decode {
	case .Unavailable:
		report_add_warning(
			report,
			"",
			"audio",
			"ffmpeg is not available, so the OGG peak check is skipped",
		)
		audio.check_levels = false
	case .Failed:
		report_add_error(
			report,
			asset.path,
			"peak",
			"ffmpeg could not decode the OGG file",
			report_value("a decodable Ogg Vorbis file"),
			report_value("decode failed"),
		)
	case .Ok:
		if peak < low || peak > high {
			report_add_error(
				report,
				asset.path,
				"peak",
				"OGG peak is outside the manifest range",
				report_value(fmt.tprintf("[%g, %g]", low, high)),
				report_value(fmt.tprintf("%g", peak)),
			)
		}
	}
}

@(private)
_asset_check_ogg_parse :: proc(
	file: string,
	data: []byte,
	report: ^Report,
) -> (
	result: _Asset_Check_Ogg,
	ok: bool,
) {
	if len(data) == 0 {
		report_add_error(report, file, "ogg", "OGG file is empty")
		return {}, false
	}

	offset := 0
	page_count := 0
	last_granule: i64
	first_packet: []byte
	for offset < len(data) {
		remaining := len(data) - offset
		if remaining < 27 {
			if remaining >= 4 && _asset_check_tag(data, offset, "OggS") {
				report_add_error(report, file, "ogg", "Ogg page header is truncated")
			} else {
				report_add_error(
					report,
					file,
					"ogg",
					"Ogg file has trailing bytes after the last page",
				)
			}
			return {}, false
		}
		if !_asset_check_tag(data, offset, "OggS") {
			report_add_error(report, file, "ogg", "Ogg page does not start with OggS")
			return {}, false
		}
		if data[offset + 4] != 0 {
			report_add_error(report, file, "ogg", "Ogg page version must be zero")
			return {}, false
		}
		header_type := data[offset + 5]
		if page_count == 0 && header_type & 0x01 != 0 {
			report_add_error(report, file, "ogg", "first Ogg page continues another page")
			return {}, false
		}
		granule := i64(_asset_check_u64le(data[offset + 6:offset + 14]))
		segment_count := int(data[offset + 26])
		table_start := offset + 27
		if segment_count > len(data) - table_start {
			report_add_error(
				report,
				file,
				"ogg",
				"Ogg segment table runs past the end of the file",
			)
			return {}, false
		}

		body_size := 0
		for index in table_start ..< table_start + segment_count {
			body_size += int(data[index])
		}
		body_start := table_start + segment_count
		if body_size > len(data) - body_start {
			report_add_error(report, file, "ogg", "Ogg page body runs past the end of the file")
			return {}, false
		}
		page_end := body_start + body_size

		serial := _asset_check_u32le(data[offset + 14:offset + 18])
		if serial != AUDIO_OGG_SERIAL {
			report_add_error(
				report,
				file,
				"ogg",
				fmt.tprintf("Ogg page at offset %d has the wrong stream serial", offset),
				report_value(fmt.tprintf("%08x", AUDIO_OGG_SERIAL)),
				report_value(fmt.tprintf("%08x", serial)),
			)
			return {}, false
		}
		page_copy, page_copy_err := make([]byte, page_end - offset, context.temp_allocator)
		if page_copy_err != nil {
			report_add_error(report, file, "ogg", "allocation failed")
			return {}, false
		}
		copy(page_copy, data[offset:page_end])
		stored_crc := _asset_check_u32le(data[offset + 22:offset + 26])
		for index in 22 ..< 26 {
			page_copy[index] = 0
		}
		computed_crc := _audio_ogg_crc(page_copy)
		if stored_crc != computed_crc {
			report_add_error(
				report,
				file,
				"ogg",
				fmt.tprintf("Ogg page at offset %d has a bad CRC", offset),
				report_value(fmt.tprintf("%08x", computed_crc)),
				report_value(fmt.tprintf("%08x", stored_crc)),
			)
			return {}, false
		}

		if page_count == 0 {
			packet_size := 0
			packet_complete := false
			for index in 0 ..< segment_count {
				lacing := int(data[table_start + index])
				packet_size += lacing
				if lacing < 255 {
					packet_complete = true
					break
				}
			}
			if !packet_complete {
				report_add_error(
					report,
					file,
					"ogg",
					"first Ogg page does not hold a complete Vorbis header",
				)
				return {}, false
			}
			first_packet = data[body_start:body_start + packet_size]
		}

		last_granule = granule
		offset = page_end
		page_count += 1
	}

	if page_count == 0 {
		report_add_error(report, file, "ogg", "OGG file has no pages")
		return {}, false
	}
	if len(first_packet) < 7 ||
	   first_packet[0] != 0x01 ||
	   !_asset_check_tag(first_packet, 1, "vorbis") {
		report_add_error(
			report,
			file,
			"ogg",
			"first Ogg packet is not a Vorbis identification header",
		)
		return {}, false
	}
	if len(first_packet) < 30 {
		report_add_error(report, file, "ogg", "Vorbis identification header is truncated")
		return {}, false
	}
	result.channels = int(first_packet[11])
	result.sample_rate = int(_asset_check_u32le(first_packet[12:16]))
	if first_packet[29] != 1 {
		report_add_error(report, file, "ogg", "Vorbis identification header has no framing flag")
		return {}, false
	}
	if result.channels <= 0 {
		report_add_error(report, file, "ogg", "Vorbis identification header has no channels")
		return {}, false
	}
	if result.sample_rate <= 0 {
		report_add_error(report, file, "ogg", "Vorbis identification header has no sample rate")
		return {}, false
	}
	if last_granule < 0 {
		report_add_error(report, file, "ogg", "last Ogg page has no granule position")
		return {}, false
	}
	result.total_samples = last_granule
	return result, true
}

@(private)
_asset_check_decode_ogg_peak :: proc(
	full_path: string,
) -> (
	peak: f64,
	result: _Asset_Check_Decode,
) {
	command := []string {
		"ffmpeg",
		"-v",
		"error",
		"-i",
		full_path,
		"-f",
		"s16le",
		"-acodec",
		"pcm_s16le",
		"-",
	}
	state, output, errors, exec_err := os.process_exec({command = command}, context.temp_allocator)
	defer delete(output, context.temp_allocator)
	defer delete(errors, context.temp_allocator)
	if exec_err != nil {
		return 0, .Unavailable
	}
	if !state.exited || state.exit_code != 0 || len(output) == 0 {
		return 0, .Failed
	}
	pcm_peak, peak_ok := _asset_check_pcm16_peak(output)
	if !peak_ok {
		return 0, .Failed
	}
	return pcm_peak, .Ok
}

@(private)
_asset_check_audio_int_field :: proc(
	asset: ^Manifest_Asset,
	name: string,
	required: bool,
	label: string,
	report: ^Report,
) -> (
	value: int,
	ok: bool,
) {
	field_value, field_ok, field_present := _asset_check_field_int(asset, name)
	if !field_present {
		if required {
			report_add_error(
				report,
				asset.path,
				name,
				fmt.tprintf("manifest version 2 needs a %s for every %s asset", name, label),
				report_value("a positive integer"),
				report_value("missing"),
			)
		}
		return 0, false
	}
	if !field_ok {
		report_add_error(report, asset.path, name, fmt.tprintf("%s must be an integer", name))
		return 0, false
	}
	if field_value <= 0 {
		report_add_error(
			report,
			asset.path,
			name,
			fmt.tprintf("%s must be greater than zero", name),
		)
		return field_value, false
	}
	return field_value, true
}

@(private)
_asset_check_audio_duration :: proc(
	asset: ^Manifest_Asset,
	label: string,
	actual: f64,
	require_fields: bool,
	report: ^Report,
) {
	duration, duration_ok, duration_present := _asset_check_field_float(asset, "duration")
	tolerance, tolerance_ok, tolerance_present := _asset_check_field_float(asset, "tolerance")
	if !duration_present {
		if require_fields {
			report_add_error(
				report,
				asset.path,
				"duration",
				fmt.tprintf("manifest version 2 needs a duration for every %s asset", label),
				report_value("seconds"),
				report_value("missing"),
			)
		}
	} else if !duration_ok {
		report_add_error(report, asset.path, "duration", "duration must be a number")
	}
	if !tolerance_present {
		if require_fields {
			report_add_error(
				report,
				asset.path,
				"tolerance",
				fmt.tprintf("manifest version 2 needs a tolerance for every %s asset", label),
				report_value("seconds"),
				report_value("missing"),
			)
		}
	} else if !tolerance_ok {
		report_add_error(report, asset.path, "tolerance", "tolerance must be a number")
	} else if tolerance < 0 {
		report_add_error(report, asset.path, "tolerance", "tolerance must be zero or greater")
		tolerance_ok = false
	}
	if !duration_present || !duration_ok || !tolerance_present || !tolerance_ok {
		return
	}
	if math.abs(actual - duration) > tolerance {
		report_add_error(
			report,
			asset.path,
			"duration",
			fmt.tprintf("%s duration does not match the manifest", label),
			report_value(fmt.tprintf("%g +/- %g s", duration, tolerance)),
			report_value(fmt.tprintf("%g s", actual)),
		)
	}
}

@(private)
_asset_check_audio_peak :: proc(
	asset: ^Manifest_Asset,
	require_field: bool,
	label: string,
	report: ^Report,
) -> (
	low: f64,
	high: f64,
	ok: bool,
) {
	value, present := asset.fields["peak"]
	if !present {
		if require_field {
			report_add_error(
				report,
				asset.path,
				"peak",
				fmt.tprintf("manifest version 2 needs a peak for every %s asset", label),
				report_value("[low, high]"),
				report_value("missing"),
			)
		}
		return 0, 0, false
	}
	array, array_ok := value.(json.Array)
	if !array_ok || len(array) != 2 {
		report_add_error(report, asset.path, "peak", "peak must hold two numbers")
		return 0, 0, false
	}
	low_value, low_ok := _asset_check_json_float(array[0])
	high_value, high_ok := _asset_check_json_float(array[1])
	if !low_ok || !high_ok {
		report_add_error(report, asset.path, "peak", "peak must hold finite numbers")
		return 0, 0, false
	}
	if low_value > high_value {
		report_add_error(
			report,
			asset.path,
			"peak",
			"peak low must not exceed peak high",
			report_value("[low, high]"),
			report_value(fmt.tprintf("[%g, %g]", low_value, high_value)),
		)
		return 0, 0, false
	}
	return low_value, high_value, true
}

@(private)
_asset_check_field_float :: proc(
	asset: ^Manifest_Asset,
	name: string,
) -> (
	value: f64,
	ok: bool,
	present: bool,
) {
	field_value, found := asset.fields[name]
	if !found {
		return 0, false, false
	}
	number, number_ok := _asset_check_json_float(field_value)
	return number, number_ok, true
}

@(private)
_asset_check_pcm16_peak :: proc(data: []byte) -> (peak: f64, ok: bool) {
	if len(data) % 2 != 0 {
		return 0, false
	}
	for index := 0; index < len(data); index += 2 {
		value := i64(i16(_asset_check_u16le(data[index:index + 2])))
		if value < 0 {
			value = -value
		}
		fraction := f64(value) / 32767.0
		if fraction > peak {
			peak = fraction
		}
	}
	return peak, true
}

@(private)
_asset_check_tag :: proc(data: []byte, offset: int, tag: string) -> bool {
	if offset < 0 || offset > len(data) || len(tag) > len(data) - offset {
		return false
	}
	for index in 0 ..< len(tag) {
		if data[offset + index] != tag[index] {
			return false
		}
	}
	return true
}

@(private)
_asset_check_u16le :: proc(data: []byte) -> u16 {
	return u16(data[0]) | u16(data[1]) << 8
}

@(private)
_asset_check_u32le :: proc(data: []byte) -> u32 {
	return u32(data[0]) | u32(data[1]) << 8 | u32(data[2]) << 16 | u32(data[3]) << 24
}

@(private)
_asset_check_u64le :: proc(data: []byte) -> u64 {
	return(
		u64(data[0]) |
		u64(data[1]) << 8 |
		u64(data[2]) << 16 |
		u64(data[3]) << 24 |
		u64(data[4]) << 32 |
		u64(data[5]) << 40 |
		u64(data[6]) << 48 |
		u64(data[7]) << 56 \
	)
}

@(private)
_asset_check_pack_size :: proc(pack_dir: string, report: ^Report) {
	walker := os.walker_create(pack_dir)
	defer os.walker_destroy(&walker)
	total: i64
	for info in os.walker_walk(&walker) {
		if info.fullpath == "" || info.type == .Directory {
			continue
		}
		total += info.size
	}
	if error_path, walk_err := os.walker_error(&walker); walk_err != nil {
		report_add_error(report, error_path, "", "cannot walk the pack directory")
		return
	}
	if total > i64(ASSET_CHECK_MAX_PACK_BYTES) {
		report_add_error(
			report,
			pack_dir,
			"size",
			"pack size exceeds the maximum",
			report_value(fmt.tprintf("at most %d bytes", ASSET_CHECK_MAX_PACK_BYTES)),
			report_value(fmt.tprintf("%d bytes", total)),
		)
	}
}

// _asset_check_web_load_size sums the listed asset bytes a web build loads.
//
// Only a png, json, wav, or ogg asset counts. The check reads the manifest and
// does not walk the pack directory, so an unlisted file does not count.
@(private)
_asset_check_web_load_size :: proc(manifest: ^Manifest, pack_dir: string, report: ^Report) {
	total: i64
	for &asset in manifest.assets {
		switch asset.kind {
		case "png", "json", "wav", "ogg":
		case:
			continue
		}
		if !vector_path_is_pack_relative(asset.path) {
			continue
		}
		full_path, join_err := os.join_path({pack_dir, asset.path}, context.temp_allocator)
		if join_err != nil {
			continue
		}
		info, stat_err := os.stat(full_path, context.temp_allocator)
		if stat_err != nil {
			continue
		}
		total += info.size
	}
	if total > i64(ASSET_CHECK_MAX_WEB_LOAD_BYTES) {
		report_add_error(
			report,
			pack_dir,
			"web_load",
			"web load exceeds the maximum",
			report_value(fmt.tprintf("at most %d bytes", ASSET_CHECK_MAX_WEB_LOAD_BYTES)),
			report_value(fmt.tprintf("%d bytes", total)),
		)
	}
}

@(private)
_asset_check_png_dimensions :: proc(
	full_path: string,
	allocator: runtime.Allocator,
) -> (
	width: int,
	height: int,
	ok: bool,
) {
	decoded, load_err := png.load_from_file(full_path, {}, allocator)
	if load_err != nil {
		return 0, 0, false
	}
	defer image.destroy(decoded, allocator)
	return decoded.width, decoded.height, true
}

@(private)
_asset_check_image_stats :: proc(decoded: ^image.Image) -> (alpha: bool, colors: int, ok: bool) {
	if decoded.width <= 0 || decoded.height <= 0 {
		return false, 0, false
	}
	if len(decoded.pixels.buf) != decoded.width * decoded.height * 4 {
		return false, 0, false
	}
	seen, seen_err := make(map[RGBA_Pixel]bool, 16, context.temp_allocator)
	if seen_err != nil {
		return false, 0, false
	}
	defer delete(seen)
	for index := 0; index + 3 < len(decoded.pixels.buf); index += 4 {
		pixel := RGBA_Pixel {
			decoded.pixels.buf[index + 0],
			decoded.pixels.buf[index + 1],
			decoded.pixels.buf[index + 2],
			decoded.pixels.buf[index + 3],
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
_asset_check_field_int :: proc(
	asset: ^Manifest_Asset,
	name: string,
) -> (
	value: int,
	ok: bool,
	present: bool,
) {
	field_value, found := asset.fields[name]
	if !found {
		return 0, false, false
	}
	number, number_ok := _asset_pack_json_int(field_value)
	return number, number_ok, true
}

@(private)
_asset_check_field_bool :: proc(
	asset: ^Manifest_Asset,
	name: string,
) -> (
	value: bool,
	ok: bool,
	present: bool,
) {
	field_value, found := asset.fields[name]
	if !found {
		return false, false, false
	}
	boolean, boolean_ok := field_value.(json.Boolean)
	return bool(boolean), boolean_ok, true
}

@(private)
_asset_check_json_float :: proc(value: json.Value) -> (result: f64, ok: bool) {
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
_asset_check_descriptor_image :: proc(descriptor: string) -> string {
	if !strings.has_suffix(descriptor, ".json") {
		return ""
	}
	return strings.concatenate(
		{descriptor[:len(descriptor) - len(".json")], ".png"},
		context.temp_allocator,
	)
}
