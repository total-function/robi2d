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
	pack_dir := "assets/examples/pack"
	if !os.is_directory(pack_dir) {
		repo_root := _asset_build_repo_root()
		if !testing.expect(t, repo_root != "", "cannot find the repo root") {
			return
		}
		pack_dir = _asset_build_test_join(t, repo_root, "assets/examples/pack")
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
asset_check_reports_the_web_load_budget :: proc(t: ^testing.T) {
	// Given a pack with one listed PNG over the web load budget
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_web_load_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	big := make([]u8, ASSET_CHECK_MAX_WEB_LOAD_BYTES + 1, context.temp_allocator)
	if !_asset_check_test_write_file(t, pack_dir, "big.png", big) {
		return
	}
	manifest := Manifest {
		assets = []Manifest_Asset{{path = "big.png", kind = "png"}},
	}
	report := report_init()
	defer report_destroy(&report)

	// When the web load total is checked
	_asset_check_web_load_size(&manifest, pack_dir, &report)

	// Then the total is reported over budget
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "web load exceeds the maximum"),
		"the web load budget is not checked",
	)
}

@(test)
asset_check_reports_a_web_load_over_budget :: proc(t: ^testing.T) {
	// Given a pack with one listed JSON asset over the web load budget
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_web_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	padding := make([]byte, ASSET_CHECK_MAX_WEB_LOAD_BYTES, context.temp_allocator)
	for &value in padding {
		value = 'a'
	}
	text := strings.concatenate({`{"pad":"`, string(padding), `"}`}, context.temp_allocator)
	if !_asset_check_test_write_file(t, pack_dir, "big.json", transmute([]byte)text) {
		return
	}
	manifest := `{
	"version": 1,
	"assets": [
		{"path": "big.json", "type": "json"}
	]
}`
	if !_asset_check_test_write_file(
		t,
		pack_dir,
		ASSET_CHECK_MANIFEST_FILE,
		transmute([]byte)manifest,
	) {
		return
	}

	// When the pack is checked
	report, err := asset_check(pack_dir, Asset_Check_Options{check_audio_levels = false})
	defer report_destroy(&report)

	// Then the web load total is reported over budget
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "web load exceeds the maximum"),
		"the pack check does not report the web load budget",
	)
}

@(test)
asset_check_ignores_unlisted_and_unsupported_web_load_kinds :: proc(t: ^testing.T) {
	// Given a listed PNG over budget, an unlisted file, and a listed txt kind
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_web_kinds_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	big := make([]u8, ASSET_CHECK_MAX_WEB_LOAD_BYTES + 1, context.temp_allocator)
	if !_asset_check_test_write_file(t, pack_dir, "big.png", big) {
		return
	}
	small := make([]u8, 1024, context.temp_allocator)
	if !_asset_check_test_write_file(t, pack_dir, "unlisted.bin", small) {
		return
	}
	if !_asset_check_test_write_file(t, pack_dir, "notes.txt", small) {
		return
	}
	manifest := Manifest {
		assets = []Manifest_Asset {
			{path = "big.png", kind = "png"},
			{path = "notes.txt", kind = "txt"},
		},
	}
	report := report_init()
	defer report_destroy(&report)

	// When the web load total is checked
	_asset_check_web_load_size(&manifest, pack_dir, &report)

	// Then only the PNG counts toward the total
	if !testing.expect_value(t, report_error_count(&report), 1) {
		return
	}
	testing.expect_value(t, report.diagnostics[0].field, "web_load")
	testing.expect_value(
		t,
		report.diagnostics[0].actual.text,
		fmt.tprintf("%d bytes", ASSET_CHECK_MAX_WEB_LOAD_BYTES + 1),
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

@(test)
asset_check_accepts_a_wav_file :: proc(t: ^testing.T) {
	// Given a PCM16 WAV written by the pack writer and a matching manifest entry
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_valid_*",
		0.6,
		2205,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the file is accepted
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
asset_check_reports_a_wav_sample_rate_mismatch :: proc(t: ^testing.T) {
	// Given a WAV whose manifest entry claims another sample rate
	fields := _asset_check_test_audio_fields(44100, 1, 0.1, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_rate_*",
		0.6,
		2205,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the sample rate mismatch is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV sample rate does not match the manifest"),
		"the sample rate mismatch is not reported",
	)
}

@(test)
asset_check_reports_a_wav_channel_mismatch :: proc(t: ^testing.T) {
	// Given a stereo WAV whose manifest entry claims one channel
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_channels_*",
		0.6,
		2205,
		22050,
		2,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the channel mismatch is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV channel count does not match the manifest"),
		"the channel mismatch is not reported",
	)
}

@(test)
asset_check_reports_a_wav_duration_mismatch :: proc(t: ^testing.T) {
	// Given a WAV whose manifest duration is outside the tolerance
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_duration_*",
		0.6,
		2205,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the duration mismatch is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV duration does not match the manifest"),
		"the duration mismatch is not reported",
	)
}

@(test)
asset_check_rejects_a_long_wav_asset :: proc(t: ^testing.T) {
	// Given a WAV that lasts two seconds with matching manifest fields
	fields := _asset_check_test_audio_fields(22050, 1, 2.0, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_long_*",
		0.6,
		44100,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the SFX duration limit is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV duration exceeds the SFX limit"),
		"the long WAV is not reported",
	)
}

@(test)
asset_check_reports_a_wav_peak_mismatch :: proc(t: ^testing.T) {
	// Given a quiet WAV whose manifest peak range is the build range
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_peak_*",
		0.2,
		2205,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the peak mismatch is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV peak is outside the manifest range"),
		"the peak mismatch is not reported",
	)
}

