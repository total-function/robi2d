package assetlib

import "core:mem"
import "core:os"
import "core:slice"
import "core:strings"
import "core:testing"

@(private)
_RIG_TEST_VALID :: `{
  "version": 1,
  "name": "hero",
  "art": "demo/hero.vec.json",
  "output": "demo/hero.rig.json",
  "bones": [
    {"name": "root"},
    {"name": "chest", "parent": "root", "offset": [0, -20], "length": 18},
    {"name": "arm", "parent": "chest", "offset": [10, 0], "length": 24}
  ],
  "slots": [
    {"part": "arm", "bone": "arm", "z": 2},
    {"part": "body", "bone": "chest", "z": 0}
  ],
  "animations": {
    "idle": {
      "duration": 0.5,
      "tracks": {
        "chest": {
          "rotate": [{"time": 0.5, "value": 2}, {"time": 0, "value": 0}]
        }
      }
    },
    "wave": {
      "duration": 1,
      "loop": true,
      "tracks": {
        "arm": {
          "rotate": [
            {"time": 0.5, "value": 40},
            {"time": 0, "value": 0},
            {"time": 1, "value": 0}
          ],
          "translate": [{"time": 0, "value": [0, 0]}],
          "scale": [{"time": 0, "value": [1, 1]}]
        },
        "chest": {
          "rotate": [{"time": 0, "value": 0}]
        }
      },
      "events": [
        {"time": 0.5, "name": "swish"},
        {"time": 0.2, "name": "thud"}
      ]
    }
  }
}`

@(private)
_RIG_TEST_SHEET :: `{
  "version": 1,
  "name": "hero",
  "style": {"mode": "smooth", "scale": 1},
  "parts": [
    {
      "name": "body",
      "size": [16, 16],
      "pivot": [8, 8],
      "shapes": [{"type": "rect", "x": 0, "y": 0, "w": 16, "h": 16, "fill": "palette:ink"}]
    },
    {
      "name": "arm",
      "size": [8, 16],
      "pivot": [4, 2],
      "shapes": [{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 16, "fill": "palette:red"}]
    }
  ]
}`

@(private)
_RIG_TEST_TILES := [2]Rig_Atlas_Tile {
	{part = "body", source = [4]int{2, 2, 16, 16}, origin = [2]f64{8, 8}},
	{part = "arm", source = [4]int{20, 2, 8, 16}, origin = [2]f64{4, 2}},
}

@(private)
_rig_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}

@(private)
_rig_test_replace :: proc(text, old, new: string) -> string {
	result, _ := strings.replace_all(text, old, new, context.temp_allocator)
	return result
}

@(private)
_rig_test_error :: proc(text: string) -> Rig_Error {
	rig, report, err := rig_parse_json(_rig_test_bytes(text), "test.rig.json")
	report_destroy(&report)
	rig_source_destroy(&rig)
	return err
}

