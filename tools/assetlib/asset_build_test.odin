package assetlib

import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import "core:slice"
import "core:strings"
import "core:testing"

@(private)
_ASSET_BUILD_TEST_ATLAS_SHEET :: `{
	"version": 1,
	"name": "shared_atlas",
	"parts": [
		{
			"name": "zulu",
			"size": [8, 8],
			"pivot": [4, 4],
			"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:red"}]
		},
		{
			"name": "alpha",
			"size": [16, 16],
			"pivot": [8, 8],
			"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 16, "h": 16, "fill": "palette:ink"}]
		}
	]
}`

@(private)
_ASSET_BUILD_TEST_IMAGE_SHEET :: `{
	"version": 1,
	"name": "shared_ui",
	"output": "shared/ui.png",
	"parts": [
		{
			"name": "logo",
			"size": [8, 8],
			"pivot": [4, 4],
			"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:white"}]
		}
	]
}`

@(private)
_ASSET_BUILD_TEST_RENDER_FAIL_SHEET :: `{
	"version": 1,
	"name": "shared_fail",
	"style": {"scale": 2},
	"parts": [
		{
			"name": "huge",
			"size": [4096, 4096],
			"pivot": [0, 0],
			"shapes": []
		}
	]
}`

@(private)
_ASSET_BUILD_TEST_NEGATIVE_PIVOT_SHEET :: `{
	"version": 1,
	"name": "shared_negative",
	"parts": [
		{
			"name": "offset",
			"size": [8, 8],
			"pivot": [-4, -5],
			"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:red"}]
		}
	]
}`

@(private)
_ASSET_BUILD_TEST_SCALED_PIVOT_SHEET :: `{
	"version": 1,
	"name": "shared_scaled",
	"style": {"scale": 2},
	"parts": [
		{
			"name": "scaled",
			"size": [8, 8],
			"pivot": [3, 5],
			"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:red"}]
		}
	]
}`

@(private)
_Asset_Build_Test_Tile :: struct {
	name:   string,
	source: [4]int,
	origin: [2]f64,
}

@(private)
_Asset_Build_Test_Descriptor :: struct {
	tiles:      []_Asset_Build_Test_Tile,
	animations: []json.Value,
}

@(test)
asset_build_writes_images_atlas_manifest_and_palette :: proc(t: ^testing.T) {
	// Given a source pack with one atlas sheet and one image sheet
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_mixed_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When the pack is built with the palette copied
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}
	testing.expect_value(t, report_error_count(&report), 0)

	// Then every output file is written
	files := []string {
		"manifest.json",
		"report.json",
		"palette.json",
		"shared/atlas.png",
		"shared/atlas.json",
		"shared/ui.png",
	}
	for relative in files {
		full_path := _asset_build_test_join(t, out_dir, relative)
		testing.expectf(t, os.is_file(full_path), "%s is missing", relative)
	}

	// And the copied palette matches the source bytes
	source_palette := _asset_build_test_join(t, source_dir, "palette.json")
	output_palette := _asset_build_test_join(t, out_dir, "palette.json")
	testing.expect(
		t,
		slice.equal(
			_asset_build_test_bytes(t, source_palette),
			_asset_build_test_bytes(t, output_palette),
		),
		"the palette copy differs from the source",
	)

	// And the manifest lists the version 2 fields in path order
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	manifest, manifest_err := manifest_load(manifest_path)
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	testing.expect_value(t, manifest.version, ASSET_BUILD_SCHEMA_VERSION)
	testing.expect_value(t, manifest.root, ".")
	testing.expect_value(t, manifest.palette, "palette.json")
	testing.expect_value(t, len(manifest.assets), 4)
	for asset, index in manifest.assets {
		testing.expectf(t, asset.sha256 != "", "%s has no sha256", asset.path)
		if index > 0 {
			testing.expectf(
				t,
				manifest.assets[index - 1].path < asset.path,
				"assets are not sorted by path",
			)
		}
	}

	// And the image sheet reports its rendered size and colors
	ui_asset, ui_found := _manifest_test_asset(&manifest, "shared/ui.png")
	if testing.expect(t, ui_found, "shared/ui.png is missing from the manifest") {
		testing.expect_value(t, _asset_build_test_asset_int(t, ui_asset, "width"), 8)
		testing.expect_value(t, _asset_build_test_asset_int(t, ui_asset, "height"), 8)
		testing.expect_value(t, _asset_build_test_asset_int(t, ui_asset, "max_colors"), 1)
		// path, type, sha256, width, height, alpha, max_colors
		testing.expect_value(t, len(ui_asset.fields), 4)
		testing.expect_value(
			t,
			_asset_build_test_asset_field_count(t, manifest_path, "shared/ui.png"),
			7,
		)
	}
	atlas_asset, atlas_found := _manifest_test_asset(&manifest, "shared/atlas.png")
	if testing.expect(t, atlas_found, "shared/atlas.png is missing from the manifest") {
		testing.expect_value(t, _asset_build_test_asset_int(t, atlas_asset, "width"), 27)
		testing.expect_value(t, _asset_build_test_asset_int(t, atlas_asset, "height"), 18)
	}

	// And the atlas descriptor is sorted by name with scaled origins
	descriptor_path := _asset_build_test_join(t, out_dir, "shared/atlas.json")
	descriptor: _Asset_Build_Test_Descriptor
	descriptor_data := _asset_build_test_bytes(t, descriptor_path)
	if !testing.expect(
		t,
		json.unmarshal(descriptor_data, &descriptor, allocator = context.temp_allocator) == nil,
		"the atlas descriptor is not valid JSON",
	) {
		return
	}
	testing.expect_value(t, len(descriptor.tiles), 2)
	testing.expect_value(t, len(descriptor.animations), 0)
	testing.expect_value(t, descriptor.tiles[0].name, "alpha")
	testing.expect_value(t, descriptor.tiles[0].source, [4]int{1, 1, 16, 16})
	testing.expect_value(t, descriptor.tiles[0].origin, [2]f64{8, 8})
	testing.expect_value(t, descriptor.tiles[1].name, "zulu")
	testing.expect_value(t, descriptor.tiles[1].source, [4]int{18, 1, 8, 8})
	testing.expect_value(t, descriptor.tiles[1].origin, [2]f64{4, 4})
}

@(test)
asset_build_is_deterministic :: proc(t: ^testing.T) {
	// Given one source pack and two output directories
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_repeat_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	first_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_first_*")
	if first_dir == "" {
		return
	}
	defer os.remove_all(first_dir)
	second_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_second_*")
	if second_dir == "" {
		return
	}
	defer os.remove_all(second_dir)

	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When the pack is built twice
	output_dirs := []string{first_dir, second_dir}
	for out_dir in output_dirs {
		report, err := asset_build(
			&pack,
			Asset_Build_Options{out_dir = out_dir, copy_palette = true},
		)
		report_destroy(&report)
		if !testing.expect_value(t, err, Asset_Build_Error.None) {
			return
		}
	}

	// Then every output file has identical bytes
	files := []string {
		"manifest.json",
		"report.json",
		"palette.json",
		"shared/atlas.png",
		"shared/atlas.json",
		"shared/ui.png",
	}
	for relative in files {
		first := _asset_build_test_bytes(t, _asset_build_test_join(t, first_dir, relative))
		second := _asset_build_test_bytes(t, _asset_build_test_join(t, second_dir, relative))
		testing.expectf(t, slice.equal(first, second), "%s differs between builds", relative)
	}
}

