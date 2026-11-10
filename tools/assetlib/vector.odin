package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strings"

// VECTOR_SCHEMA_VERSION is the version a .vec.json document must declare.
VECTOR_SCHEMA_VERSION :: 1

// VECTOR_MAX_SCALE is the largest style or render scale.
VECTOR_MAX_SCALE :: 4

// VECTOR_MAX_DIMENSION is the largest image side a part may render to.
VECTOR_MAX_DIMENSION :: 4096

// VECTOR_MAX_DEPTH is the deepest group nesting a sheet may use.
VECTOR_MAX_DEPTH :: 32

// Vector_Style_Mode selects how a part is rasterized.
//
// Pixel snaps every visible pixel to a palette color. Smooth keeps the
// anti-aliased colors and alpha the rasterizer produces.
Vector_Style_Mode :: enum {
	Smooth,
	Pixel,
}

// Vector_Style is the sheet drawing style.
//
// scale multiplies the part size and must be 1 to VECTOR_MAX_SCALE. The zero
// scale is not valid; use vector_style_default for the documented defaults.
Vector_Style :: struct {
	mode:  Vector_Style_Mode,
	scale: int,
}

// Vector_Transform is one shape or group transform.
//
// rotate is in degrees. The transform applies scale first, then rotate, then
// translate, which is T * R * S in matrix order. A parsed shape starts from
// vector_transform_identity; the zero value scales everything to zero.
Vector_Transform :: struct {
	translate: Vec2,
	rotate:    f64,
	scale:     Vec2,
}

// Vector_Fill is a resolved fill paint.
//
// kind is Solid, Linear, or Radial. color and color2 hold resolved palette
// colors, so rendering needs no color lookup. from and to are in shape units.
// For Radial, from is the center and radius is the outer radius. A radial fill
// needs a uniform composed transform: the renderer rejects a non-uniform scale
// or shear with .Invalid_Field because it cannot draw an elliptical gradient.
Vector_Fill :: struct {
	kind:   Raster_Fill_Kind,
	color:  RGBA_Pixel,
	color2: RGBA_Pixel,
	from:   Vec2,
	to:     Vec2,
	radius: f64,
}

// Vector_Stroke is a resolved stroke paint.
//
// width is in shape units and must be greater than zero. A parsed stroke
// defaults to width 1, a butt cap, and a miter join.
Vector_Stroke :: struct {
	color: RGBA_Pixel,
	width: f64,
	cap:   Stroke_Cap,
	join:  Stroke_Join,
}

// Vector_Shape_Kind selects which geometry a Vector_Shape holds.
Vector_Shape_Kind :: enum {
	Path,
	Rect,
	Circle,
	Ellipse,
	Polygon,
	Group,
}

// Vector_Shape is one drawable shape or a group of shapes.
//
// kind selects the geometry: path for .Path, rect for .Rect, center and
// radius_x for .Circle, center, radius_x, and radius_y for .Ellipse, points for
// .Polygon, and shapes for .Group. A group draws its children in order and
// has no paint of its own.
//
// opacity applies to both paints. winding selects the fill rule. transform
// applies scale, then rotate, then translate, before the parent group
// transform.
Vector_Shape :: struct {
	kind:       Vector_Shape_Kind,
	path:       Path,
	rect:       Rect,
	center:     Vec2,
	radius_x:   f64,
	radius_y:   f64,
	points:     []Vec2,
	shapes:     []Vector_Shape,
	has_fill:   bool,
	fill:       Vector_Fill,
	has_stroke: bool,
	stroke:     Vector_Stroke,
	opacity:    u8,
	winding:    Winding,
	transform:  Vector_Transform,
}

// Vector_Part is one named image in a sheet.
//
// size is the image size in shape units before the style scale. Each side must
// be finite and no larger than VECTOR_MAX_DIMENSION. pivot is the anchor the
// atlas uses; it does not change the rendered pixels. A part may hold no
// shapes, which renders a transparent image with a warning.
Vector_Part :: struct {
	name:   string,
	size:   Vec2,
	pivot:  Vec2,
	shapes: []Vector_Shape,
}

// Vector_Sheet is one parsed .vec.json document.
//
// output is empty when the sheet has no output path, which means its parts go
// to the atlas later. style holds the declared drawing style and starts from
// vector_style_default; use it to build Vector_Render_Options. Every string and
// slice is owned by the caller and is freed with vector_sheet_destroy, using
// the allocator passed to the parse.
Vector_Sheet :: struct {
	version: int,
	name:    string,
	output:  string,
	style:   Vector_Style,
	parts:   []Vector_Part,
}

// Vector_Error names a recoverable vector parse or render failure.
Vector_Error :: enum {
	None,
	Read_Failed,
	Invalid_JSON,
	Missing_Field,
	Invalid_Field,
	Unsupported_Version,
	Unknown_Shape,
	Invalid_Path,
	Invalid_Color,
	Duplicate_Part,
	Invalid_Output,
	Invalid_Size,
	Invalid_Style,
	Missing_Palette,
	Image_Too_Large,
	Allocation_Failed,
}

// vector_error_string returns a short message for a vector error.
vector_error_string :: proc(err: Vector_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Read_Failed:
		return "vector file read failed"
	case .Invalid_JSON:
		return "vector file is not valid JSON"
	case .Missing_Field:
		return "vector field is missing"
	case .Invalid_Field:
		return "vector field has the wrong type or value"
	case .Unsupported_Version:
		return "unsupported vector schema version"
	case .Unknown_Shape:
		return "unknown shape type"
	case .Invalid_Path:
		return "invalid path data"
	case .Invalid_Color:
		return "invalid or unknown color"
	case .Duplicate_Part:
		return "part name appears more than once"
	case .Invalid_Output:
		return "output path is absolute or leaves the pack root"
	case .Invalid_Size:
		return "part size is not finite, non-negative, or within the dimension limit"
	case .Invalid_Style:
		return "invalid style or render scale"
	case .Missing_Palette:
		return "pixel mode needs a non-empty palette"
	case .Image_Too_Large:
		return "rendered image exceeds the maximum dimension"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown vector error"
}

// vector_style_default returns Smooth mode at scale 1.
vector_style_default :: proc() -> Vector_Style {
	return Vector_Style{mode = .Smooth, scale = 1}
}

// vector_transform_identity returns a transform that keeps a shape unchanged.
vector_transform_identity :: proc() -> Vector_Transform {
	return Vector_Transform{scale = Vec2{1, 1}}
}

// vector_path_is_pack_relative reports whether path stays inside a pack root.
//
// A path is rejected when it is empty, absolute, uses a backslash separator, has
// an empty segment, or has a "." or ".." segment. Both the sheet output and the
// pack atlas paths use this rule.
vector_path_is_pack_relative :: proc(path: string) -> bool {
	if path == "" || os.is_absolute_path(path) {
		return false
	}
	if strings.contains(path, "\\") {
		return false
	}
	segment_start := 0
	for index in 0 ..= len(path) {
		if index < len(path) && path[index] != '/' {
			continue
		}
		segment := path[segment_start:index]
		if segment == "" || segment == "." || segment == ".." {
			return false
		}
		segment_start = index + 1
	}
	return true
}