@(test)
asset_check_rejects_a_clipped_wav_peak :: proc(t: ^testing.T) {
	// Given a full-scale clipped WAV and the build peak range
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_clipped_*",
		1.0,
		2205,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the peak above the range is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV peak is outside the manifest range"),
		"the clipped peak is not reported",
	)
}

@(test)
asset_check_rejects_a_quiet_wav_peak :: proc(t: ^testing.T) {
	// Given a WAV at 0.12 of full scale and the build peak range
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_quiet_*",
		0.12,
		2205,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the peak below the range is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV peak is outside the manifest range"),
		"the quiet peak is not reported",
	)
}

@(test)
asset_check_reports_a_truncated_wav :: proc(t: ^testing.T) {
	// Given a WAV cut off inside the first chunk
	valid := _asset_check_test_wav_bytes(t, 0.6, 2205, 22050, 1)
	if valid == nil {
		return
	}
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_raw_wav(
		t,
		"robi2d_assetlib_check_wav_truncated_*",
		valid[:20],
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the truncated file is reported
	testing.expect(t, report_has_errors(&report), "the truncated WAV was accepted")
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "runs past the end of the file"),
		"the truncated chunk is not reported",
	)
}

@(test)
asset_check_reports_a_bad_wav_chunk_size :: proc(t: ^testing.T) {
	// Given a WAV whose fmt chunk claims a size past the end of the file
	valid := _asset_check_test_wav_bytes(t, 0.6, 2205, 22050, 1)
	if valid == nil {
		return
	}
	bad := make([]byte, len(valid), context.temp_allocator)
	copy(bad, valid)
	bad[16] = 0xFF
	bad[17] = 0xFF
	bad[18] = 0xFF
	bad[19] = 0x7F
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_raw_wav(t, "robi2d_assetlib_check_wav_chunk_*", bad, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the bad chunk size is reported
	testing.expect(t, report_has_errors(&report), "the bad chunk size was accepted")
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "runs past the end of the file"),
		"the bad chunk size is not reported",
	)
}

@(test)
asset_check_reports_a_wav_without_data :: proc(t: ^testing.T) {
	// Given a WAV header with no data chunk
	valid := _asset_check_test_wav_bytes(t, 0.6, 2205, 22050, 1)
	if valid == nil {
		return
	}
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, 0.5, 0.7)
	report := _asset_check_test_check_raw_wav(
		t,
		"robi2d_assetlib_check_wav_data_*",
		valid[:36],
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then the missing data chunk is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "WAV file has no data chunk"),
		"the missing data chunk is not reported",
	)
}

