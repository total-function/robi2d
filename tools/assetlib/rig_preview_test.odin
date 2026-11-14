package assetlib

import "core:os"
import "core:slice"
import "core:strings"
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
	animations, animations_err := make([]Rig_Compiled_Animation, 2, context.temp_allocator)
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
	animations[1] = {
		name     = "idle",
		duration = 0.5,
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

@(private)
_rig_preview_test_atlas :: proc(t: ^testing.T, pack_dir: string) -> bool {
	atlas_path := _asset_build_test_join(t, pack_dir, "shared/atlas.png")
	if !_asset_build_ensure_dir(_asset_build_parent(atlas_path)) {
		testing.expect(t, false, "cannot create the atlas directory")
		return false
	}
	atlas, atlas_err := png_write_image_create(16, 16)
	if !testing.expect_value(t, atlas_err, Png_Write_Error.None) {
		return false
	}
	preview_fill(&atlas, RGBA_Pixel{200, 80, 60, 255})
	ok, write_err := png_write_file(atlas_path, atlas)
	png_write_image_destroy(&atlas)
	if !testing.expect(t, ok, png_write_error_string(write_err)) {
		return false
	}
	return true
}

@(test)
rig_preview_writes_deterministic_images :: proc(t: ^testing.T) {
	// Given a pack directory with one atlas image
	pack_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_rig_preview_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_rig_preview_test_atlas(t, pack_dir) {
		return
	}
	compiled, compiled_ok := _rig_preview_test_compiled(t)
	if !compiled_ok {
		return
	}

	// When two sets of preview images are written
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
		images_ok := rig_preview_write_poses(pack_dir, directory, &compiled, &report)
		report_destroy(&report)
		if !testing.expect(t, images_ok, "the preview image write failed") {
			return
		}
	}

	// Then the pose sheet and every strip are non-empty and identical
	files := []string{"hero_poses.png", "hero_wave_strip.png", "hero_idle_strip.png"}
	for file in files {
		first := _asset_build_test_bytes(t, _asset_build_test_join(t, first_dir, file))
		second := _asset_build_test_bytes(t, _asset_build_test_join(t, second_dir, file))
		testing.expectf(t, len(first) > 0, "%s is empty", file)
		testing.expectf(t, slice.equal(first, second), "%s differs between previews", file)
	}
}

@(test)
rig_preview_writes_one_strip_per_animation :: proc(t: ^testing.T) {
	// Given a pack with a rig that holds two animations
	pack_dir := _asset_pack_test_temp_directory(t, "robi2d_assetlib_rig_preview_strips_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	if !_rig_preview_test_atlas(t, pack_dir) {
		return
	}
	compiled, compiled_ok := _rig_preview_test_compiled(t)
	if !compiled_ok {
		return
	}
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_rig_preview_strips_out_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When the preview images are written
	report := report_init()
	images_ok := rig_preview_write_poses(pack_dir, out_dir, &compiled, &report)
	report_destroy(&report)
	if !testing.expect(t, images_ok, "the preview image write failed") {
		return
	}

	// Then one twelve-frame strip exists for each animation
	strips := []string{"hero_wave_strip.png", "hero_idle_strip.png"}
	for strip in strips {
		strip_path := _asset_build_test_join(t, out_dir, strip)
		if !testing.expect(t, os.is_file(strip_path), "a strip is missing") {
			continue
		}
		width, height, size_ok := _asset_check_png_dimensions(strip_path, context.temp_allocator)
		if testing.expect(t, size_ok, "cannot read the strip size") {
			testing.expect_value(t, width, 1640)
			testing.expect_value(t, height, 144)
		}
	}
	strip_count := 0
	entries, read_err := os.read_all_directory_by_path(out_dir, context.temp_allocator)
	if testing.expect(t, read_err == nil, "cannot read the preview directory") {
		for entry in entries {
			if strings.has_suffix(entry.name, "_strip.png") {
				strip_count += 1
			}
		}
	}
	testing.expect_value(t, strip_count, 2)

	// And the five-pose sheet still has its own size
	poses_path := _asset_build_test_join(t, out_dir, "hero_poses.png")
	width, height, size_ok := _asset_check_png_dimensions(poses_path, context.temp_allocator)
	if testing.expect(t, size_ok, "cannot read the pose sheet size") {
		testing.expect_value(t, width, 688)
		testing.expect_value(t, height, 144)
	}
}

@(test)
rig_preview_rejects_an_unsafe_animation_name :: proc(t: ^testing.T) {
	// Given a pack with an atlas and unsafe animation names
	root := _asset_pack_test_temp_directory(t, "robi2d_assetlib_rig_preview_strip_escape_*")
	if root == "" {
		return
	}
	defer os.remove_all(root)
	pack_dir := _asset_build_test_join(t, root, "pack")
	if !testing.expect(t, os.make_directory(pack_dir) == nil, "cannot create the pack directory") {
		return
	}
	if !_rig_preview_test_atlas(t, pack_dir) {
		return
	}
	compiled, compiled_ok := _rig_preview_test_compiled(t)
	if !compiled_ok {
		return
	}
	out_dir := _asset_build_test_join(t, root, "out")

	// When each unsafe name is used for an animation
	unsafe_names := []string{"../escape", "/escape", ".", "..", "nested/name"}
	for name in unsafe_names {
		compiled.animations[0].name = name
		report := report_init()
		poses_ok := rig_preview_write_poses(pack_dir, out_dir, &compiled, &report)

		// Then the write fails and the name is reported
		testing.expectf(t, !poses_ok, "the unsafe animation name %q was accepted", name)
		testing.expectf(
			t,
			_asset_preview_test_has_message(&report, "cannot be used in a strip path"),
			"the unsafe animation name %q was not reported",
			name,
		)
		report_destroy(&report)
	}

	// And no file was written outside the output directory
	testing.expect(
		t,
		!os.is_file(_asset_build_test_join(t, root, "escape_strip.png")),
		"a strip escaped the output directory",
	)
	testing.expect(
		t,
		!os.is_dir(out_dir),
		"the output directory was created before the name check",
	)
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
	if !_rig_preview_test_atlas(t, pack_dir) {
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
