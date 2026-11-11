package assetlib

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(private)
_ASSET_CHECK_TEST_BAD_TILES :: `{
	"tiles": [
		{"name": "bad", "source": [100, 100, 16, 16], "origin": [0, 0]}
	],
	"animations": []
}`

@(private)
_ASSET_CHECK_TEST_DUPLICATE_TILES :: `{
	"tiles": [
		{"name": "same", "source": [1, 1, 8, 8], "origin": [0, 0]},
		{"name": "same", "source": [10, 1, 8, 8], "origin": [0, 0]}
	],
	"animations": []
}`

@(test)
asset_check_accepts_a_built_pack :: proc(t: ^testing.T) {
	// Given a freshly built pack
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_valid")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the check passes with no diagnostics
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 0)
}

@(test)
asset_check_reports_missing_manifest :: proc(t: ^testing.T) {
	// Given an empty directory
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_empty_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the missing manifest is fatal and reported
	testing.expect_value(t, err, Asset_Check_Error.Missing_Manifest)
	testing.expect(t, report_has_errors(&report), "the check report has no error")
}

@(test)
asset_check_reports_a_missing_file :: proc(t: ^testing.T) {
	// Given a built pack with one listed file removed
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_missing")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	missing_path := _asset_build_test_join(t, pack_dir, "shared/ui.png")
	if !testing.expect(t, os.remove(missing_path) == nil, "cannot remove the image") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the missing asset is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "missing from the directory"),
		"the missing asset is not reported",
	)
}

@(test)
asset_check_reports_an_extra_file :: proc(t: ^testing.T) {
	// Given a built pack with one unlisted file
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_extra")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	extra_path := _asset_build_test_join(t, pack_dir, "extra.txt")
	if !testing.expect(
		t,
		os.write_entire_file(extra_path, "extra") == nil,
		"cannot write the extra file",
	) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the unlisted file is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "not listed in the manifest"),
		"the extra file is not reported",
	)
}

@(test)
asset_check_reports_a_bad_hash :: proc(t: ^testing.T) {
	// Given a built pack with changed file content
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_hash")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	palette_path := _asset_build_test_join(t, pack_dir, "palette.json")
	palette, read_err := os.read_entire_file(palette_path, context.temp_allocator)
	if !testing.expect(t, read_err == nil, "cannot read the palette") {
		return
	}
	changed := strings.concatenate({string(palette), " "}, context.temp_allocator)
	if !testing.expect(
		t,
		os.write_entire_file(palette_path, changed) == nil,
		"cannot append to the palette",
	) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the hash mismatch is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "hash does not match"),
		"the hash mismatch is not reported",
	)
}

@(test)
asset_check_reports_wrong_png_dimensions :: proc(t: ^testing.T) {
	// Given a manifest that claims a different image width
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_size")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_asset_int(t, pack_dir, "shared/ui.png", "width", 99) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the width mismatch is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "width does not match"),
		"the width mismatch is not reported",
	)
}

@(test)
asset_check_reports_too_many_colors :: proc(t: ^testing.T) {
	// Given a manifest with a color limit below the image colors
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_colors")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_asset_int(t, pack_dir, "shared/atlas.png", "max_colors", 1) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the color overflow is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "color count exceeds"),
		"the color overflow is not reported",
	)
}

@(test)
asset_check_reports_a_bad_atlas_rect :: proc(t: ^testing.T) {
	// Given a descriptor with a rect outside the atlas image
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_rect")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	descriptor_path := _asset_build_test_join(t, pack_dir, "shared/atlas.json")
	if !testing.expect(
		t,
		os.write_entire_file(descriptor_path, _ASSET_CHECK_TEST_BAD_TILES) == nil,
		"cannot write the bad descriptor",
	) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the out-of-bounds rect is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "outside the atlas image"),
		"the bad tile rect is not reported",
	)
}

@(test)
asset_check_reports_malformed_json :: proc(t: ^testing.T) {
	// Given a descriptor that is not valid JSON
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_json")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	descriptor_path := _asset_build_test_join(t, pack_dir, "shared/atlas.json")
	if !testing.expect(
		t,
		os.write_entire_file(descriptor_path, "{") == nil,
		"cannot write the bad descriptor",
	) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the malformed JSON is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "JSON file is not valid"),
		"the malformed JSON is not reported",
	)
}

