package assetlib

import "core:bytes"
import "core:encoding/json"
import "core:os"
import "core:slice"
import "core:strings"
import "core:testing"

@(test)
manifest_marshals_sorted_assets_and_round_trips :: proc(t: ^testing.T) {
	// Given a manifest with unsorted assets and extra fields
	source := `{
		"version": 1,
		"root": "pack",
		"palette": "shared/palette.json",
		"assets": [
			{"path": "b.txt", "type": "text"},
			{"path": "a.txt", "type": "text", "width": 4, "alpha": true, "peak": [0.1, 1.0]}
		]
	}`
	manifest, parse_err := manifest_parse(_manifest_test_bytes(source))
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	testing.expect_value(t, len(manifest.assets), 2)
	a_asset, a_found := _manifest_test_asset(&manifest, "a.txt")
	if !testing.expect(t, a_found, "a.txt is missing") {
		return
	}
	testing.expect_value(t, a_asset.kind, "text")
	width_value, width_found := a_asset.fields["width"]
	if testing.expect(t, width_found, "width field is missing") {
		width, width_ok := width_value.(json.Integer)
		testing.expect(t, width_ok, "width is not an integer")
		if width_ok {
			testing.expect_value(t, int(width), 4)
		}
	}

	// When the manifest is marshaled twice
	first, first_err := manifest_marshal(&manifest)
	if !testing.expect_value(t, first_err, Manifest_Error.None) {
		return
	}
	defer delete(first)
	second, second_err := manifest_marshal(&manifest)
	if !testing.expect_value(t, second_err, Manifest_Error.None) {
		return
	}
	defer delete(second)

	// Then the bytes are stable and a.txt is written before b.txt
	testing.expect(t, slice.equal(first, second), "manifest bytes are not stable")
	testing.expect(
		t,
		bytes.index(first, _manifest_test_bytes("\"a.txt\"")) <
		bytes.index(first, _manifest_test_bytes("\"b.txt\"")),
		"assets are not sorted by path",
	)

	// And loading the written JSON gives the same paths and fields
	loaded, load_err := manifest_parse(first)
	if !testing.expect_value(t, load_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&loaded)

	testing.expect_value(t, loaded.version, 1)
	testing.expect_value(t, loaded.root, "pack")
	testing.expect_value(t, loaded.palette, "shared/palette.json")
	testing.expect_value(t, len(loaded.assets), 2)
	testing.expect_value(t, loaded.assets[0].path, "a.txt")
	testing.expect_value(t, loaded.assets[1].path, "b.txt")
	loaded_a, loaded_a_found := _manifest_test_asset(&loaded, "a.txt")
	if testing.expect(t, loaded_a_found, "a.txt is missing after the round trip") {
		alpha_value, alpha_found := loaded_a.fields["alpha"]
		if testing.expect(t, alpha_found, "alpha field is missing after the round trip") {
			alpha, alpha_ok := alpha_value.(json.Boolean)
			testing.expect(t, alpha_ok, "alpha is not a boolean")
			if alpha_ok {
				testing.expect(t, bool(alpha), "alpha is false")
			}
		}
	}
}

@(test)
manifest_write_file_round_trips_through_a_file :: proc(t: ^testing.T) {
	// Given a manifest and a temp file
	directory := _manifest_test_temp_directory(t, "robi2d_assetlib_manifest_round_trip_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path, join_err := os.join_path({directory, "manifest.json"}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the temp path") {
		return
	}

	source := `{"version":1,"root":"pack","palette":"palette.json","assets":[{"path":"a.txt","type":"text"}]}`
	manifest, parse_err := manifest_parse(_manifest_test_bytes(source))
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest is written and read back
	ok, write_err := manifest_write_file(path, &manifest)
	testing.expect(t, ok, "manifest_write_file failed")
	testing.expect_value(t, write_err, Manifest_Error.None)

	loaded, load_err := manifest_load(path)
	if !testing.expect_value(t, load_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&loaded)

	// Then the fields survive the trip
	testing.expect_value(t, len(loaded.assets), 1)
	testing.expect_value(t, loaded.assets[0].path, "a.txt")
	testing.expect_value(t, loaded.assets[0].kind, "text")
}