@(private)
_rig_test_source :: proc(t: ^testing.T, pattern: string) -> string {
	directory := _asset_pack_test_temp_directory(t, pattern)
	if directory == "" {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "palette.json", _ASSET_PACK_TEST_PALETTE) {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "demo/hero.vec.json", _RIG_TEST_SHEET) {
		return ""
	}
	if !_asset_pack_test_write(t, directory, "demo/hero.rig.json", _RIG_TEST_VALID) {
		return ""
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
		"sheets": ["demo/hero.vec.json"],
		"rigs": ["demo/hero.rig.json"]
	}`
	if !_asset_pack_test_write(t, directory, "pack.json", pack_text) {
		return ""
	}
	return directory
}

@(test)
rig_compile_writes_deterministic_sorted_json :: proc(t: ^testing.T) {
	// Given a valid rig source and two atlas tiles
	rig, report, parse_err := rig_parse_json(_rig_test_bytes(_RIG_TEST_VALID), "test.rig.json")
	if !testing.expect_value(t, parse_err, Rig_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer rig_source_destroy(&rig)

	// When it is compiled twice
	first, first_err := rig_compile(
		&rig,
		"shared/atlas.png",
		_RIG_TEST_TILES[:],
		"test.rig.json",
		&report,
	)
	if !testing.expect_value(t, first_err, Rig_Error.None) {
		return
	}
	defer rig_compiled_destroy(&first)
	second, second_err := rig_compile(
		&rig,
		"shared/atlas.png",
		_RIG_TEST_TILES[:],
		"test.rig.json",
		&report,
	)
	if !testing.expect_value(t, second_err, Rig_Error.None) {
		return
	}
	defer rig_compiled_destroy(&second)
	first_json, first_json_err := rig_compiled_to_json(&first)
	if !testing.expect_value(t, first_json_err, Rig_Error.None) {
		return
	}
	defer delete(first_json)
	second_json, second_json_err := rig_compiled_to_json(&second)
	if !testing.expect_value(t, second_json_err, Rig_Error.None) {
		return
	}
	defer delete(second_json)

	// Then both runs write identical bytes
	testing.expect(t, slice.equal(first_json, second_json), "compiled rig JSON differs")
	testing.expect_value(t, first_json[len(first_json) - 1], u8('\n'))

	// And bones keep source order with resolved parents
	testing.expect_value(t, len(first.bones), 3)
	testing.expect_value(t, first.bones[0].parent, -1)
	testing.expect_value(t, first.bones[1].parent, 0)
	testing.expect_value(t, first.bones[2].parent, 1)

	// And slots sort by z then source order
	testing.expect_value(t, len(first.slots), 2)
	testing.expect_value(t, first.slots[0].part, "body")
	testing.expect_value(t, first.slots[0].bone, 1)
	testing.expect_value(t, first.slots[0].tile.source, [4]int{2, 2, 16, 16})
	testing.expect_value(t, first.slots[0].tile.origin, [2]f64{8, 8})
	testing.expect_value(t, first.slots[1].part, "arm")
	testing.expect_value(t, first.slots[1].bone, 2)

	// And animations sort by name
	testing.expect_value(t, len(first.animations), 2)
	testing.expect_value(t, first.animations[0].name, "idle")
	testing.expect_value(t, first.animations[1].name, "wave")

	// And tracks sort by bone index, keys by time, events by time
	wave := first.animations[1]
	testing.expect_value(t, len(wave.tracks), 2)
	testing.expect_value(t, wave.tracks[0].bone, 1)
	testing.expect_value(t, wave.tracks[1].bone, 2)
	testing.expect_value(t, wave.tracks[1].rotate[0].time, f64(0))
	testing.expect_value(t, wave.tracks[1].rotate[1].time, f64(0.5))
	testing.expect_value(t, wave.tracks[1].rotate[2].time, f64(1))
	testing.expect_value(t, len(wave.events), 2)
	testing.expect_value(t, wave.events[0].name, "thud")
	testing.expect_value(t, wave.events[1].name, "swish")
}

@(test)
rig_parse_rejects_a_parent_cycle :: proc(t: ^testing.T) {
	// Given a root bone whose parent is its own child
	text := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"name": "root"},`,
		`{"name": "root", "parent": "arm"},`,
	)

	// When it is parsed
	err := _rig_test_error(text)

	// Then the cycle is rejected
	testing.expect_value(t, err, Rig_Error.Parent_Cycle)
}

@(test)
rig_parse_rejects_a_missing_parent :: proc(t: ^testing.T) {
	// Given a bone whose parent name is not in the rig
	text := _rig_test_replace(_RIG_TEST_VALID, `"parent": "root"`, `"parent": "ghost"`)

	// When it is parsed
	// Then the missing bone is rejected
	testing.expect_value(t, _rig_test_error(text), Rig_Error.Missing_Bone)
}

