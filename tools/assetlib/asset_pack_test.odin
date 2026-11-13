package assetlib

import "core:fmt"
import "core:mem"
import "core:os"
import "core:strings"
import "core:testing"

@(private)
_ASSET_PACK_TEST_PALETTE :: `{
	"colors": [
		{"name": "ink", "hex": "#10101C"},
		{"name": "red", "hex": "#C7444A"},
		{"name": "white", "hex": "#F4F4F8"}
	]
}`

@(private)
_ASSET_PACK_TEST_SONG :: `{
	"version": 1,
	"name": "pack-test",
	"bpm": 120,
	"rows_per_beat": 4,
	"instruments": [
		{"id": "lead", "kind": "osc", "wave": "square", "volume": 0.3},
		{"id": "bass", "kind": "osc", "wave": "triangle", "volume": 0.25}
	],
	"channels": [
		{"name": "lead", "instrument": "lead"},
		{"name": "bass", "instrument": "bass"}
	],
	"orders": ["main"],
	"patterns": {
		"main": [
			["C-4 01 40", "C-2 02 40"],
			["E-4 .. ..", "..."],
			["G-4 .. ..", "G-2 .. .."],
			["OFF .. ..", "OFF .. .."]
		]
	}
}`

@(private)
_ASSET_PACK_TEST_AUDIO :: `{
	"version": 1,
	"sample_rate": 22050,
	"sfx": [
		{"path": "shared/sfx/click.wav", "kind": "click"},
		{"path": "shared/sfx/pickup.wav", "kind": "pickup"}
	],
	"music": [
		{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json"}
	]
}`

@(private)
_asset_pack_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}

@(private)
_asset_pack_test_temp_directory :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(private)
_asset_pack_test_parent :: proc(path: string) -> string {
	for index := len(path) - 1; index >= 0; index -= 1 {
		if path[index] == '/' {
			return path[:index]
		}
	}
	return ""
}

@(private)
_asset_pack_test_write :: proc(t: ^testing.T, directory, relative, text: string) -> bool {
	full_path, join_err := os.join_path({directory, relative}, context.temp_allocator)
	if !testing.expectf(t, join_err == nil, "cannot build the path for %s", relative) {
		return false
	}
	parent := _asset_pack_test_parent(full_path)
	if parent != "" {
		if make_err := os.make_directory_all(parent); make_err != nil && !os.is_directory(parent) {
			testing.expectf(t, false, "cannot create the directory for %s", relative)
			return false
		}
	}
	if write_err := os.write_entire_file(full_path, _asset_pack_test_bytes(text));
	   write_err != nil {
		testing.expectf(t, false, "cannot write %s", relative)
		return false
	}
	return true
}

@(private)
_asset_pack_test_sheet :: proc(name, part_name: string, output := "") -> string {
	output_field := ""
	if output != "" {
		output_field = fmt.tprintf(`,"output":%q`, output)
	}
	return fmt.tprintf(
		`{{
			"version": 1,
			"name": %q%s,
			"parts": [{{
				"name": %q,
				"size": [16, 16],
				"pivot": [8, 8],
				"shapes": [{{"type": "rect", "x": 0, "y": 0, "w": 16, "h": 16, "fill": "palette:ink"}}]
			}}]
		}}`,
		name,
		output_field,
		part_name,
	)
}

@(private)
_asset_pack_test_two_part_sheet :: proc(name, output: string) -> string {
	return fmt.tprintf(
		`{{
			"version": 1,
			"name": %q,
			"output": %q,
			"parts": [
				{{
					"name": "one",
					"size": [16, 16],
					"shapes": [{{"type": "rect", "x": 0, "y": 0, "w": 16, "h": 16, "fill": "palette:ink"}}]
				}},
				{{
					"name": "two",
					"size": [16, 16],
					"shapes": [{{"type": "rect", "x": 0, "y": 0, "w": 16, "h": 16, "fill": "palette:red"}}]
				}}
			]
		}}`,
		name,
		output,
	)
}

@(private)
_asset_pack_test_pack :: proc(palette, sheets: string, atlas := "") -> string {
	atlas_text := atlas
	if atlas_text == "" {
		atlas_text = `{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 256, "max_height": 256, "padding": 2}`
	}
	return fmt.tprintf(
		`{{
			"version": 1,
			"name": "examples",
			"palette": %q,
			"atlas": %s,
			"sheets": %s
		}}`,
		palette,
		atlas_text,
		sheets,
	)
}