@(test)
manifest_check_directory_reports_both_directions :: proc(t: ^testing.T) {
	// Given a directory with a listed file and an unlisted file
	directory, directory_err := os.make_directory_temp(
		"",
		"robi2d_assetlib_manifest_*",
		context.temp_allocator,
	)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return
	}
	defer os.remove_all(directory)

	a_path, a_join_err := os.join_path({directory, "a.txt"}, context.temp_allocator)
	if !testing.expect(t, a_join_err == nil, "cannot build a.txt") {
		return
	}
	extra_path, extra_join_err := os.join_path({directory, "extra.txt"}, context.temp_allocator)
	if !testing.expect(t, extra_join_err == nil, "cannot build extra.txt") {
		return
	}
	if !testing.expect(t, os.write_entire_file(a_path, "alpha") == nil, "cannot write a.txt") {
		return
	}
	if !testing.expect(
		t,
		os.write_entire_file(extra_path, "extra") == nil,
		"cannot write extra.txt",
	) {
		return
	}

	manifest, parse_err := manifest_parse(
		_manifest_test_bytes(
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text"},{"path":"missing.txt","type":"text"}]}`,
		),
	)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest and directory are compared
	report := manifest_check_directory(&manifest, directory)
	defer report_destroy(&report)

	// Then both the missing entry and the unlisted file are errors
	testing.expect_value(t, report_error_count(&report), 2)
	testing.expect(t, report_has_errors(&report))
}

@(test)
manifest_check_directory_accepts_an_exact_match :: proc(t: ^testing.T) {
	// Given a directory and a manifest that list the same file
	directory, directory_err := os.make_directory_temp(
		"",
		"robi2d_assetlib_manifest_match_*",
		context.temp_allocator,
	)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return
	}
	defer os.remove_all(directory)

	a_path, a_join_err := os.join_path({directory, "a.txt"}, context.temp_allocator)
	if !testing.expect(t, a_join_err == nil, "cannot build a.txt") {
		return
	}
	if !testing.expect(t, os.write_entire_file(a_path, "alpha") == nil, "cannot write a.txt") {
		return
	}

	manifest, parse_err := manifest_parse(
		_manifest_test_bytes(
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text"}]}`,
		),
	)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest and directory are compared
	report := manifest_check_directory(&manifest, directory)
	defer report_destroy(&report)

	// Then there are no errors
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect(t, !report_has_errors(&report))
}

@(test)
manifest_sha256_file_matches_a_known_digest :: proc(t: ^testing.T) {
	// Given a file with a known content
	directory := _manifest_test_temp_directory(t, "robi2d_assetlib_sha256_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path, join_err := os.join_path({directory, "digest.txt"}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the temp path") {
		return
	}
	if !testing.expect(t, os.write_entire_file(path, "abc") == nil, "cannot write the test file") {
		return
	}

	// When the file is hashed
	digest, hash_err := manifest_sha256_file(path)
	if !testing.expect_value(t, hash_err, Manifest_Error.None) {
		return
	}
	defer delete(digest)

	// Then the digest is the SHA-256 of "abc"
	testing.expect_value(
		t,
		digest,
		"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
	)
}