@(test)
asset_check_accepts_an_ogg_file_without_levels :: proc(t: ^testing.T) {
	// Given a handcrafted Ogg Vorbis file with a matching manifest entry
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	data := _asset_check_test_ogg_bytes(1, 22050, 11025)
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_valid_*", data, fields)
	defer report_destroy(&report)

	// When it is checked without audio levels
	// Then the header and duration are accepted
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
asset_check_reports_a_bad_ogg_page :: proc(t: ^testing.T) {
	// Given an Ogg file whose first page has a bad capture pattern
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	data := _asset_check_test_ogg_bytes(1, 22050, 11025)
	data[0] = 'X'
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_page_*", data, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the bad page is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "Ogg page does not start with OggS"),
		"the bad page is not reported",
	)
}

@(test)
asset_check_reports_a_bad_ogg_page_crc :: proc(t: ^testing.T) {
	// Given an Ogg file whose first page CRC is wrong
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	data := _asset_check_test_ogg_bytes(1, 22050, 11025)
	data[22] ~= 0xFF
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_crc_*", data, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the page CRC mismatch is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "Ogg page at offset 0 has a bad CRC"),
		"the page CRC mismatch is not reported",
	)
}

@(test)
asset_check_reports_an_ogg_page_serial :: proc(t: ^testing.T) {
	// Given an Ogg file whose first page carries the wrong serial
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	data := _asset_check_test_ogg_bytes(1, 22050, 11025)
	_asset_check_test_store_u32le(data[14:18], u32(7))
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_serial_*", data, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the serial mismatch is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "Ogg page at offset 0 has the wrong stream serial"),
		"the page serial mismatch is not reported",
	)
}

@(test)
asset_check_reports_a_missing_vorbis_header :: proc(t: ^testing.T) {
	// Given an Ogg file whose first packet is not a Vorbis header
	packet := _asset_check_test_vorbis_id(1, 22050)
	packet[0] = 0x02
	first := _asset_check_test_ogg_page(0x02, 0, AUDIO_OGG_SERIAL, 0, packet)
	last := _asset_check_test_ogg_page(0x04, 11025, AUDIO_OGG_SERIAL, 1, nil)
	data := _asset_check_test_ogg_join(first, last)
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_header_*", data, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the missing Vorbis header is reported
	testing.expect(
		t,
		_asset_check_test_has_message(
			&report,
			"first Ogg packet is not a Vorbis identification header",
		),
		"the missing Vorbis header is not reported",
	)
}

@(test)
asset_check_reports_an_ogg_duration_mismatch :: proc(t: ^testing.T) {
	// Given an Ogg file whose granule position spans two seconds
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	data := _asset_check_test_ogg_bytes(1, 22050, 44100)
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_duration_*", data, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the duration mismatch is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "OGG duration does not match the manifest"),
		"the OGG duration mismatch is not reported",
	)
}

@(test)
asset_check_rejects_a_long_ogg_asset :: proc(t: ^testing.T) {
	// Given an OGG that lasts 21 seconds with matching manifest fields
	fields := _asset_check_test_audio_fields(22050, 1, 21.0, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	data := _asset_check_test_ogg_bytes(1, 22050, 21 * 22050)
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_long_*", data, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the music duration limit is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "OGG duration exceeds the music limit"),
		"the long OGG is not reported",
	)
}

@(test)
asset_check_reports_ogg_trailing_bytes :: proc(t: ^testing.T) {
	// Given an Ogg file with extra bytes after the last page
	valid := _asset_check_test_ogg_bytes(1, 22050, 11025)
	data := make([]byte, len(valid) + 3, context.temp_allocator)
	copy(data, valid)
	data[len(valid) + 0] = 'x'
	data[len(valid) + 1] = 'y'
	data[len(valid) + 2] = 'z'
	fields := _asset_check_test_audio_fields(22050, 1, 0.5, 0.01, AUDIO_PEAK_LOW, AUDIO_PEAK_HIGH)
	report := _asset_check_test_check_ogg(t, "robi2d_assetlib_check_ogg_trailing_*", data, fields)
	defer report_destroy(&report)

	// When it is checked
	// Then the trailing bytes are reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "trailing bytes after the last page"),
		"the trailing bytes are not reported",
	)
}