@(private)
_asset_pack_test_valid_directory :: proc(t: ^testing.T, pattern: string) -> string {
	directory := _asset_pack_test_temp_directory(t, pattern)
	if directory == "" {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge"),
	) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`),
	) {
		return ""
	}
	return directory
}

@(private)
_asset_pack_test_audio :: proc(version: int, sfx, music: string) -> string {
	return fmt.tprintf(
		`{{
			"version": %d,
			"sample_rate": 22050,
			"sfx": [%s],
			"music": [%s]
		}}`,
		version,
		sfx,
		music,
	)
}

@(private)
_asset_pack_test_pack_with_audio :: proc(audio_path: string) -> string {
	return fmt.tprintf(
		`{{
			"version": 1,
			"name": "examples",
			"palette": "palette.json",
			"atlas": {{
				"image": "shared/atlas.png",
				"descriptor": "shared/atlas.json",
				"max_width": 256,
				"max_height": 256,
				"padding": 2
			}},
			"sheets": ["shared/ui.vec.json"],
			"audio": %q
		}}`,
		audio_path,
	)
}

@(private)
_asset_pack_test_audio_directory :: proc(
	t: ^testing.T,
	pattern: string,
	audio_text: string,
) -> string {
	directory := _asset_pack_test_temp_directory(t, pattern)
	if directory == "" {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return ""
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge"),
	) {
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
	if !_asset_pack_test_write(t, directory, "audio/audio.json", audio_text) {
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

@(test)
asset_pack_load_reads_a_valid_pack :: proc(t: ^testing.T) {
	// Given a source pack with one palette and one sheet
	directory := _asset_pack_test_valid_directory(t, "robi2d_assetlib_pack_valid_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	// When it is loaded
	pack, report, err := asset_pack_load(directory)
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer asset_pack_destroy(&pack)

	// Then the pack, palette, atlas, and sheets are available
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, pack.version, 1)
	testing.expect_value(t, pack.name, "examples")
	testing.expect_value(t, pack.palette_path, "palette.json")
	testing.expect_value(t, len(pack.palette.colors), 3)
	ink, ink_ok := palette_resolve(&pack.palette, "palette:ink")
	testing.expect(t, ink_ok, "the pack palette has no ink color")
	testing.expect_value(t, ink, RGBA_Pixel{0x10, 0x10, 0x1C, 0xFF})
	testing.expect_value(t, pack.atlas.image, "shared/atlas.png")
	testing.expect_value(t, pack.atlas.descriptor, "shared/atlas.json")
	testing.expect_value(t, pack.atlas.max_width, 256)
	testing.expect_value(t, pack.atlas.max_height, 256)
	testing.expect_value(t, pack.atlas.padding, 2)
	testing.expect_value(t, len(pack.sheet_paths), 1)
	testing.expect_value(t, pack.sheet_paths[0], "shared/ui.vec.json")
	testing.expect_value(t, len(pack.sheets), 1)
	testing.expect_value(t, pack.sheets[0].name, "shared_ui")
	testing.expect_value(t, len(pack.sheets[0].parts), 1)
	testing.expect_value(t, pack.sheets[0].parts[0].name, "badge")
	testing.expect_value(t, pack.sheets[0].parts[0].size, Vec2{16, 16})
}

@(test)
asset_pack_load_reports_a_missing_palette :: proc(t: ^testing.T) {
	// Given a pack that names a palette file that is not there
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_no_palette_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the palette failure is reported
	testing.expect_value(t, err, Asset_Pack_Error.Palette_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the missing palette was not reported")
}

@(test)
asset_pack_load_reports_a_missing_sheet :: proc(t: ^testing.T) {
	// Given a pack whose sheet file is missing
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_no_sheet_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the read failure is reported
	testing.expect_value(t, err, Asset_Pack_Error.Read_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the missing sheet was not reported")
}

@(test)
asset_pack_load_rejects_duplicate_part_names_in_atlas_sheets :: proc(t: ^testing.T) {
	// Given two atlas sheets that both hold a part named badge
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_duplicate_part_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/one.vec.json",
		_asset_pack_test_sheet("one", "badge"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/two.vec.json",
		_asset_pack_test_sheet("two", "badge"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/one.vec.json", "shared/two.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the duplicate part name is rejected
	testing.expect_value(t, err, Asset_Pack_Error.Duplicate_Part)
	testing.expect(t, report_error_count(&report) > 0, "the duplicate part was not reported")
}

@(test)
asset_pack_load_allows_repeated_part_names_in_output_sheets :: proc(t: ^testing.T) {
	// Given two sheets that render their own images with the same part name
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_output_parts_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/one.vec.json",
		_asset_pack_test_sheet("one", "badge", "shared/one.png"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/two.vec.json",
		_asset_pack_test_sheet("two", "badge", "shared/two.png"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/one.vec.json", "shared/two.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	pack, report, err := asset_pack_load(directory)
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer asset_pack_destroy(&pack)

	// Then both output sheets are accepted
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, len(pack.sheets), 2)
}

@(test)
asset_pack_load_rejects_duplicate_outputs :: proc(t: ^testing.T) {
	// Given two output sheets that write the same image
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_duplicate_output_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/one.vec.json",
		_asset_pack_test_sheet("one", "badge", "shared/out.png"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/two.vec.json",
		_asset_pack_test_sheet("two", "badge", "shared/out.png"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/one.vec.json", "shared/two.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the repeated output is rejected
	testing.expect_value(t, err, Asset_Pack_Error.Duplicate_Output)
	testing.expect(t, report_error_count(&report) > 0, "the duplicate output was not reported")
}

@(test)
asset_pack_load_rejects_a_multi_part_output_sheet :: proc(t: ^testing.T) {
	// Given an output sheet with two parts
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_output_parts_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_two_part_sheet("shared_ui", "shared/ui.png"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the sheet is rejected
	testing.expect_value(t, err, Asset_Pack_Error.Invalid_Output)
	testing.expect(t, report_error_count(&report) > 0, "the multi-part output was not reported")
}

@(test)
asset_pack_load_rejects_outputs_that_collide_with_inputs :: proc(t: ^testing.T) {
	// Given output paths that name pack inputs
	cases := []string {
		"pack.json",
		"palette.json",
		"shared/atlas.png",
		"shared/atlas.json",
		"shared/ui.vec.json",
	}

	// When each pack is loaded
	for output in cases {
		directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_output_collision_*")
		if directory == "" {
			return
		}
		if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
			os.remove_all(directory)
			return
		}
		if !_asset_pack_test_write(
			t,
			directory,
			"shared/ui.vec.json",
			_asset_pack_test_sheet("shared_ui", "badge", output),
		) {
			os.remove_all(directory)
			return
		}
		if !_asset_pack_test_write(
			t,
			directory,
			"pack.json",
			_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`),
		) {
			os.remove_all(directory)
			return
		}

		_, report, err := asset_pack_load(directory)
		os.remove_all(directory)

		// Then the collision is rejected
		testing.expectf(
			t,
			err == Asset_Pack_Error.Invalid_Output,
			"output %s gave %v",
			output,
			err,
		)
		testing.expect(t, report_error_count(&report) > 0, "the collision was not reported")
		report_destroy(&report)
	}
}

