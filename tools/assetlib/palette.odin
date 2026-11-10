package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:os"
import "core:strings"

// PALETTE_MAX_COLORS is the largest number of colors one palette may hold.
//
// The limit matches the 16-color look the example art uses and leaves room for
// a few highlight colors.
PALETTE_MAX_COLORS :: 32

// Palette_Color is one named color in a palette file.
Palette_Color :: struct {
	name:  string,
	color: RGBA_Pixel,
}

// Palette is a named color table loaded from a palette.json file.
//
// colors keeps the file order. by_name maps a name to its color for
// palette_resolve. allocator owns the names, the color slice, and the map, so
// palette_destroy can free the palette without another argument. When two
// entries have the same distance to a requested color, the earlier entry in
// file order wins.
Palette :: struct {
	colors:    []Palette_Color,
	by_name:   map[string]RGBA_Pixel,
	allocator: runtime.Allocator,
}

// Palette_Error names a recoverable palette load or parse failure.
Palette_Error :: enum {
	None,
	Read_Failed,
	Invalid_JSON,
	Missing_Field,
	Invalid_Field,
	Invalid_Hex,
	Empty,
	Too_Many_Colors,
	Duplicate_Name,
	Duplicate_Color,
	Allocation_Failed,
}

// palette_error_string returns a short message for a palette error.
palette_error_string :: proc(err: Palette_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Read_Failed:
		return "palette file read failed"
	case .Invalid_JSON:
		return "palette file is not valid JSON"
	case .Missing_Field:
		return "palette field is missing"
	case .Invalid_Field:
		return "palette field has the wrong type or value"
	case .Invalid_Hex:
		return "palette color is not #RRGGBB or #RRGGBBAA"
	case .Empty:
		return "palette has no colors"
	case .Too_Many_Colors:
		return "palette has more than the color limit"
	case .Duplicate_Name:
		return "palette color name appears more than once"
	case .Duplicate_Color:
		return "palette color value appears more than once"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown palette error"
}

// Palette_Error_Info locates a palette failure.
//
// index is the zero-based color entry the error belongs to, or -1 when the
// error is not about one entry.
Palette_Error_Info :: struct {
	index: int,
}

// palette_load_file reads and parses a palette.json file.
//
// The result is zero when err is not .None. Free a successful result with
// palette_destroy.
palette_load_file :: proc(
	path: string,
	allocator := context.allocator,
) -> (
	palette: Palette,
	err: Palette_Error,
) {
	return palette_load_file_with_info(path, nil, allocator)
}

// palette_load_file_with_info reads a palette file and locates an entry error.
//
// info, when not nil, receives the failing color entry index, or -1 for an
// error that is not about one entry.
palette_load_file_with_info :: proc(
	path: string,
	info: ^Palette_Error_Info,
	allocator := context.allocator,
) -> (
	palette: Palette,
	err: Palette_Error,
) {
	data, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		if info != nil {
			info^ = Palette_Error_Info {
				index = -1,
			}
		}
		return {}, .Read_Failed
	}
	defer delete(data, allocator)
	return palette_parse_json_with_info(data, info, allocator)
}

// palette_parse_json parses palette JSON bytes.
//
// The document has a colors array. Each entry needs a non-empty name and a hex
// field that holds #RRGGBB or #RRGGBBAA. Names and colors must be unique, and
// the palette holds at least one and at most PALETTE_MAX_COLORS colors. Unknown
// fields are ignored. The result is zero when err is not .None. Free a
// successful result with palette_destroy.
palette_parse_json :: proc(
	data: []byte,
	allocator := context.allocator,
) -> (
	palette: Palette,
	err: Palette_Error,
) {
	return palette_parse_json_with_info(data, nil, allocator)
}