@(test)
asset_check_requires_version_2_audio_fields :: proc(t: ^testing.T) {
	// Given a version 2 WAV entry with no audio fields
	wav_fields := make(map[string]json.Value, 0, context.temp_allocator)
	wav_report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_fields_*",
		0.6,
		2205,
		22050,
		1,
		wav_fields,
	)
	defer report_destroy(&wav_report)

	// When it is checked
	// Then every missing audio field is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&wav_report, "needs a sample_rate"),
		"the missing WAV sample_rate is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&wav_report, "needs a channels"),
		"the missing WAV channels is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&wav_report, "needs a duration"),
		"the missing WAV duration is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&wav_report, "needs a tolerance"),
		"the missing WAV tolerance is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&wav_report, "needs a peak"),
		"the missing WAV peak is not reported",
	)

	// And given a version 2 OGG entry with no audio fields
	ogg_fields := make(map[string]json.Value, 0, context.temp_allocator)
	ogg_data := _asset_check_test_ogg_bytes(1, 22050, 11025)
	ogg_report := _asset_check_test_check_ogg(
		t,
		"robi2d_assetlib_check_ogg_fields_*",
		ogg_data,
		ogg_fields,
	)
	defer report_destroy(&ogg_report)

	// Then the same requirements apply
	testing.expect(
		t,
		_asset_check_test_has_message(&ogg_report, "needs a sample_rate"),
		"the missing OGG sample_rate is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&ogg_report, "needs a channels"),
		"the missing OGG channels is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&ogg_report, "needs a duration"),
		"the missing OGG duration is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&ogg_report, "needs a tolerance"),
		"the missing OGG tolerance is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&ogg_report, "needs a peak"),
		"the missing OGG peak is not reported",
	)
}

@(test)
asset_check_reports_bad_audio_field_types :: proc(t: ^testing.T) {
	// Given a WAV entry whose numeric fields have the wrong types
	fields := _asset_check_test_audio_fields(22050, 1, 0.1, 0.01, 0.5, 0.7)
	fields["sample_rate"] = json.Boolean(true)
	fields["duration"] = json.Boolean(true)
	fields["tolerance"] = json.Boolean(true)
	fields["peak"] = json.Boolean(true)
	report := _asset_check_test_check_wav(
		t,
		"robi2d_assetlib_check_wav_types_*",
		0.6,
		2205,
		22050,
		1,
		fields,
	)
	defer report_destroy(&report)

	// When it is checked
	// Then every wrong type is reported
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "sample_rate must be an integer"),
		"the wrong sample_rate type is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "duration must be a number"),
		"the wrong duration type is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "tolerance must be a number"),
		"the wrong tolerance type is not reported",
	)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "peak must hold two numbers"),
		"the wrong peak type is not reported",
	)
}

@(test)
asset_check_accepts_an_audio_pack_without_levels :: proc(t: ^testing.T) {
	// Given a version 2 pack with one WAV and one OGG asset
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_audio_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	wav_path := _asset_check_test_write_wav(t, pack_dir, "sfx/test.wav", 0.6, 2205, 22050, 1)
	if wav_path == "" {
		return
	}
	ogg_data := _asset_check_test_ogg_bytes(1, 22050, 11025)
	if !_asset_check_test_write_file(t, pack_dir, "music/test.ogg", ogg_data) {
		return
	}
	wav_digest, wav_digest_err := manifest_sha256_file(wav_path, context.temp_allocator)
	if !testing.expect_value(t, wav_digest_err, Manifest_Error.None) {
		return
	}
	ogg_path := _asset_build_test_join(t, pack_dir, "music/test.ogg")
	if ogg_path == "" {
		return
	}
	ogg_digest, ogg_digest_err := manifest_sha256_file(ogg_path, context.temp_allocator)
	if !testing.expect_value(t, ogg_digest_err, Manifest_Error.None) {
		return
	}
	manifest := fmt.tprintf(
		`{{
	"version": 2,
	"assets": [
		{{
			"path": "sfx/test.wav",
			"type": "wav",
			"sha256": "%s",
			"sample_rate": 22050,
			"channels": 1,
			"duration": 0.1,
			"tolerance": 0.01,
			"peak": [0.5, 0.7]
		}},
		{{
			"path": "music/test.ogg",
			"type": "ogg",
			"sha256": "%s",
			"sample_rate": 22050,
			"channels": 1,
			"duration": 0.5,
			"tolerance": 0.01,
			"peak": [0.5, 0.8]
		}}
	]
}}`,
		wav_digest,
		ogg_digest,
	)
	if !_asset_check_test_write_file(t, pack_dir, "manifest.json", transmute([]u8)manifest) {
		return
	}

	// When it is checked without audio levels
	report, err := asset_check(pack_dir, Asset_Check_Options{check_audio_levels = false})
	defer report_destroy(&report)

	// Then the pack is accepted with no diagnostics
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 0)
}

