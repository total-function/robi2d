package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:image"
import "core:image/png"
import "core:os"
import "core:strings"

// ASSET_CHECK_MAX_ATLAS_SIZE is the largest allowed atlas width or height.
//
// It matches the pack loader limit so a pack that asset_pack_load accepts cannot
// be rejected by asset_check for its configured atlas size alone.
ASSET_CHECK_MAX_ATLAS_SIZE :: ASSET_PACK_MAX_ATLAS_SIZE

// ASSET_CHECK_MAX_PACK_BYTES is the largest total size of a checked pack.
ASSET_CHECK_MAX_PACK_BYTES :: 16 * 1024 * 1024

// ASSET_CHECK_MANIFEST_FILE is the manifest name inside a pack directory.
ASSET_CHECK_MANIFEST_FILE :: "manifest.json"

// ASSET_CHECK_REPORT_FILE is the report name a check ignores.
ASSET_CHECK_REPORT_FILE :: "report.json"

// ASSET_CHECK_README_FILE is a documentation name a check ignores.
ASSET_CHECK_README_FILE :: "README.md"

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
// listed file, and validates every PNG and JSON asset. A JSON object with a
// tiles array is treated as an atlas descriptor. Its tile names must be unique,
// every tile rect must lie inside the atlas image, and every origin must be
// finite. The atlas image and descriptor must be pack-relative, listed in the
// manifest, and present on disk.
//
// It also caps an atlas side at ASSET_CHECK_MAX_ATLAS_SIZE, or at the manifest
// atlas maximum when that is smaller, and caps the total pack size at
// ASSET_CHECK_MAX_PACK_BYTES. A version 2 manifest needs a sha256 and a
// max_colors for every PNG asset; a version 1 manifest may omit them. A
// max_colors of 0 means no limit. A version 2 alpha flag means some pixel is
// non-opaque, and the check compares it with the PNG. A version 1 alpha flag
// means the PNG has an alpha channel, so the check does not compare its value.
// manifest.json, report.json, and README.md are not listed in the manifest. When
// the manifest has a palette field, the palette must be pack-relative, listed,
// and present. The caller owns report and frees it with report_destroy. Pack
// problems are report errors; err is .None when the check ran.
asset_check :: proc(
	pack_dir: string,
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

	atlas := _asset_check_read_atlas(data, ASSET_CHECK_MANIFEST_FILE, &report)
	if report.allocation_failed {
		return report, .Allocation_Failed
	}
	_asset_check_validate_atlas(&manifest, pack_dir, atlas, &report)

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
		}
	}

	_asset_check_pack_size(pack_dir, &report)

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