@(test)
asset_check_reports_duplicate_tile_names :: proc(t: ^testing.T) {
	// Given a descriptor with two tiles of the same name
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_duplicate")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	descriptor_path := _asset_build_test_join(t, pack_dir, "shared/atlas.json")
	if !testing.expect(
		t,
		os.write_entire_file(descriptor_path, _ASSET_CHECK_TEST_DUPLICATE_TILES) == nil,
		"cannot write the duplicate descriptor",
	) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the duplicate tile name is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "tile name appears more than once"),
		"the duplicate tile name is not reported",
	)
}

@(test)
asset_check_reports_a_missing_atlas_image :: proc(t: ^testing.T) {
	// Given a pack with the atlas image removed
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_atlas_image")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	image_path := _asset_build_test_join(t, pack_dir, "shared/atlas.png")
	if !testing.expect(t, os.remove(image_path) == nil, "cannot remove the atlas image") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the descriptor's missing image is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "atlas image for the descriptor is missing"),
		"the missing atlas image is not reported",
	)
}

@(test)
asset_check_accepts_a_version_1_manifest :: proc(t: ^testing.T) {
	// Given a built pack whose manifest is version 1
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_v1")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_manifest_int(t, pack_dir, "version", 1) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the version 1 manifest is accepted
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
asset_check_accepts_the_examples_pack :: proc(t: ^testing.T) {
	// Given the shipped version 1 example pack
	pack_dir := "assets/examples"
	if !os.is_directory(pack_dir) {
		repo_root := _asset_build_repo_root()
		if !testing.expect(t, repo_root != "", "cannot find the repo root") {
			return
		}
		pack_dir = _asset_build_test_join(t, repo_root, "assets/examples")
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the pack passes with no errors
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
asset_check_accepts_a_version_1_alpha_channel_flag :: proc(t: ^testing.T) {
	// Given a version 1 manifest whose alpha flag means channel presence
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_v1_alpha")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_manifest_int(t, pack_dir, "version", 1) {
		return
	}
	if !_asset_check_test_set_asset_bool(t, pack_dir, "shared/ui.png", "alpha", true) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the opaque image is accepted because version 1 does not compare alpha
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
asset_check_requires_a_sha256_for_version_2 :: proc(t: ^testing.T) {
	// Given a version 2 manifest whose asset has no sha256
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_sha256")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_remove_asset_field(t, pack_dir, "shared/ui.png", "sha256") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the missing version 2 hash is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "needs a sha256"),
		"the missing sha256 is not reported",
	)
}

@(test)
asset_check_reports_an_unlisted_atlas_image :: proc(t: ^testing.T) {
	// Given a manifest that does not list the atlas image
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_atlas_unlisted")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_remove_asset(t, pack_dir, "shared/atlas.png") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the unlisted atlas image is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "atlas image is not listed in the manifest"),
		"the unlisted atlas image is not reported",
	)
}

@(test)
asset_check_rejects_an_unsupported_version :: proc(t: ^testing.T) {
	// Given a manifest with an unknown version
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_version")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_manifest_int(t, pack_dir, "version", 3) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the version is rejected
	testing.expect_value(t, err, Asset_Check_Error.Unsupported_Version)
	testing.expect(t, report_has_errors(&report), "the check report has no error")
}

@(test)
asset_check_reports_the_atlas_max_budget :: proc(t: ^testing.T) {
	// Given a manifest that caps the atlas below the built image width
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_atlas_max")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_atlas_int(t, pack_dir, "max_width", 20) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the atlas image is reported over budget
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "exceeds the maximum atlas size"),
		"the atlas max budget is not checked",
	)
}

@(test)
asset_check_reports_the_total_byte_budget :: proc(t: ^testing.T) {
	// Given a pack with one file over the total byte budget
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_bytes")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	big_path := _asset_build_test_join(t, pack_dir, "big.bin")
	big := make([]u8, ASSET_CHECK_MAX_PACK_BYTES + 1, context.temp_allocator)
	if !testing.expect(t, os.write_entire_file(big_path, big) == nil, "cannot write big.bin") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the pack size is reported over budget
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "pack size exceeds the maximum"),
		"the total byte budget is not checked",
	)
}

@(test)
asset_check_reports_a_missing_atlas_descriptor_entry :: proc(t: ^testing.T) {
	// Given a manifest that does not list the atlas descriptor
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_descriptor_entry")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_remove_asset(t, pack_dir, "shared/atlas.json") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the unlisted descriptor is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "atlas descriptor is not listed in the manifest"),
		"the unlisted atlas descriptor is not reported",
	)
}

