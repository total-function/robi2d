package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:image"
import "core:image/png"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

// ASSET_PREVIEW_SPRITES_FILE is the preview image name.
ASSET_PREVIEW_SPRITES_FILE :: "sprites.png"

// ASSET_PREVIEW_JSON_FILE is the preview descriptor name.
ASSET_PREVIEW_JSON_FILE :: "preview.json"

// ASSET_PREVIEW_CELL_SIZE is the side length of one preview cell in pixels.
ASSET_PREVIEW_CELL_SIZE :: 64

// ASSET_PREVIEW_PADDING is the gap around and between preview cells.
ASSET_PREVIEW_PADDING :: 8

// ASSET_PREVIEW_COLUMNS is the largest number of preview columns.
ASSET_PREVIEW_COLUMNS :: 8

// ASSET_PREVIEW_SWATCH is the side length of one palette swatch.
ASSET_PREVIEW_SWATCH :: 16

// _ASSET_PREVIEW_AUDIO_DIR is the directory that holds audio views.
@(private)
_ASSET_PREVIEW_AUDIO_DIR :: "audio"

// _ASSET_PREVIEW_WAVE_SUFFIX ends one waveform view file name.
@(private)
_ASSET_PREVIEW_WAVE_SUFFIX :: ".wave.png"

// _ASSET_PREVIEW_SPEC_SUFFIX ends one spectrogram view file name.
@(private)
_ASSET_PREVIEW_SPEC_SUFFIX :: ".spec.png"

// Asset_Preview_Error names a recoverable preview failure.
Asset_Preview_Error :: enum {
	None,
	Invalid_Argument,
	Missing_Manifest,
	Read_Failed,
	Invalid_Manifest,
	Unsupported_Version,
	Missing_Atlas_Descriptor,
	Missing_Atlas_Image,
	Invalid_Descriptor,
	Invalid_Rig,
	Duplicate_Cell,
	Duplicate_Audio_View,
	Write_Failed,
	Allocation_Failed,
	Ffmpeg_Missing,
}

// asset_preview_error_string returns a short message for a preview error.
asset_preview_error_string :: proc(err: Asset_Preview_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Invalid_Argument:
		return "invalid preview argument"
	case .Missing_Manifest:
		return "the pack has no manifest"
	case .Read_Failed:
		return "a preview source file could not be read"
	case .Invalid_Manifest:
		return "the manifest is not valid"
	case .Unsupported_Version:
		return "the manifest version is not supported"
	case .Missing_Atlas_Descriptor:
		return "the atlas descriptor is missing"
	case .Missing_Atlas_Image:
		return "the atlas image is missing"
	case .Invalid_Descriptor:
		return "the atlas descriptor has an unusable tile"
	case .Invalid_Rig:
		return "a compiled rig is missing or unusable"
	case .Duplicate_Cell:
		return "two preview cells have the same name"
	case .Duplicate_Audio_View:
		return "two audio views have the same name"
	case .Write_Failed:
		return "a preview file could not be written"
	case .Allocation_Failed:
		return "allocation failed"
	case .Ffmpeg_Missing:
		return "ffmpeg is not available on PATH"
	}
	return "unknown preview error"
}

@(private)
_Asset_Preview_Tile :: struct {
	name:   string,
	source: [4]int,
	origin: [2]f64,
}

@(private)
_Asset_Preview_Cell :: struct {
	name:        string,
	source:      string,
	source_rect: [4]int,
	image:       RGBA_Image,
	origin:      [2]f64,
	has_origin:  bool,
}

@(private)
_Asset_Preview_Cell_Record :: struct {
	rect:        [4]int,
	source:      string,
	source_rect: [4]int,
	// pivot is the atlas tile origin in atlas pixels. A standalone image leaves
	// it nil, so the field is absent from the JSON.
	pivot:       []f64 `json:",omitempty"`,
}

@(private)
_Asset_Preview_Sprites :: struct {
	width:  int,
	height: int,
}

@(private)
_Asset_Preview_Document :: struct {
	sprites: _Asset_Preview_Sprites,
	cells:   map[string]_Asset_Preview_Cell_Record,
}

@(private)
_Asset_Preview_Audio_View :: enum {
	Waveform,
	Spectrogram,
}