@(test)
manifest_check_directory_accepts_a_matching_sha256 :: proc(t: ^testing.T) {
	// Given a directory whose file content is listed with the matching digest
	directory := _manifest_test_temp_directory(t, "robi2d_assetlib_sha256_match_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	a_path, a_join_err := os.join_path({directory, "a.txt"}, context.temp_allocator)
	if !testing.expect(t, a_join_err == nil, "cannot build a.txt") {
		return
	}
	if !testing.expect(t, os.write_entire_file(a_path, "alpha") == nil, "cannot write a.txt") {
		return
	}

	manifest, parse_err := manifest_parse(
		_manifest_test_bytes(
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text","sha256":"8ed3f6ad685b959ead7022518e1af76cd816f8e8ec7ccdda1ed4018e8f2223f8"}]}`,
		),
	)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest and directory are compared
	report := manifest_check_directory(&manifest, directory)
	defer report_destroy(&report)

	// Then the matching hash has no errors
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
manifest_check_directory_rejects_a_mismatched_sha256 :: proc(t: ^testing.T) {
	// Given a directory whose file content is listed with a different digest
	directory := _manifest_test_temp_directory(t, "robi2d_assetlib_sha256_mismatch_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	a_path, a_join_err := os.join_path({directory, "a.txt"}, context.temp_allocator)
	if !testing.expect(t, a_join_err == nil, "cannot build a.txt") {
		return
	}
	if !testing.expect(t, os.write_entire_file(a_path, "alpha") == nil, "cannot write a.txt") {
		return
	}

	manifest, parse_err := manifest_parse(
		_manifest_test_bytes(
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text","sha256":"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"}]}`,
		),
	)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest and directory are compared
	report := manifest_check_directory(&manifest, directory)
	defer report_destroy(&report)

	// Then the hash mismatch is the only error
	testing.expect_value(t, report_error_count(&report), 1)
	if testing.expect(t, len(report.diagnostics) == 1, "expected one diagnostic") {
		testing.expect_value(t, report.diagnostics[0].field, "sha256")
		testing.expect_value(
			t,
			report.diagnostics[0].message,
			"asset hash does not match the manifest",
		)
	}
}

@(test)
manifest_parse_rejects_bad_input_and_returns_a_zero_manifest :: proc(t: ^testing.T) {
	// Given a set of bad manifest documents
	cases := []struct {
		name:   string,
		source: string,
		want:   Manifest_Error,
	} {
		{"invalid JSON", `{"version":1,`, .Invalid_JSON},
		{"null root", `null`, .Invalid_JSON},
		{
			"missing path",
			`{"version":1,"root":".","palette":"","assets":[{"type":"text"}]}`,
			.Missing_Field,
		},
		{
			"missing type",
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt"}]}`,
			.Missing_Field,
		},
		{
			"empty path",
			`{"version":1,"root":".","palette":"","assets":[{"path":"","type":"text"}]}`,
			.Invalid_Field,
		},
		{
			"non-string path",
			`{"version":1,"root":".","palette":"","assets":[{"path":7,"type":"text"}]}`,
			.Invalid_Field,
		},
		{
			"empty type",
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":""}]}`,
			.Invalid_Field,
		},
		{
			"non-string type",
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":false}]}`,
			.Invalid_Field,
		},
		{
			"non-string sha256",
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text","sha256":4}]}`,
			.Invalid_Field,
		},
	}

	for test_case in cases {
		// When the document is parsed
		manifest, err := manifest_parse(_manifest_test_bytes(test_case.source))

		// Then the call fails and the manifest is zero, so the caller has no
		// owned data to free.
		testing.expectf(t, err == test_case.want, "%s: got %v", test_case.name, err)
		testing.expectf(t, manifest.version == 0, "%s: version is not zero", test_case.name)
		testing.expectf(t, manifest.root == "", "%s: root is not empty", test_case.name)
		testing.expectf(t, manifest.palette == "", "%s: palette is not empty", test_case.name)
		testing.expectf(t, len(manifest.assets) == 0, "%s: assets are not empty", test_case.name)
	}
}

@(test)
manifest_parse_rejects_null_fields :: proc(t: ^testing.T) {
	// Given a manifest document with one top-level field set to null
	cases := []struct {
		name:   string,
		source: string,
		field:  string,
	} {
		{"null version", `{"version":null,"root":".","palette":"","assets":[]}`, "version"},
		{"null root", `{"version":1,"root":null,"palette":"","assets":[]}`, "root"},
		{"null palette", `{"version":1,"root":".","palette":null,"assets":[]}`, "palette"},
		{"null assets", `{"version":1,"root":".","palette":"","assets":null}`, "assets"},
	}

	for test_case in cases {
		// When the document is parsed with a field name output
		field: string
		manifest, err := manifest_parse(
			_manifest_test_bytes(test_case.source),
			error_field = &field,
		)

		// Then the field type is rejected, the field is named, and the manifest
		// is zero so the caller has no owned data to free.
		testing.expectf(t, err == .Invalid_Field, "%s: got %v", test_case.name, err)
		testing.expectf(t, field == test_case.field, "%s: got field %q", test_case.name, field)
		_manifest_test_expect_zero(t, manifest, test_case.name)
	}
}

@(test)
manifest_parse_rejects_wrong_field_types :: proc(t: ^testing.T) {
	// Given a manifest document with one top-level field of the wrong JSON type
	cases := []struct {
		name:   string,
		source: string,
		field:  string,
	} {
		{"string version", `{"version":"1","root":".","palette":"","assets":[]}`, "version"},
		{"fractional version", `{"version":1.5,"root":".","palette":"","assets":[]}`, "version"},
		{"number root", `{"version":1,"root":7,"palette":"","assets":[]}`, "root"},
		{"array root", `{"version":1,"root":[],"palette":"","assets":[]}`, "root"},
		{"number palette", `{"version":1,"root":".","palette":3,"assets":[]}`, "palette"},
		{"object assets", `{"version":1,"root":".","palette":"","assets":{}}`, "assets"},
		{"string assets", `{"version":1,"root":".","palette":"","assets":"a.txt"}`, "assets"},
	}

	for test_case in cases {
		// When the document is parsed with a field name output
		field: string
		manifest, err := manifest_parse(
			_manifest_test_bytes(test_case.source),
			error_field = &field,
		)

		// Then the field type is rejected, the field is named, and the manifest
		// is zero.
		testing.expectf(t, err == .Invalid_Field, "%s: got %v", test_case.name, err)
		testing.expectf(t, field == test_case.field, "%s: got field %q", test_case.name, field)
		_manifest_test_expect_zero(t, manifest, test_case.name)
	}
}

@(test)
manifest_parse_accepts_a_valid_manifest :: proc(t: ^testing.T) {
	// Given a manifest document with every top-level field
	source := `{
		"version": 1,
		"root": "pack",
		"palette": "shared/palette.json",
		"assets": [{"path": "a.txt", "type": "text"}]
	}`

	// When the document is parsed
	field: string
	manifest, err := manifest_parse(_manifest_test_bytes(source), error_field = &field)
	if !testing.expect_value(t, err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// Then every field is read and the error field is empty
	testing.expect_value(t, manifest.version, 1)
	testing.expect_value(t, manifest.root, "pack")
	testing.expect_value(t, manifest.palette, "shared/palette.json")
	testing.expect_value(t, len(manifest.assets), 1)
	testing.expect_value(t, manifest.assets[0].path, "a.txt")
	testing.expect_value(t, field, "")
}

@(test)
manifest_parse_keeps_defaults_for_missing_fields :: proc(t: ^testing.T) {
	// Given a manifest document with only a version, so every optional field is
	// missing
	source := `{"version":1}`

	// When the document is parsed
	manifest, err := manifest_parse(_manifest_test_bytes(source))
	if !testing.expect_value(t, err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// Then the missing fields keep their zero values and assets is empty
	testing.expect_value(t, manifest.version, 1)
	testing.expect_value(t, manifest.root, "")
	testing.expect_value(t, manifest.palette, "")
	testing.expect_value(t, len(manifest.assets), 0)
}

@(test)
manifest_marshals_a_seven_field_asset :: proc(t: ^testing.T) {
	// Given an asset with the same seven-field shape as the example pack's WAV
	// entries
	source := `{
		"version": 1,
		"root": "assets/examples/pack",
		"palette": "shared/palette.json",
		"assets": [
			{
				"path": "shared/sfx/click.wav",
				"type": "wav",
				"sample_rate": 22050,
				"channels": 1,
				"duration": 0.06,
				"tolerance": 0.01,
				"peak": [0.1, 1.0]
			}
		]
	}`
	manifest, parse_err := manifest_parse(_manifest_test_bytes(source))
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest is marshaled and the bytes are parsed again
	data, marshal_err := manifest_marshal(&manifest)
	if !testing.expect_value(t, marshal_err, Manifest_Error.None) {
		return
	}
	defer delete(data)

	loaded, load_err := manifest_parse(data)
	if !testing.expect_value(t, load_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&loaded)

	// Then every field survives the round trip
	testing.expect_value(t, len(loaded.assets), 1)
	testing.expect_value(t, loaded.assets[0].path, "shared/sfx/click.wav")
	testing.expect_value(t, loaded.assets[0].kind, "wav")
	testing.expect_value(t, len(loaded.assets[0].fields), 5)
	testing.expect(t, loaded.assets[0].fields["peak"] != nil, "peak field is missing")
}

@(test)
manifest_marshals_the_example_pack :: proc(t: ^testing.T) {
	// Given the committed example pack
	pack_path, join_err := os.join_path(
		{#directory, "..", "..", "assets", "examples", "pack", "manifest.json"},
		context.temp_allocator,
	)
	if !testing.expect(t, join_err == nil, "cannot build the example pack path") {
		return
	}
	manifest, load_err := manifest_load(pack_path)
	if !testing.expect_value(t, load_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)
	if !testing.expect(t, len(manifest.assets) > 0, "the example pack has no assets") {
		return
	}

	// When the pack is marshaled
	data, marshal_err := manifest_marshal(&manifest)
	if !testing.expect_value(t, marshal_err, Manifest_Error.None) {
		return
	}
	defer delete(data)

	// Then every asset comes back and the asset count is unchanged
	loaded, parse_err := manifest_parse(data)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&loaded)
	testing.expect_value(t, len(loaded.assets), len(manifest.assets))
}

@(test)
manifest_marshal_keeps_reserved_fields_over_caller_fields :: proc(t: ^testing.T) {
	// Given a parsed asset with caller fields that try to replace reserved ones
	source := `{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text","sha256":"abc"}]}`
	manifest, parse_err := manifest_parse(_manifest_test_bytes(source))
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	asset := &manifest.assets[0]
	asset.fields = make(map[string]json.Value, 3)
	asset.fields[strings.clone("path")] = json.String(strings.clone("evil.txt"))
	asset.fields[strings.clone("type")] = json.String(strings.clone("evil"))
	asset.fields[strings.clone("sha256")] = json.String(strings.clone("evil"))

	// When the manifest is marshaled
	data, marshal_err := manifest_marshal(&manifest)
	if !testing.expect_value(t, marshal_err, Manifest_Error.None) {
		return
	}
	defer delete(data)

	loaded, load_err := manifest_parse(data)
	if !testing.expect_value(t, load_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&loaded)

	// Then the required values are unchanged and the caller fields are skipped
	testing.expect_value(t, loaded.assets[0].path, "a.txt")
	testing.expect_value(t, loaded.assets[0].kind, "text")
	testing.expect_value(t, loaded.assets[0].sha256, "abc")
	testing.expect_value(t, len(loaded.assets[0].fields), 0)
}

@(test)
manifest_check_directory_accepts_a_relative_directory :: proc(t: ^testing.T) {
	// Given a temp directory that is passed as a relative path
	directory := _manifest_test_temp_directory(t, "robi2d_assetlib_manifest_relative_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	a_path, a_join_err := os.join_path({directory, "a.txt"}, context.temp_allocator)
	if !testing.expect(t, a_join_err == nil, "cannot build a.txt") {
		return
	}
	if !testing.expect(t, os.write_entire_file(a_path, "alpha") == nil, "cannot write a.txt") {
		return
	}

	manifest, parse_err := manifest_parse(
		_manifest_test_bytes(
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text"}]}`,
		),
	)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	working_directory, working_err := os.get_working_directory(context.temp_allocator)
	if !testing.expect(t, working_err == nil, "cannot read the working directory") {
		return
	}
	relative, relative_err := os.get_relative_path(
		working_directory,
		directory,
		context.temp_allocator,
	)
	if !testing.expect(t, relative_err == nil, "cannot build the relative directory") {
		return
	}

	// When the manifest is compared with the relative directory
	report := manifest_check_directory(&manifest, relative)
	defer report_destroy(&report)

	// Then the match has no errors
	testing.expect_value(t, report_error_count(&report), 0)
}

@(test)
manifest_check_directory_reports_a_duplicate_path :: proc(t: ^testing.T) {
	// Given a directory with one file and a manifest that lists it twice
	directory := _manifest_test_temp_directory(t, "robi2d_assetlib_manifest_duplicate_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)

	a_path, a_join_err := os.join_path({directory, "a.txt"}, context.temp_allocator)
	if !testing.expect(t, a_join_err == nil, "cannot build a.txt") {
		return
	}
	if !testing.expect(t, os.write_entire_file(a_path, "alpha") == nil, "cannot write a.txt") {
		return
	}

	manifest, parse_err := manifest_parse(
		_manifest_test_bytes(
			`{"version":1,"root":".","palette":"","assets":[{"path":"a.txt","type":"text"},{"path":"a.txt","type":"text"}]}`,
		),
	)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest is checked
	report := manifest_check_directory(&manifest, directory)
	defer report_destroy(&report)

	// Then the duplicate is the only error
	testing.expect_value(t, report_error_count(&report), 1)
	if testing.expect(t, len(report.diagnostics) == 1, "expected one diagnostic") {
		testing.expect_value(
			t,
			report.diagnostics[0].message,
			"asset path is listed more than once",
		)
	}
}

@(test)
manifest_check_directory_ignores_only_pack_root_paths :: proc(t: ^testing.T) {
	// Given a root report.json and an unlisted nested file of the same name
	directory := _manifest_test_temp_directory(t, "robi2d_assetlib_manifest_ignored_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	if !testing.expect(
		t,
		os.write_entire_file(_manifest_test_join(t, directory, "report.json"), "{}") == nil,
		"cannot write the root report",
	) {
		return
	}
	nested := _manifest_test_join(t, directory, "nested/report.json")
	if !testing.expect(
		t,
		_asset_build_ensure_dir(_manifest_test_parent(nested)),
		"cannot create the nested directory",
	) {
		return
	}
	if !testing.expect(
		t,
		os.write_entire_file(nested, "{}") == nil,
		"cannot write the nested report",
	) {
		return
	}
	manifest, parse_err := manifest_parse(
		_manifest_test_bytes(`{"version":1,"root":".","palette":"","assets":[]}`),
	)
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the directory is checked with report.json ignored
	report := manifest_check_directory(&manifest, directory, []string{"report.json"})
	defer report_destroy(&report)

	// Then only the nested file is reported
	testing.expect_value(t, report_error_count(&report), 1)
	if testing.expect(t, len(report.diagnostics) == 1, "expected one diagnostic") {
		testing.expect_value(t, report.diagnostics[0].file, "nested/report.json")
	}
}

@(test)
manifest_round_trips_a_soundfont :: proc(t: ^testing.T) {
	// Given a manifest with a soundfont object
	source := `{
		"version": 2,
		"root": "assets/examples/pack",
		"palette": "palette.json",
		"soundfont": {
			"name": "FluidR3_GM.sf2",
			"sha256": "74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0",
			"license": "MIT"
		},
		"assets": []
	}`
	manifest, parse_err := manifest_parse(_manifest_test_bytes(source))
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When the manifest is marshaled and parsed again
	testing.expect_value(t, manifest.soundfont.name, "FluidR3_GM.sf2")
	testing.expect_value(
		t,
		manifest.soundfont.sha256,
		"74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0",
	)
	testing.expect_value(t, manifest.soundfont.license, "MIT")
	data, marshal_err := manifest_marshal(&manifest)
	if !testing.expect_value(t, marshal_err, Manifest_Error.None) {
		return
	}
	defer delete(data)
	loaded, load_err := manifest_parse(data)
	if !testing.expect_value(t, load_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&loaded)

	// Then every soundfont field survives
	testing.expect_value(t, loaded.soundfont.name, "FluidR3_GM.sf2")
	testing.expect_value(t, loaded.soundfont.sha256, manifest.soundfont.sha256)
	testing.expect_value(t, loaded.soundfont.license, "MIT")
}

@(test)
manifest_parse_rejects_a_bad_soundfont :: proc(t: ^testing.T) {
	// Given soundfont objects with missing, malformed, or unknown fields
	cases := []struct {
		name:   string,
		source: string,
		want:   Manifest_Error,
	} {
		{
			"missing name",
			`{"soundfont":{"sha256":"74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"}}`,
			.Missing_Field,
		},
		{
			"empty name",
			`{"soundfont":{"name":"","sha256":"74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"}}`,
			.Invalid_Field,
		},
		{"missing sha256", `{"soundfont":{"name":"FluidR3_GM.sf2"}}`, .Missing_Field},
		{
			"short sha256",
			`{"soundfont":{"name":"FluidR3_GM.sf2","sha256":"74594e8f"}}`,
			.Invalid_Field,
		},
		{
			"uppercase sha256",
			`{"soundfont":{"name":"FluidR3_GM.sf2","sha256":"74594E8F4250680ADF590507A306655A299935343583256F3B722C48A1BC1CB0"}}`,
			.Invalid_Field,
		},
		{
			"non-hex sha256",
			`{"soundfont":{"name":"FluidR3_GM.sf2","sha256":"g4594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"}}`,
			.Invalid_Field,
		},
		{
			"unknown field",
			`{"soundfont":{"name":"FluidR3_GM.sf2","sha256":"74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0","url":"x"}}`,
			.Invalid_Field,
		},
		{
			"non-string license",
			`{"soundfont":{"name":"FluidR3_GM.sf2","sha256":"74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0","license":4}}`,
			.Invalid_Field,
		},
		{"soundfont is not an object", `{"soundfont":"FluidR3_GM.sf2"}`, .Invalid_Field},
	}

	for test_case in cases {
		// When the document is parsed
		field: string
		manifest, err := manifest_parse(
			_manifest_test_bytes(test_case.source),
			error_field = &field,
		)

		// Then the soundfont is rejected and the manifest is zero
		testing.expectf(t, err == test_case.want, "%s: got %v", test_case.name, err)
		testing.expectf(t, field == "soundfont", "%s: got field %q", test_case.name, field)
		_manifest_test_expect_zero(t, manifest, test_case.name)
	}
}

@(test)
manifest_marshal_omits_an_absent_soundfont :: proc(t: ^testing.T) {
	// Given a manifest without a soundfont object
	manifest, parse_err := manifest_parse(_manifest_test_bytes(`{"version":1}`))
	if !testing.expect_value(t, parse_err, Manifest_Error.None) {
		return
	}
	defer manifest_destroy(&manifest)

	// When it is marshaled
	data, marshal_err := manifest_marshal(&manifest)
	if !testing.expect_value(t, marshal_err, Manifest_Error.None) {
		return
	}
	defer delete(data)

	// Then the document has no soundfont key
	testing.expect(
		t,
		!bytes.contains(data, _manifest_test_bytes(`"soundfont"`)),
		"the manifest wrote an empty soundfont object",
	)
}

@(private)
_manifest_test_join :: proc(t: ^testing.T, directory, relative: string) -> string {
	joined, join_err := os.join_path({directory, relative}, context.temp_allocator)
	if !testing.expectf(t, join_err == nil, "cannot build the path for %s", relative) {
		return ""
	}
	return joined
}

@(private)
_manifest_test_parent :: proc(path: string) -> string {
	for index := len(path) - 1; index >= 0; index -= 1 {
		if path[index] == '/' {
			return path[:index]
		}
	}
	return ""
}

@(private)
_manifest_test_temp_directory :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(private)
_manifest_test_asset :: proc(
	manifest: ^Manifest,
	path: string,
) -> (
	asset: ^Manifest_Asset,
	found: bool,
) {
	for &entry in manifest.assets {
		if entry.path == path {
			return &entry, true
		}
	}
	return nil, false
}

@(private)
_manifest_test_expect_zero :: proc(t: ^testing.T, manifest: Manifest, name: string) {
	testing.expectf(t, manifest.version == 0, "%s: version is not zero", name)
	testing.expectf(t, manifest.root == "", "%s: root is not empty", name)
	testing.expectf(t, manifest.palette == "", "%s: palette is not empty", name)
	testing.expectf(t, manifest.soundfont.name == "", "%s: soundfont name is not empty", name)
	testing.expectf(t, manifest.soundfont.sha256 == "", "%s: soundfont sha256 is not empty", name)
	testing.expectf(t, len(manifest.assets) == 0, "%s: assets are not empty", name)
}

@(private)
_manifest_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}