@(private)
_asset_check_test_set_soundfont :: proc(
	t: ^testing.T,
	pack_dir, name, sha256, license: string,
) -> bool {
	fields, fields_ok := _asset_check_test_manifest_fields(t, pack_dir)
	if !fields_ok {
		return false
	}
	defer json.destroy_value(json.Object(fields), context.temp_allocator)
	soundfont := make(map[string]json.Value, 3, context.temp_allocator)
	soundfont["name"] = json.String(name)
	soundfont["sha256"] = json.String(sha256)
	if license != "" {
		soundfont["license"] = json.String(license)
	}
	fields["soundfont"] = json.Object(soundfont)
	return _asset_check_test_write_manifest_fields(t, pack_dir, fields)
}

@(test)
asset_check_accepts_a_matching_soundfont_hash :: proc(t: ^testing.T) {
	// Given a built pack with a soundfont hash and the matching font file
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_font_match")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	font_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_font_match_file_*")
	if font_dir == "" {
		return
	}
	defer os.remove_all(font_dir)
	font_path := _asset_build_test_join(t, font_dir, "Test_Font.sf2")
	if !testing.expect(
		t,
		os.write_entire_file(font_path, "font bytes") == nil,
		"cannot write the font file",
	) {
		return
	}
	digest, digest_err := manifest_sha256_file(font_path, context.temp_allocator)
	if !testing.expect_value(t, digest_err, Manifest_Error.None) {
		return
	}
	if !_asset_check_test_set_soundfont(t, pack_dir, "Test_Font.sf2", digest, "MIT") {
		return
	}

	// When the pack is checked with the font
	report, err := asset_check(
		pack_dir,
		Asset_Check_Options{check_audio_levels = true, soundfont_path = font_path},
	)
	defer report_destroy(&report)

	// Then the hash matches and there are no diagnostics
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 0)
}

@(test)
asset_check_rejects_a_mismatched_soundfont_hash :: proc(t: ^testing.T) {
	// Given a built pack whose soundfont hash is not the font file hash
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_font_mismatch")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	font_dir := _asset_build_test_temp(t, "robi2d_assetlib_check_font_mismatch_file_*")
	if font_dir == "" {
		return
	}
	defer os.remove_all(font_dir)
	font_path := _asset_build_test_join(t, font_dir, "Test_Font.sf2")
	if !testing.expect(
		t,
		os.write_entire_file(font_path, "font bytes") == nil,
		"cannot write the font file",
	) {
		return
	}
	if !_asset_check_test_set_soundfont(
		t,
		pack_dir,
		"Test_Font.sf2",
		"0000000000000000000000000000000000000000000000000000000000000000",
		"",
	) {
		return
	}

	// When the pack is checked with the font
	report, err := asset_check(
		pack_dir,
		Asset_Check_Options{check_audio_levels = true, soundfont_path = font_path},
	)
	defer report_destroy(&report)

	// Then the mismatch is reported
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect(t, report_has_errors(&report), "the hash mismatch was not reported")
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "soundfont hash does not match"),
		"the message does not name the soundfont hash",
	)
}

@(test)
asset_check_warns_when_the_soundfont_hash_is_not_verified :: proc(t: ^testing.T) {
	// Given a built pack with a soundfont hash and no font path
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_font_warn")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_asset_check_test_set_soundfont(
		t,
		pack_dir,
		"Test_Font.sf2",
		"0000000000000000000000000000000000000000000000000000000000000000",
		"",
	) {
		return
	}

	// When the pack is checked without a font
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then one warning says the hash was not verified
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 1)
	testing.expect(
		t,
		_asset_check_test_has_message(&report, "was not verified"),
		"the warning does not name the unchecked hash",
	)
}