@(test)
asset_build_with_only_image_sheets_skips_the_atlas :: proc(t: ^testing.T) {
	// Given a pack with only an output sheet
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_images_*",
		false,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_images_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the image is written and no atlas file appears
	testing.expect(t, os.is_file(_asset_build_test_join(t, out_dir, "shared/ui.png")))
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "shared/atlas.png")),
		"an atlas image was written for a pack without atlas sheets",
	)
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "shared/atlas.json")),
		"an atlas descriptor was written for a pack without atlas sheets",
	)

	// And the manifest has no atlas object
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	fields: map[string]json.Value
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, manifest_path),
			&fields,
			allocator = context.temp_allocator,
		) ==
		nil,
		"the manifest is not valid JSON",
	) {
		return
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	_, has_atlas := fields["atlas"]
	testing.expect(t, !has_atlas, "the manifest lists an atlas that was not written")
}

@(test)
asset_build_with_only_atlas_sheets_writes_the_atlas :: proc(t: ^testing.T) {
	// Given a pack with only an atlas sheet
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_atlas_*",
		true,
		false,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_atlas_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = false})
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the atlas image and descriptor are written
	testing.expect(t, os.is_file(_asset_build_test_join(t, out_dir, "shared/atlas.png")))
	testing.expect(t, os.is_file(_asset_build_test_join(t, out_dir, "shared/atlas.json")))

	// And the manifest has the atlas object and no copied palette
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	fields: map[string]json.Value
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, manifest_path),
			&fields,
			allocator = context.temp_allocator,
		) ==
		nil,
		"the manifest is not valid JSON",
	) {
		return
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	_, has_palette := fields["palette"]
	testing.expect(t, !has_palette, "the manifest names a palette that was not copied")
	atlas_value, has_atlas := fields["atlas"]
	if !testing.expect(t, has_atlas, "the manifest has no atlas object") {
		return
	}
	atlas_object, atlas_ok := atlas_value.(json.Object)
	if !testing.expect(t, atlas_ok, "the manifest atlas field is not an object") {
		return
	}
	image_value, image_found := atlas_object["image"]
	if testing.expect(t, image_found, "the manifest atlas has no image") {
		image_path, image_ok := image_value.(json.String)
		testing.expect(t, image_ok, "the atlas image path is not a string")
		if image_ok {
			testing.expect_value(t, string(image_path), "shared/atlas.png")
		}
	}
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "palette.json")),
		"the palette was copied when copy_palette was false",
	)
}

@(test)
asset_build_without_palette_copy_passes_check_and_preview :: proc(t: ^testing.T) {
	// Given a source pack with an atlas sheet and an image sheet
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_no_palette_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_no_palette_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	preview_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_no_palette_preview_*")
	if preview_dir == "" {
		return
	}
	defer os.remove_all(preview_dir)

	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When the pack is built without copying the palette
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = false},
	)
	defer report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}

	// Then the manifest has no palette field
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	fields: map[string]json.Value
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, manifest_path),
			&fields,
			allocator = context.temp_allocator,
		) ==
		nil,
		"the manifest is not valid JSON",
	) {
		return
	}
	_, has_palette := fields["palette"]
	json.destroy_value(json.Object(fields), context.temp_allocator)
	testing.expect(t, !has_palette, "the manifest names a palette that was not copied")

	// And the check accepts the pack
	check_report, check_err := asset_check(out_dir)
	defer report_destroy(&check_report)
	testing.expect_value(t, check_err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&check_report), 0)

	// And the preview warns about nothing
	preview_report, preview_err := asset_preview(out_dir, preview_dir)
	defer report_destroy(&preview_report)
	testing.expect_value(t, preview_err, Asset_Preview_Error.None)
	testing.expect_value(t, report_error_count(&preview_report), 0)
	testing.expect_value(t, report_warning_count(&preview_report), 0)
}

@(test)
asset_build_reports_atlas_failure_without_a_manifest :: proc(t: ^testing.T) {
	// Given a pack whose part is larger than the atlas limit
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_overflow_*",
		true,
		false,
		16,
		16,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_overflow_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = false})
	defer report_destroy(&report)

	// Then the build reports the atlas failure and leaves no manifest
	testing.expect_value(t, err, Asset_Build_Error.Atlas_Failed)
	testing.expect(t, report_has_errors(&report), "the build report has no error")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "manifest.json")),
		"a manifest was written after a failed build",
	)
}

@(test)
asset_build_rebuilds_in_place :: proc(t: ^testing.T) {
	// Given one source pack and one output directory
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_in_place_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_in_place_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)

	// When the pack is built twice into the same directory
	for _ in 0 ..< 2 {
		report, err := asset_build(
			&pack,
			Asset_Build_Options{out_dir = out_dir, copy_palette = true},
		)
		report_destroy(&report)
		if !testing.expect_value(t, err, Asset_Build_Error.None) {
			return
		}
	}

	// Then the pack is complete in place
	testing.expect(t, os.is_file(_asset_build_test_join(t, out_dir, "manifest.json")))
	testing.expect(t, os.is_file(_asset_build_test_join(t, out_dir, "shared/atlas.png")))
	testing.expect(t, os.is_file(_asset_build_test_join(t, out_dir, "shared/ui.png")))
}

@(test)
asset_build_rebuild_removes_stale_files :: proc(t: ^testing.T) {
	// Given a built pack with two sheets
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_stale_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_stale_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	first_pack, first_report, first_err := asset_pack_load(source_dir)
	defer report_destroy(&first_report)
	if !testing.expect_value(t, first_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&first_pack)
	first_build_report, first_build_err := asset_build(
		&first_pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&first_build_report)
	if !testing.expect_value(t, first_build_err, Asset_Build_Error.None) {
		return
	}
	stale_path := _asset_build_test_join(t, out_dir, "stale.txt")
	if !testing.expect(
		t,
		os.write_entire_file(stale_path, "old") == nil,
		"cannot write stale.txt",
	) {
		return
	}

	// When the image sheet is removed and the pack is rebuilt
	if !testing.expect(
		t,
		os.remove(_asset_build_test_join(t, source_dir, "shared/ui.vec.json")) == nil,
		"cannot remove the image sheet",
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"pack.json",
		_asset_pack_test_pack(
			"palette.json",
			`["shared/atlas.vec.json"]`,
			`{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 256, "max_height": 256, "padding": 1}`,
		),
	) {
		return
	}
	second_pack, second_report, second_err := asset_pack_load(source_dir)
	defer report_destroy(&second_report)
	if !testing.expect_value(t, second_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&second_pack)
	second_build_report, second_build_err := asset_build(
		&second_pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&second_build_report)
	if !testing.expect_value(t, second_build_err, Asset_Build_Error.None) {
		return
	}

	// Then the removed output and the stale file are gone
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "shared/ui.png")),
		"the removed sheet output survived the rebuild",
	)
	testing.expect(t, !os.is_file(stale_path), "the stale file survived the rebuild")
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	_, ui_found := _manifest_test_asset(&manifest, "shared/ui.png")
	testing.expect(t, !ui_found, "the manifest still lists the removed sheet")
}