@(test)
asset_pack_load_rejects_an_output_that_names_another_sheet :: proc(t: ^testing.T) {
	// Given one sheet that writes another sheet's source file
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_output_source_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/one.vec.json",
		_asset_pack_test_sheet("one", "badge", "shared/two.vec.json"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/two.vec.json",
		_asset_pack_test_sheet("two", "badge"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/one.vec.json", "shared/two.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the collision with the source path is rejected
	testing.expect_value(t, err, Asset_Pack_Error.Invalid_Output)
	testing.expect(t, report_error_count(&report) > 0, "the collision was not reported")
}

@(test)
asset_pack_load_reports_a_missing_atlas_member_once :: proc(t: ^testing.T) {
	// Given atlas settings without max_width
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_atlas_missing_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge"),
	) {
		return
	}
	atlas := `{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_height": 256, "padding": 2}`
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`, atlas),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the missing member produces one diagnostic
	testing.expect_value(t, err, Asset_Pack_Error.Missing_Field)
	testing.expect_value(t, report_error_count(&report), 1)
}

@(test)
asset_pack_destroy_uses_the_pack_allocator :: proc(t: ^testing.T) {
	// Given a pack loaded with a tracking allocator
	directory := _asset_pack_test_valid_directory(t, "robi2d_assetlib_pack_allocator_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	pack, report, err := asset_pack_load(directory, allocator)
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		report_destroy(&report)
		return
	}
	testing.expect(t, len(tracker.allocation_map) > 0, "the pack should hold tracked memory")
	report_destroy(&report)

	// When it is destroyed without an allocator argument
	asset_pack_destroy(&pack)

	// Then the stored allocator frees every byte
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
asset_pack_load_rejects_duplicate_sheet_names :: proc(t: ^testing.T) {
	// Given two sheets with one name
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_duplicate_sheet_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/one.vec.json",
		_asset_pack_test_sheet("shared_ui", "one"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/two.vec.json",
		_asset_pack_test_sheet("shared_ui", "two"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/one.vec.json", "shared/two.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the duplicate sheet name is rejected
	testing.expect_value(t, err, Asset_Pack_Error.Duplicate_Sheet)
	testing.expect(t, report_error_count(&report) > 0, "the duplicate sheet was not reported")
}

@(test)
asset_pack_load_rejects_sheet_path_traversal :: proc(t: ^testing.T) {
	// Given a sheet path that leaves the pack root
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_sheet_escape_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["../outside.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the path is rejected
	testing.expect_value(t, err, Asset_Pack_Error.Path_Outside_Root)
	testing.expect(t, report_error_count(&report) > 0, "the escape was not reported")
}

@(test)
asset_pack_load_rejects_palette_path_traversal :: proc(t: ^testing.T) {
	// Given a palette path that is absolute
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_palette_escape_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("/etc/palette.json", `["shared/ui.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the path is rejected
	testing.expect_value(t, err, Asset_Pack_Error.Path_Outside_Root)
	testing.expect(t, report_error_count(&report) > 0, "the escape was not reported")
}

@(test)
asset_pack_load_rejects_a_sheet_output_outside_the_root :: proc(t: ^testing.T) {
	// Given a sheet whose output leaves the pack root
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_output_escape_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge", "../ui.png"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the sheet parse failure is reported
	testing.expect_value(t, err, Asset_Pack_Error.Vector_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the bad output was not reported")
}

@(test)
asset_pack_load_rejects_bad_atlas_settings :: proc(t: ^testing.T) {
	// Given atlas settings outside the valid range
	cases := []string {
		`{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 0, "max_height": 256, "padding": 2}`,
		`{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 256, "max_height": 99999, "padding": 2}`,
		`{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 256, "max_height": 256, "padding": -1}`,
		`{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 64, "max_height": 64, "padding": 32}`,
		`{"image": "../atlas.png", "descriptor": "shared/atlas.json", "max_width": 256, "max_height": 256, "padding": 2}`,
		`{"image": "shared/atlas.png", "descriptor": "/atlas.json", "max_width": 256, "max_height": 256, "padding": 2}`,
	}

	// When each pack is loaded
	for atlas in cases {
		directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_atlas_*")
		if directory == "" {
			return
		}
		if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
			os.remove_all(directory)
			return
		}
		if !_asset_pack_test_write(
			t,
			directory,
			"shared/ui.vec.json",
			_asset_pack_test_sheet("shared_ui", "badge"),
		) {
			os.remove_all(directory)
			return
		}
		if !_asset_pack_test_write(
			t,
			directory,
			"pack.json",
			_asset_pack_test_pack("palette.json", `["shared/ui.vec.json"]`, atlas),
		) {
			os.remove_all(directory)
			return
		}

		_, report, err := asset_pack_load(directory)
		os.remove_all(directory)

		// Then the atlas is rejected
		testing.expectf(
			t,
			err == Asset_Pack_Error.Invalid_Atlas ||
			err == Asset_Pack_Error.Path_Outside_Root ||
			err == Asset_Pack_Error.Invalid_Field,
			"atlas %s gave %v",
			atlas,
			err,
		)
		testing.expect(t, report_error_count(&report) > 0, "the atlas error was not reported")
		report_destroy(&report)
	}
}

@(test)
asset_pack_rejects_unknown_fields :: proc(t: ^testing.T) {
	// Given a valid pack with one extra key at the pack or atlas level
	cases := []struct {
		name:  string,
		pack:  string,
		field: string,
	} {
		{
			"pack",
			`{
				"version": 1,
				"name": "examples",
				"palette": "palette.json",
				"atlas": {
					"image": "shared/atlas.png",
					"descriptor": "shared/atlas.json",
					"max_width": 256,
					"max_height": 256,
					"padding": 2
				},
				"sheets": ["shared/ui.vec.json"],
				"options": 1
			}`,
			"options",
		},
		{
			"atlas",
			_asset_pack_test_pack(
				"palette.json",
				`["shared/ui.vec.json"]`,
				`{"image": "shared/atlas.png", "descriptor": "shared/atlas.json", "max_width": 256, "max_height": 256, "padding": 2, "extra": 1}`,
			),
			"atlas.extra",
		},
	}

	// When each pack is loaded
	for test_case in cases {
		directory := _asset_pack_test_temp_directory(
			t,
			fmt.tprintf("robi2d_assetlib_pack_unknown_%s_*", test_case.name),
		)
		if directory == "" {
			return
		}
		if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
			os.remove_all(directory)
			return
		}
		if !_asset_pack_test_write(
			t,
			directory,
			"shared/ui.vec.json",
			_asset_pack_test_sheet("shared_ui", "badge"),
		) {
			os.remove_all(directory)
			return
		}
		if !_asset_pack_test_write(t, directory, "pack.json", test_case.pack) {
			os.remove_all(directory)
			return
		}

		_, report, err := asset_pack_load(directory)
		os.remove_all(directory)

		// Then the unknown field is rejected with its full path
		testing.expectf(
			t,
			err == Asset_Pack_Error.Invalid_Field,
			"%s gave %v",
			test_case.name,
			err,
		)
		if testing.expect(t, len(report.diagnostics) > 0, "the unknown field was not reported") {
			testing.expect_value(t, report.diagnostics[0].field, test_case.field)
			testing.expect(
				t,
				strings.contains(report.diagnostics[0].message, "unknown field"),
				"the diagnostic does not name an unknown field",
			)
		}
		report_destroy(&report)
	}
}

@(test)
asset_pack_load_reports_a_missing_pack_file :: proc(t: ^testing.T) {
	// Given an empty directory
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_empty_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the missing pack.json is reported
	testing.expect_value(t, err, Asset_Pack_Error.Read_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the missing pack was not reported")
}

@(test)
asset_pack_load_accepts_rigs :: proc(t: ^testing.T) {
	// Given a source pack with one atlas sheet and one rig
	source_dir := _rig_test_source(t, "robi2d_assetlib_pack_rigs_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)

	// When it is loaded
	pack, report, err := asset_pack_load(source_dir)
	defer report_destroy(&report)
	defer asset_pack_destroy(&pack)

	// Then the rig is available with resolved slots
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		return
	}
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, len(pack.rig_paths), 1)
	testing.expect_value(t, pack.rig_paths[0], "demo/hero.rig.json")
	testing.expect_value(t, len(pack.rigs), 1)
	testing.expect_value(t, pack.rigs[0].name, "hero")
	testing.expect_value(t, pack.rigs[0].art, "demo/hero.vec.json")
	testing.expect_value(t, len(pack.rigs[0].slots), 2)
	testing.expect_value(t, pack.rigs[0].slots[0].bone, 2)
}

@(test)
asset_pack_load_rejects_a_rig_output_collision :: proc(t: ^testing.T) {
	// Given a rig whose output is also its art sheet source
	source_dir := _rig_test_source(t, "robi2d_assetlib_pack_rig_collision_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	colliding := _rig_test_replace(
		_RIG_TEST_VALID,
		`"output": "demo/hero.rig.json"`,
		`"output": "demo/hero.vec.json"`,
	)
	if !_asset_pack_test_write(t, source_dir, "demo/hero.rig.json", colliding) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(source_dir)
	defer report_destroy(&report)

	// Then the output collision is reported
	testing.expect_value(t, err, Asset_Pack_Error.Invalid_Rig)
	testing.expect(t, report_error_count(&report) > 0, "the collision was not reported")
}

@(test)
asset_pack_load_rejects_a_rig_with_missing_art :: proc(t: ^testing.T) {
	// Given a rig that names an art sheet the pack does not load
	source_dir := _rig_test_source(t, "robi2d_assetlib_pack_rig_art_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	missing := _rig_test_replace(
		_RIG_TEST_VALID,
		`"art": "demo/hero.vec.json"`,
		`"art": "demo/missing.vec.json"`,
	)
	if !_asset_pack_test_write(t, source_dir, "demo/hero.rig.json", missing) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(source_dir)
	defer report_destroy(&report)

	// Then the missing art sheet is reported
	testing.expect_value(t, err, Asset_Pack_Error.Invalid_Rig)
	testing.expect(t, report_error_count(&report) > 0, "the missing art was not reported")
}

@(test)
asset_pack_load_rejects_rig_art_that_is_an_output_sheet :: proc(t: ^testing.T) {
	// Given a rig whose art sheet writes its own image
	source_dir := _rig_test_source(t, "robi2d_assetlib_pack_rig_output_art_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	if !_asset_pack_test_write(
		t,
		source_dir,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge", "shared/ui.png"),
	) {
		return
	}
	pack_text := `{
		"version": 1,
		"name": "examples",
		"palette": "palette.json",
		"atlas": {
			"image": "shared/atlas.png",
			"descriptor": "shared/atlas.json",
			"max_width": 256,
			"max_height": 256,
			"padding": 2
		},
		"sheets": ["demo/hero.vec.json", "shared/ui.vec.json"],
		"rigs": ["demo/hero.rig.json"]
	}`
	if !_asset_pack_test_write(t, source_dir, "pack.json", pack_text) {
		return
	}
	output_art := _rig_test_replace(
		_RIG_TEST_VALID,
		`"art": "demo/hero.vec.json"`,
		`"art": "shared/ui.vec.json"`,
	)
	if !_asset_pack_test_write(t, source_dir, "demo/hero.rig.json", output_art) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(source_dir)
	defer report_destroy(&report)

	// Then the output sheet is rejected as an art source
	testing.expect_value(t, err, Asset_Pack_Error.Invalid_Rig)
	testing.expect(t, report_error_count(&report) > 0, "the output sheet art was not reported")
}

@(test)
asset_pack_load_rejects_duplicate_rig_names :: proc(t: ^testing.T) {
	// Given the same rig source listed twice
	source_dir := _rig_test_source(t, "robi2d_assetlib_pack_rig_duplicate_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	pack_text := `{
		"version": 1,
		"name": "examples",
		"palette": "palette.json",
		"atlas": {
			"image": "shared/atlas.png",
			"descriptor": "shared/atlas.json",
			"max_width": 256,
			"max_height": 256,
			"padding": 2
		},
		"sheets": ["demo/hero.vec.json"],
		"rigs": ["demo/hero.rig.json", "demo/hero.rig.json"]
	}`
	if !_asset_pack_test_write(t, source_dir, "pack.json", pack_text) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(source_dir)
	defer report_destroy(&report)

	// Then the duplicate rig is reported
	testing.expect_value(t, err, Asset_Pack_Error.Duplicate_Rig)
	testing.expect(t, report_error_count(&report) > 0, "the duplicate rig was not reported")
}

@(test)
asset_pack_load_frees_rigs :: proc(t: ^testing.T) {
	// Given a source pack with a rig and a tracking allocator
	source_dir := _rig_test_source(t, "robi2d_assetlib_pack_rig_allocator_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)

	// When it is loaded and freed
	pack, report, err := asset_pack_load(source_dir, allocator)
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		report_destroy(&report)
		return
	}
	asset_pack_destroy(&pack, allocator)
	report_destroy(&report)

	// Then every tracked byte was freed
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
asset_pack_load_reads_the_audio_source :: proc(t: ^testing.T) {
	// Given a source pack with two effects and one music track
	directory := _asset_pack_test_audio_directory(
		t,
		"robi2d_assetlib_pack_audio_valid_*",
		_ASSET_PACK_TEST_AUDIO,
	)
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	// When it is loaded
	pack, report, err := asset_pack_load(directory)
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer asset_pack_destroy(&pack)

	// Then the parsed audio source is available
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, pack.audio_path, "audio/audio.json")
	testing.expect_value(t, pack.audio.sample_rate, 22050)
	testing.expect_value(t, len(pack.audio.sfx), 2)
	testing.expect_value(t, pack.audio.sfx[0].path, "shared/sfx/click.wav")
	testing.expect_value(t, pack.audio.sfx[0].kind, Audio_Sfx_Kind.Click)
	testing.expect_value(t, pack.audio.sfx[1].path, "shared/sfx/pickup.wav")
	testing.expect_value(t, pack.audio.sfx[1].kind, Audio_Sfx_Kind.Pickup)
	testing.expect_value(t, len(pack.audio.music), 1)
	testing.expect_value(t, pack.audio.music[0].path, "shared/music/launcher.ogg")
	testing.expect_value(t, pack.audio.music[0].song_path, "audio/songs/launcher.song.json")

	// And the song source is parsed and owned by the pack
	testing.expect_value(t, pack.audio.music[0].song.bpm, 120)
	testing.expect_value(t, pack.audio.music[0].song.rows_per_beat, 4)
	testing.expect_value(t, len(pack.audio.music[0].song.channels), 2)
	testing.expect_value(t, len(pack.audio.music[0].song.patterns), 1)
	testing.expect_value(t, len(pack.audio.music[0].song.patterns[0].rows), 4)
}

@(test)
asset_pack_load_reports_a_missing_audio_source :: proc(t: ^testing.T) {
	// Given a pack that names an audio source that is not there
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_audio_missing_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack_with_audio("audio/audio.json"),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the read failure is reported
	testing.expect_value(t, err, Asset_Pack_Error.Read_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the missing audio was not reported")
}

@(test)
asset_pack_load_accepts_a_pack_without_audio :: proc(t: ^testing.T) {
	// Given a pack with no audio key
	directory := _asset_pack_test_valid_directory(t, "robi2d_assetlib_pack_no_audio_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	// When it is loaded
	pack, report, err := asset_pack_load(directory)
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer asset_pack_destroy(&pack)

	// Then the audio source is empty
	testing.expect_value(t, pack.audio_path, "")
	testing.expect_value(t, pack.audio.sample_rate, 0)
	testing.expect_value(t, len(pack.audio.sfx), 0)
	testing.expect_value(t, len(pack.audio.music), 0)
}

@(test)
asset_pack_load_accepts_audio_with_no_entries :: proc(t: ^testing.T) {
	// Given audio sources with omitted or empty entry arrays
	sources := []string {
		`{"version": 1, "sample_rate": 22050}`,
		`{"version": 1, "sample_rate": 22050, "sfx": [], "music": []}`,
	}

	// When each is loaded
	for source in sources {
		directory := _asset_pack_test_audio_directory(
			t,
			"robi2d_assetlib_pack_audio_empty_*",
			source,
		)
		if directory == "" {
			return
		}
		pack, report, err := asset_pack_load(directory)
		os.remove_all(directory)

		// Then the pack loads with an empty audio config
		testing.expectf(t, err == Asset_Pack_Error.None, "audio %s gave %v", source, err)
		testing.expect_value(t, report_error_count(&report), 0)
		testing.expect_value(t, pack.audio.sample_rate, 22050)
		testing.expect_value(t, len(pack.audio.sfx), 0)
		testing.expect_value(t, len(pack.audio.music), 0)
		asset_pack_destroy(&pack)
		report_destroy(&report)
	}
}

@(test)
asset_pack_load_rejects_bad_audio_sources :: proc(t: ^testing.T) {
	// Given audio sources with bad contents
	sfx_one := `{"path": "shared/sfx/click.wav", "kind": "click"}`
	music_one := `{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json"}`
	cases := []struct {
		name:           string,
		audio:          string,
		expected_error: Asset_Pack_Error,
	} {
		{"version", _asset_pack_test_audio(2, sfx_one, music_one), .Unsupported_Version},
		{
			"unknown_field",
			`{"version": 1, "sample_rate": 22050, "sfx": [], "music": [], "extra": true}`,
			.Audio_Failed,
		},
		{
			"bad_kind",
			_asset_pack_test_audio(1, `{"path": "shared/sfx/click.wav", "kind": "boom"}`, ""),
			.Audio_Failed,
		},
		{
			"duplicate_path",
			_asset_pack_test_audio(
				1,
				`{"path": "shared/sfx/click.wav", "kind": "click"}, {"path": "shared/sfx/click.wav", "kind": "pickup"}`,
				"",
			),
			.Audio_Failed,
		},
		{
			"absolute_path",
			_asset_pack_test_audio(1, `{"path": "/shared/sfx/click.wav", "kind": "click"}`, ""),
			.Audio_Failed,
		},
		{
			"parent_path",
			_asset_pack_test_audio(1, `{"path": "../sfx/click.wav", "kind": "click"}`, ""),
			.Audio_Failed,
		},
		{
			"wrong_extension",
			_asset_pack_test_audio(1, `{"path": "shared/sfx/click.ogg", "kind": "click"}`, ""),
			.Audio_Failed,
		},
		{
			"music_wrong_extension",
			_asset_pack_test_audio(
				1,
				"",
				`{"path": "shared/music/launcher.wav", "song": "audio/songs/launcher.song.json"}`,
			),
			.Audio_Failed,
		},
		{
			"music_unknown_field",
			_asset_pack_test_audio(
				1,
				"",
				`{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json", "bpm": 90}`,
			),
			.Audio_Failed,
		},
		{
			"missing_song",
			_asset_pack_test_audio(1, "", `{"path": "shared/music/launcher.ogg"}`),
			.Audio_Failed,
		},
		{
			"song_not_a_string",
			_asset_pack_test_audio(1, "", `{"path": "shared/music/launcher.ogg", "song": 5}`),
			.Audio_Failed,
		},
		{
			"song_absolute_path",
			_asset_pack_test_audio(
				1,
				"",
				`{"path": "shared/music/launcher.ogg", "song": "/audio/songs/launcher.song.json"}`,
			),
			.Audio_Failed,
		},
		{
			"song_parent_path",
			_asset_pack_test_audio(
				1,
				"",
				`{"path": "shared/music/launcher.ogg", "song": "../audio/songs/launcher.song.json"}`,
			),
			.Audio_Failed,
		},
		{
			"song_wrong_extension",
			_asset_pack_test_audio(
				1,
				"",
				`{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.json"}`,
			),
			.Audio_Failed,
		},
	}

	// When each pack is loaded
	for test_case in cases {
		directory := _asset_pack_test_audio_directory(
			t,
			fmt.tprintf("robi2d_assetlib_pack_audio_%s_*", test_case.name),
			test_case.audio,
		)
		if directory == "" {
			return
		}

		_, report, err := asset_pack_load(directory)
		os.remove_all(directory)

		// Then the audio source is rejected
		testing.expectf(t, err == test_case.expected_error, "%s gave %v", test_case.name, err)
		testing.expectf(t, report_error_count(&report) > 0, "%s was not reported", test_case.name)
		report_destroy(&report)
	}
}

@(test)
asset_pack_load_rejects_a_missing_song_file :: proc(t: ^testing.T) {
	// Given a music entry whose song source is not in the pack
	directory := _asset_pack_test_audio_directory(
		t,
		"robi2d_assetlib_pack_song_missing_*",
		_asset_pack_test_audio(
			1,
			"",
			`{"path": "shared/music/launcher.ogg", "song": "audio/songs/absent.song.json"}`,
		),
	)
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the missing song is reported as an audio failure
	testing.expect_value(t, err, Asset_Pack_Error.Audio_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the missing song was not reported")
}

@(test)
asset_pack_load_rejects_a_song_parse_failure :: proc(t: ^testing.T) {
	// Given a music entry whose song source is not a valid song
	directory := _asset_pack_test_audio_directory(
		t,
		"robi2d_assetlib_pack_song_bad_*",
		_asset_pack_test_audio(
			1,
			"",
			`{"path": "shared/music/launcher.ogg", "song": "audio/songs/broken.song.json"}`,
		),
	)
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(
		t,
		directory,
		"audio/songs/broken.song.json",
		`{"version": 1, "bpm": 0}`,
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the parse failure is mapped to an audio failure and keeps its diagnostics
	testing.expect_value(t, err, Asset_Pack_Error.Audio_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the song parse failure was not reported")
}

@(test)
asset_pack_load_rejects_a_duplicate_song_source :: proc(t: ^testing.T) {
	// Given two music entries that share one song source
	directory := _asset_pack_test_audio_directory(
		t,
		"robi2d_assetlib_pack_song_duplicate_*",
		_asset_pack_test_audio(
			1,
			"",
			`{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json"}, {"path": "shared/music/other.ogg", "song": "audio/songs/launcher.song.json"}`,
		),
	)
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the repeated source is reported
	testing.expect_value(t, err, Asset_Pack_Error.Audio_Failed)
	testing.expect(
		t,
		report_error_count(&report) > 0,
		"the duplicate song source was not reported",
	)
}

@(test)
asset_pack_load_rejects_a_song_source_that_collides_with_an_output :: proc(t: ^testing.T) {
	// Given a sheet that writes the same path as a song source
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_song_collision_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge", "audio/songs/launcher.song.json"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"audio/songs/launcher.song.json",
		_ASSET_PACK_TEST_SONG,
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"audio/audio.json",
		_asset_pack_test_audio(
			1,
			"",
			`{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json"}`,
		),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack_with_audio("audio/audio.json"),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the collision is reported
	testing.expect_value(t, err, Asset_Pack_Error.Audio_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the song collision was not reported")
}

@(test)
asset_pack_load_rejects_an_audio_sample_rate_out_of_range :: proc(t: ^testing.T) {
	// Given audio sources whose sample rate is outside the accepted range
	sample_rates := []int{0, 7999, 192001}

	// When each is loaded
	for sample_rate in sample_rates {
		source := fmt.tprintf(
			`{"version": 1, "sample_rate": %d, "sfx": [], "music": []}`,
			sample_rate,
		)
		directory := _asset_pack_test_audio_directory(
			t,
			fmt.tprintf("robi2d_assetlib_pack_audio_rate_%d_*", sample_rate),
			source,
		)
		if directory == "" {
			return
		}
		_, report, err := asset_pack_load(directory)
		os.remove_all(directory)

		// Then the source is rejected
		testing.expectf(t, err == .Audio_Failed, "%d gave %v", sample_rate, err)
		testing.expectf(t, report_error_count(&report) > 0, "%d was not reported", sample_rate)
		report_destroy(&report)
	}
}

@(test)
asset_pack_load_rejects_an_audio_path_that_collides_with_a_sheet_output :: proc(t: ^testing.T) {
	// Given a sheet that writes the same path as an effect
	directory := _asset_pack_test_temp_directory(t, "robi2d_assetlib_pack_audio_collision_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"shared/ui.vec.json",
		_asset_pack_test_sheet("shared_ui", "badge", "shared/sfx/click.wav"),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"audio/audio.json",
		_asset_pack_test_audio(1, `{"path": "shared/sfx/click.wav", "kind": "click"}`, ""),
	) {
		return
	}
	if !_asset_pack_test_write(
		t,
		directory,
		"pack.json",
		_asset_pack_test_pack_with_audio("audio/audio.json"),
	) {
		return
	}

	// When it is loaded
	_, report, err := asset_pack_load(directory)
	defer report_destroy(&report)

	// Then the collision is reported
	testing.expect_value(t, err, Asset_Pack_Error.Audio_Failed)
	testing.expect(t, report_error_count(&report) > 0, "the collision was not reported")
}

@(test)
asset_pack_load_frees_audio :: proc(t: ^testing.T) {
	// Given an audio source loaded with a tracking allocator
	directory := _asset_pack_test_audio_directory(
		t,
		"robi2d_assetlib_pack_audio_allocator_*",
		_ASSET_PACK_TEST_AUDIO,
	)
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	pack, report, err := asset_pack_load(directory, allocator)
	if !testing.expect_value(t, err, Asset_Pack_Error.None) {
		report_destroy(&report)
		return
	}
	testing.expect(
		t,
		len(tracker.allocation_map) > 0,
		"the audio source should hold tracked memory",
	)

	// When the pack is destroyed without an allocator argument
	asset_pack_destroy(&pack)
	report_destroy(&report)

	// Then every tracked byte was freed
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
