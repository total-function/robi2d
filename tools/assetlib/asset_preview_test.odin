package assetlib

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"
import "core:testing"

@(private)
_Asset_Preview_Test_Sprites :: struct {
	width:  int,
	height: int,
}

@(private)
_Asset_Preview_Test_Cell :: struct {
	rect:        [4]int,
	source:      string,
	source_rect: [4]int,
	pivot:       []f64,
}

@(private)
_Asset_Preview_Test_Document :: struct {
	sprites: _Asset_Preview_Test_Sprites,
	cells:   map[string]_Asset_Preview_Test_Cell,
}

@(test)
asset_preview_draws_atlas_tiles_and_standalone_images :: proc(t: ^testing.T) {
	// Given a built pack with one atlas and one standalone image
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Preview_Error.None) {
		return
	}

	// Then both preview files exist
	sprites_path := _asset_build_test_join(t, out_dir, ASSET_PREVIEW_SPRITES_FILE)
	preview_path := _asset_build_test_join(t, out_dir, ASSET_PREVIEW_JSON_FILE)
	testing.expect(t, os.is_file(sprites_path), "sprites.png is missing")
	testing.expect(t, os.is_file(preview_path), "preview.json is missing")

	// And the descriptor lists both atlas tiles and the image
	document: _Asset_Preview_Test_Document
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, preview_path),
			&document,
			allocator = context.temp_allocator,
		) ==
		nil,
		"preview.json is not valid JSON",
	) {
		return
	}
	testing.expect_value(t, len(document.cells), 3)
	testing.expect_value(t, document.sprites.width, 224)
	testing.expect_value(t, document.sprites.height, 112)

	alpha_cell, alpha_found := document.cells["alpha"]
	if testing.expect(t, alpha_found, "the alpha tile is not in the preview") {
		testing.expect_value(t, alpha_cell.source, "shared/atlas.png")
		testing.expect_value(t, alpha_cell.source_rect, [4]int{1, 1, 16, 16})
		testing.expect_value(t, alpha_cell.rect, [4]int{8, 8, 64, 64})
		testing.expectf(
			t,
			slice.equal(alpha_cell.pivot, []f64{8, 8}),
			"the alpha tile pivot is %v",
			alpha_cell.pivot,
		)
	}
	zulu_cell, zulu_found := document.cells["zulu"]
	if testing.expect(t, zulu_found, "the zulu tile is not in the preview") {
		testing.expect_value(t, zulu_cell.source, "shared/atlas.png")
		testing.expect_value(t, zulu_cell.source_rect, [4]int{18, 1, 8, 8})
		testing.expect_value(t, zulu_cell.rect, [4]int{80, 8, 64, 64})
		testing.expectf(
			t,
			slice.equal(zulu_cell.pivot, []f64{4, 4}),
			"the zulu tile pivot is %v",
			zulu_cell.pivot,
		)
	}
	image_cell, image_found := document.cells["shared/ui.png"]
	if testing.expect(t, image_found, "the standalone image is not in the preview") {
		testing.expect_value(t, image_cell.source, "shared/ui.png")
		testing.expect_value(t, image_cell.source_rect, [4]int{0, 0, 8, 8})
		testing.expect_value(t, image_cell.rect, [4]int{152, 8, 64, 64})
		testing.expect_value(t, len(image_cell.pivot), 0)
	}
	_, atlas_cell_found := document.cells["shared/atlas.png"]
	testing.expect(t, !atlas_cell_found, "the atlas image was drawn as a standalone cell")

	// And the PNG has the size recorded in the descriptor
	width, height, size_ok := _asset_check_png_dimensions(sprites_path, context.temp_allocator)
	if testing.expect(t, size_ok, "cannot read the preview image size") {
		testing.expect_value(t, width, document.sprites.width)
		testing.expect_value(t, height, document.sprites.height)
	}
}