@(test)
asset_build_failure_keeps_the_old_manifest :: proc(t: ^testing.T) {
	// Given a built pack
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_keep_old_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_keep_old_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	before := _asset_build_test_bytes(t, manifest_path)

	// When a later build fails after rendering one sheet
	failing_source := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_render_fail_*",
		false,
		true,
		256,
		256,
		1,
	)
	if failing_source == "" {
		return
	}
	defer os.remove_all(failing_source)
	if !_asset_pack_test_write(
		t,
		failing_source,
		"shared/fail.vec.json",
		_ASSET_BUILD_TEST_RENDER_FAIL_SHEET,
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		failing_source,
		"pack.json",
		_asset_pack_test_pack(
			"palette.json",
			`["shared/ui.vec.json", "shared/fail.vec.json"]`,
			`{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 256, "max_height": 256, "padding": 1}`,
		),
	) {
		return
	}
	failing_pack, failing_report, failing_err := asset_pack_load(failing_source)
	defer report_destroy(&failing_report)
	if !testing.expect_value(t, failing_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&failing_pack)
	failing_build_report, failing_build_err := asset_build(
		&failing_pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	defer report_destroy(&failing_build_report)

	// Then the failure is reported and the old manifest is unchanged
	testing.expect_value(t, failing_build_err, Asset_Build_Error.Render_Failed)
	after := _asset_build_test_bytes(t, manifest_path)
	testing.expect(t, slice.equal(before, after), "the old manifest changed after a failed build")
}

@(test)
asset_build_write_failure_keeps_the_old_manifest :: proc(t: ^testing.T) {
	// Given a built pack
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_write_fail_*",
		true,
		false,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_write_fail_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = false},
	)
	report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	before := _asset_build_test_bytes(t, manifest_path)

	// When a later build cannot create the descriptor directory
	if !_asset_pack_test_write(
		t,
		source_dir,
		"pack.json",
		_asset_pack_test_pack(
			"palette.json",
			`["shared/atlas.vec.json"]`,
			`{"image": "shared/atlas.png", "descriptor": "shared/atlas.png/inner.json", "max_width": 256, "max_height": 256, "padding": 1}`,
		),
	) {
		return
	}
	failing_pack, failing_report, failing_err := asset_pack_load(source_dir)
	defer report_destroy(&failing_report)
	if !testing.expect_value(t, failing_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&failing_pack)
	failing_build_report, failing_build_err := asset_build(
		&failing_pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = false},
	)
	defer report_destroy(&failing_build_report)

	// Then the write failure is reported and the old manifest is unchanged
	testing.expect_value(t, failing_build_err, Asset_Build_Error.Write_Failed)
	after := _asset_build_test_bytes(t, manifest_path)
	testing.expect(t, slice.equal(before, after), "the old manifest changed after a failed build")
}

@(test)
asset_build_writes_negative_pivot_origins :: proc(t: ^testing.T) {
	// Given a pack whose part pivot is outside the part
	source_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_build_pivot_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	if !_asset_pack_test_write(t, source_dir, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"shared/atlas.vec.json",
		_ASSET_BUILD_TEST_NEGATIVE_PIVOT_SHEET,
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/atlas.vec.json"]`),
	) {
		return
	}
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_pivot_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the pack is built and checked
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}
	check_report, check_err := asset_check(out_dir)
	defer report_destroy(&check_report)

	// Then the negative origin is written and accepted
	testing.expect_value(t, check_err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&check_report), 0)
	descriptor_path := _asset_build_test_join(t, out_dir, "shared/atlas.json")
	descriptor: _Asset_Build_Test_Descriptor
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, descriptor_path),
			&descriptor,
			allocator = context.temp_allocator,
		) ==
		nil,
		"the atlas descriptor is not valid JSON",
	) {
		return
	}
	if !testing.expect_value(t, len(descriptor.tiles), 1) {
		return
	}
	testing.expect_value(t, descriptor.tiles[0].origin, [2]f64{-4, -5})
}

@(test)
asset_build_scales_an_atlas_origin :: proc(t: ^testing.T) {
	// Given a pack whose part pivot is [3, 5] and whose style scale is 2
	source_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_build_scaled_pivot_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	if !_asset_pack_test_write(t, source_dir, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"shared/scaled.vec.json",
		_ASSET_BUILD_TEST_SCALED_PIVOT_SHEET,
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/scaled.vec.json"]`),
	) {
		return
	}
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_scaled_pivot_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the pack is built
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}

	// Then the descriptor origin is the pivot multiplied by the scale
	descriptor_path := _asset_build_test_join(t, out_dir, "shared/atlas.json")
	descriptor: _Asset_Build_Test_Descriptor
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, descriptor_path),
			&descriptor,
			allocator = context.temp_allocator,
		) ==
		nil,
		"the atlas descriptor is not valid JSON",
	) {
		return
	}
	if !testing.expect_value(t, len(descriptor.tiles), 1) {
		return
	}
	testing.expect_value(t, descriptor.tiles[0].origin, [2]f64{6, 10})
}

@(test)
asset_build_copies_a_nested_palette :: proc(t: ^testing.T) {
	// Given a pack whose palette lives in a subdirectory
	source_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_build_palette_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	if !_asset_pack_test_write(t, source_dir, "shared/palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge", "shared/ui.png"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"pack.json",
		_asset_pack_test_pack("shared/palette.json", `["shared/ui.vec.json"]`),
	) {
		return
	}
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_palette_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the pack is built with the palette copied
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the palette is copied to its base name and hashed
	source_palette := _asset_build_test_join(t, source_dir, "shared/palette.json")
	output_palette := _asset_build_test_join(t, out_dir, "palette.json")
	testing.expect(
		t,
		slice.equal(
			_asset_build_test_bytes(t, source_palette),
			_asset_build_test_bytes(t, output_palette),
		),
		"the nested palette copy differs from the source",
	)
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	testing.expect_value(t, manifest.palette, "palette.json")
	palette_asset, palette_found := _manifest_test_asset(&manifest, "palette.json")
	if !testing.expect(t, palette_found, "the copied palette is not listed") {
		return
	}
	digest, digest_err := manifest_sha256_file(output_palette, context.temp_allocator)
	if !testing.expect_value(t, digest_err, Manifest_Error.None) {
		return
	}
	testing.expect_value(t, palette_asset.sha256, digest)
}

@(test)
asset_build_root_uses_the_working_directory :: proc(t: ^testing.T) {
	// Given the current working directory
	working_directory, working_err := os.get_working_directory(context.temp_allocator)
	if !testing.expect(t, working_err == nil, "cannot read the working directory") {
		return
	}

	// When a relative, nested, external, or dot path is resolved
	relative_root := _asset_build_root("relative/pack")
	nested_path := _asset_build_test_join(t, working_directory, "relative/pack")
	nested_root := _asset_build_root(nested_path)
	external_root := _asset_build_root("/")
	dot_root := _asset_build_root(".")

	// Then the result is relative to the working directory
	testing.expect_value(t, relative_root, "relative/pack")
	testing.expect_value(t, nested_root, "relative/pack")
	testing.expect_value(t, external_root, ".")
	testing.expect_value(t, dot_root, ".")
}