@(test)
asset_check_reports_a_deleted_atlas_descriptor :: proc(t: ^testing.T) {
	// Given a pack with the atlas descriptor file removed
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_descriptor_missing")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	descriptor_path := _asset_build_test_join(t, pack_dir, "shared/atlas.json")
	if !testing.expect(t, os.remove(descriptor_path) == nil, "cannot remove the descriptor") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the missing descriptor is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "the atlas descriptor is missing"),
		"the missing atlas descriptor is not reported",
	)
}

@(test)
asset_check_rejects_an_atlas_path_outside_the_pack :: proc(t: ^testing.T) {
	// Given a manifest atlas descriptor that leaves the pack root
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_descriptor_escape")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_atlas_string(t, pack_dir, "descriptor", "../outside.json") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the escaping path is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(
			&report,
			"atlas descriptor must be relative and stay inside the pack root",
		),
		"the escaping atlas descriptor is not reported",
	)
}

@(test)
asset_check_reports_a_duplicate_asset_path :: proc(t: ^testing.T) {
	// Given a manifest that lists one asset twice
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_duplicate_asset")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_duplicate_asset(t, pack_dir, "shared/ui.png") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the duplicate path is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "asset path is listed more than once"),
		"the duplicate asset path is not reported",
	)
}

@(test)
asset_check_reports_an_alpha_mismatch :: proc(t: ^testing.T) {
	// Given a manifest that claims alpha on an opaque image
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_alpha")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_asset_bool(t, pack_dir, "shared/ui.png", "alpha", true) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the alpha mismatch is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "alpha use does not match"),
		"the alpha mismatch is not reported",
	)
}

@(test)
asset_check_requires_max_colors_for_version_2 :: proc(t: ^testing.T) {
	// Given a version 2 manifest whose PNG has no max_colors
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_max_colors")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_remove_asset_field(t, pack_dir, "shared/ui.png", "max_colors") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the missing version 2 field is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "needs a max_colors"),
		"the missing max_colors is not reported",
	)
}

@(test)
asset_check_accepts_a_zero_max_colors :: proc(t: ^testing.T) {
	// Given a version 2 manifest that sets max_colors to no limit
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_max_colors_zero")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_asset_int(t, pack_dir, "shared/atlas.png", "max_colors", 0) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then zero means no limit and the pack passes
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
asset_check_accepts_a_negative_tile_origin :: proc(t: ^testing.T) {
	// Given a descriptor with a negative tile origin
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_origin")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	descriptor_path := _asset_build_test_join(t, pack_dir, "shared/atlas.json")
	descriptor := `{
		"tiles": [
			{"name": "alpha", "source": [1, 1, 16, 16], "origin": [-4, -5]}
		],
		"animations": []
	}`
	if !testing.expect(
		t,
		os.write_entire_file(descriptor_path, descriptor) == nil,
		"cannot write the descriptor",
	) {
		return
	}
	digest, digest_err := manifest_sha256_file(descriptor_path, context.temp_allocator)
	if !testing.expect_value(t, digest_err, Manifest_Error.None) {
		return
	}
	if !_asset_check_test_set_asset_string(t, pack_dir, "shared/atlas.json", "sha256", digest) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the negative origin is accepted
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
asset_check_validates_a_present_manifest_palette :: proc(t: ^testing.T) {
	// Given a built pack whose manifest palette names a missing, unlisted file
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_palette")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_manifest_string(t, pack_dir, "palette", "missing.json") {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)

	// Then the unlisted palette is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "not listed in the manifest"),
		"the unlisted palette is not reported",
	)
	report_destroy(&report)

	// And when the manifest palette leaves the pack root
	if !_asset_check_test_set_manifest_string(t, pack_dir, "palette", "../palette.json") {
		return
	}
	escape_report, escape_err := asset_check(pack_dir)
	defer report_destroy(&escape_report)

	// Then the unsafe palette path is reported
	testing.expect_value(t, escape_err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&escape_report, "must be relative"),
		"the unsafe palette path is not reported",
	)
}