@(test)
rig_compile_rejects_a_missing_part :: proc(t: ^testing.T) {
	// Given a valid rig and an atlas with only the body tile
	rig, report, parse_err := rig_parse_json(_rig_test_bytes(_RIG_TEST_VALID), "test.rig.json")
	if !testing.expect_value(t, parse_err, Rig_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer rig_source_destroy(&rig)
	tiles := []Rig_Atlas_Tile {
		{part = "body", source = [4]int{2, 2, 16, 16}, origin = [2]f64{8, 8}},
	}

	// When it is compiled
	_, compile_err := rig_compile(&rig, "shared/atlas.png", tiles, "test.rig.json", &report)

	// Then the missing part is rejected
	testing.expect_value(t, compile_err, Rig_Error.Missing_Part)
}

@(test)
rig_parse_rejects_duplicate_names :: proc(t: ^testing.T) {
	// Given duplicate bone, slot part, animation, and track names
	cases := []struct {
		name: string,
		old:  string,
		new:  string,
	} {
		{"bone", `{"name": "arm", "parent": "chest"`, `{"name": "chest", "parent": "chest"`},
		{"slot part", `"part": "body"`, `"part": "arm"`},
		{"animation", `"idle": {`, `"wave": {`},
		{
			"track",
			`"chest": {
          "rotate": [{"time": 0, "value": 0}]`,
			`"arm": {
          "rotate": [{"time": 0, "value": 0}]`,
		},
	}
	for entry in cases {
		// When the document is parsed
		text := _rig_test_replace(_RIG_TEST_VALID, entry.old, entry.new)
		err := _rig_test_error(text)

		// Then the duplicate is rejected
		testing.expectf(t, err != .None, "%s duplicate was accepted", entry.name)
	}
}

@(test)
rig_parse_rejects_a_duplicate_key_in_a_large_object :: proc(t: ^testing.T) {
	// Given a bone object with nine distinct keys, more than one map page, and a
	// repeated name after them
	text := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"name": "root"}`,
		`{"name": "root", "parent": "", "offset": [0, 0], "length": 1,
		 "a": 1, "b": 2, "c": 3, "d": 4, "e": 5, "name": "root"}`,
	)

	// When it is parsed
	// Then the duplicate key is rejected without a panic
	testing.expect_value(t, _rig_test_error(text), Rig_Error.Duplicate_Name)
}

@(test)
rig_parse_rejects_bad_key_times :: proc(t: ^testing.T) {
	// Given a key before zero and a key after the duration
	below := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"time": 0.5, "value": 40}`,
		`{"time": -0.1, "value": 40}`,
	)
	above := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"time": 0.5, "value": 40}`,
		`{"time": 2, "value": 40}`,
	)

	// When each is parsed
	// Then both are rejected
	testing.expect_value(t, _rig_test_error(below), Rig_Error.Invalid_Time)
	testing.expect_value(t, _rig_test_error(above), Rig_Error.Invalid_Time)
}

@(test)
rig_parse_rejects_duplicate_key_times :: proc(t: ^testing.T) {
	// Given a track with two keys at the same time
	text := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"time": 1, "value": 0}
          ]`,
		`{"time": 0.5, "value": 0}
          ]`,
	)

	// When it is parsed
	// Then the duplicate key time is rejected
	testing.expect_value(t, _rig_test_error(text), Rig_Error.Duplicate_Key)
}

@(test)
rig_parse_rejects_an_event_outside_the_duration :: proc(t: ^testing.T) {
	// Given an event after the animation duration
	text := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"time": 0.2, "name": "thud"}`,
		`{"time": 2, "name": "thud"}`,
	)

	// When it is parsed
	// Then the event is rejected
	testing.expect_value(t, _rig_test_error(text), Rig_Error.Invalid_Event)
}

@(test)
rig_parse_rejects_unknown_fields :: proc(t: ^testing.T) {
	// Given a bone with an undocumented field
	text := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"name": "root"},`,
		`{"name": "root", "extra": 1},`,
	)

	// When it is parsed
	// Then the unknown field is rejected
	testing.expect_value(t, _rig_test_error(text), Rig_Error.Invalid_Field)
}