@(test)
asset_build_rejects_the_working_and_repo_root :: proc(t: ^testing.T) {
	// Given a valid pack
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_root_*",
		false,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)
	repo_root := _asset_build_repo_root()

	// When the output is the working directory
	dot_report, dot_err := asset_build(&pack, Asset_Build_Options{out_dir = "."})
	defer report_destroy(&dot_report)
	testing.expect_value(t, dot_err, Asset_Build_Error.Invalid_Options)
	testing.expect(
		t,
		report_has_errors(&dot_report),
		"the rejected working directory is not reported",
	)

	// And when it is the repo root
	if repo_root != "" {
		root_report, root_err := asset_build(&pack, Asset_Build_Options{out_dir = repo_root})
		defer report_destroy(&root_report)
		testing.expect_value(t, root_err, Asset_Build_Error.Invalid_Options)
	}
}

@(test)
asset_build_rejects_the_source_directory_and_its_parents :: proc(t: ^testing.T) {
	// Given a pack at <root>/assets/examples/source
	root := _asset_build_test_temp(t, "robi2d_assetlib_build_source_cover_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	source_dir := _asset_build_test_join(t, root, "assets/src/examples")
	if !testing.expect(
		t,
		_asset_build_ensure_dir(source_dir),
		"cannot create the source directory",
	) {
		return
	}
	if !_asset_pack_test_write(t, source_dir, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`),
	) {
		return
	}
	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)

	// When the output is the source directory or one of its parents
	cases := []string{source_dir, _asset_build_test_join(t, root, "assets")}
	for out_dir in cases {
		report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir})

		// Then the output is rejected
		testing.expectf(
			t,
			err == Asset_Build_Error.Invalid_Options,
			"out_dir %s gave %v",
			out_dir,
			err,
		)
		testing.expect(
			t,
			report_has_errors(&report),
			"the rejected output directory is not reported",
		)
		report_destroy(&report)
	}

	// And the source pack is untouched
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, source_dir, "pack.json")),
		"the source pack was changed",
	)
}

@(test)
asset_build_repo_root_accepts_a_git_file :: proc(t: ^testing.T) {
	// Given a worktree root whose .git entry is a file and a nested directory
	repo_root := _asset_build_test_temp(t, "robi2d_assetlib_build_worktree_*")
	if repo_root == "" {
		return
	}
	defer os.remove_all(repo_root)
	if !_asset_pack_test_write(t, repo_root, ".git", "gitdir: /tmp/robi2d-worktree") {
		return
	}
	nested := _asset_build_test_join(t, repo_root, "game/nested")
	if !testing.expect(t, _asset_build_ensure_dir(nested), "cannot create the nested directory") {
		return
	}

	// When the repo root is found from the nested directory
	found := _asset_build_repo_root_from(nested)

	// Then the .git file marks the root
	testing.expect_value(t, found, repo_root)
}

@(test)
asset_build_rejects_the_repo_root_from_a_subdirectory :: proc(t: ^testing.T) {
	// Given a worktree root and a nested working directory
	repo_root := _asset_build_test_temp(t, "robi2d_assetlib_build_subdir_*")
	if repo_root == "" {
		return
	}
	defer os.remove_all(repo_root)
	if !_asset_pack_test_write(t, repo_root, ".git", "gitdir: /tmp/robi2d-worktree") {
		return
	}
	nested := _asset_build_test_join(t, repo_root, "game/nested")
	if !testing.expect(t, _asset_build_ensure_dir(nested), "cannot create the nested directory") {
		return
	}
	outside := _asset_build_test_join(t, repo_root, "build")

	// When the output is the repo root from the nested directory
	allowed := _asset_build_output_allowed_from(repo_root, nested)

	// Then the repo root is rejected and a nested output is allowed
	testing.expect(t, !allowed, "the repo root is accepted from a subdirectory")
	testing.expect(
		t,
		_asset_build_output_allowed_from(outside, nested),
		"a nested output is rejected",
	)
}

@(test)
asset_build_rejects_reserved_output_names :: proc(t: ^testing.T) {
	// Given a source pack whose image sheet writes to a reserved name
	reserved := []string{"manifest.json", "report.json"}
	for name, index in reserved {
		source_dir := _asset_build_test_directory(
			t,
			fmt.tprintf("robi2d_assetlib_build_reserved_%d_*", index),
			false,
			true,
			256,
			256,
			1,
		)
		if source_dir == "" {
			return
		}
		defer os.remove_all(source_dir)
		sheet := fmt.tprintf(
			`{{"version": 1, "name": "shared_ui", "output": %q, "parts": [{{"name": "logo", "size": [8, 8], "pivot": [4, 4], "shapes": [{{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:white"}}]}}]}}`,
			name,
		)
		if !_asset_pack_test_write(t, source_dir, "shared/ui.vec.json", sheet) {
			return
		}
		pack, load_report, load_err := asset_pack_load(source_dir)
		defer report_destroy(&load_report)
		if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
			return
		}
		defer asset_pack_destroy(&pack)
		out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_reserved_out_*")
		if out_dir == "" {
			return
		}
		defer os.remove_all(out_dir)

		// When the sheet output is built
		build_report, build_err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir})
		defer report_destroy(&build_report)

		// Then the reserved output is rejected
		testing.expectf(
			t,
			build_err == Asset_Build_Error.Duplicate_Output,
			"%s was not rejected",
			name,
		)
		testing.expectf(
			t,
			report_has_errors(&build_report),
			"%s was rejected without a report error",
			name,
		)
	}
}

@(test)
asset_build_frees_all_memory :: proc(t: ^testing.T) {
	// Given a pack loaded with a tracking allocator
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_allocator_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_allocator_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	pack, load_report, load_err := asset_pack_load(source_dir, allocator)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}

	// When the pack is built and the results are freed
	report, err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
		allocator,
	)
	report_destroy(&load_report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		report_destroy(&report)
		asset_pack_destroy(&pack)
		return
	}
	report_destroy(&report)
	asset_pack_destroy(&pack)

	// Then every tracked byte was freed
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(private)
_asset_build_test_directory :: proc(
	t: ^testing.T,
	pattern: string,
	with_atlas, with_image: bool,
	max_width, max_height, padding: int,
) -> string {
	directory := _asset_pack_test_temp_directory(t, pattern)
	if directory == "" {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return ""
	}
	sheet_paths: [dynamic]string
	defer delete(sheet_paths)
	if with_atlas {
		if !_asset_pack_test_write(
			t,
			directory,
			"shared/atlas.vec.json",
			_ASSET_BUILD_TEST_ATLAS_SHEET,
		) {
			return ""
		}
		append(&sheet_paths, `"shared/atlas.vec.json"`)
	}
	if with_image {
		if !_asset_pack_test_write(
			t,
			directory,
			"shared/ui.vec.json",
			_ASSET_BUILD_TEST_IMAGE_SHEET,
		) {
			return ""
		}
		append(&sheet_paths, `"shared/ui.vec.json"`)
	}
	sheets_text, join_err := strings.join(sheet_paths[:], ", ", context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot join the sheet paths") {
		return ""
	}
	atlas_text := fmt.tprintf(
		`{{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": %d, "max_height": %d, "padding": %d}}`,
		max_width,
		max_height,
		padding,
	)
	pack_text := _asset_pack_test_pack(
		"palette.json",
		fmt.tprintf("[%s]", sheets_text),
		atlas_text,
	)
	if !_asset_pack_test_write(t, directory, "pack.json", pack_text) {
		return ""
	}
	return directory
}

@(private)
_asset_build_test_temp :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(private)
_asset_build_test_join :: proc(t: ^testing.T, directory, relative: string) -> string {
	joined, join_err := os.join_path({directory, relative}, context.temp_allocator)
	if !testing.expectf(t, join_err == nil, "cannot build the path for %s", relative) {
		return ""
	}
	return joined
}

@(private)
_asset_build_test_bytes :: proc(t: ^testing.T, path: string) -> []byte {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if !testing.expectf(t, read_err == nil, "cannot read %s", path) {
		return nil
	}
	return data
}

@(private)
_asset_build_test_asset_field_count :: proc(
	t: ^testing.T,
	manifest_path, asset_path: string,
) -> int {
	fields: map[string]json.Value
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, manifest_path),
			&fields,
			allocator = context.temp_allocator,
		) ==
		nil,
		"the manifest is not valid JSON",
	) {
		return 0
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	assets_value, assets_found := fields["assets"]
	assets, assets_ok := assets_value.(json.Array)
	if !testing.expect(t, assets_found && assets_ok, "the manifest has no assets array") {
		return 0
	}
	for element in assets {
		record, record_ok := element.(json.Object)
		if !record_ok {
			continue
		}
		path_value, path_found := record["path"]
		path, path_ok := _asset_pack_json_string(path_value)
		if path_found && path_ok && path == asset_path {
			return len(record)
		}
	}
	testing.expectf(t, false, "%s is not in the manifest", asset_path)
	return 0
}

@(private)
_asset_build_test_asset_int :: proc(t: ^testing.T, asset: ^Manifest_Asset, name: string) -> int {
	value, found := asset.fields[name]
	if !testing.expectf(t, found, "%s has no %s field", asset.path, name) {
		return 0
	}
	switch variant in value {
	case json.Integer:
		return int(variant)
	case json.Float:
		return int(variant)
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0
	}
	return 0
}

@(test)
asset_build_writes_a_compiled_rig_with_atlas_tiles :: proc(t: ^testing.T) {
	// Given a source pack with a rig
	source_dir := _rig_test_source(t, "robi2d_assetlib_build_rig_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_rig_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the compiled rig names the atlas and carries resolved tiles
	rig_path := _asset_build_test_join(t, out_dir, "demo/hero.rig.json")
	compiled, compiled_report, compiled_err := rig_compiled_parse(
		_asset_build_test_bytes(t, rig_path),
		"demo/hero.rig.json",
	)
	defer report_destroy(&compiled_report)
	defer rig_compiled_destroy(&compiled)
	if !testing.expect_value(t, compiled_err, Rig_Error.None) {
		return
	}
	testing.expect_value(t, compiled.atlas, "shared/atlas.png")
	testing.expect_value(t, compiled.name, "hero")
	testing.expect_value(t, len(compiled.slots), 2)
	testing.expect_value(t, compiled.slots[0].part, "body")
	testing.expect_value(t, compiled.slots[0].bone, 1)
	testing.expect(t, compiled.slots[0].tile.source[2] > 0, "the body tile has no width")
	testing.expect(
		t,
		compiled.slots[1].tile.source[0] != compiled.slots[0].tile.source[0] ||
		compiled.slots[1].tile.source[1] != compiled.slots[0].tile.source[1],
		"the two slots share one atlas tile",
	)
}

@(test)
asset_build_bad_rig_leaves_the_old_pack_unchanged :: proc(t: ^testing.T) {
	// Given a built pack with a rig
	source_dir := _rig_test_source(t, "robi2d_assetlib_build_rig_bad_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_rig_bad_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	first_report, first_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&first_report)
	asset_pack_destroy(&pack)
	report_destroy(&load_report)
	if !testing.expect_value(t, first_err, Asset_Build_Error.None) {
		return
	}
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	before := _asset_build_test_bytes(t, manifest_path)
	before_copy := make([]u8, len(before), context.temp_allocator)
	copy(before_copy, before)

	// When the rig output is changed to a reserved build file
	bad_rig := _rig_test_replace(
		_RIG_TEST_VALID,
		`"output": "demo/hero.rig.json"`,
		`"output": "manifest.json"`,
	)
	if !_asset_pack_test_write(t, source_dir, "demo/hero.rig.json", bad_rig) {
		return
	}
	bad_pack, bad_load_report, bad_load_err := asset_pack_load(source_dir)
	defer report_destroy(&bad_load_report)
	defer asset_pack_destroy(&bad_pack)
	if !testing.expect_value(t, bad_load_err, Asset_Pack_Error.None) {
		return
	}
	bad_report, bad_err := asset_build(
		&bad_pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	defer report_destroy(&bad_report)

	// Then the build fails and the old manifest is untouched
	testing.expect_value(t, bad_err, Asset_Build_Error.Duplicate_Output)
	testing.expect(t, report_has_errors(&bad_report), "the bad rig was not reported")
	after := _asset_build_test_bytes(t, manifest_path)
	testing.expect(t, slice.equal(before_copy, after), "the old pack changed after a failed build")
}

@(test)
asset_build_frees_rig_memory :: proc(t: ^testing.T) {
	// Given a source pack with a rig loaded with a tracking allocator
	source_dir := _rig_test_source(t, "robi2d_assetlib_build_rig_allocator_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_rig_allocator_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	pack, load_report, load_err := asset_pack_load(source_dir, allocator)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}

	// When the pack is built and the results are freed
	report, err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
		allocator,
	)
	report_destroy(&load_report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		report_destroy(&report)
		asset_pack_destroy(&pack)
		return
	}
	report_destroy(&report)
	asset_pack_destroy(&pack)

	// Then every tracked byte was freed
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
asset_build_rig_compile_failure_keeps_old_pack_and_no_staging :: proc(t: ^testing.T) {
	// Given a built pack with a rig and a tracking allocator
	source_dir := _rig_test_source(t, "robi2d_assetlib_build_rig_staging_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	root_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_rig_staging_root_*")
	if root_dir == "" {
		return
	}
	defer os.remove_all(root_dir)
	out_dir := _asset_build_test_join(t, root_dir, "pack")
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	pack, load_report, load_err := asset_pack_load(source_dir, allocator)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	first_report, first_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
		allocator,
	)
	report_destroy(&first_report)
	if !testing.expect_value(t, first_err, Asset_Build_Error.None) {
		asset_pack_destroy(&pack, allocator)
		report_destroy(&load_report)
		return
	}
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	before := _asset_build_test_bytes(t, manifest_path)
	before_copy := make([]u8, len(before), context.temp_allocator)
	copy(before_copy, before)

	// When a loaded slot part is changed to a name that has no atlas tile
	if !testing.expect(t, len(pack.rigs) == 1, "the pack has no rig") {
		asset_pack_destroy(&pack, allocator)
		report_destroy(&load_report)
		return
	}
	if !testing.expect(t, len(pack.rigs[0].slots) > 1, "the rig has too few slots") {
		asset_pack_destroy(&pack, allocator)
		report_destroy(&load_report)
		return
	}
	missing, clone_err := strings.clone("missing_part", pack.allocator)
	if !testing.expect(t, clone_err == nil, "cannot clone the missing part name") {
		asset_pack_destroy(&pack, allocator)
		report_destroy(&load_report)
		return
	}
	delete(pack.rigs[0].slots[1].part, pack.allocator)
	pack.rigs[0].slots[1].part = missing
	second_report, second_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
		allocator,
	)

	// Then the build reports a rig failure, the old pack is untouched, and no
	// staging directory remains
	testing.expect_value(t, second_err, Asset_Build_Error.Rig_Failed)
	testing.expect(t, report_has_errors(&second_report), "the rig failure was not reported")
	after := _asset_build_test_bytes(t, manifest_path)
	testing.expect(
		t,
		slice.equal(before_copy, after),
		"the old pack changed after the failed build",
	)
	entries, entries_err := os.read_all_directory_by_path(root_dir, context.temp_allocator)
	if testing.expect(t, entries_err == nil, "cannot read the output parent directory") {
		for entry in entries {
			testing.expect(
				t,
				!strings.has_prefix(entry.name, ".asset_build_staging_"),
				"a staging directory was left behind",
			)
		}
	}

	// And every tracked byte is freed
	report_destroy(&second_report)
	asset_pack_destroy(&pack, allocator)
	report_destroy(&load_report)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
asset_build_writes_a_wav_and_lists_its_record :: proc(t: ^testing.T) {
	// Given a source pack with one effect and no music
	source_dir := _asset_build_test_audio_source(
		t,
		"robi2d_assetlib_build_wav_*",
		`{"path": "shared/sfx/click.wav", "kind": "click"}`,
		"",
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_wav_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When the pack is built with the palette copied
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	defer report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}

	// Then the WAV file exists
	wav_path := _asset_build_test_join(t, out_dir, "shared/sfx/click.wav")
	if !testing.expect(t, os.is_file(wav_path), "the WAV file is missing") {
		return
	}

	// And the manifest records the audio fields
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	asset, found := _manifest_test_asset(&manifest, "shared/sfx/click.wav")
	if !testing.expect(t, found, "the WAV is not in the manifest") {
		return
	}
	testing.expect_value(t, asset.kind, "wav")
	testing.expect_value(
		t,
		_asset_build_test_asset_int(t, asset, "sample_rate"),
		AUDIO_SAMPLE_RATE,
	)
	testing.expect_value(t, _asset_build_test_asset_int(t, asset, "channels"), 1)
	testing.expect_value(
		t,
		_asset_build_test_asset_float(t, asset, "tolerance"),
		AUDIO_TOLERANCE_WAV,
	)
	duration := _asset_build_test_asset_float(t, asset, "duration")
	testing.expectf(t, math.abs(duration - 0.06) < 0.001, "the duration is %v", duration)
	low, high, peak_ok := _asset_build_test_asset_peak(t, asset)
	if testing.expect(t, peak_ok, "the WAV has no peak pair") {
		testing.expect_value(t, low, AUDIO_PEAK_LOW)
		testing.expect_value(t, high, AUDIO_PEAK_HIGH)
	}

	// And the check accepts the pack
	check_report, check_err := asset_check(out_dir)
	defer report_destroy(&check_report)
	testing.expect_value(t, check_err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&check_report), 0)
}

@(test)
asset_build_lists_an_ogg_record :: proc(t: ^testing.T) {
	// Given a fabricated OGG file and one second of mono samples
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_ogg_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	if !_asset_pack_test_write(t, out_dir, "shared/music/fake.ogg", "fake ogg bytes") {
		return
	}
	assets: [dynamic]_Asset_Build_Asset
	defer delete(assets)
	report := report_init()
	defer report_destroy(&report)
	context_state := _Asset_Build_Context {
		report    = &report,
		assets    = &assets,
		allocator = context.allocator,
	}

	// When the record is added and the manifest is written
	full_path := _asset_build_test_join(t, out_dir, "shared/music/fake.ogg")
	added := _asset_build_add_audio(
		&context_state,
		"shared/music/fake.ogg",
		"ogg",
		full_path,
		SONG_SAMPLE_RATE,
		SONG_SAMPLE_RATE,
		SONG_CHANNELS,
		AUDIO_TOLERANCE_OGG,
	)
	if !testing.expect(t, added, "the OGG record was not added") {
		return
	}
	written, write_err := _asset_build_write_manifest(
		out_dir,
		"assets/examples/pack",
		"",
		Atlas_Config{},
		false,
		Manifest_Soundfont{},
		assets[:],
		context.allocator,
	)
	if !testing.expect_value(t, write_err, Asset_Build_Error.None) {
		return
	}
	if !testing.expect(t, written, "the manifest was not written") {
		return
	}

	// Then the manifest has one OGG record with every audio field
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	testing.expect_value(t, manifest.root, "assets/examples/pack")
	asset, found := _manifest_test_asset(&manifest, "shared/music/fake.ogg")
	if !testing.expect(t, found, "the OGG is not in the manifest") {
		return
	}
	testing.expect_value(t, asset.kind, "ogg")
	testing.expect_value(t, _asset_build_test_asset_int(t, asset, "sample_rate"), SONG_SAMPLE_RATE)
	testing.expect_value(t, _asset_build_test_asset_int(t, asset, "channels"), SONG_CHANNELS)
	testing.expect_value(t, _asset_build_test_asset_float(t, asset, "duration"), 1.0)
	testing.expect_value(
		t,
		_asset_build_test_asset_float(t, asset, "tolerance"),
		AUDIO_TOLERANCE_OGG,
	)
	low, high, peak_ok := _asset_build_test_asset_peak(t, asset)
	if testing.expect(t, peak_ok, "the OGG has no peak pair") {
		testing.expect_value(t, low, AUDIO_PEAK_LOW)
		testing.expect_value(t, high, AUDIO_PEAK_HIGH)
	}
	testing.expect_value(
		t,
		_asset_build_test_asset_field_count(
			t,
			_asset_build_test_join(t, out_dir, "manifest.json"),
			"shared/music/fake.ogg",
		),
		8,
	)
}

@(test)
asset_build_writes_the_explicit_manifest_root :: proc(t: ^testing.T) {
	// Given a source pack with one image sheet
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_root_override_*",
		false,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_root_override_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When the build is given a manifest root
	report, err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true, root = "assets/examples/pack"},
	)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the manifest uses that root unchanged
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	testing.expect_value(t, manifest.root, "assets/examples/pack")
}

@(test)
asset_build_rejects_a_bad_manifest_root :: proc(t: ^testing.T) {
	// Given a valid source pack and a list of bad roots
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_bad_root_*",
		false,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_bad_root_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)
	bad_roots := []string{"..", "../pack", "/tmp/pack", ".", "pack/../other", "pack//other"}

	// When each root is used
	for bad_root in bad_roots {
		report, err := asset_build(
			&pack,
			Asset_Build_Options{out_dir = out_dir, copy_palette = true, root = bad_root},
		)

		// Then the build rejects the root and writes nothing
		testing.expectf(
			t,
			err == Asset_Build_Error.Invalid_Options,
			"root %q gave %v",
			bad_root,
			err,
		)
		testing.expectf(t, report_has_errors(&report), "root %q was not reported", bad_root)
		report_destroy(&report)
	}
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "manifest.json")),
		"a bad root wrote a manifest",
	)
}