// vector_load_file reads and parses a .vec.json file.
//
// The report receives errors and warnings for the file. The caller owns the
// sheet and the report and frees them with vector_sheet_destroy and
// report_destroy, using the same allocator.
vector_load_file :: proc(
	path: string,
	palette: ^Palette,
	allocator := context.allocator,
) -> (
	sheet: Vector_Sheet,
	report: Report,
	err: Vector_Error,
) {
	report = report_init(allocator)
	data, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		report_add_error(&report, path, "", "cannot read the vector file")
		return {}, report, .Read_Failed
	}
	defer delete(data, allocator)
	sheet, err = _vector_parse_json_into(data, palette, path, &report, allocator)
	if err != .None {
		return {}, report, err
	}
	return sheet, report, .None
}

// vector_parse_json parses .vec.json bytes.
//
// palette resolves every color string. The caller owns the sheet and the report
// and frees them with vector_sheet_destroy and report_destroy, using the same
// allocator. file names the document in diagnostics.
vector_parse_json :: proc(
	data: []byte,
	palette: ^Palette,
	file: string,
	allocator := context.allocator,
) -> (
	sheet: Vector_Sheet,
	report: Report,
	err: Vector_Error,
) {
	report = report_init(allocator)
	sheet, err = _vector_parse_json_into(data, palette, file, &report, allocator)
	return sheet, report, err
}

// vector_sheet_destroy frees every part, shape, path, point, and string.
//
// Pass the allocator that parsed the sheet.
vector_sheet_destroy :: proc(sheet: ^Vector_Sheet, allocator := context.allocator) {
	if sheet == nil {
		return
	}
	for &part in sheet.parts {
		_vector_part_destroy(&part, allocator)
	}
	delete(sheet.parts, allocator)
	delete(sheet.name, allocator)
	delete(sheet.output, allocator)
	sheet^ = {}
}

// vector_image_has_visible_pixels reports whether any pixel has a non-zero
// alpha.
vector_image_has_visible_pixels :: proc(image: RGBA_Image) -> bool {
	for index := 3; index < len(image.pixels); index += 4 {
		if image.pixels[index] != 0 {
			return true
		}
	}
	return false
}

// Vector_Render_Options controls one part render.
//
// mode and scale must match the sheet style unless the caller overrides them
// on purpose. palette is required in Pixel mode. report, when not nil, receives
// a warning when the part paints no visible pixels.
Vector_Render_Options :: struct {
	mode:    Vector_Style_Mode,
	scale:   int,
	palette: ^Palette,
	report:  ^Report,
}

// vector_part_render draws a part into a new image.
//
// The scaled size is computed in double precision. The output side is
// round(part.size * scale), clamped to at least one pixel. A non-finite scaled
// side or one above VECTOR_MAX_DIMENSION is rejected with .Image_Too_Large.
// Pixel mode renders with one vertical sample, then snaps each pixel to the
// nearest palette color by RGB distance. An alpha below 128 becomes
// transparent; every other pixel takes the palette entry, including its alpha.
// When two palette entries are equally close, the earlier entry wins. Smooth
// mode keeps the rasterized color and alpha. A radial gradient under a
// non-uniform composed transform is rejected with .Invalid_Field. An empty part
// or a fully transparent result is not an error; pass options.report to receive
// a warning. The caller owns the image and frees it with png_write_image_destroy,
// using the same allocator.
vector_part_render :: proc(
	part: Vector_Part,
	options: Vector_Render_Options,
	allocator := context.allocator,
) -> (
	image: RGBA_Image,
	err: Vector_Error,
) {
	if options.scale < 1 || options.scale > VECTOR_MAX_SCALE {
		return {}, .Invalid_Style
	}
	if !_geom_is_finite(part.size.x) ||
	   !_geom_is_finite(part.size.y) ||
	   part.size.x < 0 ||
	   part.size.y < 0 {
		return {}, .Invalid_Size
	}
	if options.mode == .Pixel && (options.palette == nil || len(options.palette.colors) == 0) {
		return {}, .Missing_Palette
	}

	image_scale := f64(options.scale)
	scaled_width := part.size.x * image_scale
	scaled_height := part.size.y * image_scale
	max_side := f64(VECTOR_MAX_DIMENSION)
	if !_geom_is_finite(scaled_width) ||
	   !_geom_is_finite(scaled_height) ||
	   scaled_width > max_side ||
	   scaled_height > max_side {
		return {}, .Image_Too_Large
	}
	width := max(1, int(math.round(scaled_width)))
	height := max(1, int(math.round(scaled_height)))

	render_context := _Vector_Render_Context {
		allocator = allocator,
		report    = options.report,
		part_name = part.name,
	}
	defer _vector_render_destroy(&render_context)

	collect_err := _vector_render_collect(
		&render_context,
		part.shapes,
		geom_identity(),
		image_scale,
	)
	if collect_err != .None {
		return {}, collect_err
	}

	raster_options := Raster_Options{}
	if options.mode == .Pixel {
		raster_options.vertical_samples = 1
	}
	rendered, raster_err := raster_render(
		render_context.shapes[:],
		width,
		height,
		raster_options,
		allocator,
	)
	if raster_err != .None {
		return {}, _vector_raster_error(raster_err)
	}

	if options.mode == .Pixel {
		_vector_snap_to_palette(&rendered, options.palette)
	}
	if options.report != nil && !vector_image_has_visible_pixels(rendered) {
		report_add_warning(
			options.report,
			"",
			"",
			fmt.tprintf("part \"%s\" paints no visible pixels", part.name),
		)
	}
	return rendered, .None
}

@(private)
_Vector_Parser :: struct {
	file:      string,
	palette:   ^Palette,
	report:    ^Report,
	allocator: runtime.Allocator,
	err:       Vector_Error,
	depth:     int,
}

@(private)
_vector_parser_error :: proc(
	parser: ^_Vector_Parser,
	kind: Vector_Error,
	field: string,
	message: string,
	expected := Report_Value{},
	actual := Report_Value{},
) -> bool {
	if parser.err == .None {
		parser.err = kind
	}
	report_add_error(parser.report, parser.file, field, message, expected, actual)
	return false
}

@(private)
_vector_field_index :: proc(prefix: string, index: int) -> string {
	return fmt.aprintf("%s[%d]", prefix, index, allocator = context.temp_allocator)
}

@(private)
_vector_field_member :: proc(prefix, member: string) -> string {
	if prefix == "" {
		return member
	}
	return fmt.aprintf("%s.%s", prefix, member, allocator = context.temp_allocator)
}

