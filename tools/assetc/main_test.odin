package main

import "core:os"
import "core:testing"

import assetlib "../assetlib"

@(private = "file")
_ASSETC_TEST_PALETTE :: `{
	"colors": [
		{"name": "ink", "hex": "#10101C"},
		{"name": "red", "hex": "#C7444A"}
	]
}`

@(private = "file")
_ASSETC_TEST_SHEET :: `{
	"version": 1,
	"name": "shared_ui",
	"output": "shared/ui.png",
	"parts": [{
		"name": "badge",
		"size": [8, 8],
		"pivot": [4, 4],
		"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:ink"}]
	}]
}`

@(private = "file")
_ASSETC_TEST_PACK :: `{
	"version": 1,
	"name": "test",
	"palette": "palette.json",
	"atlas": {
		"image": "shared/atlas.png",
		"descriptor": "shared/atlas.json",
		"max_width": 256,
		"max_height": 256,
		"padding": 1
	},
	"sheets": ["shared/ui.vec.json"]
}`

@(private = "file")
_assetc_test_temp :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(private = "file")
_assetc_test_join :: proc(t: ^testing.T, directory, relative: string) -> string {
	joined, join_err := os.join_path({directory, relative}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the test path") {
		return ""
	}
	return joined
}

@(private = "file")
_assetc_test_write :: proc(t: ^testing.T, directory, relative, text: string) -> bool {
	full_path := _assetc_test_join(t, directory, relative)
	if full_path == "" {
		return false
	}
	parent, _ := os.split_path(full_path)
	if parent != "" {
		if make_err := os.make_directory_all(parent); make_err != nil && !os.is_directory(parent) {
			testing.expectf(t, false, "cannot create the directory for %s", relative)
			return false
		}
	}
	if write_err := os.write_entire_file(full_path, text); write_err != nil {
		testing.expectf(t, false, "cannot write %s", relative)
		return false
	}
	return true
}

@(private = "file")
_assetc_test_source :: proc(t: ^testing.T, pattern: string) -> string {
	source_dir := _assetc_test_temp(t, pattern)
	if source_dir == "" {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "palette.json", _ASSETC_TEST_PALETTE) {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "shared/ui.vec.json", _ASSETC_TEST_SHEET) {
		return ""
	}
	if !_assetc_test_write(t, source_dir, "pack.json", _ASSETC_TEST_PACK) {
		return ""
	}
	return source_dir
}

@(test)
assetc_run_help_succeeds :: proc(t: ^testing.T) {
	// Given the top-level and build help flags
	// When each runs
	// Then both succeed
	testing.expect_value(t, assetc_run([]string{"--help"}), EXIT_OK)
	testing.expect_value(t, assetc_run([]string{"build", "--help"}), EXIT_OK)
}

@(test)
assetc_run_rejects_bad_usage :: proc(t: ^testing.T) {
	// Given no command, an unknown command, and missing required options
	// When each runs
	// Then each is a usage error
	testing.expect_value(t, assetc_run([]string{}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"unknown"}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"build", "--source", "source"}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"check"}), EXIT_USAGE)
	testing.expect_value(t, assetc_run([]string{"preview", "--pack", "pack"}), EXIT_USAGE)
}