@(test)
asset_build_rejects_an_audio_output_that_matches_a_sheet_output :: proc(t: ^testing.T) {
	// Given a loaded pack whose effect path is changed to a sheet output
	source_dir := _asset_build_test_audio_source(
		t,
		"robi2d_assetlib_build_audio_collision_*",
		`{"path": "shared/sfx/click.wav", "kind": "click"}`,
		"",
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_audio_collision_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)
	replacement, clone_err := strings.clone("shared/ui.png", pack.allocator)
	if !testing.expect(t, clone_err == nil, "cannot clone the colliding path") {
		return
	}
	delete(pack.audio.sfx[0].path, pack.allocator)
	pack.audio.sfx[0].path = replacement

	// When the pack is built
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)

	// Then the collision is reported and the build stops
	testing.expect_value(t, err, Asset_Build_Error.Duplicate_Output)
	testing.expect(t, report_has_errors(&report), "the audio collision was not reported")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "manifest.json")),
		"the failed build wrote a manifest",
	)
}

@(test)
asset_build_rejects_a_repeated_audio_output :: proc(t: ^testing.T) {
	// Given a loaded pack whose two effects share one path
	source_dir := _asset_build_test_audio_source(
		t,
		"robi2d_assetlib_build_audio_repeat_*",
		`{"path": "shared/sfx/click.wav", "kind": "click"}, {"path": "shared/sfx/pickup.wav", "kind": "pickup"}`,
		"",
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_audio_repeat_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)
	if !testing.expect(t, len(pack.audio.sfx) == 2, "the pack does not hold two effects") {
		return
	}
	replacement, clone_err := strings.clone(pack.audio.sfx[0].path, pack.allocator)
	if !testing.expect(t, clone_err == nil, "cannot clone the repeated path") {
		return
	}
	delete(pack.audio.sfx[1].path, pack.allocator)
	pack.audio.sfx[1].path = replacement

	// When the pack is built
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)

	// Then the repeated output is reported and the build stops
	testing.expect_value(t, err, Asset_Build_Error.Duplicate_Output)
	testing.expect(t, report_has_errors(&report), "the repeated audio output was not reported")
}