@(private)
_vector_check_fields :: proc(
	parser: ^_Vector_Parser,
	record: json.Object,
	field: string,
	allowed: []string,
) -> bool {
	keys, keys_err := make([]string, len(record), context.temp_allocator)
	if keys_err != nil {
		_vector_parser_error(parser, .Allocation_Failed, field, "allocation failed")
		return false
	}
	defer delete(keys, context.temp_allocator)
	index := 0
	for key in record {
		keys[index] = key
		index += 1
	}
	slice.stable_sort_by(keys, proc(left, right: string) -> bool {
		return left < right
	})
	for key in keys {
		known := false
		for name in allowed {
			if key == name {
				known = true
				break
			}
		}
		if !known {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, key),
				fmt.tprintf("unknown field %q", key),
				report_value("a documented field"),
				report_value(key),
			)
			return false
		}
	}
	return true
}

@(private)
_vector_parse_json_into :: proc(
	data: []byte,
	palette: ^Palette,
	file: string,
	report: ^Report,
	allocator: runtime.Allocator,
) -> (
	sheet: Vector_Sheet,
	err: Vector_Error,
) {
	parser := _Vector_Parser {
		file      = file,
		palette   = palette,
		report    = report,
		allocator = allocator,
	}
	parsed: Vector_Sheet
	defer if err != .None {
		vector_sheet_destroy(&parsed, allocator)
	}

	if _vector_is_null_root(data) {
		_vector_parser_error(&parser, .Invalid_JSON, "", "vector document is null")
		err = parser.err
		return {}, err
	}
	fields: map[string]json.Value
	unmarshal_err := json.unmarshal(data, &fields, allocator = allocator)
	defer json.destroy_value(json.Object(fields), allocator)
	if unmarshal_err != nil {
		_vector_parser_error(&parser, .Invalid_JSON, "", "vector document is not valid JSON")
		err = parser.err
		return {}, err
	}
	if !_vector_check_fields(
		&parser,
		json.Object(fields),
		"",
		[]string{"version", "name", "output", "style", "parts"},
	) {
		err = parser.err
		return {}, err
	}

	version_value, version_found := fields["version"]
	if !version_found {
		_vector_parser_error(&parser, .Missing_Field, "version", "vector document needs version")
		err = parser.err
		return {}, err
	}
	version, version_ok := _vector_json_int(version_value)
	if !version_ok {
		_vector_parser_error(&parser, .Invalid_Field, "version", "version must be an integer")
		err = parser.err
		return {}, err
	}
	if version != VECTOR_SCHEMA_VERSION {
		_vector_parser_error(
			&parser,
			.Unsupported_Version,
			"version",
			"unsupported vector schema version",
			report_value(fmt.tprintf("%d", VECTOR_SCHEMA_VERSION)),
			report_value(fmt.tprintf("%d", version)),
		)
		err = parser.err
		return {}, err
	}
	parsed.version = version

	name_value, name_found := fields["name"]
	if !name_found {
		_vector_parser_error(&parser, .Missing_Field, "name", "sheet needs a name")
		err = parser.err
		return {}, err
	}
	name_text, name_ok := _vector_json_string(name_value)
	if !name_ok || name_text == "" {
		_vector_parser_error(
			&parser,
			.Invalid_Field,
			"name",
			"sheet name must be a non-empty string",
		)
		err = parser.err
		return {}, err
	}
	cloned_name, name_clone_err := strings.clone(name_text, allocator)
	if name_clone_err != nil {
		_vector_parser_error(&parser, .Allocation_Failed, "name", "allocation failed")
		err = parser.err
		return {}, err
	}
	parsed.name = cloned_name

	if output_value, output_found := fields["output"]; output_found {
		output_text, output_ok := _vector_json_string(output_value)
		if !output_ok || output_text == "" {
			_vector_parser_error(
				&parser,
				.Invalid_Field,
				"output",
				"output must be a non-empty string",
			)
			err = parser.err
			return {}, err
		}
		if !vector_path_is_pack_relative(output_text) {
			_vector_parser_error(
				&parser,
				.Invalid_Output,
				"output",
				"output path must be relative and stay inside the pack root",
				report_value("a relative path"),
				report_value(output_text),
			)
			err = parser.err
			return {}, err
		}
		cloned_output, output_clone_err := strings.clone(output_text, allocator)
		if output_clone_err != nil {
			_vector_parser_error(&parser, .Allocation_Failed, "output", "allocation failed")
			err = parser.err
			return {}, err
		}
		parsed.output = cloned_output
	}

	parsed.style = vector_style_default()
	if style_value, style_found := fields["style"]; style_found {
		style, style_ok := _vector_parse_style(&parser, style_value, "style")
		if !style_ok {
			err = parser.err
			return {}, err
		}
		parsed.style = style
	}

	parts_value, parts_found := fields["parts"]
	if !parts_found {
		_vector_parser_error(&parser, .Missing_Field, "parts", "sheet needs a parts array")
		err = parser.err
		return {}, err
	}
	parts_array, parts_ok := parts_value.(json.Array)
	if !parts_ok {
		_vector_parser_error(&parser, .Invalid_Field, "parts", "parts must be an array")
		err = parser.err
		return {}, err
	}
	if len(parts_array) == 0 {
		_vector_parser_error(&parser, .Invalid_Field, "parts", "sheet needs at least one part")
		err = parser.err
		return {}, err
	}

	parts, parts_err := make([]Vector_Part, len(parts_array), allocator)
	if parts_err != nil {
		_vector_parser_error(&parser, .Allocation_Failed, "parts", "allocation failed")
		err = parser.err
		return {}, err
	}
	parsed.parts = parts
	part_names, part_names_err := make(map[string]bool, len(parts_array), allocator)
	if part_names_err != nil {
		_vector_parser_error(&parser, .Allocation_Failed, "parts", "allocation failed")
		err = parser.err
		return {}, err
	}
	defer delete(part_names)
	for element, index in parts_array {
		field := _vector_field_index("parts", index)
		part, part_ok := _vector_parse_part(&parser, element, field, allocator)
		if !part_ok {
			err = parser.err
			return {}, err
		}
		if part_names[part.name] {
			_vector_parser_error(
				&parser,
				.Duplicate_Part,
				_vector_field_member(field, "name"),
				fmt.tprintf("part name %q appears more than once in the sheet", part.name),
				report_value("a unique name"),
				report_value(part.name),
			)
			_vector_part_destroy(&part, allocator)
			err = parser.err
			return {}, err
		}
		part_names[part.name] = true
		parsed.parts[index] = part
	}

	sheet = parsed
	return sheet, .None
}