@(test)
asset_preview_omits_the_pivot_field_for_a_standalone_image :: proc(t: ^testing.T) {
	// Given a built pack with one atlas and one standalone image
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview_pivot")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_pivot_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Preview_Error.None) {
		return
	}

	// Then only the atlas tile cell records a pivot field
	preview_path := _asset_build_test_join(t, out_dir, ASSET_PREVIEW_JSON_FILE)
	document: map[string]json.Value
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, preview_path),
			&document,
			allocator = context.temp_allocator,
		) ==
		nil,
		"preview.json is not valid JSON",
	) {
		return
	}
	cells_value, cells_ok := document["cells"].(json.Object)
	if !testing.expect(t, cells_ok, "preview.json has no cells object") {
		return
	}
	alpha, alpha_ok := cells_value["alpha"].(json.Object)
	if !testing.expect(t, alpha_ok, "the alpha tile is not in the preview") {
		return
	}
	_, alpha_has_pivot := alpha["pivot"]
	testing.expect(t, alpha_has_pivot, "the alpha tile has no pivot field")
	image, image_ok := cells_value["shared/ui.png"].(json.Object)
	if !testing.expect(t, image_ok, "the standalone image is not in the preview") {
		return
	}
	_, image_has_pivot := image["pivot"]
	testing.expect(t, !image_has_pivot, "the standalone image has a pivot field")
}

@(test)
asset_preview_is_deterministic :: proc(t: ^testing.T) {
	// Given one built pack and two preview directories
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview_repeat")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	first_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_first_*")
	if first_dir == "" {
		return
	}
	defer os.remove_all(first_dir)
	second_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_second_*")
	if second_dir == "" {
		return
	}
	defer os.remove_all(second_dir)

	// When the preview is written twice
	output_dirs := []string{first_dir, second_dir}
	for out_dir in output_dirs {
		report, err := asset_preview(pack_dir, out_dir)
		report_destroy(&report)
		if !testing.expect_value(t, err, Asset_Preview_Error.None) {
			return
		}
	}

	// Then both files have identical bytes
	files := []string{ASSET_PREVIEW_SPRITES_FILE, ASSET_PREVIEW_JSON_FILE}
	for relative in files {
		first := _asset_build_test_bytes(t, _asset_build_test_join(t, first_dir, relative))
		second := _asset_build_test_bytes(t, _asset_build_test_join(t, second_dir, relative))
		testing.expectf(t, slice.equal(first, second), "%s differs between previews", relative)
	}
}

@(test)
asset_preview_rebuilds_into_an_existing_directory :: proc(t: ^testing.T) {
	// Given a built pack and an existing preview directory
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview_rebuild")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_rebuild_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is built twice into the same directory
	for _ in 0 ..< 2 {
		report, err := asset_preview(pack_dir, out_dir)
		report_destroy(&report)
		if !testing.expect_value(t, err, Asset_Preview_Error.None) {
			return
		}
	}

	// Then both preview files are present
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_SPRITES_FILE)),
		"sprites.png is missing after the rebuild",
	)
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_JSON_FILE)),
		"preview.json is missing after the rebuild",
	)
}

@(test)
asset_preview_writes_an_empty_pack :: proc(t: ^testing.T) {
	// Given a manifest with no assets
	pack_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_preview_empty_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	manifest := `{"version": 2, "root": ".", "palette": "", "assets": []}`
	if !_asset_pack_test_write(t, pack_dir, "manifest.json", manifest) {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_empty_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Preview_Error.None) {
		return
	}

	// Then the empty sheet and descriptor are written
	preview_path := _asset_build_test_join(t, out_dir, ASSET_PREVIEW_JSON_FILE)
	document: _Asset_Preview_Test_Document
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, preview_path),
			&document,
			allocator = context.temp_allocator,
		) ==
		nil,
		"preview.json is not valid JSON",
	) {
		return
	}
	testing.expect_value(t, len(document.cells), 0)
	testing.expect_value(t, document.sprites.width, 1)
	testing.expect_value(t, document.sprites.height, 1)
}