@(test)
asset_build_audio_failure_keeps_the_old_pack :: proc(t: ^testing.T) {
	// Given a built pack with one effect
	source_dir := _asset_build_test_audio_source(
		t,
		"robi2d_assetlib_build_audio_keep_*",
		`{"path": "shared/sfx/click.wav", "kind": "click"}`,
		"",
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_audio_keep_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)
	first_report, first_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&first_report)
	if !testing.expect_value(t, first_err, Asset_Build_Error.None) {
		return
	}
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	wav_path := _asset_build_test_join(t, out_dir, "shared/sfx/click.wav")
	before_manifest := _asset_build_test_bytes(t, manifest_path)
	before_wav := _asset_build_test_bytes(t, wav_path)
	manifest_copy := make([]u8, len(before_manifest), context.temp_allocator)
	copy(manifest_copy, before_manifest)
	wav_copy := make([]u8, len(before_wav), context.temp_allocator)
	copy(wav_copy, before_wav)

	// When the sample rate makes the synth fail
	pack.audio.sample_rate = 0
	second_report, second_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	defer report_destroy(&second_report)

	// Then the failure is reported and the old pack is unchanged
	testing.expect_value(t, second_err, Asset_Build_Error.Audio_Failed)
	testing.expect(t, report_has_errors(&second_report), "the audio failure was not reported")
	testing.expect(
		t,
		slice.equal(manifest_copy, _asset_build_test_bytes(t, manifest_path)),
		"the old manifest changed after a failed build",
	)
	testing.expect(
		t,
		slice.equal(wav_copy, _asset_build_test_bytes(t, wav_path)),
		"the old WAV changed after a failed build",
	)
}

