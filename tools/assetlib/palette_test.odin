package assetlib

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(private)
_palette_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}

@(private)
_palette_test_temp_directory :: proc(t: ^testing.T, pattern: string) -> string {
	directory, directory_err := os.make_directory_temp("", pattern, context.temp_allocator)
	if !testing.expect(t, directory_err == nil, "cannot create the temp directory") {
		return ""
	}
	return directory
}

@(test)
palette_parse_json_keeps_order_and_exact_colors :: proc(t: ^testing.T) {
	// Given a palette with an opaque and a translucent color
	source := `{
		"name": "test",
		"colors": [
			{"name": "ink", "hex": "#10101C"},
			{"name": "shine", "hex": "#F4F4F880"},
			{"name": "red", "hex": "#C7444A"}
		]
	}`

	// When it is parsed
	palette, err := palette_parse_json(_palette_test_bytes(source))
	if !testing.expect_value(t, err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)

	// Then the file order and every channel are preserved
	testing.expect_value(t, len(palette.colors), 3)
	testing.expect_value(t, palette.colors[0].name, "ink")
	testing.expect_value(t, palette.colors[0].color, RGBA_Pixel{0x10, 0x10, 0x1C, 0xFF})
	testing.expect_value(t, palette.colors[1].name, "shine")
	testing.expect_value(t, palette.colors[1].color, RGBA_Pixel{0xF4, 0xF4, 0xF8, 0x80})
	testing.expect_value(t, palette.colors[2].color, RGBA_Pixel{0xC7, 0x44, 0x4A, 0xFF})
}

@(test)
palette_resolve_reads_names_and_hex_forms :: proc(t: ^testing.T) {
	// Given a palette with one named color
	source := `{"colors": [{"name": "ink", "hex": "#10101C"}]}`
	palette, err := palette_parse_json(_palette_test_bytes(source))
	if !testing.expect_value(t, err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)

	// When each accepted form is resolved
	named, named_ok := palette_resolve(&palette, "palette:ink")
	hex, hex_ok := palette_resolve(&palette, "#112233")
	hex_alpha, hex_alpha_ok := palette_resolve(&palette, "#11223344")

	// Then the channels are exact
	testing.expect(t, named_ok, "palette:ink did not resolve")
	testing.expect_value(t, named, RGBA_Pixel{0x10, 0x10, 0x1C, 0xFF})
	testing.expect(t, hex_ok, "#112233 did not resolve")
	testing.expect_value(t, hex, RGBA_Pixel{0x11, 0x22, 0x33, 0xFF})
	testing.expect(t, hex_alpha_ok, "#11223344 did not resolve")
	testing.expect_value(t, hex_alpha, RGBA_Pixel{0x11, 0x22, 0x33, 0x44})
}

@(test)
palette_resolve_rejects_unknown_forms :: proc(t: ^testing.T) {
	// Given a palette with one color
	source := `{"colors": [{"name": "ink", "hex": "#10101C"}]}`
	palette, err := palette_parse_json(_palette_test_bytes(source))
	if !testing.expect_value(t, err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)

	// When unknown names, bare names, and bad hex are resolved
	_, unknown_name := palette_resolve(&palette, "palette:missing")
	_, bare_name := palette_resolve(&palette, "ink")
	_, empty_name := palette_resolve(&palette, "palette:")
	_, bad_hex := palette_resolve(&palette, "#12345")
	_, nil_palette := palette_resolve(nil, "palette:ink")
	nil_hex, nil_hex_ok := palette_resolve(nil, "#010203")

	// Then only the plain hex form resolves without a palette
	testing.expect(t, !unknown_name, "an unknown palette name resolved")
	testing.expect(t, !bare_name, "a bare name resolved")
	testing.expect(t, !empty_name, "an empty palette name resolved")
	testing.expect(t, !bad_hex, "a short hex string resolved")
	testing.expect(t, !nil_palette, "a palette reference resolved without a palette")
	testing.expect(t, nil_hex_ok, "plain hex needs no palette")
	testing.expect_value(t, nil_hex, RGBA_Pixel{1, 2, 3, 255})
}

@(test)
palette_load_file_reads_a_palette_from_disk :: proc(t: ^testing.T) {
	// Given a palette file in a temp directory
	directory := _palette_test_temp_directory(t, "robi2d_assetlib_palette_load_*")
	if directory == "" {
		return
	}
	defer os.remove_all(directory)
	path, join_err := os.join_path({directory, "palette.json"}, context.temp_allocator)
	if !testing.expect(t, join_err == nil, "cannot build the palette path") {
		return
	}
	write_err := os.write_entire_file(
		path,
		_palette_test_bytes(`{"colors": [{"name": "ink", "hex": "#10101C"}]}`),
	)
	if !testing.expect(t, write_err == nil, "cannot write the palette file") {
		return
	}

	// When it is loaded
	palette, err := palette_load_file(path)
	if !testing.expect_value(t, err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)

	// Then the color is available by name
	color, ok := palette_resolve(&palette, "palette:ink")
	testing.expect(t, ok, "ink did not resolve")
	testing.expect_value(t, color, RGBA_Pixel{0x10, 0x10, 0x1C, 0xFF})
}

@(test)
palette_load_file_reports_a_missing_file :: proc(t: ^testing.T) {
	// Given a path that does not exist
	// When the palette is loaded
	_, err := palette_load_file("/nonexistent/robi2d/palette.json")

	// Then the read failure is reported
	testing.expect_value(t, err, Palette_Error.Read_Failed)
}