@(test)
asset_preview_rejects_paths_outside_the_pack :: proc(t: ^testing.T) {
	// Given a pack that lists one PNG and one JSON file above its root
	root := _asset_pack_test_temp_directory(t, "robi2d_assetlib_preview_escape_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	pack_dir := _asset_build_test_join(t, root, "pack")
	if !testing.expect(t, os.make_directory(pack_dir) == nil, "cannot create the pack directory") {
		return
	}
	manifest := `{"version": 2, "root": ".", "palette": "", "assets": [
		{"path": "../outside.png", "type": "png"},
		{"path": "../outside.json", "type": "json"}
	]}`
	if !_asset_pack_test_write(t, pack_dir, "manifest.json", manifest) {
		return
	}
	if !testing.expect(
		t,
		os.write_entire_file(_asset_build_test_join(t, root, "outside.png"), "not a png") == nil,
		"cannot write outside.png",
	) {
		return
	}
	if !testing.expect(
		t,
		os.write_entire_file(_asset_build_test_join(t, root, "outside.json"), `{"tiles": []}`) ==
		nil,
		"cannot write outside.json",
	) {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_escape_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is built
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)

	// Then both escaping paths are reported and neither file is read
	testing.expect_value(t, err, Asset_Preview_Error.None)
	escape_errors := 0
	for diagnostic in report.diagnostics {
		if strings.contains(diagnostic.message, "must be relative and stay inside the pack root") {
			escape_errors += 1
		}
	}
	testing.expect_value(t, escape_errors, 2)
}

@(test)
asset_preview_reports_a_missing_atlas_image :: proc(t: ^testing.T) {
	// Given a built pack whose atlas image is removed
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview_no_image")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	image_path := _asset_build_test_join(t, pack_dir, "shared/atlas.png")
	if !testing.expect(t, os.remove(image_path) == nil, "cannot remove the atlas image") {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_no_image_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is built
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)

	// Then the missing image is fatal and reported
	testing.expect_value(t, err, Asset_Preview_Error.Missing_Atlas_Image)
	testing.expect(t, report_has_errors(&report), "the preview report has no error")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_SPRITES_FILE)),
		"a preview image was written after a missing atlas image",
	)
}

@(test)
asset_preview_lays_out_many_cells :: proc(t: ^testing.T) {
	// Given a pack with ten atlas parts
	source_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_preview_many_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	if !_asset_pack_test_write(t, source_dir, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	parts: [dynamic]string
	defer delete(parts)
	for index in 0 ..< 10 {
		part := fmt.tprintf(
			`{{"name": "part_%d", "size": [8, 8], "pivot": [4, 4], "shapes": [{{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:ink"}}]}}`,
			index,
		)
		append(&parts, part)
	}
	parts_text, join_err := strings.join(parts[:], ", ", context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot join the parts") {
		return
	}
	sheet := fmt.tprintf(`{{"version": 1, "name": "many", "parts": [%s]}}`, parts_text)
	if !_asset_pack_test_write(t, source_dir, "shared/many.vec.json", sheet) {
		return
	}
	if !_asset_pack_test_write(
		t,
		source_dir,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/many.vec.json"]`),
	) {
		return
	}

	pack, load_report, load_err := asset_pack_load(source_dir)
	defer report_destroy(&load_report)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		return
	}
	defer asset_pack_destroy(&pack)
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_many_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = pack_dir, copy_palette = true},
	)
	report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_many_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Preview_Error.None) {
		return
	}

	// Then the cells wrap into two rows of eight columns
	preview_path := _asset_build_test_join(t, out_dir, ASSET_PREVIEW_JSON_FILE)
	document: _Asset_Preview_Test_Document
	if !testing.expect(
		t,
		json.unmarshal(
			_asset_build_test_bytes(t, preview_path),
			&document,
			allocator = context.temp_allocator,
		) ==
		nil,
		"preview.json is not valid JSON",
	) {
		return
	}
	testing.expect_value(t, len(document.cells), 10)
	testing.expect_value(t, document.sprites.width, 584)
	testing.expect_value(t, document.sprites.height, 184)
}