@(test)
asset_check_accepts_a_pack_without_a_soundfont :: proc(t: ^testing.T) {
	// Given a built pack with no soundfont object
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_check_font_absent")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When the pack is checked
	report, err := asset_check(pack_dir)
	defer report_destroy(&report)

	// Then there are no errors and no soundfont warning
	testing.expect_value(t, err, Asset_Check_Error.None)
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 0)
}

@(private)
_asset_check_test_audio_fields :: proc(
	sample_rate, channels: int,
	duration, tolerance, low, high: f64,
) -> map[string]json.Value {
	fields := make(map[string]json.Value, 5, context.temp_allocator)
	fields["sample_rate"] = json.Integer(sample_rate)
	fields["channels"] = json.Integer(channels)
	fields["duration"] = json.Float(duration)
	fields["tolerance"] = json.Float(tolerance)
	peak := make([dynamic]json.Value, 2, context.temp_allocator)
	peak[0] = json.Float(low)
	peak[1] = json.Float(high)
	fields["peak"] = json.Array(peak)
	return fields
}

@(private)
_asset_check_test_check_wav :: proc(
	t: ^testing.T,
	pattern: string,
	amplitude: f32,
	sample_count, sample_rate, channels: int,
	fields: map[string]json.Value,
	require_fields := true,
) -> Report {
	report := report_init()
	dir := _asset_build_test_temp(t, pattern)
	if dir == "" {
		return report
	}
	defer os.remove_all(dir)
	path := _asset_check_test_write_wav(
		t,
		dir,
		"test.wav",
		amplitude,
		sample_count,
		sample_rate,
		channels,
	)
	if path == "" {
		return report
	}
	asset := Manifest_Asset {
		path   = "test.wav",
		kind   = "wav",
		fields = fields,
	}
	_asset_check_wav(path, &asset, require_fields, &report)
	return report
}

@(private)
_asset_check_test_check_raw_wav :: proc(
	t: ^testing.T,
	pattern: string,
	data: []byte,
	fields: map[string]json.Value,
	require_fields := true,
) -> Report {
	report := report_init()
	dir := _asset_build_test_temp(t, pattern)
	if dir == "" {
		return report
	}
	defer os.remove_all(dir)
	if !_asset_check_test_write_file(t, dir, "test.wav", data) {
		return report
	}
	path := _asset_build_test_join(t, dir, "test.wav")
	if path == "" {
		return report
	}
	asset := Manifest_Asset {
		path   = "test.wav",
		kind   = "wav",
		fields = fields,
	}
	_asset_check_wav(path, &asset, require_fields, &report)
	return report
}

@(private)
_asset_check_test_check_ogg :: proc(
	t: ^testing.T,
	pattern: string,
	data: []byte,
	fields: map[string]json.Value,
	require_fields := true,
) -> Report {
	report := report_init()
	dir := _asset_build_test_temp(t, pattern)
	if dir == "" {
		return report
	}
	defer os.remove_all(dir)
	if !_asset_check_test_write_file(t, dir, "test.ogg", data) {
		return report
	}
	path := _asset_build_test_join(t, dir, "test.ogg")
	if path == "" {
		return report
	}
	asset := Manifest_Asset {
		path   = "test.ogg",
		kind   = "ogg",
		fields = fields,
	}
	audio := _Asset_Check_Audio {
		check_levels = false,
	}
	_asset_check_ogg(path, &asset, require_fields, &audio, &report)
	return report
}

@(private)
_asset_check_test_write_wav :: proc(
	t: ^testing.T,
	dir, name: string,
	amplitude: f32,
	sample_count, sample_rate, channels: int,
) -> string {
	path := _asset_build_test_join(t, dir, name)
	if path == "" {
		return ""
	}
	parent := os.dir(path)
	if parent != "" && parent != path && !os.is_directory(parent) {
		if !testing.expect(
			t,
			os.make_directory_all(parent) == nil,
			"cannot create the WAV directory",
		) {
			return ""
		}
	}
	samples := make([]f32, sample_count * channels, context.temp_allocator)
	for &sample in samples {
		sample = amplitude
	}
	written, write_err := wav_write_float(path, samples, sample_rate, channels)
	if !testing.expectf(
		t,
		written,
		"cannot write %s: %s",
		name,
		wav_write_error_string(write_err),
	) {
		return ""
	}
	return path
}