@(private)
_vector_parse_style :: proc(
	parser: ^_Vector_Parser,
	value: json.Value,
	field: string,
) -> (
	style: Vector_Style,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		_vector_parser_error(parser, .Invalid_Field, field, "style must be an object")
		return {}, false
	}
	if !_vector_check_fields(parser, record, field, []string{"mode", "scale"}) {
		return {}, false
	}
	style = vector_style_default()
	if mode_value, mode_found := record["mode"]; mode_found {
		mode_text, mode_ok := _vector_json_string(mode_value)
		if !mode_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "mode"),
				"mode must be a string",
			)
			return {}, false
		}
		switch mode_text {
		case "smooth":
			style.mode = .Smooth
		case "pixel":
			style.mode = .Pixel
		case:
			_vector_parser_error(
				parser,
				.Invalid_Style,
				_vector_field_member(field, "mode"),
				"mode must be smooth or pixel",
				report_value("\"smooth\" or \"pixel\""),
				report_value(mode_text),
			)
			return {}, false
		}
	}
	if scale_value, scale_found := record["scale"]; scale_found {
		scale, scale_ok := _vector_json_int(scale_value)
		if !scale_ok || scale < 1 || scale > VECTOR_MAX_SCALE {
			_vector_parser_error(
				parser,
				.Invalid_Style,
				_vector_field_member(field, "scale"),
				fmt.tprintf("scale must be an integer from 1 to %d", VECTOR_MAX_SCALE),
				report_value(fmt.tprintf("1 to %d", VECTOR_MAX_SCALE)),
			)
			return {}, false
		}
		style.scale = scale
	}
	return style, true
}

@(private)
_vector_parse_part :: proc(
	parser: ^_Vector_Parser,
	value: json.Value,
	field: string,
	allocator: runtime.Allocator,
) -> (
	part: Vector_Part,
	ok: bool,
) {
	parsed: Vector_Part
	defer if !ok {
		_vector_part_destroy(&parsed, allocator)
	}
	record, record_ok := value.(json.Object)
	if !record_ok {
		_vector_parser_error(parser, .Invalid_Field, field, "part must be an object")
		return {}, false
	}
	if !_vector_check_fields(parser, record, field, []string{"name", "size", "pivot", "shapes"}) {
		return {}, false
	}

	name_value, name_found := record["name"]
	if !name_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "name"),
			"part needs a name",
		)
		return {}, false
	}
	name_text, name_ok := _vector_json_string(name_value)
	if !name_ok || name_text == "" {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "name"),
			"part name must be a non-empty string",
		)
		return {}, false
	}
	cloned_name, name_clone_err := strings.clone(name_text, allocator)
	if name_clone_err != nil {
		_vector_parser_error(
			parser,
			.Allocation_Failed,
			_vector_field_member(field, "name"),
			"allocation failed",
		)
		return {}, false
	}
	parsed.name = cloned_name

	size_value, size_found := record["size"]
	if !size_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "size"),
			"part needs a size",
		)
		return {}, false
	}
	size, size_ok := _vector_json_point(size_value)
	if !size_ok ||
	   size.x < 0 ||
	   size.y < 0 ||
	   size.x > f64(VECTOR_MAX_DIMENSION) ||
	   size.y > f64(VECTOR_MAX_DIMENSION) {
		_vector_parser_error(
			parser,
			.Invalid_Size,
			_vector_field_member(field, "size"),
			fmt.tprintf(
				"size must hold two finite non-negative numbers no larger than %d",
				VECTOR_MAX_DIMENSION,
			),
		)
		return {}, false
	}
	parsed.size = size

	if pivot_value, pivot_found := record["pivot"]; pivot_found {
		pivot, pivot_ok := _vector_json_point(pivot_value)
		if !pivot_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "pivot"),
				"pivot must hold two finite numbers",
			)
			return {}, false
		}
		parsed.pivot = pivot
	}

	shapes_value, shapes_found := record["shapes"]
	if !shapes_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "shapes"),
			"part needs a shapes array",
		)
		return {}, false
	}
	shapes, shapes_ok := _vector_parse_shapes(
		parser,
		shapes_value,
		_vector_field_member(field, "shapes"),
		allocator,
	)
	if !shapes_ok {
		return {}, false
	}
	parsed.shapes = shapes
	return parsed, true
}

@(private)
_vector_parse_shapes :: proc(
	parser: ^_Vector_Parser,
	value: json.Value,
	field: string,
	allocator: runtime.Allocator,
) -> (
	shapes: []Vector_Shape,
	ok: bool,
) {
	array, array_ok := value.(json.Array)
	if !array_ok {
		_vector_parser_error(parser, .Invalid_Field, field, "shapes must be an array")
		return nil, false
	}
	result, result_err := make([]Vector_Shape, len(array), allocator)
	if result_err != nil {
		_vector_parser_error(parser, .Allocation_Failed, field, "allocation failed")
		return nil, false
	}
	for element, index in array {
		element_field := _vector_field_index(field, index)
		parsed, parsed_ok := _vector_parse_shape(parser, element, element_field, allocator)
		if !parsed_ok {
			for &done in result[:index] {
				_vector_shape_destroy(&done, allocator)
			}
			delete(result, allocator)
			return nil, false
		}
		result[index] = parsed
	}
	return result, true
}