@(test)
asset_preview_reports_a_missing_atlas_descriptor :: proc(t: ^testing.T) {
	// Given a built pack whose atlas descriptor is removed
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview_missing")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	descriptor_path := _asset_build_test_join(t, pack_dir, "shared/atlas.json")
	if !testing.expect(t, os.remove(descriptor_path) == nil, "cannot remove the descriptor") {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_missing_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is built
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)

	// Then the missing descriptor is fatal and reported
	testing.expect_value(t, err, Asset_Preview_Error.Missing_Atlas_Descriptor)
	testing.expect(t, report_has_errors(&report), "the preview report has no error")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_SPRITES_FILE)),
		"a preview image was written after a missing descriptor",
	)
}

@(test)
asset_preview_writes_a_pose_sheet_for_a_rig :: proc(t: ^testing.T) {
	// Given a built pack with one compiled rig
	source_dir := _rig_test_source(t, "robi2d_assetlib_preview_rig_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_rig_pack_*")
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
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_rig_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)
	if !testing.expect_value(t, err, Asset_Preview_Error.None) {
		return
	}

	// Then the pose sheet and the normal preview files are present
	poses_path := _asset_build_test_join(t, out_dir, "hero_poses.png")
	testing.expect(t, os.is_file(poses_path), "hero_poses.png is missing")
	info, stat_err := os.stat(poses_path, context.temp_allocator)
	if testing.expect(t, stat_err == nil, "cannot read the pose sheet") {
		testing.expect(t, info.size > 0, "the pose sheet is empty")
	}
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_SPRITES_FILE)),
		"sprites.png is missing",
	)
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_JSON_FILE)),
		"preview.json is missing",
	)
	width, height, size_ok := _asset_check_png_dimensions(poses_path, context.temp_allocator)
	if testing.expect(t, size_ok, "cannot read the pose sheet size") {
		testing.expect(t, width > 0 && height > 0, "the pose sheet has no pixels")
	}
}

@(test)
asset_preview_still_writes_sprites_for_a_pack_without_rigs :: proc(t: ^testing.T) {
	// Given a built pack without rigs
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview_no_rigs")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_no_rigs_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)

	// Then the contact sheet is still written and no pose sheet appears
	testing.expect_value(t, err, Asset_Preview_Error.None)
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_SPRITES_FILE)),
		"sprites.png is missing",
	)
	entries, read_err := os.read_all_directory_by_path(out_dir, context.temp_allocator)
	if testing.expect(t, read_err == nil, "cannot read the preview directory") {
		for entry in entries {
			testing.expect(
				t,
				!strings.has_suffix(entry.name, "_poses.png"),
				"a pose sheet was written for a pack without rigs",
			)
		}
	}
}

@(test)
asset_preview_rejects_an_unsafe_rig_name :: proc(t: ^testing.T) {
	// Given a built pack whose compiled rig name tries to leave the out directory
	source_dir := _rig_test_source(t, "robi2d_assetlib_preview_escape_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	unsafe := _rig_test_replace(_RIG_TEST_VALID, `"name": "hero"`, `"name": "../escape"`)
	if !_asset_pack_test_write(t, source_dir, "demo/hero.rig.json", unsafe) {
		return
	}
	pack_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_escape_pack_*")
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
	root_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_escape_root_*")
	if root_dir == "" {
		return
	}
	defer os.remove_all(root_dir)
	out_dir := _asset_build_test_join(t, root_dir, "out")

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)

	// Then it fails and writes no pose sheet outside the output directory
	testing.expect_value(t, err, Asset_Preview_Error.Invalid_Rig)
	testing.expect(t, report_has_errors(&report), "the unsafe name was not reported")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, root_dir, "escape_poses.png")),
		"a pose sheet escaped the output directory",
	)
}