@(test)
rig_parse_rejects_non_finite_numbers :: proc(t: ^testing.T) {
	// Given a bone rotation that is not finite
	text := _rig_test_replace(
		_RIG_TEST_VALID,
		`{"name": "root"},`,
		`{"name": "root", "rotation": 1e999},`,
	)

	// When it is parsed
	// Then the number is rejected
	testing.expect(t, _rig_test_error(text) != .None, "a non-finite number was accepted")
}

@(test)
rig_sample_rotation_takes_the_shortest_path :: proc(t: ^testing.T) {
	// Given keys at 350 and 10 degrees
	keys := []Rig_Key{{time = 0, value = 350}, {time = 1, value = 10}}

	// When the middle is sampled
	middle := rig_sample_rotation(keys, 0.5)

	// Then the rotation crosses zero by the short path
	testing.expect_value(t, middle, f64(360))
}

@(test)
rig_sample_holds_before_and_after_the_keys :: proc(t: ^testing.T) {
	// Given one translate key and one scale key
	translate := []Rig_Compiled_Vec_Key{{time = 0.5, value = [2]f64{4, 6}}}
	scale := []Rig_Compiled_Vec_Key{{time = 0.5, value = [2]f64{2, 3}}}

	// When times outside the key range are sampled
	before := rig_sample_translate(translate, 0)
	after := rig_sample_translate(translate, 2)
	scale_before := rig_sample_scale(scale, 0)
	scale_after := rig_sample_scale(scale, 2)

	// Then the single key is held
	testing.expect_value(t, before, Vec2{4, 6})
	testing.expect_value(t, after, Vec2{4, 6})
	testing.expect_value(t, scale_before, Vec2{2, 3})
	testing.expect_value(t, scale_after, Vec2{2, 3})
}

@(test)
rig_sample_interpolates_translate_and_scale :: proc(t: ^testing.T) {
	// Given two keys in each vector channel
	translate := []Rig_Compiled_Vec_Key {
		{time = 0, value = [2]f64{0, 0}},
		{time = 1, value = [2]f64{10, -10}},
	}
	scale := []Rig_Compiled_Vec_Key {
		{time = 0, value = [2]f64{1, 1}},
		{time = 1, value = [2]f64{3, 5}},
	}

	// When the middle is sampled
	middle_translate := rig_sample_translate(translate, 0.5)
	middle_scale := rig_sample_scale(scale, 0.5)

	// Then both interpolate linearly
	testing.expect_value(t, middle_translate, Vec2{5, -5})
	testing.expect_value(t, middle_scale, Vec2{2, 3})
}