@(private)
_vector_parse_shape :: proc(
	parser: ^_Vector_Parser,
	value: json.Value,
	field: string,
	allocator: runtime.Allocator,
) -> (
	shape: Vector_Shape,
	ok: bool,
) {
	parsed: Vector_Shape
	defer if !ok {
		_vector_shape_destroy(&parsed, allocator)
	}
	record, record_ok := value.(json.Object)
	if !record_ok {
		_vector_parser_error(parser, .Invalid_Field, field, "shape must be an object")
		return {}, false
	}
	if !_vector_check_fields(
		parser,
		record,
		field,
		[]string {
			"type",
			"d",
			"x",
			"y",
			"w",
			"h",
			"cx",
			"cy",
			"r",
			"rx",
			"ry",
			"points",
			"shapes",
			"fill",
			"stroke",
			"opacity",
			"winding",
			"transform",
		},
	) {
		return {}, false
	}

	type_value, type_found := record["type"]
	if !type_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "type"),
			"shape needs a type",
		)
		return {}, false
	}
	type_text, type_ok := _vector_json_string(type_value)
	if !type_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "type"),
			"shape type must be a string",
		)
		return {}, false
	}

	parsed.opacity = 255
	parsed.winding = .Non_Zero
	parsed.transform = vector_transform_identity()

	switch type_text {
	case "path":
		parsed.kind = .Path
		d_value, d_found := record["d"]
		if !d_found {
			_vector_parser_error(
				parser,
				.Missing_Field,
				_vector_field_member(field, "d"),
				"path shape needs d",
			)
			return {}, false
		}
		d_text, d_ok := _vector_json_string(d_value)
		if !d_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "d"),
				"path d must be a string",
			)
			return {}, false
		}
		info: Path_Error_Info
		parsed_path, path_err := path_parse_svg_with_info(d_text, &info, allocator)
		if path_err != .None {
			message := path_error_string(path_err)
			if info.message != "" {
				message = fmt.tprintf("%s at byte %d", info.message, info.position)
			}
			_vector_parser_error(parser, .Invalid_Path, _vector_field_member(field, "d"), message)
			return {}, false
		}
		parsed.path = parsed_path
	case "rect":
		parsed.kind = .Rect
		x, x_ok := _vector_parse_member_number(parser, record, "x", field)
		if !x_ok {
			return {}, false
		}
		y, y_ok := _vector_parse_member_number(parser, record, "y", field)
		if !y_ok {
			return {}, false
		}
		w, w_ok := _vector_parse_member_number(parser, record, "w", field)
		if !w_ok {
			return {}, false
		}
		h, h_ok := _vector_parse_member_number(parser, record, "h", field)
		if !h_ok {
			return {}, false
		}
		if w < 0 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "w"),
				"rect w must not be negative",
			)
			return {}, false
		}
		if h < 0 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "h"),
				"rect h must not be negative",
			)
			return {}, false
		}
		parsed.rect = Rect {
			x = x,
			y = y,
			w = w,
			h = h,
		}
	case "circle":
		parsed.kind = .Circle
		cx, cx_ok := _vector_parse_member_number(parser, record, "cx", field)
		if !cx_ok {
			return {}, false
		}
		cy, cy_ok := _vector_parse_member_number(parser, record, "cy", field)
		if !cy_ok {
			return {}, false
		}
		r, r_ok := _vector_parse_member_number(parser, record, "r", field)
		if !r_ok {
			return {}, false
		}
		if r < 0 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "r"),
				"circle r must not be negative",
			)
			return {}, false
		}
		parsed.center = Vec2{cx, cy}
		parsed.radius_x = r
		parsed.radius_y = r
	case "ellipse":
		parsed.kind = .Ellipse
		cx, cx_ok := _vector_parse_member_number(parser, record, "cx", field)
		if !cx_ok {
			return {}, false
		}
		cy, cy_ok := _vector_parse_member_number(parser, record, "cy", field)
		if !cy_ok {
			return {}, false
		}
		rx, rx_ok := _vector_parse_member_number(parser, record, "rx", field)
		if !rx_ok {
			return {}, false
		}
		ry, ry_ok := _vector_parse_member_number(parser, record, "ry", field)
		if !ry_ok {
			return {}, false
		}
		if rx < 0 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "rx"),
				"ellipse rx must not be negative",
			)
			return {}, false
		}
		if ry < 0 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "ry"),
				"ellipse ry must not be negative",
			)
			return {}, false
		}
		parsed.center = Vec2{cx, cy}
		parsed.radius_x = rx
		parsed.radius_y = ry
	case "polygon":
		parsed.kind = .Polygon
		points_value, points_found := record["points"]
		if !points_found {
			_vector_parser_error(
				parser,
				.Missing_Field,
				_vector_field_member(field, "points"),
				"polygon needs points",
			)
			return {}, false
		}
		points_array, points_ok := points_value.(json.Array)
		if !points_ok || len(points_array) < 3 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "points"),
				"polygon points must hold at least three [x, y] pairs",
			)
			return {}, false
		}
		points, points_err := make([]Vec2, len(points_array), allocator)
		if points_err != nil {
			_vector_parser_error(
				parser,
				.Allocation_Failed,
				_vector_field_member(field, "points"),
				"allocation failed",
			)
			return {}, false
		}
		parsed.points = points
		for element, index in points_array {
			point, point_ok := _vector_json_point(element)
			if !point_ok {
				_vector_parser_error(
					parser,
					.Invalid_Field,
					_vector_field_index(_vector_field_member(field, "points"), index),
					"polygon point must hold two finite numbers",
				)
				return {}, false
			}
			points[index] = point
		}
	case "group":
		parsed.kind = .Group
		if parser.depth >= VECTOR_MAX_DEPTH {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				field,
				"groups nest deeper than the limit",
			)
			return {}, false
		}
		children_value, children_found := record["shapes"]
		if !children_found {
			_vector_parser_error(
				parser,
				.Missing_Field,
				_vector_field_member(field, "shapes"),
				"group needs a shapes array",
			)
			return {}, false
		}
		parser.depth += 1
		children, children_ok := _vector_parse_shapes(
			parser,
			children_value,
			_vector_field_member(field, "shapes"),
			allocator,
		)
		parser.depth -= 1
		if !children_ok {
			return {}, false
		}
		parsed.shapes = children
	case:
		_vector_parser_error(
			parser,
			.Unknown_Shape,
			_vector_field_member(field, "type"),
			"unknown shape type",
			report_value("\"path\", \"rect\", \"circle\", \"ellipse\", \"polygon\", or \"group\""),
			report_value(type_text),
		)
		return {}, false
	}

	if parsed.kind == .Group {
		for key in ([]string{"fill", "stroke", "opacity", "winding"}) {
			if _, found := record[key]; found {
				_vector_parser_error(
					parser,
					.Invalid_Field,
					_vector_field_member(field, key),
					"a group does not take paint, opacity, or winding",
				)
				return {}, false
			}
		}
	} else {
		if fill_value, fill_found := record["fill"]; fill_found {
			fill, fill_ok := _vector_parse_fill(
				parser,
				fill_value,
				_vector_field_member(field, "fill"),
			)
			if !fill_ok {
				return {}, false
			}
			parsed.has_fill = true
			parsed.fill = fill
		}
		if stroke_value, stroke_found := record["stroke"]; stroke_found {
			stroke, stroke_ok := _vector_parse_stroke(
				parser,
				stroke_value,
				_vector_field_member(field, "stroke"),
			)
			if !stroke_ok {
				return {}, false
			}
			parsed.has_stroke = true
			parsed.stroke = stroke
		}
		if !parsed.has_fill && !parsed.has_stroke {
			_vector_parser_error(parser, .Missing_Field, field, "shape needs a fill or a stroke")
			return {}, false
		}
	}

	if opacity_value, opacity_found := record["opacity"]; opacity_found {
		opacity, opacity_ok := _vector_json_int(opacity_value)
		if !opacity_ok || opacity < 0 || opacity > 255 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "opacity"),
				"opacity must be an integer from 0 to 255",
				report_value("0 to 255"),
			)
			return {}, false
		}
		parsed.opacity = u8(opacity)
	}

	if winding_value, winding_found := record["winding"]; winding_found {
		winding_text, winding_ok := _vector_json_string(winding_value)
		if !winding_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "winding"),
				"winding must be a string",
			)
			return {}, false
		}
		switch winding_text {
		case "nonzero":
			parsed.winding = .Non_Zero
		case "evenodd":
			parsed.winding = .Even_Odd
		case:
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "winding"),
				"winding must be nonzero or evenodd",
				report_value("\"nonzero\" or \"evenodd\""),
				report_value(winding_text),
			)
			return {}, false
		}
	}

	if transform_value, transform_found := record["transform"]; transform_found {
		transform, transform_ok := _vector_parse_transform(
			parser,
			transform_value,
			_vector_field_member(field, "transform"),
		)
		if !transform_ok {
			return {}, false
		}
		parsed.transform = transform
	}

	return parsed, true
}