@(test)
asset_preview_audio_view_name_uses_the_file_stem :: proc(t: ^testing.T) {
	// Given two OGG paths in different directories
	// When the audio view name is derived
	// Then the name drops ".ogg", and a "music" stem uses its parent directory
	testing.expect_value(
		t,
		_asset_preview_audio_view_name("shared/music/launcher.ogg"),
		"launcher",
	)
	testing.expect_value(
		t,
		_asset_preview_audio_view_name("bullet_heaven/music.ogg"),
		"bullet_heaven",
	)
}

@(test)
asset_preview_audio_commands_have_fixed_arguments :: proc(t: ^testing.T) {
	// Given one OGG source and one output path per view
	source := "assets/examples/shared/music/launcher.ogg"
	wave_output := "/tmp/out/audio/launcher.wave.png"
	spec_output := "/tmp/out/audio/launcher.spec.png"

	// When each view command is built
	wave := _asset_preview_audio_command(source, wave_output, .Waveform)
	spec := _asset_preview_audio_command(source, spec_output, .Spectrogram)

	// Then the argument lists match the fixed ffmpeg lines
	wave_expected := [11]string {
		"ffmpeg",
		"-y",
		"-loglevel",
		"error",
		"-i",
		source,
		"-lavfi",
		"showwavespic=s=640x128:colors=#C4C4D0",
		"-frames:v",
		"1",
		wave_output,
	}
	spec_expected := [11]string {
		"ffmpeg",
		"-y",
		"-loglevel",
		"error",
		"-i",
		source,
		"-lavfi",
		"showspectrumpic=s=640x256:legend=0",
		"-frames:v",
		"1",
		spec_output,
	}
	testing.expect_value(t, wave, wave_expected)
	testing.expect_value(t, spec, spec_expected)
}

@(test)
asset_preview_rejects_duplicate_audio_view_names :: proc(t: ^testing.T) {
	// Given two OGG assets that map to the same view name
	assets := []Manifest_Asset {
		{path = "a.ogg", kind = "ogg"},
		{path = "a/music.ogg", kind = "ogg"},
	}
	manifest := Manifest {
		assets = assets,
	}
	report := report_init()
	defer report_destroy(&report)

	// When the audio views are written
	err, ok := _asset_preview_write_audio_views(
		".",
		".",
		&manifest,
		&report,
		context.temp_allocator,
	)

	// Then the duplicate is reported before ffmpeg runs
	testing.expect_value(t, err, Asset_Preview_Error.Duplicate_Audio_View)
	testing.expect(t, !ok, "the duplicate view names were accepted")
	testing.expect(
		t,
		_asset_preview_test_has_message(&report, "share the name"),
		"the duplicate view names are not reported",
	)
	testing.expect(
		t,
		_asset_preview_test_has_message(&report, "a.ogg"),
		"the first path is not reported",
	)
	testing.expect(
		t,
		_asset_preview_test_has_message(&report, "a/music.ogg"),
		"the second path is not reported",
	)
}

@(private)
_asset_preview_test_has_message :: proc(report: ^Report, text: string) -> bool {
	for diagnostic in report.diagnostics {
		if strings.contains(diagnostic.message, text) {
			return true
		}
	}
	return false
}

@(test)
asset_preview_writes_no_audio_directory_without_ogg :: proc(t: ^testing.T) {
	// Given a built pack with PNG and JSON assets and no OGG assets
	pack_dir := _asset_check_test_built_pack(t, "robi2d_assetlib_preview_no_audio")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_preview_no_audio_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview is written
	report, err := asset_preview(pack_dir, out_dir)
	defer report_destroy(&report)

	// Then the normal files are present and no audio directory appears
	testing.expect_value(t, err, Asset_Preview_Error.None)
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_SPRITES_FILE)),
		"sprites.png is missing",
	)
	testing.expect(
		t,
		os.is_file(_asset_build_test_join(t, out_dir, ASSET_PREVIEW_JSON_FILE)),
		"preview.json is missing",
	)
	testing.expect(
		t,
		!os.is_dir(_asset_build_test_join(t, out_dir, _ASSET_PREVIEW_AUDIO_DIR)),
		"an audio directory was created for a pack without OGG assets",
	)
}