@(test)
asset_build_reports_a_music_render_failure :: proc(t: ^testing.T) {
	// Given a loaded pack with one music entry
	source_dir := _asset_build_test_audio_source(
		t,
		"robi2d_assetlib_build_music_fail_*",
		"",
		`{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json"}`,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_music_fail_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)
	if !testing.expect(t, len(pack.audio.music) == 1, "the pack does not hold one music entry") {
		return
	}

	// When the parsed song is not renderable
	pack.audio.music[0].song.bpm = 0
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)

	// Then the render failure is reported and the build stops
	testing.expect_value(t, err, Asset_Build_Error.Audio_Failed)
	testing.expect(t, report_has_errors(&report), "the music render failure was not reported")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "manifest.json")),
		"the failed build wrote a manifest",
	)
}

@(test)
asset_build_creates_audio_output_parents :: proc(t: ^testing.T) {
	// Given a source pack whose effect path has nested parents
	source_dir := _asset_build_test_audio_source(
		t,
		"robi2d_assetlib_build_audio_parents_*",
		`{"path": "shared/sfx/nested/deep/click.wav", "kind": "click"}`,
		"",
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_audio_parents_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When the pack is built
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, copy_palette = true})
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the nested output directory is created
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, "shared/sfx/nested/deep/click.wav")),
		"the nested audio output is missing",
	)
}

@(test)
asset_build_keeps_an_existing_readme :: proc(t: ^testing.T) {
	// Given a built pack without a README
	source_dir := _asset_build_test_directory(
		t,
		"robi2d_assetlib_build_readme_*",
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_readme_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)
	first_report, first_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&first_report)
	if !testing.expect_value(t, first_err, Asset_Build_Error.None) {
		return
	}
	readme_path := _asset_build_test_join(t, out_dir, "README.md")
	testing.expect(t, !os.is_file(readme_path), "the build wrote a README that did not exist")

	// When a README is added and the pack is rebuilt
	readme := "# Example pack\n\nHand-written notes.\n"
	if !testing.expect(
		t,
		os.write_entire_file(readme_path, readme) == nil,
		"cannot write README.md",
	) {
		return
	}
	second_report, second_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	defer report_destroy(&second_report)
	if !testing.expect_value(t, second_err, Asset_Build_Error.None) {
		return
	}

	// Then the README survives with the same bytes
	data := _asset_build_test_bytes(t, readme_path)
	testing.expect_value(t, string(data), readme)

	// And the manifest still does not list it
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	_, listed := _manifest_test_asset(&manifest, "README.md")
	testing.expect(t, !listed, "the manifest lists README.md")
}

@(private)
_ASSET_BUILD_TEST_SF2_SONG :: `{
	"version": 1,
	"name": "sf2-test",
	"bpm": 240,
	"rows_per_beat": 4,
	"instruments": [
		{"id": "lead", "kind": "sf2", "bank": BANK, "program": PROGRAM, "volume": 0.5}
	],
	"channels": [
		{"name": "lead", "instrument": "lead"}
	],
	"orders": ["a"],
	"patterns": {"a": [
		["C-4 01 64"],
		["..."],
		["OFF .. .."]
	]}
}`

// _asset_build_test_sf2_song fills the bank and program placeholders.
@(private)
_asset_build_test_sf2_song :: proc(bank, program: int) -> string {
	text, _ := strings.replace_all(
		_ASSET_BUILD_TEST_SF2_SONG,
		"BANK",
		fmt.aprintf("%d", bank, allocator = context.temp_allocator),
		context.temp_allocator,
	)
	text, _ = strings.replace_all(
		text,
		"PROGRAM",
		fmt.aprintf("%d", program, allocator = context.temp_allocator),
		context.temp_allocator,
	)
	return text
}