@(test)
rig_compiled_parse_accepts_compiled_json :: proc(t: ^testing.T) {
	// Given a valid source compiled to JSON
	rig, report, parse_err := rig_parse_json(_rig_test_bytes(_RIG_TEST_VALID), "test.rig.json")
	if !testing.expect_value(t, parse_err, Rig_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer rig_source_destroy(&rig)
	compiled, compile_err := rig_compile(
		&rig,
		"shared/atlas.png",
		_RIG_TEST_TILES[:],
		"test.rig.json",
		&report,
	)
	if !testing.expect_value(t, compile_err, Rig_Error.None) {
		return
	}
	defer rig_compiled_destroy(&compiled)
	data, json_err := rig_compiled_to_json(&compiled)
	if !testing.expect_value(t, json_err, Rig_Error.None) {
		return
	}
	defer delete(data)

	// When the compiled bytes are parsed
	parsed, parsed_report, parsed_err := rig_compiled_parse(data, "compiled.rig.json")
	defer report_destroy(&parsed_report)
	defer rig_compiled_destroy(&parsed)

	// Then they are accepted with the same counts
	testing.expect_value(t, parsed_err, Rig_Error.None)
	testing.expect_value(t, len(parsed.bones), len(compiled.bones))
	testing.expect_value(t, len(parsed.slots), len(compiled.slots))
	testing.expect_value(t, len(parsed.animations), len(compiled.animations))
}

@(test)
rig_parse_and_compile_free_all_memory :: proc(t: ^testing.T) {
	// Given a tracking allocator
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)

	// When a rig is parsed, compiled, and every result is freed
	rig, report, parse_err := rig_parse_json(
		_rig_test_bytes(_RIG_TEST_VALID),
		"test.rig.json",
		allocator,
	)
	if !testing.expect_value(t, parse_err, Rig_Error.None) {
		report_destroy(&report)
		return
	}
	compiled, compile_err := rig_compile(
		&rig,
		"shared/atlas.png",
		_RIG_TEST_TILES[:],
		"test.rig.json",
		&report,
		allocator,
	)
	if testing.expect_value(t, compile_err, Rig_Error.None) {
		data, json_err := rig_compiled_to_json(&compiled, allocator)
		if testing.expect_value(t, json_err, Rig_Error.None) {
			delete(data, allocator)
		}
	}
	rig_compiled_destroy(&compiled, allocator)
	rig_source_destroy(&rig, allocator)
	report_destroy(&report)

	// Then every tracked byte was freed
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
rig_test_source_pack_builds_a_compiled_rig :: proc(t: ^testing.T) {
	// Given a source pack with a rig
	source_dir := _rig_test_source(t, "robi2d_assetlib_rig_source_*")
	if source_dir == "" {
		return
	}
	defer os.remove_all(source_dir)
	out_dir := _asset_build_test_temp(t, "robi2d_assetlib_rig_build_*")
	if out_dir == "" {
		return
	}
	defer os.remove_all(out_dir)

	// When it is built
	pack, load_report, load_err := asset_pack_load(source_dir)
	if !testing.expect_value(t, load_err, Asset_Pack_Error.None) {
		report_destroy(&load_report)
		return
	}
	defer report_destroy(&load_report)
	defer asset_pack_destroy(&pack)
	build_report, build_err := asset_build(
		&pack,
		Asset_Build_Options{out_dir = out_dir, copy_palette = true},
	)
	defer report_destroy(&build_report)
	if !testing.expect_value(t, build_err, Asset_Build_Error.None) {
		return
	}

	// Then the compiled rig is written and listed in the manifest
	rig_path := _asset_build_test_join(t, out_dir, "demo/hero.rig.json")
	testing.expect(t, os.is_file(rig_path), "the compiled rig is missing")
	manifest_path := _asset_build_test_join(t, out_dir, "manifest.json")
	manifest, manifest_err := manifest_load(manifest_path)
	if !testing.expect_value(t, manifest_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	rig_asset, rig_found := _manifest_test_asset(&manifest, "demo/hero.rig.json")
	if testing.expect(t, rig_found, "the compiled rig is not in the manifest") {
		testing.expect_value(t, rig_asset.kind, "json")
		testing.expect(t, rig_asset.sha256 != "", "the compiled rig has no hash")
	}
}

@(test)
rig_compile_missing_part_frees_a_valid_slot_before_it :: proc(t: ^testing.T) {
	// Given a tracking allocator and a rig with a valid slot before a missing one
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	rig, report, parse_err := rig_parse_json(
		_rig_test_bytes(_RIG_TEST_VALID),
		"test.rig.json",
		allocator,
	)
	if !testing.expect_value(t, parse_err, Rig_Error.None) {
		report_destroy(&report)
		return
	}
	tiles := []Rig_Atlas_Tile{{part = "arm", source = [4]int{20, 2, 8, 16}, origin = [2]f64{4, 2}}}

	// When the first slot compiles and the second slot part is missing
	compiled, compile_err := rig_compile(
		&rig,
		"shared/atlas.png",
		tiles,
		"test.rig.json",
		&report,
		allocator,
	)

	// Then the compile fails and every tracked byte is freed
	testing.expect_value(t, compile_err, Rig_Error.Missing_Part)
	rig_compiled_destroy(&compiled, allocator)
	rig_source_destroy(&rig, allocator)
	report_destroy(&report)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
