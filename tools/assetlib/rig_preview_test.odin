package assetlib

import "core:os"
import "core:slice"
import "core:testing"

@(private)
_rig_preview_test_compiled :: proc(t: ^testing.T) -> (compiled: Rig_Compiled, ok: bool) {
	bones, bones_err := make([]Rig_Compiled_Bone, 1, context.temp_allocator)
	if !testing.expect(t, bones_err == nil, "cannot allocate the test bones") {
		return {}, false
	}
	bones[0] = {
		name   = "root",
		parent = -1,
		scale  = [2]f64{1, 1},
	}
	slots, slots_err := make([]Rig_Compiled_Slot, 1, context.temp_allocator)
	if !testing.expect(t, slots_err == nil, "cannot allocate the test slots") {
		return {}, false
	}
	slots[0] = {
		part = "body",
		bone = 0,
		scale = [2]f64{1, 1},
		tile = Rig_Tile{source = [4]int{0, 0, 8, 8}, origin = [2]f64{4, 4}},
	}
	rotate, rotate_err := make([]Rig_Key, 2, context.temp_allocator)
	if !testing.expect(t, rotate_err == nil, "cannot allocate the test keys") {
		return {}, false
	}
	rotate[0] = {
		time  = 0,
		value = 0,
	}
	rotate[1] = {
		time  = 1,
		value = 20,
	}
	tracks, tracks_err := make([]Rig_Compiled_Track, 1, context.temp_allocator)
	if !testing.expect(t, tracks_err == nil, "cannot allocate the test tracks") {
		return {}, false
	}
	tracks[0] = {
		bone   = 0,
		rotate = rotate,
	}
	events, events_err := make([]Rig_Event, 0, context.temp_allocator)
	if !testing.expect(t, events_err == nil, "cannot allocate the test events") {
		return {}, false
	}
	animations, animations_err := make([]Rig_Compiled_Animation, 1, context.temp_allocator)
	if !testing.expect(t, animations_err == nil, "cannot allocate the test animations") {
		return {}, false
	}
	animations[0] = {
		name     = "wave",
		duration = 1,
		loop     = true,
		tracks   = tracks,
		events   = events,
	}
	return Rig_Compiled {
			version = 1,
			name = "hero",
			atlas = "shared/atlas.png",
			bones = bones,
			slots = slots,
			animations = animations,
		},
		true
}

@(test)
rig_preview_writes_a_deterministic_pose_sheet :: proc(t: ^testing.T) {
	// Given a pack directory with one atlas image
	pack_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_rig_preview_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	atlas_path := _asset_build_test_join(t, pack_dir, "shared/atlas.png")
	if !_asset_build_ensure_dir(_asset_build_parent(atlas_path)) {
		testing.expect(t, false, "cannot create the atlas directory")
		return
	}
	atlas, atlas_err := png_write_image_create(16, 16)
	if !testing.expect_value(t, atlas_err, Png_Write_Error.None) {
		return
	}
	preview_fill(&atlas, RGBA_Pixel{200, 80, 60, 255})
	ok, write_err := png_write_file(atlas_path, atlas)
	png_write_image_destroy(&atlas)
	if !testing.expect(t, ok, png_write_error_string(write_err)) {
		return
	}
	compiled, compiled_ok := _rig_preview_test_compiled(t)
	if !compiled_ok {
		return
	}

	// When two pose sheets are written
	first_dir := _asset_build_test_temp(t, "robi2d_assetlib_rig_preview_first_*")
	if first_dir == "" {
		return
	}
	defer os.remove_all(first_dir)
	second_dir := _asset_build_test_temp(t, "robi2d_assetlib_rig_preview_second_*")
	if second_dir == "" {
		return
	}
	defer os.remove_all(second_dir)
	directories := []string{first_dir, second_dir}
	for directory in directories {
		report := report_init()
		poses_ok := rig_preview_write_poses(pack_dir, directory, &compiled, &report)
		report_destroy(&report)
		if !testing.expect(t, poses_ok, "the pose sheet write failed") {
			return
		}
	}

	// Then both sheets are non-empty and identical
	first := _asset_build_test_bytes(t, _asset_build_test_join(t, first_dir, "hero_poses.png"))
	second := _asset_build_test_bytes(t, _asset_build_test_join(t, second_dir, "hero_poses.png"))
	testing.expect(t, len(first) > 0, "the pose sheet is empty")
	testing.expect(t, slice.equal(first, second), "the pose sheets differ")
}

@(test)
rig_preview_reports_a_missing_atlas :: proc(t: ^testing.T) {
	// Given a compiled rig whose atlas is not in the pack
	pack_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_rig_preview_missing_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	compiled, compiled_ok := _rig_preview_test_compiled(t)
	if !compiled_ok {
		return
	}
	report := report_init()
	defer report_destroy(&report)

	// When the pose sheet is written
	ok := rig_preview_write_poses(pack_dir, pack_dir, &compiled, &report)

	// Then the failure is a report error, not a crash
	testing.expect(t, !ok, "a missing atlas was accepted")
	testing.expect(t, report_has_errors(&report), "the missing atlas was not reported")
}

@(test)
rig_preview_rejects_an_unsafe_rig_name :: proc(t: ^testing.T) {
	// Given a pack with an atlas and a compiled rig named ../escape
	root := _asset_pack_test_temp_directory(t, "robi2d_assetlib_rig_preview_escape_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	pack_dir := _asset_build_test_join(t, root, "pack")
	out_dir := _asset_build_test_join(t, root, "out")
	if !testing.expect(
		t,
		os.make_directory_all(pack_dir) == nil,
		"cannot create the pack directory",
	) {
		return
	}
	if !testing.expect(
		t,
		os.make_directory(out_dir) == nil,
		"cannot create the preview directory",
	) {
		return
	}
	atlas_path := _asset_build_test_join(t, pack_dir, "shared/atlas.png")
	if !_asset_build_ensure_dir(_asset_build_parent(atlas_path)) {
		testing.expect(t, false, "cannot create the atlas directory")
		return
	}
	atlas, atlas_err := png_write_image_create(16, 16)
	if !testing.expect_value(t, atlas_err, Png_Write_Error.None) {
		return
	}
	preview_fill(&atlas, RGBA_Pixel{60, 80, 200, 255})
	ok, write_err := png_write_file(atlas_path, atlas)
	png_write_image_destroy(&atlas)
	if !testing.expect(t, ok, png_write_error_string(write_err)) {
		return
	}
	compiled, compiled_ok := _rig_preview_test_compiled(t)
	if !compiled_ok {
		return
	}
	compiled.name = "../escape"
	report := report_init()
	defer report_destroy(&report)

	// When the pose sheet is written
	poses_ok := rig_preview_write_poses(pack_dir, out_dir, &compiled, &report)

	// Then the write fails and no file appears outside the output directory
	testing.expect(t, !poses_ok, "an unsafe rig name was accepted")
	testing.expect(t, report_has_errors(&report), "the unsafe name was not reported")
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, root, "escape_poses.png")),
		"a pose sheet escaped the output directory",
	)
}