@(private)
_asset_build_test_sf2_source :: proc(
	t: ^testing.T,
	pattern: string,
	bank, program: int,
) -> string {
	directory := _asset_pack_test_temp_directory(t, pattern)
	if directory == "" {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "shared/ui.vec.json", _ASSET_BUILD_TEST_IMAGE_SHEET) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"audio/songs/launcher.song.json",
		_asset_build_test_sf2_song(bank, program),
	) {
		return ""
	}; if !_asset_pack_test_write(
		t,
		directory,
		"audio/audio.json",
		_asset_pack_test_audio(
			1,
			"",
			`{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json"}`,
		),
	) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack_with_audio("audio/audio.json"),
	) {
		return ""
	}
	return directory
}

// _asset_build_test_font_file writes the synthetic font and returns its path.
@(private)
_asset_build_test_font_file :: proc(t: ^testing.T, directory, name: string) -> string {
	spec := _sf2_test_valid_font()
	data := _sf2_test_build(&spec, context.temp_allocator)
	if !testing.expect(t, len(data) > 0, "cannot build the test font") {
		return ""
	}
	path := _asset_build_test_join(t, directory, name)
	if !testing.expect(t, os.write_entire_file(path, data) == nil, "cannot write the test font") {
		return ""
	}
	return path
}

@(test)
asset_build_sf2_song_without_a_font_fails :: proc(t: ^testing.T) {
	// Given a pack whose song uses an sf2 instrument
	source_dir := _asset_build_test_sf2_source(t, "robi2d_assetlib_build_sf2_no_font_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_sf2_no_font_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built without a font and without the fallback
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir})
	defer report_destroy(&report)

	// Then the build fails and names the song, instrument, bank, program, and
	// both ways to continue
	testing.expect_value(t, err, Asset_Build_Error.Invalid_Options)
	testing.expect(t, report_has_errors(&report), "the missing font was not reported")
	found := false
	for diagnostic in report.diagnostics {
		if strings.contains(diagnostic.message, "instrument \"lead\"") &&
		   strings.contains(diagnostic.message, "bank 0") &&
		   strings.contains(diagnostic.message, "program 0") &&
		   strings.contains(diagnostic.message, "--soundfont") &&
		   strings.contains(diagnostic.message, "--fallback-osc") {
			found = true
		}
	}
	testing.expect(
		t,
		found,
		"the report does not name the song, instrument, bank, program, and flags",
	)
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "manifest.json")),
		"the failed build wrote a manifest",
	)
}

@(test)
asset_build_sf2_song_falls_back_to_the_oscillator :: proc(t: ^testing.T) {
	// Given a pack whose song uses an sf2 instrument
	source_dir := _asset_build_test_sf2_source(t, "robi2d_assetlib_build_sf2_fallback_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_sf2_fallback_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built with the oscillator fallback
	report, err := asset_build(&pack, Asset_Build_Options{out_dir = out_dir, fallback_osc = true})
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the music is written and the manifest has no soundfont object
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, "shared/music/launcher.ogg")),
		"the fallback music is missing",
	)
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	testing.expect_value(t, manifest.soundfont.name, "")
}

@(test)
asset_build_sf2_song_records_the_font_hash :: proc(t: ^testing.T) {
	// Given a pack whose song uses an sf2 instrument and a synthetic font
	source_dir := _asset_build_test_sf2_source(t, "robi2d_assetlib_build_sf2_font_*", 0, 0)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	font_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_sf2_font_file_*")
	if font_dir == "" {
		return
	}
	defer os.remove_all(font_dir)
	font_path := _asset_build_test_font_file(t, font_dir, "Test_Font.sf2")
	if font_path == "" {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_sf2_font_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built with the font and a license
	report, err := asset_build(
		&pack,
		Asset_Build_Options {
			out_dir = out_dir,
			soundfont_path = font_path,
			soundfont_license = "MIT",
		},
	)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Build_Error.None) {
		return
	}

	// Then the manifest records the base name, file hash, and license
	manifest, manifest_err := manifest_load(_asset_build_test_join(t, out_dir, "manifest.json"))
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	digest, digest_err := manifest_sha256_file(font_path, context.temp_allocator)
	if !testing.expect_value(t, digest_err, Manifest_Error.None) {
		return
	}
	testing.expect_value(t, manifest.soundfont.name, "Test_Font.sf2")
	testing.expect_value(t, manifest.soundfont.sha256, digest)
	testing.expect_value(t, manifest.soundfont.license, "MIT")
}

@(test)
asset_build_sf2_song_rejects_a_missing_preset :: proc(t: ^testing.T) {
	// Given a song that asks for a preset the font does not hold
	source_dir := _asset_build_test_sf2_source(t, "robi2d_assetlib_build_sf2_preset_*", 0, 1)
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	font_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_sf2_preset_file_*")
	if font_dir == "" {
		return
	}
	defer os.remove_all(font_dir)
	font_path := _asset_build_test_font_file(t, font_dir, "Test_Font.sf2")
	if font_path == "" {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_build_sf2_preset_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)

	// When it is built with the font
	report, err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, soundfont_path = font_path},
	)
	defer report_destroy(&report)

	// Then the missing preset fails the build
	testing.expect_value(t, err, Asset_Build_Error.Audio_Failed)
	found := false
	for diagnostic in report.diagnostics {
		if strings.contains(diagnostic.message, "no preset") &&
		   strings.contains(diagnostic.message, "bank 0 program 1") {
			found = true
		}
	}
	testing.expect(t, found, "the missing preset was not reported")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, "manifest.json")),
		"the failed build wrote a manifest",
	)
}

@(private)
_asset_build_test_audio_source :: proc(t: ^testing.T, pattern, sfx, music: string) -> string {
	directory := _asset_pack_test_temp_directory(t, pattern)
	if directory == "" {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "shared/ui.vec.json", _ASSET_BUILD_TEST_IMAGE_SHEET) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"audio/songs/launcher.song.json",
		_ASSET_PACK_TEST_SONG,
	) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"audio/audio.json",
		_asset_pack_test_audio(1, sfx, music),
	) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack_with_audio("audio/audio.json"),
	) {
		return ""
	}
	return directory
}

@(private)
_asset_build_test_number :: proc(value: json.Value) -> (number: f64, ok: bool) {
	switch variant in value {
	case json.Integer:
		return f64(variant), true
	case json.Float:
		return f64(variant), true
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	return 0, false
}

@(private)
_asset_build_test_asset_float :: proc(t: ^testing.T, asset: ^Manifest_Asset, name: string) -> f64 {
	value, found := asset.fields[name]
	if !testing.expectf(t, found, "%s has no %s field", asset.path, name) {
		return 0
	}
	number, number_ok := _asset_build_test_number(value)
	if !testing.expectf(t, number_ok, "%s field %s is not a number", asset.path, name) {
		return 0
	}
	return number
}

@(private)
_asset_build_test_asset_peak :: proc(
	t: ^testing.T,
	asset: ^Manifest_Asset,
) -> (
	low: f64,
	high: f64,
	ok: bool,
) {
	value, found := asset.fields["peak"]
	if !testing.expectf(t, found, "%s has no peak field", asset.path) {
		return 0, 0, false
	}
	array, array_ok := value.(json.Array)
	if !testing.expectf(
		t,
		array_ok && len(array) == 2,
		"%s peak is not a two-value array",
		asset.path,
	) {
		return 0, 0, false
	}
	low_value, low_ok := _asset_build_test_number(array[0])
	high_value, high_ok := _asset_build_test_number(array[1])
	if !testing.expectf(t, low_ok && high_ok, "%s peak holds a non-number", asset.path) {
		return 0, 0, false
	}
	return low_value, high_value, true
}