// palette_parse_json_with_info parses palette bytes and locates an entry error.
//
// info, when not nil, receives the failing color entry index, or -1 for an
// error that is not about one entry.
palette_parse_json_with_info :: proc(
	data: []byte,
	info: ^Palette_Error_Info,
	allocator := context.allocator,
) -> (
	palette: Palette,
	err: Palette_Error,
) {
	if info != nil {
		info^ = Palette_Error_Info {
			index = -1,
		}
	}
	result := Palette {
		allocator = allocator,
	}
	defer if err != .None {
		_palette_free(&result, allocator)
	}

	if _palette_is_null_root(data) {
		err = .Invalid_JSON
		return {}, err
	}

	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		err = .Invalid_JSON
		return {}, err
	}

	colors_value, colors_found := fields["colors"]
	if !colors_found {
		err = .Missing_Field
		return {}, err
	}
	entries, entries_ok := colors_value.(json.Array)
	if !entries_ok {
		err = .Invalid_Field
		return {}, err
	}
	if len(entries) == 0 {
		err = .Empty
		return {}, err
	}
	if len(entries) > PALETTE_MAX_COLORS {
		err = .Too_Many_Colors
		return {}, err
	}

	colors, colors_err := make([]Palette_Color, len(entries), allocator)
	if colors_err != nil {
		err = .Allocation_Failed
		return {}, err
	}
	result.colors = colors
	by_name, map_err := make(map[string]RGBA_Pixel, len(entries), allocator)
	if map_err != nil {
		err = .Allocation_Failed
		return {}, err
	}
	result.by_name = by_name

	seen_colors, seen_colors_err := make(map[RGBA_Pixel]string, len(entries), allocator)
	if seen_colors_err != nil {
		err = .Allocation_Failed
		return {}, err
	}
	defer delete(seen_colors)

	for entry, index in entries {
		if info != nil {
			info.index = index
		}
		record, record_ok := entry.(json.Object)
		if !record_ok {
			err = .Invalid_Field
			return {}, err
		}

		name_value, name_found := record["name"]
		if !name_found {
			err = .Missing_Field
			return {}, err
		}
		name_text, name_ok := name_value.(json.String)
		if !name_ok || name_text == "" {
			err = .Invalid_Field
			return {}, err
		}
		name := string(name_text)
		if _, duplicate := result.by_name[name]; duplicate {
			err = .Duplicate_Name
			return {}, err
		}

		hex_value, hex_found := record["hex"]
		if !hex_found {
			err = .Missing_Field
			return {}, err
		}
		hex_text, hex_ok := hex_value.(json.String)
		if !hex_ok {
			err = .Invalid_Field
			return {}, err
		}
		color, color_ok := _palette_parse_hex(string(hex_text))
		if !color_ok {
			err = .Invalid_Hex
			return {}, err
		}
		if _, duplicate := seen_colors[color]; duplicate {
			err = .Duplicate_Color
			return {}, err
		}
		seen_colors[color] = name

		cloned_name, clone_err := strings.clone(name, allocator)
		if clone_err != nil {
			err = .Allocation_Failed
			return {}, err
		}
		result.colors[index] = Palette_Color {
			name  = cloned_name,
			color = color,
		}
		result.by_name[cloned_name] = color
	}

	palette = result
	return palette, .None
}

// palette_resolve turns a color string into a pixel.
//
// It accepts palette:name, #RRGGBB, and #RRGGBBAA. A palette reference needs a
// palette, and an unknown name returns false. The hex forms need no palette and
// keep their exact channels.
palette_resolve :: proc(palette: ^Palette, value: string) -> (color: RGBA_Pixel, ok: bool) {
	if strings.has_prefix(value, "palette:") {
		if palette == nil {
			return {}, false
		}
		name := value[len("palette:"):]
		if name == "" {
			return {}, false
		}
		found, present := palette.by_name[name]
		if !present {
			return {}, false
		}
		return found, true
	}
	if len(value) > 0 && value[0] == '#' {
		return _palette_parse_hex(value)
	}
	return {}, false
}

// palette_destroy frees every string, the color slice, and the name map.
palette_destroy :: proc(palette: ^Palette) {
	if palette == nil {
		return
	}
	allocator := palette.allocator
	if allocator.procedure == nil {
		allocator = context.allocator
	}
	_palette_free(palette, allocator)
}

@(private)
_palette_free :: proc(palette: ^Palette, allocator: runtime.Allocator) {
	for &entry in palette.colors {
		delete(entry.name, allocator)
		entry = {}
	}
	delete(palette.colors, allocator)
	delete(palette.by_name)
	palette^ = {}
}

// _palette_parse_hex reads #RRGGBB or #RRGGBBAA and keeps the exact channels.
@(private)
_palette_parse_hex :: proc(text: string) -> (color: RGBA_Pixel, ok: bool) {
	if len(text) == 0 || text[0] != '#' {
		return {}, false
	}
	digits := text[1:]
	if len(digits) != 6 && len(digits) != 8 {
		return {}, false
	}
	result := RGBA_Pixel{0, 0, 0, 255}
	for index in 0 ..< len(digits) / 2 {
		high, high_ok := _palette_hex_digit(digits[index * 2])
		low, low_ok := _palette_hex_digit(digits[index * 2 + 1])
		if !high_ok || !low_ok {
			return {}, false
		}
		result[index] = high * 16 + low
	}
	return result, true
}

@(private)
_palette_hex_digit :: proc(character: byte) -> (value: u8, ok: bool) {
	switch {
	case character >= '0' && character <= '9':
		return character - '0', true
	case character >= 'a' && character <= 'f':
		return character - 'a' + 10, true
	case character >= 'A' && character <= 'F':
		return character - 'A' + 10, true
	}
	return 0, false
}

@(private)
_palette_is_null_root :: proc(data: []byte) -> bool {
	for byte in data {
		switch byte {
		case ' ', '\t', '\r', '\n':
			continue
		case:
			return byte == 'n'
		}
	}
	return false
}