@(test)
palette_parse_json_rejects_duplicate_names :: proc(t: ^testing.T) {
	// Given two entries with one name
	source := `{"colors": [
		{"name": "ink", "hex": "#10101C"},
		{"name": "ink", "hex": "#202020"}
	]}`

	// When it is parsed
	_, err := palette_parse_json(_palette_test_bytes(source))

	// Then the duplicate name is rejected
	testing.expect_value(t, err, Palette_Error.Duplicate_Name)
}

@(test)
palette_parse_json_rejects_duplicate_colors :: proc(t: ^testing.T) {
	// Given two names for one color
	source := `{"colors": [
		{"name": "ink", "hex": "#10101C"},
		{"name": "night", "hex": "#10101c"}
	]}`

	// When it is parsed
	_, err := palette_parse_json(_palette_test_bytes(source))

	// Then the duplicate color is rejected
	testing.expect_value(t, err, Palette_Error.Duplicate_Color)
}

@(test)
palette_parse_json_rejects_bad_hex :: proc(t: ^testing.T) {
	// Given hex strings that are not #RRGGBB or #RRGGBBAA
	cases := []string{"#12345", "#1234567", "#GGGGGG", "112233", "#", ""}

	// When each is parsed
	for source in cases {
		document := fmt.tprintf(`{{"colors": [{{"name": "ink", "hex": "%s"}}]}}`, source)
		_, err := palette_parse_json(_palette_test_bytes(document))

		// Then the hex is rejected
		testing.expectf(t, err == Palette_Error.Invalid_Hex, "hex %q gave %v", source, err)
	}
}

@(test)
palette_parse_json_rejects_empty_and_oversized_palettes :: proc(t: ^testing.T) {
	// Given a palette with no colors
	_, empty_err := palette_parse_json(_palette_test_bytes(`{"colors": []}`))

	// Then it is rejected
	testing.expect_value(t, empty_err, Palette_Error.Empty)

	// Given a palette with one color too many
	builder: strings.Builder
	strings.builder_init(&builder)
	defer strings.builder_destroy(&builder)
	fmt.sbprint(&builder, `{"colors": [`)
	for index in 0 ..< PALETTE_MAX_COLORS + 1 {
		if index > 0 {
			fmt.sbprint(&builder, ",")
		}
		fmt.sbprintf(&builder, `{{"name": "c%d", "hex": "#%06X"}}`, index, index + 1)
	}
	fmt.sbprint(&builder, `]}`)

	// When it is parsed
	_, oversized_err := palette_parse_json(_palette_test_bytes(strings.to_string(builder)))

	// Then the size limit is reported
	testing.expect_value(t, oversized_err, Palette_Error.Too_Many_Colors)
}

@(test)
palette_parse_json_accepts_the_maximum_color_count :: proc(t: ^testing.T) {
	// Given a palette with exactly the maximum number of colors
	builder: strings.Builder
	strings.builder_init(&builder)
	defer strings.builder_destroy(&builder)
	fmt.sbprint(&builder, `{"colors": [`)
	for index in 0 ..< PALETTE_MAX_COLORS {
		if index > 0 {
			fmt.sbprint(&builder, ",")
		}
		fmt.sbprintf(&builder, `{{"name": "c%d", "hex": "#%06X"}}`, index, index + 1)
	}
	fmt.sbprint(&builder, `]}`)

	// When it is parsed
	palette, err := palette_parse_json(_palette_test_bytes(strings.to_string(builder)))
	if !testing.expect_value(t, err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)

	// Then every entry is kept
	testing.expect_value(t, len(palette.colors), PALETTE_MAX_COLORS)
}

@(test)
palette_parse_json_reports_the_failing_color_entry :: proc(t: ^testing.T) {
	// Given a palette whose second entry has a bad hex value
	source := `{"colors": [
		{"name": "ink", "hex": "#10101C"},
		{"name": "red", "hex": "#GGGGGG"}
	]}`
	info: Palette_Error_Info

	// When it is parsed
	_, err := palette_parse_json_with_info(_palette_test_bytes(source), &info)

	// Then the error names the second entry
	testing.expect_value(t, err, Palette_Error.Invalid_Hex)
	testing.expect_value(t, info.index, 1)
}

@(test)
palette_parse_json_rejects_invalid_documents :: proc(t: ^testing.T) {
	// Given documents with a bad shape
	cases := []struct {
		source: string,
		want:   Palette_Error,
	} {
		{`null`, Palette_Error.Invalid_JSON},
		{`{"colors": [`, Palette_Error.Invalid_JSON},
		{`{}`, Palette_Error.Missing_Field},
		{`{"colors": 4}`, Palette_Error.Invalid_Field},
		{`{"colors": [4]}`, Palette_Error.Invalid_Field},
		{`{"colors": [{"hex": "#10101C"}]}`, Palette_Error.Missing_Field},
		{`{"colors": [{"name": "", "hex": "#10101C"}]}`, Palette_Error.Invalid_Field},
		{`{"colors": [{"name": "ink"}]}`, Palette_Error.Missing_Field},
		{`{"colors": [{"name": "ink", "hex": 4}]}`, Palette_Error.Invalid_Field},
	}

	// When each is parsed
	for test_case in cases {
		_, err := palette_parse_json(_palette_test_bytes(test_case.source))

		// Then the expected error is reported
		testing.expectf(
			t,
			err == test_case.want,
			"%s gave %v, want %v",
			test_case.source,
			err,
			test_case.want,
		)
	}
}