@(private)
_asset_check_test_built_pack :: proc(t: ^testing.T, pattern: string) -> string {
	source_dir := _asset_build_test_directory(
		t,
		fmt.tprintf("%s_source_*", pattern),
		true,
		true,
		256,
		256,
		1,
	)
	if source_dir == "" {
		return ""
	}
	defer os.remove_all(source_dir)

	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return ""
	}
	defer asset_pack_destroy(&pack)

	out_dir := _asset_build_test_temp(t, fmt.tprintf("%s_out_*", pattern))
	if out_dir == "" {
		return ""
	}
	report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	report_destroy(&report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		os.remove_all(out_dir)
		return ""
	}
	return out_dir
}

@(private)
_asset_check_test_set_asset_int :: proc(
	t: ^testing.T,
	pack_dir, asset_path, field: string,
	value: int,
) -> bool {
	return _asset_check_test_set_asset_field(t, pack_dir, asset_path, field, json.Integer(value))
}

@(private)
_asset_check_test_set_asset_string :: proc(
	t: ^testing.T,
	pack_dir, asset_path, field, value: string,
) -> bool {
	return _asset_check_test_set_asset_field(t, pack_dir, asset_path, field, json.String(value))
}

@(private)
_asset_check_test_set_asset_bool :: proc(
	t: ^testing.T,
	pack_dir, asset_path, field: string,
	value: bool,
) -> bool {
	return _asset_check_test_set_asset_field(t, pack_dir, asset_path, field, json.Boolean(value))
}

@(private)
_asset_check_test_set_asset_field :: proc(
	t: ^testing.T,
	pack_dir, asset_path, field: string,
	value: json.Value,
) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)

	assets_value, assets_found := fields["assets"]
	assets, assets_ok := assets_value.(json.Array)
	if !testing.expect(t, assets_found && assets_ok, "the manifest has no assets array") {
		return false
	}
	found := false
	for element in assets {
		record, record_ok := element.(json.Object)
		if !record_ok {
			continue
		}
		path_value, path_found := record["path"]
		path, path_ok := _asset_pack_json_string(path_value)
		if path_found && path_ok && path == asset_path {
			record[field] = value
			found = true
		}
	}
	if !testing.expectf(t, found, "%s is not in the manifest", asset_path) {
		return false
	}
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_remove_asset_field :: proc(
	t: ^testing.T,
	pack_dir, asset_path, field: string,
) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)

	assets_value, assets_found := fields["assets"]
	assets, assets_ok := assets_value.(json.Array)
	if !testing.expect(t, assets_found && assets_ok, "the manifest has no assets array") {
		return false
	}
	found := false
	for element in assets {
		record, record_ok := element.(json.Object)
		if !record_ok {
			continue
		}
		path_value, path_found := record["path"]
		path, path_ok := _asset_pack_json_string(path_value)
		if path_found && path_ok && path == asset_path {
			if _, field_found := record[field]; field_found {
				delete_key(&record, field)
				found = true
			}
		}
	}
	if !testing.expectf(t, found, "%s has no %s field", asset_path, field) {
		return false
	}
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_set_atlas_int :: proc(
	t: ^testing.T,
	pack_dir, field: string,
	value: int,
) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	atlas, atlas_ok := _asset_check_test_atlas_object(t, fields)
	if !atlas_ok {
		return false
	}
	atlas[field] = json.Integer(value)
	fields["atlas"] = json.Object(atlas)
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_set_atlas_string :: proc(t: ^testing.T, pack_dir, field, value: string) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	atlas, atlas_ok := _asset_check_test_atlas_object(t, fields)
	if !atlas_ok {
		return false
	}
	atlas[field] = json.String(value)
	fields["atlas"] = json.Object(atlas)
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_set_manifest_int :: proc(
	t: ^testing.T,
	pack_dir, field: string,
	value: int,
) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	fields[field] = json.Integer(value)
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_set_manifest_string :: proc(
	t: ^testing.T,
	pack_dir, field, value: string,
) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	fields[field] = json.String(value)
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_remove_asset :: proc(t: ^testing.T, pack_dir, asset_path: string) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	assets_value, assets_found := fields["assets"]
	assets, assets_ok := assets_value.(json.Array)
	if !testing.expect(t, assets_found && assets_ok, "the manifest has no assets array") {
		return false
	}
	kept := make(json.Array, len(assets), context.temp_allocator)
	count := 0
	found := false
	for element in assets {
		record, record_ok := element.(json.Object)
		if record_ok {
			path_value, path_found := record["path"]
			path, path_ok := _asset_pack_json_string(path_value)
			if path_found && path_ok && path == asset_path {
				found = true
				continue
			}
		}
		kept[count] = element
		count += 1
	}
	if !testing.expectf(t, found, "%s is not in the manifest", asset_path) {
		return false
	}
	resize(&kept, count)
	fields["assets"] = kept
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_duplicate_asset :: proc(t: ^testing.T, pack_dir, asset_path: string) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	assets_value, assets_found := fields["assets"]
	assets, assets_ok := assets_value.(json.Array)
	if !testing.expect(t, assets_found && assets_ok, "the manifest has no assets array") {
		return false
	}
	duplicated := make(json.Array, len(assets) + 1, context.temp_allocator)
	copy(duplicated[:], assets[:])
	found := false
	for element in assets {
		record, record_ok := element.(json.Object)
		if !record_ok {
			continue
		}
		path_value, path_found := record["path"]
		path, path_ok := _asset_pack_json_string(path_value)
		if path_found && path_ok && path == asset_path {
			duplicated[len(assets)] = json.clone_value(element, context.temp_allocator)
			found = true
			break
		}
	}
	if !testing.expectf(t, found, "%s is not in the manifest", asset_path) {
		return false
	}
	fields["assets"] = duplicated
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(private)
_asset_check_test_manifest_fields :: proc(
	t: ^testing.T,
	pack_dir: string,
) -> (
	fields: map[string]json.Value,
	ok: bool,
) {
	manifest_path := _asset_build_test_join(t, pack_dir, "manifest.json")
	data := _asset_build_test_bytes(t, manifest_path)
	if !testing.expect(
		t,
		json.unmarshal(data, &fields, allocator = context.temp_allocator) == nil,
		"the manifest is not valid JSON",
	) {
		return nil, false
	}
	return fields, true
}