@(private)
_vector_parse_fill :: proc(
	parser: ^_Vector_Parser,
	value: json.Value,
	field: string,
) -> (
	fill: Vector_Fill,
	ok: bool,
) {
	if color_text, is_string := value.(json.String); is_string {
		color, resolved := palette_resolve(parser.palette, string(color_text))
		if !resolved {
			_vector_parser_error(
				parser,
				.Invalid_Color,
				field,
				"unknown color or palette reference",
				report_value("palette:name, #RRGGBB, or #RRGGBBAA"),
				report_value(string(color_text)),
			)
			return {}, false
		}
		return Vector_Fill{kind = .Solid, color = color}, true
	}

	record, record_ok := value.(json.Object)
	if !record_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			field,
			"fill must be a color string or a gradient object",
		)
		return {}, false
	}
	if !_vector_check_fields(
		parser,
		record,
		field,
		[]string{"type", "color", "color2", "from", "to", "radius"},
	) {
		return {}, false
	}
	type_value, type_found := record["type"]
	if !type_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "type"),
			"gradient fill needs a type",
		)
		return {}, false
	}
	type_text, type_ok := _vector_json_string(type_value)
	if !type_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "type"),
			"gradient type must be a string",
		)
		return {}, false
	}
	switch type_text {
	case "linear":
		fill.kind = .Linear
	case "radial":
		fill.kind = .Radial
	case:
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "type"),
			"gradient type must be linear or radial",
			report_value("\"linear\" or \"radial\""),
			report_value(type_text),
		)
		return {}, false
	}

	color_value, color_found := record["color"]
	if !color_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "color"),
			"gradient needs color",
		)
		return {}, false
	}
	color_text, color_ok := _vector_json_string(color_value)
	if !color_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "color"),
			"gradient color must be a string",
		)
		return {}, false
	}
	color, color_resolved := palette_resolve(parser.palette, color_text)
	if !color_resolved {
		_vector_parser_error(
			parser,
			.Invalid_Color,
			_vector_field_member(field, "color"),
			"unknown color or palette reference",
			report_value("palette:name, #RRGGBB, or #RRGGBBAA"),
			report_value(color_text),
		)
		return {}, false
	}
	fill.color = color

	color2_value, color2_found := record["color2"]
	if !color2_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "color2"),
			"gradient needs color2",
		)
		return {}, false
	}
	color2_text, color2_ok := _vector_json_string(color2_value)
	if !color2_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "color2"),
			"gradient color2 must be a string",
		)
		return {}, false
	}
	color2, color2_resolved := palette_resolve(parser.palette, color2_text)
	if !color2_resolved {
		_vector_parser_error(
			parser,
			.Invalid_Color,
			_vector_field_member(field, "color2"),
			"unknown color or palette reference",
			report_value("palette:name, #RRGGBB, or #RRGGBBAA"),
			report_value(color2_text),
		)
		return {}, false
	}
	fill.color2 = color2

	from_value, from_found := record["from"]
	if !from_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "from"),
			"gradient needs from",
		)
		return {}, false
	}
	from, from_ok := _vector_json_point(from_value)
	if !from_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "from"),
			"gradient from must hold two finite numbers",
		)
		return {}, false
	}
	fill.from = from

	switch fill.kind {
	case .Linear:
		to_value, to_found := record["to"]
		if !to_found {
			_vector_parser_error(
				parser,
				.Missing_Field,
				_vector_field_member(field, "to"),
				"linear gradient needs to",
			)
			return {}, false
		}
		to, to_ok := _vector_json_point(to_value)
		if !to_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "to"),
				"gradient to must hold two finite numbers",
			)
			return {}, false
		}
		fill.to = to
	case .Radial:
		radius_value, radius_found := record["radius"]
		if !radius_found {
			_vector_parser_error(
				parser,
				.Missing_Field,
				_vector_field_member(field, "radius"),
				"radial gradient needs radius",
			)
			return {}, false
		}
		radius, radius_ok := _vector_json_f64(radius_value)
		if !radius_ok || radius <= 0 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "radius"),
				"radial radius must be a finite number greater than zero",
			)
			return {}, false
		}
		fill.radius = radius
	case .Solid:
		return {}, false
	}
	return fill, true
}

@(private)
_vector_parse_stroke :: proc(
	parser: ^_Vector_Parser,
	value: json.Value,
	field: string,
) -> (
	stroke: Vector_Stroke,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		_vector_parser_error(parser, .Invalid_Field, field, "stroke must be an object")
		return {}, false
	}
	if !_vector_check_fields(parser, record, field, []string{"color", "width", "cap", "join"}) {
		return {}, false
	}
	stroke.width = 1
	stroke.cap = .Butt
	stroke.join = .Miter

	color_value, color_found := record["color"]
	if !color_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, "color"),
			"stroke needs color",
		)
		return {}, false
	}
	color_text, color_ok := _vector_json_string(color_value)
	if !color_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, "color"),
			"stroke color must be a string",
		)
		return {}, false
	}
	color, color_resolved := palette_resolve(parser.palette, color_text)
	if !color_resolved {
		_vector_parser_error(
			parser,
			.Invalid_Color,
			_vector_field_member(field, "color"),
			"unknown color or palette reference",
			report_value("palette:name, #RRGGBB, or #RRGGBBAA"),
			report_value(color_text),
		)
		return {}, false
	}
	stroke.color = color

	if width_value, width_found := record["width"]; width_found {
		width, width_ok := _vector_json_f64(width_value)
		if !width_ok || width <= 0 {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "width"),
				"stroke width must be a finite number greater than zero",
			)
			return {}, false
		}
		stroke.width = width
	}

	if cap_value, cap_found := record["cap"]; cap_found {
		cap_text, cap_ok := _vector_json_string(cap_value)
		if !cap_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "cap"),
				"stroke cap must be a string",
			)
			return {}, false
		}
		switch cap_text {
		case "butt":
			stroke.cap = .Butt
		case "round":
			stroke.cap = .Round
		case "square":
			stroke.cap = .Square
		case:
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "cap"),
				"stroke cap must be butt, round, or square",
				report_value("\"butt\", \"round\", or \"square\""),
				report_value(cap_text),
			)
			return {}, false
		}
	}

	if join_value, join_found := record["join"]; join_found {
		join_text, join_ok := _vector_json_string(join_value)
		if !join_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "join"),
				"stroke join must be a string",
			)
			return {}, false
		}
		switch join_text {
		case "miter":
			stroke.join = .Miter
		case "round":
			stroke.join = .Round
		case "bevel":
			stroke.join = .Bevel
		case:
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "join"),
				"stroke join must be miter, round, or bevel",
				report_value("\"miter\", \"round\", or \"bevel\""),
				report_value(join_text),
			)
			return {}, false
		}
	}

	return stroke, true
}

@(private)
_vector_parse_transform :: proc(
	parser: ^_Vector_Parser,
	value: json.Value,
	field: string,
) -> (
	transform: Vector_Transform,
	ok: bool,
) {
	record, record_ok := value.(json.Object)
	if !record_ok {
		_vector_parser_error(parser, .Invalid_Field, field, "transform must be an object")
		return {}, false
	}
	if !_vector_check_fields(parser, record, field, []string{"translate", "rotate", "scale"}) {
		return {}, false
	}
	transform = vector_transform_identity()

	if translate_value, translate_found := record["translate"]; translate_found {
		translate, translate_ok := _vector_json_point(translate_value)
		if !translate_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "translate"),
				"translate must hold two finite numbers",
			)
			return {}, false
		}
		transform.translate = translate
	}

	if rotate_value, rotate_found := record["rotate"]; rotate_found {
		rotate, rotate_ok := _vector_json_f64(rotate_value)
		if !rotate_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "rotate"),
				"rotate must be a finite number of degrees",
			)
			return {}, false
		}
		transform.rotate = rotate
	}

	if scale_value, scale_found := record["scale"]; scale_found {
		scale, scale_ok := _vector_json_point(scale_value)
		if !scale_ok {
			_vector_parser_error(
				parser,
				.Invalid_Field,
				_vector_field_member(field, "scale"),
				"scale must hold two finite numbers",
			)
			return {}, false
		}
		transform.scale = scale
	}

	return transform, true
}