// asset_preview draws a contact sheet and descriptor for one output pack.
//
// Each atlas tile becomes one cell. A cell has a checkerboard background and,
// for atlas tiles, a cross at the tile origin. A standalone PNG becomes one
// cell. Images are scaled to fit with nearest-neighbor sampling. When the
// manifest names a palette, a palette strip is added below the grid. A pack
// built with no copied palette has no field, so it gets no strip and no warning.
//
// The call writes sprites.png and preview.json under out_dir. preview.json maps
// each cell name to its cell rect, source path, and source rect. An atlas tile
// also records `pivot`, its origin in atlas pixels. A standalone image has no
// `pivot` field. preview.json contains no absolute paths. The caller owns
// report and frees it with report_destroy.
asset_preview :: proc(
	pack_dir, out_dir: string,
	allocator := context.allocator,
) -> (
	report: Report,
	err: Asset_Preview_Error,
) {
	report = report_init(allocator)
	if pack_dir == "" || out_dir == "" {
		report_add_error(&report, "", "path", "asset preview needs a pack and output directory")
		return report, .Invalid_Argument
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
		report_add_error(&report, ASSET_CHECK_MANIFEST_FILE, "path", "the pack has no manifest")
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

	atlas := _asset_check_read_atlas(data, ASSET_CHECK_MANIFEST_FILE, &report)
	if report.allocation_failed {
		return report, .Allocation_Failed
	}
	if atlas.descriptor != "" {
		if !vector_path_is_pack_relative(atlas.descriptor) {
			report_add_error(
				&report,
				atlas.descriptor,
				"atlas.descriptor",
				"atlas descriptor must stay inside the pack root",
			)
			return report, .Missing_Atlas_Descriptor
		}
		descriptor_path, descriptor_join_err := os.join_path(
			{pack_dir, atlas.descriptor},
			context.temp_allocator,
		)
		if descriptor_join_err != nil || !os.is_file(descriptor_path) {
			report_add_error(
				&report,
				atlas.descriptor,
				"path",
				"the atlas descriptor is missing",
				report_value("present"),
				report_value("missing"),
			)
			return report, .Missing_Atlas_Descriptor
		}
	}

	palette: Palette
	have_palette := false
	if manifest.palette != "" && vector_path_is_pack_relative(manifest.palette) {
		palette_path, palette_join_err := os.join_path(
			{pack_dir, manifest.palette},
			context.temp_allocator,
		)
		if palette_join_err == nil && os.is_file(palette_path) {
			loaded, palette_err := palette_load_file(palette_path, allocator)
			if palette_err == .None {
				palette = loaded
				have_palette = true
			} else {
				report_add_warning(
					&report,
					manifest.palette,
					"palette",
					fmt.tprintf(
						"palette could not be loaded: %s",
						palette_error_string(palette_err),
					),
				)
			}
		} else {
			report_add_warning(
				&report,
				manifest.palette,
				"palette",
				"the manifest palette is missing",
			)
		}
	}
	defer if have_palette {
		palette_destroy(&palette)
	}

	cells: [dynamic]_Asset_Preview_Cell
	defer {
		for &cell in cells {
			png_write_image_destroy(&cell.image, allocator)
		}
		delete(cells)
	}
	cell_names, cell_names_err := make(
		map[string]bool,
		len(manifest.assets),
		context.temp_allocator,
	)
	if cell_names_err != nil {
		report_add_error(&report, "", "cells", "allocation failed")
		return report, .Allocation_Failed
	}
	defer delete(cell_names)

	atlas_images, atlas_images_err := make(map[string]bool, 4, context.temp_allocator)
	if atlas_images_err != nil {
		report_add_error(&report, "", "cells", "allocation failed")
		return report, .Allocation_Failed
	}
	defer delete(atlas_images)

	for &asset in manifest.assets {
		if asset.kind != "json" {
			continue
		}
		if !vector_path_is_pack_relative(asset.path) {
			report_add_error(
				&report,
				asset.path,
				"path",
				"asset path must be relative and stay inside the pack root",
			)
			continue
		}
		asset_path, asset_join_err := os.join_path({pack_dir, asset.path}, context.temp_allocator)
		if asset_join_err != nil {
			continue
		}
		tiles, is_descriptor, descriptor_ok := _asset_preview_read_descriptor(
			asset_path,
			asset.path,
			&report,
		)
		if !descriptor_ok {
			return report, .Invalid_Descriptor
		}
		if !is_descriptor {
			continue
		}
		image_path := ""
		if atlas.descriptor == asset.path {
			image_path = atlas.image
		}
		if image_path == "" {
			image_path = _asset_check_descriptor_image(asset.path)
		}
		if image_path == "" || !vector_path_is_pack_relative(image_path) {
			report_add_error(
				&report,
				asset.path,
				"tiles",
				"the atlas descriptor has no usable atlas image path",
			)
			return report, .Missing_Atlas_Image
		}
		image_full_path, image_join_err := os.join_path(
			{pack_dir, image_path},
			context.temp_allocator,
		)
		if image_join_err != nil || !os.is_file(image_full_path) {
			report_add_error(
				&report,
				image_path,
				"path",
				"the atlas image is missing",
				report_value("present"),
				report_value("missing"),
			)
			return report, .Missing_Atlas_Image
		}
		atlas_image, load_ok := _asset_preview_load_image(
			image_full_path,
			image_path,
			&report,
			allocator,
		)
		if !load_ok {
			return report, .Read_Failed
		}
		atlas_images[image_path] = true
		for tile in tiles {
			if tile.source[0] < 0 ||
			   tile.source[1] < 0 ||
			   tile.source[2] <= 0 ||
			   tile.source[3] <= 0 ||
			   tile.source[0] > atlas_image.width - tile.source[2] ||
			   tile.source[1] > atlas_image.height - tile.source[3] {
				report_add_error(
					&report,
					asset.path,
					"tiles",
					fmt.tprintf("tile %q rect is outside the atlas image", tile.name),
				)
				png_write_image_destroy(&atlas_image, allocator)
				return report, .Invalid_Descriptor
			}
			cropped, crop_ok := _asset_preview_crop(
				atlas_image,
				tile.source[0],
				tile.source[1],
				tile.source[2],
				tile.source[3],
				allocator,
			)
			if !crop_ok {
				png_write_image_destroy(&atlas_image, allocator)
				report_add_error(&report, asset.path, "tiles", "allocation failed")
				return report, .Allocation_Failed
			}
			if !_asset_preview_append_cell(
				&cells,
				&cell_names,
				_Asset_Preview_Cell {
					name = tile.name,
					source = image_path,
					source_rect = tile.source,
					image = cropped,
					origin = tile.origin,
					has_origin = true,
				},
				asset.path,
				&report,
				allocator,
			) {
				png_write_image_destroy(&atlas_image, allocator)
				return report, .Duplicate_Cell
			}
		}
		png_write_image_destroy(&atlas_image, allocator)
	}

	for &asset in manifest.assets {
		if asset.kind != "png" || atlas_images[asset.path] {
			continue
		}
		if !vector_path_is_pack_relative(asset.path) {
			report_add_error(
				&report,
				asset.path,
				"path",
				"asset path must be relative and stay inside the pack root",
			)
			continue
		}
		asset_path, asset_join_err := os.join_path({pack_dir, asset.path}, context.temp_allocator)
		if asset_join_err != nil {
			continue
		}
		loaded_image, load_ok := _asset_preview_load_image(
			asset_path,
			asset.path,
			&report,
			allocator,
		)
		if !load_ok {
			return report, .Read_Failed
		}
		if !_asset_preview_append_cell(
			&cells,
			&cell_names,
			_Asset_Preview_Cell {
				name = asset.path,
				source = asset.path,
				source_rect = {0, 0, loaded_image.width, loaded_image.height},
				image = loaded_image,
				has_origin = false,
			},
			asset.path,
			&report,
			allocator,
		) {
			return report, .Duplicate_Cell
		}
	}

	if !_asset_build_ensure_dir(out_dir) {
		report_add_error(&report, out_dir, "path", "cannot create the preview directory")
		return report, .Write_Failed
	}

	sheet, cells_rects, layout_err := _asset_preview_render(
		cells[:],
		&palette,
		have_palette,
		&report,
		allocator,
	)
	defer delete(cells_rects, context.temp_allocator)
	if layout_err != .None {
		return report, layout_err
	}
	defer png_write_image_destroy(&sheet, allocator)

	sprites_path, sprites_join_err := os.join_path(
		{out_dir, ASSET_PREVIEW_SPRITES_FILE},
		context.temp_allocator,
	)
	if sprites_join_err != nil {
		report_add_error(&report, out_dir, "path", "cannot build the sprites path")
		return report, .Write_Failed
	}
	ok, write_err := png_write_file(sprites_path, sheet, allocator)
	if !ok {
		report_add_error(
			&report,
			ASSET_PREVIEW_SPRITES_FILE,
			"path",
			png_write_error_string(write_err),
		)
		return report, .Write_Failed
	}

	records, records_err := make(
		map[string]_Asset_Preview_Cell_Record,
		len(cells),
		context.temp_allocator,
	)
	if records_err != nil {
		report_add_error(&report, "", "cells", "allocation failed")
		return report, .Allocation_Failed
	}
	defer delete(records)
	pivots, pivots_err := make([]f64, len(cells) * 2, allocator)
	if pivots_err != nil {
		report_add_error(&report, "", "cells", "allocation failed")
		return report, .Allocation_Failed
	}
	defer delete(pivots, allocator)
	for cell, index in cells {
		record := _Asset_Preview_Cell_Record {
			rect        = cells_rects[index],
			source      = cell.source,
			source_rect = cell.source_rect,
		}
		if cell.has_origin {
			pivots[index * 2] = cell.origin[0]
			pivots[index * 2 + 1] = cell.origin[1]
			record.pivot = pivots[index * 2:index * 2 + 2]
		}
		records[cell.name] = record
	}
	document := _Asset_Preview_Document {
		sprites = _Asset_Preview_Sprites{width = sheet.width, height = sheet.height},
		cells = records,
	}
	preview_data, marshal_ok := _asset_preview_marshal(document, allocator)
	if !marshal_ok {
		report_add_error(&report, ASSET_PREVIEW_JSON_FILE, "", "cannot build the preview JSON")
		return report, .Write_Failed
	}
	defer delete(preview_data, allocator)

	preview_path, preview_join_err := os.join_path(
		{out_dir, ASSET_PREVIEW_JSON_FILE},
		context.temp_allocator,
	)
	if preview_join_err != nil {
		report_add_error(&report, out_dir, "path", "cannot build the preview path")
		return report, .Write_Failed
	}
	if preview_write_err := os.write_entire_file(preview_path, preview_data);
	   preview_write_err != nil {
		report_add_error(
			&report,
			ASSET_PREVIEW_JSON_FILE,
			"path",
			"cannot write the preview descriptor",
		)
		return report, .Write_Failed
	}

	rig_err, rigs_ok := _rig_preview_write_rig_assets(
		pack_dir,
		out_dir,
		&manifest,
		&report,
		allocator,
	)
	if !rigs_ok {
		return report, rig_err
	}

	audio_err, audio_ok := _asset_preview_write_audio_views(
		pack_dir,
		out_dir,
		&manifest,
		&report,
		allocator,
	)
	if !audio_ok {
		return report, audio_err
	}

	return report, .None
}

@(private)
_asset_preview_read_descriptor :: proc(
	full_path, relative_path: string,
	report: ^Report,
) -> (
	tiles: []_Asset_Preview_Tile,
	is_descriptor: bool,
	ok: bool,
) {
	data, read_err := os.read_entire_file(full_path, context.temp_allocator)
	if read_err != nil {
		report_add_error(report, relative_path, "json", "cannot read the JSON file")
		return nil, false, false
	}
	fields: map[string]json.Value
	if json.unmarshal(data, &fields, allocator = context.temp_allocator) != nil {
		report_add_error(report, relative_path, "json", "JSON file is not valid")
		return nil, false, false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)

	tiles_value, tiles_found := fields["tiles"]
	if !tiles_found {
		return nil, false, true
	}
	tile_values, tiles_ok := tiles_value.(json.Array)
	if !tiles_ok {
		report_add_error(report, relative_path, "tiles", "tiles must be an array")
		return nil, true, false
	}
	result, result_err := make([]_Asset_Preview_Tile, len(tile_values), context.temp_allocator)
	if result_err != nil {
		report_add_error(report, relative_path, "tiles", "allocation failed")
		return nil, true, false
	}
	for tile_value, index in tile_values {
		field := fmt.tprintf("tiles[%d]", index)
		record, record_ok := tile_value.(json.Object)
		if !record_ok {
			report_add_error(report, relative_path, field, "tile must be an object")
			return nil, true, false
		}
		name_value, name_found := record["name"]
		if !name_found {
			report_add_error(report, relative_path, field, "tile needs a name")
			return nil, true, false
		}
		name, name_ok := _asset_pack_json_string(name_value)
		if !name_ok || name == "" {
			report_add_error(report, relative_path, field, "tile name must be a non-empty string")
			return nil, true, false
		}
		cloned_name, clone_err := strings.clone(name, context.temp_allocator)
		if clone_err != nil {
			report_add_error(report, relative_path, field, "allocation failed")
			return nil, true, false
		}
		result[index].name = cloned_name

		source_value, source_found := record["source"]
		if !source_found {
			report_add_error(report, relative_path, field, "tile needs a source rect")
			return nil, true, false
		}
		source_array, source_ok := source_value.(json.Array)
		if !source_ok || len(source_array) != 4 {
			report_add_error(report, relative_path, field, "tile source must hold four integers")
			return nil, true, false
		}
		for element, source_index in source_array {
			number, number_ok := _asset_pack_json_int(element)
			if !number_ok {
				report_add_error(
					report,
					relative_path,
					field,
					"tile source must hold four integers",
				)
				return nil, true, false
			}
			result[index].source[source_index] = number
		}

		if origin_value, origin_found := record["origin"]; origin_found {
			origin_array, origin_ok := origin_value.(json.Array)
			if !origin_ok || len(origin_array) != 2 {
				report_add_error(report, relative_path, field, "tile origin must hold two numbers")
				return nil, true, false
			}
			for element, origin_index in origin_array {
				number, number_ok := _asset_check_json_float(element)
				if !number_ok {
					report_add_error(
						report,
						relative_path,
						field,
						"tile origin must hold two numbers",
					)
					return nil, true, false
				}
				result[index].origin[origin_index] = number
			}
		}
	}
	return result, true, true
}

@(private)
_asset_preview_load_image :: proc(
	full_path, relative_path: string,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	image_result: RGBA_Image,
	ok: bool,
) {
	decoded, load_err := png.load_from_file(full_path, {.alpha_add_if_missing}, allocator)
	if load_err != nil {
		report_add_error(
			report,
			relative_path,
			"png",
			"cannot load the PNG file",
			report_value("a valid PNG"),
			report_value("unreadable"),
		)
		return {}, false
	}
	defer image.destroy(decoded, allocator)
	if decoded.width <= 0 || decoded.height <= 0 {
		report_add_error(report, relative_path, "png", "PNG has no pixels")
		return {}, false
	}
	if len(decoded.pixels.buf) != decoded.width * decoded.height * 4 {
		report_add_error(report, relative_path, "png", "PNG pixel data has the wrong size")
		return {}, false
	}
	converted, create_err := png_write_image_create(decoded.width, decoded.height, allocator)
	if create_err != .None {
		report_add_error(report, relative_path, "png", png_write_error_string(create_err))
		return {}, false
	}
	copy(converted.pixels, decoded.pixels.buf[:])
	return converted, true
}

@(private)
_asset_preview_crop :: proc(
	source: RGBA_Image,
	x, y, width, height: int,
	allocator: runtime.Allocator,
) -> (
	cropped: RGBA_Image,
	ok: bool,
) {
	created, create_err := png_write_image_create(width, height, allocator)
	if create_err != .None {
		return {}, false
	}
	source_stride := source.width * 4
	destination_stride := width * 4
	for row in 0 ..< height {
		source_start := (y + row) * source_stride + x * 4
		destination_start := row * destination_stride
		copy(
			created.pixels[destination_start:destination_start + destination_stride],
			source.pixels[source_start:source_start + destination_stride],
		)
	}
	return created, true
}

@(private)
_asset_preview_append_cell :: proc(
	cells: ^[dynamic]_Asset_Preview_Cell,
	names: ^map[string]bool,
	cell: _Asset_Preview_Cell,
	file: string,
	report: ^Report,
	allocator: runtime.Allocator,
) -> bool {
	if names^[cell.name] {
		failed_image := cell.image
		png_write_image_destroy(&failed_image, allocator)
		report_add_error(
			report,
			file,
			"cells",
			fmt.tprintf("cell name %q appears more than once", cell.name),
			report_value("a unique cell name"),
			report_value(cell.name),
		)
		return false
	}
	_, append_err := append(cells, cell)
	if append_err != nil {
		failed_image := cell.image
		png_write_image_destroy(&failed_image, allocator)
		report_add_error(report, file, "cells", "allocation failed")
		return false
	}
	names^[cell.name] = true
	return true
}

@(private)
_asset_preview_render :: proc(
	cells: []_Asset_Preview_Cell,
	palette: ^Palette,
	have_palette: bool,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	sheet: RGBA_Image,
	rects: [][4]int,
	err: Asset_Preview_Error,
) {
	columns := 0
	rows := 0
	if len(cells) > 0 {
		columns = min(ASSET_PREVIEW_COLUMNS, len(cells))
		rows = (len(cells) + columns - 1) / columns
	}
	grid_width := 0
	grid_height := 0
	if columns > 0 {
		grid_width = columns * ASSET_PREVIEW_CELL_SIZE + (columns + 1) * ASSET_PREVIEW_PADDING
		grid_height = rows * ASSET_PREVIEW_CELL_SIZE + (rows + 1) * ASSET_PREVIEW_PADDING
	}

	swatch_gap := 4
	palette_width := 0
	strip_height := 0
	if have_palette && len(palette.colors) > 0 {
		palette_width =
			ASSET_PREVIEW_PADDING +
			len(palette.colors) * (ASSET_PREVIEW_SWATCH + swatch_gap) +
			ASSET_PREVIEW_PADDING
		strip_height = ASSET_PREVIEW_PADDING + ASSET_PREVIEW_SWATCH + ASSET_PREVIEW_PADDING
	}
	sheet_width := max(1, max(grid_width, palette_width))
	sheet_height := max(1, grid_height + strip_height)

	created, create_err := png_write_image_create(sheet_width, sheet_height, allocator)
	if create_err != .None {
		report_add_error(report, "", "preview", png_write_error_string(create_err))
		err = .Invalid_Descriptor
		if create_err == .Allocation_Failed {
			err = .Allocation_Failed
		}
		return {}, nil, err
	}
	defer if err != .None {
		png_write_image_destroy(&created, allocator)
	}
	background := RGBA_Pixel{24, 24, 32, 255}
	checker_light := RGBA_Pixel{60, 60, 72, 255}
	checker_dark := RGBA_Pixel{40, 40, 50, 255}
	border := RGBA_Pixel{120, 120, 140, 255}
	cross := RGBA_Pixel{255, 96, 96, 255}
	preview_fill(&created, background)

	cell_rects, cell_rects_err := make([][4]int, len(cells), context.temp_allocator)
	if cell_rects_err != nil {
		report_add_error(report, "", "preview", "allocation failed")
		return {}, nil, .Allocation_Failed
	}
	for cell, index in cells {
		column := index % columns
		row := index / columns
		cell_x :=
			ASSET_PREVIEW_PADDING + column * (ASSET_PREVIEW_CELL_SIZE + ASSET_PREVIEW_PADDING)
		cell_y := ASSET_PREVIEW_PADDING + row * (ASSET_PREVIEW_CELL_SIZE + ASSET_PREVIEW_PADDING)
		cell_rects[index] = {cell_x, cell_y, ASSET_PREVIEW_CELL_SIZE, ASSET_PREVIEW_CELL_SIZE}

		_asset_preview_checker_cell(
			&created,
			cell_x,
			cell_y,
			ASSET_PREVIEW_CELL_SIZE,
			checker_light,
			checker_dark,
		)
		scaled_width := ASSET_PREVIEW_CELL_SIZE
		scaled_height := ASSET_PREVIEW_CELL_SIZE
		if cell.image.width * ASSET_PREVIEW_CELL_SIZE >=
		   cell.image.height * ASSET_PREVIEW_CELL_SIZE {
			scaled_height = max(1, cell.image.height * ASSET_PREVIEW_CELL_SIZE / cell.image.width)
		} else {
			scaled_width = max(1, cell.image.width * ASSET_PREVIEW_CELL_SIZE / cell.image.height)
		}
		scaled, scale_err := preview_scale_nearest(
			cell.image,
			scaled_width,
			scaled_height,
			allocator,
		)
		if scale_err != .None {
			report_add_error(report, "", "preview", preview_error_string(scale_err))
			err = .Invalid_Descriptor
			if scale_err == .Allocation_Failed {
				err = .Allocation_Failed
			}
			return {}, nil, err
		}
		offset_x := cell_x + (ASSET_PREVIEW_CELL_SIZE - scaled_width) / 2
		offset_y := cell_y + (ASSET_PREVIEW_CELL_SIZE - scaled_height) / 2
		preview_blit(&created, scaled, offset_x, offset_y)
		png_write_image_destroy(&scaled, allocator)
		preview_outline(
			&created,
			cell_x,
			cell_y,
			ASSET_PREVIEW_CELL_SIZE,
			ASSET_PREVIEW_CELL_SIZE,
			border,
		)
		if cell.has_origin && cell.source_rect[2] > 0 && cell.source_rect[3] > 0 {
			fraction_x := cell.origin[0] / f64(cell.source_rect[2])
			fraction_y := cell.origin[1] / f64(cell.source_rect[3])
			center_x := offset_x + int(math.round(fraction_x * f64(scaled_width)))
			center_y := offset_y + int(math.round(fraction_y * f64(scaled_height)))
			_asset_preview_cross(
				&created,
				cell_x,
				cell_y,
				ASSET_PREVIEW_CELL_SIZE,
				center_x,
				center_y,
				cross,
			)
		}
	}

	if have_palette && len(palette.colors) > 0 {
		strip_y := grid_height + ASSET_PREVIEW_PADDING
		for color, index in palette.colors {
			swatch_x := ASSET_PREVIEW_PADDING + index * (ASSET_PREVIEW_SWATCH + swatch_gap)
			preview_rect(
				&created,
				swatch_x,
				strip_y,
				ASSET_PREVIEW_SWATCH,
				ASSET_PREVIEW_SWATCH,
				color.color,
			)
			preview_outline(
				&created,
				swatch_x,
				strip_y,
				ASSET_PREVIEW_SWATCH,
				ASSET_PREVIEW_SWATCH,
				border,
			)
		}
	}

	err = .None
	return created, cell_rects, err
}

@(private)
_asset_preview_checker_cell :: proc(sheet: ^RGBA_Image, x, y, size: int, light, dark: RGBA_Pixel) {
	square := 8
	for pixel_y in 0 ..< size {
		for pixel_x in 0 ..< size {
			cell := (pixel_x / square) + (pixel_y / square)
			color := light if cell % 2 == 0 else dark
			png_write_image_set(sheet, x + pixel_x, y + pixel_y, color)
		}
	}
}

@(private)
_asset_preview_cross :: proc(
	sheet: ^RGBA_Image,
	cell_x, cell_y, cell_size: int,
	center_x, center_y: int,
	color: RGBA_Pixel,
) {
	arm := 4
	cx := clamp(center_x, cell_x, cell_x + cell_size - 1)
	cy := clamp(center_y, cell_y, cell_y + cell_size - 1)
	left := max(cell_x, cx - arm)
	right := min(cell_x + cell_size - 1, cx + arm)
	top := max(cell_y, cy - arm)
	bottom := min(cell_y + cell_size - 1, cy + arm)
	preview_line(sheet, left, cy, right, cy, color)
	preview_line(sheet, cx, top, cx, bottom, color)
}

@(private)
_asset_preview_marshal :: proc(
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

// _asset_preview_write_audio_views writes a waveform and a spectrogram for each
// OGG asset in the manifest.
//
// Tracks are processed in sorted path order. The views go in
// <out_dir>/audio/<name>.wave.png and <out_dir>/audio/<name>.spec.png. The name
// is the source file base name without ".ogg", or the parent directory name
// when the base name is the generic "music". Two tracks that map to the same
// name are rejected before ffmpeg runs. A pack with no OGG assets writes no
// directory and does not probe ffmpeg. A missing ffmpeg is one fatal error, not
// one error per track.
@(private)
_asset_preview_write_audio_views :: proc(
	pack_dir, out_dir: string,
	manifest: ^Manifest,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	err: Asset_Preview_Error,
	ok: bool,
) {
	tracks, tracks_err := make([dynamic]^Manifest_Asset, 0, len(manifest.assets), allocator)
	if tracks_err != nil {
		report_add_error(report, "", "audio", "allocation failed")
		return .Allocation_Failed, false
	}
	defer delete(tracks)
	for &asset in manifest.assets {
		if asset.kind == "ogg" {
			if _, append_err := append(&tracks, &asset); append_err != nil {
				report_add_error(report, "", "audio", "allocation failed")
				return .Allocation_Failed, false
			}
		}
	}
	if len(tracks) == 0 {
		return .None, true
	}
	slice.stable_sort_by(tracks[:], proc(a, b: ^Manifest_Asset) -> bool {
		return a.path < b.path
	})
	view_names, view_names_err := make(map[string]string, len(tracks), allocator)
	if view_names_err != nil {
		report_add_error(report, "", "audio", "allocation failed")
		return .Allocation_Failed, false
	}
	defer delete(view_names)
	for asset in tracks {
		name := _asset_preview_audio_view_name(asset.path)
		if first, found := view_names[name]; found {
			report_add_error(
				report,
				asset.path,
				"audio",
				fmt.tprintf("audio views %s and %s share the name %q", first, asset.path, name),
				report_value("one view name per track"),
				report_value(name),
			)
			return .Duplicate_Audio_View, false
		}
		view_names[name] = asset.path
	}
	if !_asset_preview_ffmpeg_available(allocator) {
		report_add_error(
			report,
			"ffmpeg",
			"audio",
			"ffmpeg is not on PATH, so no audio views were written",
		)
		return .Ffmpeg_Missing, false
	}

	audio_dir, audio_join_err := os.join_path(
		{out_dir, _ASSET_PREVIEW_AUDIO_DIR},
		context.temp_allocator,
	)
	if audio_join_err != nil {
		report_add_error(report, out_dir, "path", "cannot build the audio view directory path")
		return .Write_Failed, false
	}
	if !_asset_build_ensure_dir(audio_dir) {
		report_add_error(
			report,
			_ASSET_PREVIEW_AUDIO_DIR,
			"path",
			"cannot create the audio view directory",
		)
		return .Write_Failed, false
	}

	views := [?]_Asset_Preview_Audio_View{.Waveform, .Spectrogram}
	for asset in tracks {
		if !vector_path_is_pack_relative(asset.path) {
			report_add_error(
				report,
				asset.path,
				"path",
				"asset path must be relative and stay inside the pack root",
			)
			continue
		}
		source, source_join_err := os.join_path({pack_dir, asset.path}, context.temp_allocator)
		if source_join_err != nil {
			report_add_error(report, asset.path, "path", "cannot build the audio source path")
			continue
		}
		name := _asset_preview_audio_view_name(asset.path)
		for view in views {
			file_name := fmt.aprintf(
				"%s%s",
				name,
				_asset_preview_audio_view_suffix(view),
				allocator = context.temp_allocator,
			)
			output, output_join_err := os.join_path({audio_dir, file_name}, context.temp_allocator)
			if output_join_err != nil {
				report_add_error(report, asset.path, "path", "cannot build the audio view path")
				return .Write_Failed, false
			}
			command := _asset_preview_audio_command(source, output, view)
			state, standard_output, standard_error, exec_err := os.process_exec(
				{command = command[:]},
				allocator,
			)
			delete(standard_output, allocator)
			delete(standard_error, allocator)
			if exec_err != nil || !state.exited || state.exit_code != 0 {
				report_add_error(
					report,
					asset.path,
					"audio",
					fmt.tprintf("ffmpeg could not write %s", file_name),
				)
				return .Write_Failed, false
			}
		}
	}
	return .None, true
}

// _asset_preview_audio_view_name returns the view file stem for an OGG path.
//
// It keeps the last path segment and removes a trailing ".ogg". A generic
// "music" base name uses its parent directory instead. For example
// "shared/music/launcher.ogg" becomes "launcher" and
// "bullet_heaven/music.ogg" becomes "bullet_heaven".
@(private)
_asset_preview_audio_view_name :: proc(path: string) -> string {
	base := path
	parent := ""
	if slash := strings.last_index_byte(path, '/'); slash >= 0 {
		base = path[slash + 1:]
		parent = path[:slash]
	}
	if strings.has_suffix(base, ".ogg") {
		base = base[:len(base) - len(".ogg")]
	}
	if base != "music" {
		return base
	}
	if slash := strings.last_index_byte(parent, '/'); slash >= 0 {
		parent = parent[slash + 1:]
	}
	if parent == "" {
		return base
	}
	return parent
}

// _asset_preview_audio_view_suffix returns the file suffix for one view.
@(private)
_asset_preview_audio_view_suffix :: proc(view: _Asset_Preview_Audio_View) -> string {
	switch view {
	case .Waveform:
		return _ASSET_PREVIEW_WAVE_SUFFIX
	case .Spectrogram:
		return _ASSET_PREVIEW_SPEC_SUFFIX
	}
	return ""
}

// _asset_preview_audio_command returns the ffmpeg argument list for one view.
@(private)
_asset_preview_audio_command :: proc(
	source, output: string,
	view: _Asset_Preview_Audio_View,
) -> [11]string {
	filter := "showwavespic=s=640x128:colors=#C4C4D0"
	if view == .Spectrogram {
		filter = "showspectrumpic=s=640x256:legend=0"
	}
	return {
		"ffmpeg",
		"-y",
		"-loglevel",
		"error",
		"-i",
		source,
		"-lavfi",
		filter,
		"-frames:v",
		"1",
		output,
	}
}

// _asset_preview_ffmpeg_available reports whether ffmpeg answers a version
// probe. It runs before any view so a missing tool gives one clear error.
@(private)
_asset_preview_ffmpeg_available :: proc(allocator: runtime.Allocator) -> bool {
	command := []string{"ffmpeg", "-version"}
	state, standard_output, standard_error, exec_err := os.process_exec(
		{command = command},
		allocator,
	)
	delete(standard_output, allocator)
	delete(standard_error, allocator)
	return exec_err == nil && state.exited && state.exit_code == 0
}