@(test)
assetc_run_builds_checks_and_previews_a_pack :: proc(t: ^testing.T) {
	// Given a source pack and two output directories
	source_dir := _assetc_test_source(t, "robi2d_assetc_source_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	preview_dir := _assetc_test_temp(t, "robi2d_assetc_preview_*")
	if preview_dir == "" {
		return
	}
	defer os.remove_all(preview_dir)

	// When the pack is built without the palette, checked, and previewed
	// Then every command succeeds
	testing.expect_value(
		t,
		assetc_run(
			[]string{"build", "--source", source_dir, "--out", pack_dir, "--no-palette-copy"},
		),
		EXIT_OK,
	)
	testing.expect_value(t, assetc_run([]string{"check", "--pack", pack_dir}), EXIT_OK)
	testing.expect_value(
		t,
		assetc_run([]string{"preview", "--pack", pack_dir, "--out", preview_dir}),
		EXIT_OK,
	)
}

@(test)
assetc_run_reports_a_missing_input :: proc(t: ^testing.T) {
	// Given a missing source and a missing pack
	// When each command runs
	// Then each reports a failure exit code
	testing.expect_value(
		t,
		assetc_run(
			[]string {
				"build",
				"--source",
				"/rob2d_missing_source",
				"--out",
				"/tmp/robi2d_assetc_out",
			},
		),
		EXIT_FAIL,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", "/robi2d_missing_pack"}),
		EXIT_FAIL,
	)
	testing.expect_value(
		t,
		assetc_run(
			[]string {
				"preview",
				"--pack",
				"/robi2d_missing_pack",
				"--out",
				"/tmp/robi2d_assetc_preview",
			},
		),
		EXIT_FAIL,
	)
}

@(private = "file")
_ASSETC_TEST_ATLAS_SHEET :: `{
	"version": 1,
	"name": "shared_atlas",
	"parts": [{
		"name": "badge",
		"size": [8, 8],
		"pivot": [4, 4],
		"shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:ink"}]
	}]
}`

@(private = "file")
_ASSETC_TEST_RIG :: `{
	"version": 1,
	"name": "hero",
	"art": "shared/atlas.vec.json",
	"output": "shared/hero.rig.json",
	"bones": [{"name": "root"}],
	"slots": [{"part": "badge", "bone": "root"}],
	"animations": {
		"wave": {
			"duration": 1,
			"loop": true,
			"tracks": {
				"root": {
					"rotate": [
						{"time": 0, "value": 0},
						{"time": 1, "value": 10}
					]
				}
			}
		}
	}
}`

@(private = "file")
_ASSETC_TEST_RIG_PACK :: `{
	"version": 1,
	"name": "test",
	"palette": "palette.json",
	"atlas": {
		"image": "shared/atlas.png",
		"descriptor": "shared/atlas.json",
		"max_width": 256,
		"max_height": 256,
		"padding": 1
	},
	"sheets": ["shared/atlas.vec.json"],
	"rigs": ["shared/hero.rig.json"]
}`

@(test)
assetc_run_builds_checks_and_previews_a_rig_pack :: proc(t: ^testing.T) {
	// Given a source pack with one atlas sheet and one rig
	source_dir := _assetc_test_temp(t, "robi2d_assetc_rig_source_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	if !_assetc_test_write(t, source_dir, "palette.json", _ASSETC_TEST_PALETTE) {
		return
	}
	if !_assetc_test_write(t, source_dir, "shared/atlas.vec.json", _ASSETC_TEST_ATLAS_SHEET) {
		return
	}
	if !_assetc_test_write(t, source_dir, "shared/hero.rig.json", _ASSETC_TEST_RIG) {
		return
	}
	if !_assetc_test_write(t, source_dir, "pack.json", _ASSETC_TEST_RIG_PACK) {
		return
	}
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_rig_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)
	preview_dir := _assetc_test_temp(t, "robi2d_assetc_rig_preview_*")
	if preview_dir == "" {
		return
	}
	defer os.remove_all(preview_dir)

	// When the pack is built, checked, and previewed
	// Then every command succeeds
	testing.expect_value(
		t,
		assetc_run([]string{"build", "--source", source_dir, "--out", pack_dir}),
		EXIT_OK,
	)
	testing.expect_value(t, assetc_run([]string{"check", "--pack", pack_dir}), EXIT_OK)
	testing.expect_value(
		t,
		assetc_run([]string{"preview", "--pack", pack_dir, "--out", preview_dir}),
		EXIT_OK,
	)

	// And the compiled rig and pose sheet are present
	testing.expect(
		t,
		os.is_file(_assetc_test_join(t, pack_dir, "shared/hero.rig.json")),
		"the compiled rig is missing",
	)
	testing.expect(
		t,
		os.is_file(_assetc_test_join(t, preview_dir, "hero_poses.png")),
		"the pose sheet is missing",
	)
}

@(test)
assetc_run_build_accepts_a_manifest_root :: proc(t: ^testing.T) {
	// Given a source pack and an output directory
	source_dir := _assetc_test_source(t, "robi2d_assetc_root_source_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_dir := _assetc_test_temp(t, "robi2d_assetc_root_pack_*")
	if pack_dir == "" {
		return
	}
	defer os.remove_all(pack_dir)

	// When the build sets a manifest root
	// Then the build succeeds and the manifest carries the root
	testing.expect_value(
		t,
		assetc_run(
			[]string {
				"build",
				"--source",
				source_dir,
				"--out",
				pack_dir,
				"--root",
				"assets/examples",
			},
		),
		EXIT_OK,
	)
	manifest, manifest_err := assetlib.manifest_load(
		_assetc_test_join(t, pack_dir, "manifest.json"),
	)
	if !testing.expect_value(t, manifest_err, assetlib.Manifest_Error.None) {
		return
	}
	defer assetlib.manifest_destroy(&manifest)
	testing.expect_value(t, manifest.root, "assets/examples")
}

@(test)
assetc_run_rejects_a_bad_root_argument :: proc(t: ^testing.T) {
	// Given a build without a root value and a root on another command
	// When each runs
	// Then each is a usage error
	testing.expect_value(
		t,
		assetc_run([]string{"build", "--source", "source", "--out", "out", "--root"}),
		EXIT_USAGE,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"check", "--pack", "pack", "--root", "assets"}),
		EXIT_USAGE,
	)
	testing.expect_value(
		t,
		assetc_run([]string{"preview", "--pack", "pack", "--out", "out", "--root", "assets"}),
		EXIT_USAGE,
	)
}