@(private)
_vector_parse_member_number :: proc(
	parser: ^_Vector_Parser,
	record: json.Object,
	member: string,
	field: string,
) -> (
	value: f64,
	ok: bool,
) {
	member_value, member_found := record[member]
	if !member_found {
		_vector_parser_error(
			parser,
			.Missing_Field,
			_vector_field_member(field, member),
			fmt.tprintf("shape needs %s", member),
		)
		return 0, false
	}
	number, number_ok := _vector_json_f64(member_value)
	if !number_ok {
		_vector_parser_error(
			parser,
			.Invalid_Field,
			_vector_field_member(field, member),
			fmt.tprintf("%s must be a finite number", member),
		)
		return 0, false
	}
	return number, true
}

@(private)
_vector_json_f64 :: proc(value: json.Value) -> (result: f64, ok: bool) {
	switch variant in value {
	case json.Integer:
		return f64(variant), true
	case json.Float:
		if !_geom_is_finite(f64(variant)) {
			return 0, false
		}
		return f64(variant), true
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	return 0, false
}

@(private)
_vector_json_int :: proc(value: json.Value) -> (result: int, ok: bool) {
	switch variant in value {
	case json.Integer:
		if variant < i64(min(int)) || variant > i64(max(int)) {
			return 0, false
		}
		return int(variant), true
	case json.Float:
		integral, fraction := math.modf(f64(variant))
		if fraction != 0 || integral < f64(min(int)) || integral > f64(max(int)) {
			return 0, false
		}
		return int(integral), true
	case json.Null, json.Boolean, json.String, json.Array, json.Object:
		return 0, false
	}
	return 0, false
}

@(private)
_vector_json_string :: proc(value: json.Value) -> (result: string, ok: bool) {
	text, text_ok := value.(json.String)
	if !text_ok {
		return "", false
	}
	return string(text), true
}

@(private)
_vector_json_point :: proc(value: json.Value) -> (result: Vec2, ok: bool) {
	array, array_ok := value.(json.Array)
	if !array_ok || len(array) != 2 {
		return {}, false
	}
	x, x_ok := _vector_json_f64(array[0])
	if !x_ok {
		return {}, false
	}
	y, y_ok := _vector_json_f64(array[1])
	if !y_ok {
		return {}, false
	}
	return Vec2{x, y}, true
}

@(private)
_vector_is_null_root :: proc(data: []byte) -> bool {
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

@(private)
_vector_transform_matrix :: proc(transform: Vector_Transform) -> Transform {
	rotation := geom_rotate(transform.rotate * math.PI / 180)
	scaling := geom_scale(transform.scale.x, transform.scale.y)
	translation := geom_translate(transform.translate.x, transform.translate.y)
	return geom_multiply(translation, geom_multiply(rotation, scaling))
}

@(private)
_vector_transform_scale :: proc(transform: Transform) -> f64 {
	determinant := transform.a * transform.d - transform.b * transform.c
	return math.sqrt(math.abs(determinant))
}

// _vector_transform_is_uniform reports whether the linear part maps a circle to
// a circle, up to a small tolerance.
@(private)
_vector_transform_is_uniform :: proc(transform: Transform) -> bool {
	x_scale := math.hypot(transform.a, transform.b)
	y_scale := math.hypot(transform.c, transform.d)
	scale := max(x_scale, y_scale)
	if scale <= 0 {
		return true
	}
	length_tolerance := scale * 1e-9
	dot := transform.a * transform.c + transform.b * transform.d
	dot_tolerance := scale * scale * 1e-9
	return math.abs(x_scale - y_scale) <= length_tolerance && math.abs(dot) <= dot_tolerance
}

@(private)
_vector_path_error :: proc(err: Path_Error) -> Vector_Error {
	switch err {
	case .None:
		return .None
	case .Allocation_Failed:
		return .Allocation_Failed
	case .Unexpected_Character,
	     .Missing_Number,
	     .Invalid_Number,
	     .Missing_Command,
	     .Unknown_Command,
	     .Invalid_Arc,
	     .Invalid_Argument,
	     .Invalid_Tolerance:
		return .Invalid_Field
	}
	return .Invalid_Field
}

@(private)
_vector_raster_fill :: proc(fill: Vector_Fill, transform: Transform, scale: f64) -> Raster_Fill {
	switch fill.kind {
	case .Solid:
		return Raster_Fill{kind = .Solid, color = fill.color}
	case .Linear:
		return Raster_Fill {
			kind = .Linear,
			color = fill.color,
			color2 = fill.color2,
			from = geom_apply(transform, fill.from),
			to = geom_apply(transform, fill.to),
		}
	case .Radial:
		return Raster_Fill {
			kind = .Radial,
			color = fill.color,
			color2 = fill.color2,
			from = geom_apply(transform, fill.from),
			radius = fill.radius * scale,
		}
	}
	return Raster_Fill{kind = .Solid, color = fill.color}
}

@(private)
_Vector_Render_Context :: struct {
	shapes:       [dynamic]Raster_Shape,
	polygon_sets: [dynamic][]Polyline,
	allocator:    runtime.Allocator,
	report:       ^Report,
	part_name:    string,
}

@(private)
_vector_render_destroy :: proc(render_context: ^_Vector_Render_Context) {
	for polygon_set in render_context.polygon_sets {
		_vector_polygon_set_destroy(polygon_set, render_context.allocator)
	}
	delete(render_context.polygon_sets)
	delete(render_context.shapes)
	render_context^ = {}
}

@(private)
_vector_polygon_set_destroy :: proc(polygons: []Polyline, allocator: runtime.Allocator) {
	for polyline in polygons {
		delete(polyline.points, allocator)
	}
	delete(polygons, allocator)
}

@(private)
_vector_render_collect :: proc(
	render_context: ^_Vector_Render_Context,
	shapes: []Vector_Shape,
	parent: Transform,
	image_scale: f64,
) -> Vector_Error {
	scale_transform := geom_scale(image_scale, image_scale)
	tolerance := PATH_DEFAULT_TOLERANCE / image_scale
	for shape in shapes {
		local := _vector_transform_matrix(shape.transform)
		world := geom_multiply(parent, local)
		if shape.kind == .Group {
			group_err := _vector_render_collect(render_context, shape.shapes, world, image_scale)
			if group_err != .None {
				return group_err
			}
			continue
		}

		if shape.has_fill && shape.fill.kind == .Radial && !_vector_transform_is_uniform(world) {
			if render_context.report != nil {
				report_add_error(
					render_context.report,
					"",
					"",
					fmt.tprintf(
						"part %q uses a radial gradient under a non-uniform transform",
						render_context.part_name,
					),
				)
			}
			return .Invalid_Field
		}

		pixel := geom_multiply(scale_transform, world)
		base, base_owned, base_err := _vector_shape_path(shape, render_context.allocator)
		if base_err != .None {
			return base_err
		}
		transformed, transform_err := path_transform(base, pixel, render_context.allocator)
		if base_owned {
			path_destroy(&base, render_context.allocator)
		}
		if transform_err != .None {
			return _vector_path_error(transform_err)
		}
		flattened, flatten_err := path_flatten(transformed, tolerance, render_context.allocator)
		path_destroy(&transformed, render_context.allocator)
		if flatten_err != .None {
			return _vector_path_error(flatten_err)
		}

		if len(flattened) > 0 {
			if _, append_err := append(&render_context.polygon_sets, flattened);
			   append_err != nil {
				_vector_polygon_set_destroy(flattened, render_context.allocator)
				return .Allocation_Failed
			}
		} else {
			delete(flattened, render_context.allocator)
		}

		scale_factor := _vector_transform_scale(world) * image_scale
		if shape.has_fill && shape.opacity > 0 {
			raster_shape := Raster_Shape {
				polygons = flattened,
				fill     = _vector_raster_fill(shape.fill, pixel, scale_factor),
				winding  = shape.winding,
				opacity  = shape.opacity,
			}
			if _, append_err := append(&render_context.shapes, raster_shape); append_err != nil {
				return .Allocation_Failed
			}
		}

		if shape.has_stroke &&
		   shape.opacity > 0 &&
		   scale_factor > 0 &&
		   _geom_is_finite(scale_factor) {
			width := shape.stroke.width * scale_factor
			expanded, stroke_err := stroke_expand(
				flattened,
				width,
				shape.stroke.cap,
				shape.stroke.join,
				render_context.allocator,
			)
			switch stroke_err {
			case .None:
			case .Allocation_Failed:
				return .Allocation_Failed
			case .Invalid_Width, .Unsupported_Cap, .Unsupported_Join:
				return .Invalid_Field
			}
			if len(expanded) > 0 {
				if _, append_err := append(&render_context.polygon_sets, expanded);
				   append_err != nil {
					_vector_polygon_set_destroy(expanded, render_context.allocator)
					return .Allocation_Failed
				}
				stroke_shape := Raster_Shape {
					polygons = expanded,
					fill = Raster_Fill{kind = .Solid, color = shape.stroke.color},
					winding = .Non_Zero,
					opacity = shape.opacity,
				}
				if _, append_err := append(&render_context.shapes, stroke_shape);
				   append_err != nil {
					return .Allocation_Failed
				}
			} else {
				delete(expanded, render_context.allocator)
			}
		}
	}
	return .None
}

@(private)
_vector_shape_path :: proc(
	shape: Vector_Shape,
	allocator: runtime.Allocator,
) -> (
	path: Path,
	owned: bool,
	err: Vector_Error,
) {
	switch shape.kind {
	case .Path:
		return shape.path, false, .None
	case .Rect:
		created, rect_err := path_rect(shape.rect, allocator)
		if rect_err != .None {
			return {}, false, _vector_path_error(rect_err)
		}
		return created, true, .None
	case .Circle:
		if shape.radius_x <= 0 {
			return {}, false, .None
		}
		created, circle_err := path_circle(shape.center, shape.radius_x, allocator)
		if circle_err != .None {
			return {}, false, _vector_path_error(circle_err)
		}
		return created, true, .None
	case .Ellipse:
		if shape.radius_x <= 0 || shape.radius_y <= 0 {
			return {}, false, .None
		}
		created, ellipse_err := path_ellipse(
			shape.center,
			shape.radius_x,
			shape.radius_y,
			allocator,
		)
		if ellipse_err != .None {
			return {}, false, _vector_path_error(ellipse_err)
		}
		return created, true, .None
	case .Polygon:
		created, polygon_err := path_polygon(shape.points, allocator)
		if polygon_err != .None {
			return {}, false, _vector_path_error(polygon_err)
		}
		return created, true, .None
	case .Group:
		return {}, false, .None
	}
	return {}, false, .None
}

// _vector_snap_to_palette replaces each visible pixel with the nearest palette
// entry by RGB distance. A pixel below alpha 128 becomes transparent. The
// palette entry keeps its own alpha. A distance tie keeps the earlier entry.
@(private)
_vector_snap_to_palette :: proc(image: ^RGBA_Image, palette: ^Palette) {
	if image == nil || palette == nil || len(palette.colors) == 0 {
		return
	}
	for y in 0 ..< image.height {
		for x in 0 ..< image.width {
			color, ok := png_write_image_get(image, x, y)
			if !ok {
				continue
			}
			if color[3] < 128 {
				png_write_image_set(image, x, y, RGBA_Pixel{0, 0, 0, 0})
				continue
			}
			best := palette.colors[0].color
			best_distance := _vector_color_distance(color, best)
			for entry in palette.colors[1:] {
				distance := _vector_color_distance(color, entry.color)
				if distance < best_distance {
					best = entry.color
					best_distance = distance
				}
			}
			png_write_image_set(image, x, y, best)
		}
	}
}

@(private)
_vector_color_distance :: proc(first, second: RGBA_Pixel) -> int {
	red := int(first[0]) - int(second[0])
	green := int(first[1]) - int(second[1])
	blue := int(first[2]) - int(second[2])
	return red * red + green * green + blue * blue
}

@(private)
_vector_raster_error :: proc(err: Raster_Error) -> Vector_Error {
	switch err {
	case .None:
		return .None
	case .Invalid_Dimensions:
		return .Invalid_Size
	case .Invalid_Options:
		return .Invalid_Style
	case .Invalid_Shape:
		return .Invalid_Field
	case .Invalid_Fill:
		return .Invalid_Color
	case .Allocation_Failed:
		return .Allocation_Failed
	}
	return .Invalid_Field
}

@(private)
_vector_part_destroy :: proc(part: ^Vector_Part, allocator: runtime.Allocator) {
	if part == nil {
		return
	}
	delete(part.name, allocator)
	_vector_shape_list_destroy(part.shapes, allocator)
	part^ = {}
}

@(private)
_vector_shape_list_destroy :: proc(shapes: []Vector_Shape, allocator: runtime.Allocator) {
	for &shape in shapes {
		_vector_shape_destroy(&shape, allocator)
	}
	delete(shapes, allocator)
}

@(private)
_vector_shape_destroy :: proc(shape: ^Vector_Shape, allocator: runtime.Allocator) {
	if shape == nil {
		return
	}
	path_destroy(&shape.path, allocator)
	delete(shape.points, allocator)
	_vector_shape_list_destroy(shape.shapes, allocator)
	shape^ = {}
}