@(private)
_asset_check_test_wav_bytes :: proc(
	t: ^testing.T,
	amplitude: f32,
	sample_count, sample_rate, channels: int,
) -> []byte {
	dir := _asset_build_test_temp(t, "robi2d_assetlib_check_wav_bytes_*")
	if dir == "" {
		return nil
	}
	defer os.remove_all(dir)
	path := _asset_check_test_write_wav(
		t,
		dir,
		"test.wav",
		amplitude,
		sample_count,
		sample_rate,
		channels,
	)
	if path == "" {
		return nil
	}
	return _asset_build_test_bytes(t, path)
}

@(private)
_asset_check_test_vorbis_id :: proc(channels, sample_rate: int) -> []byte {
	packet := make([]byte, 30, context.temp_allocator)
	packet[0] = 0x01
	copy(packet[1:7], "vorbis")
	packet[11] = u8(channels)
	_asset_check_test_store_u32le(packet[12:16], u32(sample_rate))
	packet[28] = 0
	packet[29] = 1
	return packet
}

@(private)
_asset_check_test_ogg_page :: proc(
	header_type: u8,
	granule: i64,
	serial, sequence: u32,
	body: []byte,
) -> []byte {
	segment_count := 0
	if len(body) > 0 {
		segment_count = len(body) / 255 + 1
	}
	page := make([]byte, 27 + segment_count + len(body), context.temp_allocator)
	copy(page[0:4], "OggS")
	page[4] = 0
	page[5] = header_type
	_asset_check_test_store_u64le(page[6:14], u64(granule))
	_asset_check_test_store_u32le(page[14:18], serial)
	_asset_check_test_store_u32le(page[18:22], sequence)
	page[26] = u8(segment_count)
	remaining := len(body)
	table := 27
	for remaining >= 255 {
		page[table] = 255
		table += 1
		remaining -= 255
	}
	if segment_count > 0 {
		page[table] = u8(remaining)
	}
	copy(page[27 + segment_count:], body)
	checksum := _audio_ogg_crc(page)
	_asset_check_test_store_u32le(page[22:26], checksum)
	return page
}

@(private)
_asset_check_test_ogg_join :: proc(first, last: []byte) -> []byte {
	result := make([]byte, len(first) + len(last), context.temp_allocator)
	copy(result, first)
	copy(result[len(first):], last)
	return result
}

@(private)
_asset_check_test_ogg_bytes :: proc(channels, sample_rate: int, total_samples: i64) -> []byte {
	packet := _asset_check_test_vorbis_id(channels, sample_rate)
	first := _asset_check_test_ogg_page(0x02, 0, AUDIO_OGG_SERIAL, 0, packet)
	last := _asset_check_test_ogg_page(0x04, total_samples, AUDIO_OGG_SERIAL, 1, nil)
	return _asset_check_test_ogg_join(first, last)
}

@(private)
_asset_check_test_write_file :: proc(t: ^testing.T, dir, name: string, data: []byte) -> bool {
	path := _asset_build_test_join(t, dir, name)
	if path == "" {
		return false
	}
	parent := os.dir(path)
	if parent != "" && parent != path && !os.is_directory(parent) {
		if !testing.expect(
			t,
			os.make_directory_all(parent) == nil,
			"cannot create a fixture directory",
		) {
			return false
		}
	}
	if !testing.expectf(t, os.write_entire_file(path, data) == nil, "cannot write %s", name) {
		return false
	}
	return true
}

@(private)
_asset_check_test_store_u32le :: proc(data: []byte, value: u32) {
	data[0] = u8(value)
	data[1] = u8(value >> 8)
	data[2] = u8(value >> 16)
	data[3] = u8(value >> 24)
}

@(private)
_asset_check_test_store_u64le :: proc(data: []byte, value: u64) {
	data[0] = u8(value)
	data[1] = u8(value >> 8)
	data[2] = u8(value >> 16)
	data[3] = u8(value >> 24)
	data[4] = u8(value >> 32)
	data[5] = u8(value >> 40)
	data[6] = u8(value >> 48)
	data[7] = u8(value >> 56)
}