@(private)
_asset_check_test_atlas_object :: proc(
	t: ^testing.T,
	fields: map[string]json.Value,
) -> (
	atlas: json.Object,
	ok: bool,
) {
	atlas_value, atlas_found := fields["atlas"]
	atlas_object, atlas_ok := atlas_value.(json.Object)
	if !testing.expect(t, atlas_found && atlas_ok, "the manifest has no atlas object") {
		return nil, false
	}
	return atlas_object, true
}

@(private)
_asset_check_test_write_manifest_fields :: proc(
	t: ^testing.T,
	pack_dir: string,
	fields: map[string]json.Value,
) -> bool {
	manifest_path := _asset_build_test_join(t, pack_dir, "manifest.json")
	data, marshal_ok := _asset_build_marshal(fields, context.temp_allocator)
	if !testing.expect(t, marshal_ok, "cannot build the manifest JSON") {
		return false
	}
	if !testing.expect(
		t,
		os.write_entire_file(manifest_path, data) == nil,
		"cannot write the manifest",
	) {
		return false
	}
	return true
}

@(private)
_asset_check_test_has_message :: proc(report: ^Report, text: string) -> bool {
	for diagnostic in report.diagnostics {
		if strings.contains(diagnostic.message, text) {
			return true
		}
	}
	return false
}

@(test)
asset_check_rejects_an_invalid_compiled_rig :: proc(t: ^testing.T) {
	// Given a built pack with a compiled rig
	source_dir := _rig_test_source(t, "robi2d_assetlib_check_rig_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_rig_out_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = pack_dir, copy_palette = true},
	)
	report_destroy(&build_report)
	asset_pack_destroy(&pack)
	report_destroy(&load_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}
	rig_path := _asset_build_test_join(t, pack_dir, "demo/hero.rig.json")
	text := string(_asset_build_test_bytes(t, rig_path))
	broken := _rig_test_replace(text, `"parent": 1`, `"parent": 99`)
	if !testing.expect(
		t,
		os.write_entire_file(rig_path, broken) == nil,
		"cannot write the broken rig",
	) {
		return
	}
	digest, digest_err := manifest_sha256_file(rig_path, context.temp_allocator)
	if !testing.expect_value(t, digest_err, Manifest_Error.None) {
		return
	}
	if !_asset_check_test_set_asset_string(t, pack_dir, "demo/hero.rig.json", "sha256", digest) {
		return
	}

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then the bad bone index is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(t, report_has_errors(&report), "the invalid rig was accepted")
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "bone parent"),
		"the invalid parent is not reported",
	)
}

@(test)
asset_check_accepts_a_pack_with_no_rigs :: proc(t: ^testing.T) {
	// Given a built pack without rigs
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_no_rigs")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When it is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then it is accepted with no errors
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
}
