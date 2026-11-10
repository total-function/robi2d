package assetlib

import "core:fmt"
import "core:slice"
import "core:strings"
import "core:testing"

@(private)
_vector_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}

@(private)
_vector_test_palette :: proc(t: ^testing.T) -> Palette {
	source := `{
		"colors": [
			{"name": "ink", "hex": "#10101C"},
			{"name": "black", "hex": "#000000"},
			{"name": "white", "hex": "#FFFFFF"},
			{"name": "red", "hex": "#FF0000"},
			{"name": "blue", "hex": "#0000FF"},
			{"name": "green", "hex": "#00FF00"}
		]
	}`
	palette, err := palette_parse_json(_vector_test_bytes(source))
	if !testing.expect_value(t, err, Palette_Error.None) {
		return {}
	}
	return palette
}

@(private)
_vector_test_source :: proc(shapes: string, extra := "") -> string {
	return fmt.tprintf(
		`{{"version":1,"name":"test"%s,"parts":[{{"name":"p","size":[16,16],"pivot":[8,8],"shapes":[%s]}}]}}`,
		extra,
		shapes,
	)
}

@(private)
_vector_test_parse :: proc(
	t: ^testing.T,
	source: string,
) -> (
	sheet: Vector_Sheet,
	report: Report,
	err: Vector_Error,
) {
	palette := _vector_test_palette(t)
	defer palette_destroy(&palette)
	return vector_parse_json(_vector_test_bytes(source), &palette, "test.vec.json")
}

@(private)
_vector_test_solid :: proc(color: RGBA_Pixel) -> Vector_Fill {
	return Vector_Fill{kind = .Solid, color = color}
}

@(private)
_vector_test_rect_shape :: proc(rect: Rect, color: RGBA_Pixel) -> Vector_Shape {
	return Vector_Shape {
		kind = .Rect,
		rect = rect,
		has_fill = true,
		fill = _vector_test_solid(color),
		opacity = 255,
		winding = .Non_Zero,
		transform = vector_transform_identity(),
	}
}

@(private)
_vector_test_part :: proc(size: Vec2, shapes: []Vector_Shape) -> Vector_Part {
	return Vector_Part {
		name = "p",
		size = size,
		pivot = Vec2{size.x / 2, size.y / 2},
		shapes = shapes,
	}
}

@(private)
_vector_test_color :: proc(t: ^testing.T, image: ^RGBA_Image, x, y: int) -> RGBA_Pixel {
	color, ok := png_write_image_get(image, x, y)
	if !testing.expectf(t, ok, "pixel %d,%d is out of bounds", x, y) {
		return {}
	}
	return color
}

@(test)
vector_parse_reads_every_shape_type :: proc(t: ^testing.T) {
	// Given a sheet with one shape of each type
	source := `{
		"version": 1,
		"name": "shared_ui",
		"parts": [{
			"name": "badge",
			"size": [48, 48],
			"pivot": [24, 24],
			"shapes": [
				{"type": "rect", "x": 1, "y": 2, "w": 3, "h": 4, "fill": "palette:ink"},
				{"type": "circle", "cx": 5, "cy": 6, "r": 7, "fill": "palette:red"},
				{"type": "ellipse", "cx": 8, "cy": 9, "rx": 10, "ry": 11, "fill": "palette:blue"},
				{"type": "polygon", "points": [[0, 0], [4, 0], [4, 4]], "fill": "palette:green"},
				{"type": "path", "d": "M0 0 L4 0 L4 4 Z", "fill": "palette:white"},
				{"type": "group", "shapes": [
					{"type": "rect", "x": 0, "y": 0, "w": 2, "h": 2, "fill": "palette:ink"}
				]}
			]
		}]
	}`

	// When it is parsed
	sheet, report, err := _vector_test_parse(t, source)
	if !testing.expect_value(t, err, Vector_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer vector_sheet_destroy(&sheet)

	// Then every kind and its geometry is stored
	testing.expect_value(t, sheet.version, 1)
	testing.expect_value(t, sheet.name, "shared_ui")
	testing.expect_value(t, len(sheet.parts), 1)
	part := sheet.parts[0]
	testing.expect_value(t, part.name, "badge")
	testing.expect_value(t, part.size, Vec2{48, 48})
	testing.expect_value(t, part.pivot, Vec2{24, 24})
	if !testing.expect_value(t, len(part.shapes), 6) {
		return
	}
	testing.expect_value(t, part.shapes[0].kind, Vector_Shape_Kind.Rect)
	testing.expect_value(t, part.shapes[0].rect, Rect{x = 1, y = 2, w = 3, h = 4})
	testing.expect_value(t, part.shapes[0].fill.color, RGBA_Pixel{0x10, 0x10, 0x1C, 0xFF})
	testing.expect_value(t, part.shapes[1].kind, Vector_Shape_Kind.Circle)
	testing.expect_value(t, part.shapes[1].center, Vec2{5, 6})
	testing.expect_value(t, part.shapes[1].radius_x, f64(7))
	testing.expect_value(t, part.shapes[2].kind, Vector_Shape_Kind.Ellipse)
	testing.expect_value(t, part.shapes[2].radius_x, f64(10))
	testing.expect_value(t, part.shapes[2].radius_y, f64(11))
	testing.expect_value(t, part.shapes[3].kind, Vector_Shape_Kind.Polygon)
	testing.expect_value(t, len(part.shapes[3].points), 3)
	testing.expect_value(t, part.shapes[4].kind, Vector_Shape_Kind.Path)
	testing.expect(t, len(part.shapes[4].path.commands) > 0, "the path has no commands")
	testing.expect_value(t, part.shapes[5].kind, Vector_Shape_Kind.Group)
	testing.expect_value(t, len(part.shapes[5].shapes), 1)
}

@(test)
vector_parse_reads_fill_stroke_and_style :: proc(t: ^testing.T) {
	// Given a shape with a fill, a stroke, and a pixel style
	source := _vector_test_source(
		`{"type": "rect", "x": 0, "y": 0, "w": 4, "h": 4, "fill": "palette:red",
		  "stroke": {"color": "#00FF00", "width": 2, "cap": "round", "join": "bevel"},
		  "opacity": 128, "winding": "evenodd"}`,
		`,"style":{"mode":"pixel","scale":3}`,
	)

	// When it is parsed
	sheet, report, err := _vector_test_parse(t, source)
	if !testing.expect_value(t, err, Vector_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer vector_sheet_destroy(&sheet)

	// Then the paint and style are resolved
	testing.expect_value(t, sheet.style.mode, Vector_Style_Mode.Pixel)
	testing.expect_value(t, sheet.style.scale, 3)
	shape := sheet.parts[0].shapes[0]
	testing.expect(t, shape.has_fill, "the shape has no fill")
	testing.expect_value(t, shape.fill.color, RGBA_Pixel{255, 0, 0, 255})
	testing.expect(t, shape.has_stroke, "the shape has no stroke")
	testing.expect_value(t, shape.stroke.color, RGBA_Pixel{0, 255, 0, 255})
	testing.expect_value(t, shape.stroke.width, f64(2))
	testing.expect_value(t, shape.stroke.cap, Stroke_Cap.Round)
	testing.expect_value(t, shape.stroke.join, Stroke_Join.Bevel)
	testing.expect_value(t, shape.opacity, u8(128))
	testing.expect_value(t, shape.winding, Winding.Even_Odd)
}

@(test)
vector_parse_defaults_to_smooth_scale_one :: proc(t: ^testing.T) {
	// Given a sheet with no style field
	source := _vector_test_source(
		`{"type": "rect", "x": 0, "y": 0, "w": 4, "h": 4, "fill": "palette:red"}`,
	)

	// When it is parsed
	sheet, report, err := _vector_test_parse(t, source)
	if !testing.expect_value(t, err, Vector_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer vector_sheet_destroy(&sheet)

	// Then the documented defaults apply
	testing.expect_value(t, sheet.style.mode, Vector_Style_Mode.Smooth)
	testing.expect_value(t, sheet.style.scale, 1)
	testing.expect_value(t, sheet.output, "")
}

@(test)
vector_parse_reads_gradients :: proc(t: ^testing.T) {
	// Given a linear and a radial gradient fill
	shapes := `[
		{"type": "rect", "x": 0, "y": 0, "w": 4, "h": 4,
		 "fill": {"type": "linear", "color": "palette:black", "color2": "palette:white",
		          "from": [0, 0], "to": [4, 0]}},
		{"type": "circle", "cx": 4, "cy": 4, "r": 4,
		 "fill": {"type": "radial", "color": "palette:red", "color2": "palette:blue",
		          "from": [4, 4], "radius": 3}}
	]`
	source := fmt.tprintf(
		`{{"version":1,"name":"test","parts":[{{"name":"p","size":[16,16],"shapes":%s}}]}}`,
		shapes,
	)

	// When it is parsed
	sheet, report, err := _vector_test_parse(t, source)
	if !testing.expect_value(t, err, Vector_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer vector_sheet_destroy(&sheet)

	// Then both gradient descriptions are kept
	linear := sheet.parts[0].shapes[0].fill
	testing.expect_value(t, linear.kind, Raster_Fill_Kind.Linear)
	testing.expect_value(t, linear.color, RGBA_Pixel{0, 0, 0, 255})
	testing.expect_value(t, linear.color2, RGBA_Pixel{255, 255, 255, 255})
	testing.expect_value(t, linear.from, Vec2{0, 0})
	testing.expect_value(t, linear.to, Vec2{4, 0})

	radial := sheet.parts[0].shapes[1].fill
	testing.expect_value(t, radial.kind, Raster_Fill_Kind.Radial)
	testing.expect_value(t, radial.from, Vec2{4, 4})
	testing.expect_value(t, radial.radius, f64(3))
}

@(test)
vector_parse_keeps_group_transforms :: proc(t: ^testing.T) {
	// Given a group transform with every member
	shapes := `[
		{"type": "group", "transform": {"translate": [10, 20], "rotate": 45, "scale": [2, 3]},
		 "shapes": [{"type": "rect", "x": 0, "y": 0, "w": 2, "h": 2, "fill": "#010203"}]}
	]`
	source := fmt.tprintf(
		`{{"version":1,"name":"test","parts":[{{"name":"p","size":[32,32],"shapes":%s}}]}}`,
		shapes,
	)

	// When it is parsed
	sheet, report, err := _vector_test_parse(t, source)
	if !testing.expect_value(t, err, Vector_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer vector_sheet_destroy(&sheet)

	// Then the group keeps its transform and the child keeps its own
	group := sheet.parts[0].shapes[0]
	testing.expect_value(t, group.transform.translate, Vec2{10, 20})
	testing.expect_value(t, group.transform.rotate, f64(45))
	testing.expect_value(t, group.transform.scale, Vec2{2, 3})
	child := group.shapes[0]
	testing.expect_value(t, child.transform.scale, Vec2{1, 1})
	testing.expect_value(t, child.transform.rotate, f64(0))
}

@(test)
vector_parse_accepts_a_relative_output_path :: proc(t: ^testing.T) {
	// Given a sheet with a nested relative output
	source := _vector_test_source(
		`{"type": "rect", "x": 0, "y": 0, "w": 4, "h": 4, "fill": "palette:red"}`,
		`,"output":"shared/ui.png"`,
	)

	// When it is parsed
	sheet, report, err := _vector_test_parse(t, source)
	if !testing.expect_value(t, err, Vector_Error.None) {
		report_destroy(&report)
		return
	}
	defer report_destroy(&report)
	defer vector_sheet_destroy(&sheet)

	// Then the output is kept as written
	testing.expect_value(t, sheet.output, "shared/ui.png")
}

@(test)
vector_parse_rejects_output_path_traversal :: proc(t: ^testing.T) {
	// Given output paths that are absolute or leave the pack root
	cases := []string{"/shared/ui.png", "../ui.png", "shared/../../ui.png", ""}

	// When each is parsed
	for value in cases {
		source := _vector_test_source(
			`{"type": "rect", "x": 0, "y": 0, "w": 4, "h": 4, "fill": "palette:red"}`,
			fmt.tprintf(`,"output":"%s"`, value),
		)
		_, report, err := _vector_test_parse(t, source)

		// Then the path is rejected and reported
		testing.expectf(
			t,
			err == Vector_Error.Invalid_Output || err == Vector_Error.Invalid_Field,
			"output %q gave %v",
			value,
			err,
		)
		testing.expect(t, report_error_count(&report) > 0, "the bad output was not reported")
		report_destroy(&report)
	}
}

@(test)
vector_parse_rejects_duplicate_part_names :: proc(t: ^testing.T) {
	// Given two parts with one name
	source := `{
		"version": 1,
		"name": "test",
		"parts": [
			{"name": "badge", "size": [4, 4], "shapes": []},
			{"name": "badge", "size": [4, 4], "shapes": []}
		]
	}`

	// When it is parsed
	_, report, err := _vector_test_parse(t, source)
	defer report_destroy(&report)

	// Then the duplicate name is rejected and the diagnostic names the part
	testing.expect_value(t, err, Vector_Error.Duplicate_Part)
	if testing.expect(t, report_error_count(&report) > 0, "the duplicate was not reported") {
		testing.expect(
			t,
			strings.contains(report.diagnostics[0].message, "badge"),
			"the diagnostic does not name the part",
		)
	}
}

@(test)
vector_parse_rejects_unknown_shape_types :: proc(t: ^testing.T) {
	// Given a shape with an unknown type
	source := _vector_test_source(`{"type": "triangle", "fill": "palette:red"}`)

	// When it is parsed
	_, report, err := _vector_test_parse(t, source)
	defer report_destroy(&report)

	// Then the type is rejected
	testing.expect_value(t, err, Vector_Error.Unknown_Shape)
}

@(test)
vector_parse_rejects_bad_palette_references :: proc(t: ^testing.T) {
	// Given fill colors the palette cannot resolve
	cases := []string{"palette:missing", "red", "#12345", ""}

	// When each is parsed
	for value in cases {
		source := _vector_test_source(
			fmt.tprintf(`{{"type":"rect","x":0,"y":0,"w":4,"h":4,"fill":"%s"}}`, value),
		)
		_, report, err := _vector_test_parse(t, source)

		// Then the color is rejected
		testing.expectf(t, err == Vector_Error.Invalid_Color, "color %q gave %v", value, err)
		report_destroy(&report)
	}
}

@(test)
vector_parse_rejects_shapes_without_paint :: proc(t: ^testing.T) {
	// Given a rect with neither a fill nor a stroke
	source := _vector_test_source(`{"type": "rect", "x": 0, "y": 0, "w": 4, "h": 4}`)

	// When it is parsed
	_, report, err := _vector_test_parse(t, source)
	defer report_destroy(&report)

	// Then the missing paint is rejected
	testing.expect_value(t, err, Vector_Error.Missing_Field)
}

@(test)
vector_parse_rejects_negative_sizes :: proc(t: ^testing.T) {
	// Given a negative part size
	negative_part := `{"version":1,"name":"test","parts":[{"name":"p","size":[-4,4],"shapes":[]}]}`
	// When it is parsed
	_, part_report, part_err := _vector_test_parse(t, negative_part)
	// Then it is rejected
	testing.expect_value(t, part_err, Vector_Error.Invalid_Size)
	report_destroy(&part_report)

	// Given a negative rect width
	negative_rect := _vector_test_source(
		`{"type": "rect", "x": 0, "y": 0, "w": -4, "h": 4, "fill": "palette:red"}`,
	)
	// When it is parsed
	_, rect_report, rect_err := _vector_test_parse(t, negative_rect)
	// Then it is rejected
	testing.expect_value(t, rect_err, Vector_Error.Invalid_Field)
	report_destroy(&rect_report)

	// Given a negative circle radius
	negative_circle := _vector_test_source(
		`{"type": "circle", "cx": 4, "cy": 4, "r": -1, "fill": "palette:red"}`,
	)
	// When it is parsed
	_, circle_report, circle_err := _vector_test_parse(t, negative_circle)
	// Then it is rejected
	testing.expect_value(t, circle_err, Vector_Error.Invalid_Field)
	report_destroy(&circle_report)
}

@(test)
vector_parse_rejects_non_finite_numbers :: proc(t: ^testing.T) {
	// Given values that overflow a double
	non_finite_shape := _vector_test_source(
		`{"type": "rect", "x": 1e400, "y": 0, "w": 4, "h": 4, "fill": "palette:red"}`,
	)
	// When the shape is parsed
	_, shape_report, shape_err := _vector_test_parse(t, non_finite_shape)
	// Then the value is rejected
	testing.expect_value(t, shape_err, Vector_Error.Invalid_Field)
	report_destroy(&shape_report)

	// Given a part size that overflows a double
	non_finite_part := `{"version":1,"name":"test","parts":[{"name":"p","size":[1e400,4],"shapes":[]}]}`
	// When it is parsed
	_, part_report, part_err := _vector_test_parse(t, non_finite_part)
	// Then the size is rejected
	testing.expect_value(t, part_err, Vector_Error.Invalid_Size)
	report_destroy(&part_report)
}

@(test)
vector_parse_rejects_sizes_above_the_dimension_limit :: proc(t: ^testing.T) {
	// Given a part size over the limit
	source := fmt.tprintf(
		`{{"version":1,"name":"test","parts":[{{"name":"p","size":[%d,1],"shapes":[]}}]}}`,
		VECTOR_MAX_DIMENSION + 1,
	)

	// When it is parsed
	_, report, err := _vector_test_parse(t, source)
	defer report_destroy(&report)

	// Then the size is rejected
	testing.expect_value(t, err, Vector_Error.Invalid_Size)

	// Given a part size exactly at the limit
	limit := fmt.tprintf(
		`{{"version":1,"name":"test","parts":[{{"name":"p","size":[%d,1],"shapes":[]}}]}}`,
		VECTOR_MAX_DIMENSION,
	)

	// When it is parsed
	limit_sheet, limit_report, limit_err := _vector_test_parse(t, limit)
	defer report_destroy(&limit_report)
	defer vector_sheet_destroy(&limit_sheet)

	// Then the size is accepted
	testing.expect_value(t, limit_err, Vector_Error.None)
}

@(test)
vector_parse_rejects_group_paint_opacity_and_winding :: proc(t: ^testing.T) {
	// Given groups that set fields a group does not support
	cases := []string {
		`{"type": "group", "opacity": 0, "shapes": [{"type": "rect", "x": 0, "y": 0, "w": 2, "h": 2, "fill": "palette:red"}]}`,
		`{"type": "group", "opacity": 128, "shapes": [{"type": "rect", "x": 0, "y": 0, "w": 2, "h": 2, "fill": "palette:red"}]}`,
		`{"type": "group", "winding": "evenodd", "shapes": [{"type": "rect", "x": 0, "y": 0, "w": 2, "h": 2, "fill": "palette:red"}]}`,
		`{"type": "group", "shapes": [{"type": "group", "opacity": 128, "shapes": [{"type": "rect", "x": 0, "y": 0, "w": 2, "h": 2, "fill": "palette:red"}]}]}`,
	}

	// When each is parsed
	for shapes in cases {
		source := _vector_test_source(shapes)
		_, report, err := _vector_test_parse(t, source)

		// Then the group field is rejected with a clear message
		testing.expect_value(t, err, Vector_Error.Invalid_Field)
		if testing.expect(t, report_error_count(&report) > 0, "the group field was not reported") {
			testing.expect(
				t,
				strings.contains(report.diagnostics[0].message, "group"),
				"the diagnostic does not mention a group",
			)
		}
		report_destroy(&report)
	}
}

@(test)
vector_parse_rejects_bad_styles :: proc(t: ^testing.T) {
	// Given styles outside the allowed range
	cases := []string {
		`,"style":{"mode":"blurry"}`,
		`,"style":{"scale":0}`,
		`,"style":{"scale":5}`,
		`,"style":{"scale":1.5}`,
		`,"style":4`,
	}

	// When each is parsed
	for extra in cases {
		source := _vector_test_source(
			`{"type": "rect", "x": 0, "y": 0, "w": 4, "h": 4, "fill": "palette:red"}`,
			extra,
		)
		_, report, err := _vector_test_parse(t, source)

		// Then the style is rejected
		testing.expectf(
			t,
			err == Vector_Error.Invalid_Style || err == Vector_Error.Invalid_Field,
			"style %q gave %v",
			extra,
			err,
		)
		report_destroy(&report)
	}
}

@(test)
vector_parse_rejects_missing_fields :: proc(t: ^testing.T) {
	// Given documents with a required field missing
	cases := []struct {
		source: string,
		want:   Vector_Error,
	} {
		{`null`, Vector_Error.Invalid_JSON},
		{`{"name":"s","parts":[]}`, Vector_Error.Missing_Field},
		{`{"version":1,"parts":[]}`, Vector_Error.Missing_Field},
		{`{"version":2,"name":"s","parts":[]}`, Vector_Error.Unsupported_Version},
		{`{"version":1,"name":"s"}`, Vector_Error.Missing_Field},
		{`{"version":1,"name":"s","parts":[]}`, Vector_Error.Invalid_Field},
		{
			`{"version":1,"name":"s","parts":[{"name":"p","shapes":[]}]}`,
			Vector_Error.Missing_Field,
		},
		{
			`{"version":1,"name":"s","parts":[{"name":"p","size":[4,4]}]}`,
			Vector_Error.Missing_Field,
		},
	}

	// When each is parsed
	for test_case in cases {
		_, report, err := _vector_test_parse(t, test_case.source)

		// Then the expected error is reported
		testing.expectf(
			t,
			err == test_case.want,
			"%s gave %v, want %v",
			test_case.source,
			err,
			test_case.want,
		)
		report_destroy(&report)
	}
}

@(test)
vector_path_is_pack_relative_rejects_escape :: proc(t: ^testing.T) {
	// Given a set of pack paths
	allowed := []string{"ui.png", "shared/ui.png", "a/b/c.json"}
	rejected := []string {
		"",
		".",
		"./ui.png",
		"a/./b.png",
		"/ui.png",
		"../ui.png",
		"shared/../../ui.png",
		"a//b.png",
		"a\\b.png",
	}

	// When each is checked
	for path in allowed {
		testing.expectf(t, vector_path_is_pack_relative(path), "%q was rejected", path)
	}
	for path in rejected {
		testing.expectf(t, !vector_path_is_pack_relative(path), "%q was allowed", path)
	}
}

@(test)
vector_part_render_fills_a_rect :: proc(t: ^testing.T) {
	// Given a four pixel square filled red
	shapes := []Vector_Shape {
		_vector_test_rect_shape(Rect{w = 4, h = 4}, RGBA_Pixel{255, 0, 0, 255}),
	}
	part := _vector_test_part(Vec2{4, 4}, shapes)

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1, palette = nil})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then every pixel is the fill color
	testing.expect_value(t, image.width, 4)
	testing.expect_value(t, image.height, 4)
	testing.expect_value(t, _vector_test_color(t, &image, 2, 2), RGBA_Pixel{255, 0, 0, 255})
}

@(test)
vector_part_render_draws_a_circle :: proc(t: ^testing.T) {
	// Given a circle in a transparent image
	shapes := []Vector_Shape {
		{
			kind = .Circle,
			center = Vec2{8, 8},
			radius_x = 6,
			radius_y = 6,
			has_fill = true,
			fill = _vector_test_solid(RGBA_Pixel{255, 255, 255, 255}),
			opacity = 255,
			transform = vector_transform_identity(),
		},
	}
	part := _vector_test_part(Vec2{16, 16}, shapes)

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the center is filled and the corner is clear
	testing.expect_value(t, _vector_test_color(t, &image, 8, 8), RGBA_Pixel{255, 255, 255, 255})
	testing.expect_value(t, _vector_test_color(t, &image, 0, 0)[3], u8(0))
}

@(test)
vector_part_render_composes_group_transforms :: proc(t: ^testing.T) {
	// Given a group that translates after rotating
	child := _vector_test_rect_shape(Rect{w = 4, h = 2}, RGBA_Pixel{255, 0, 0, 255})
	group := Vector_Shape {
		kind = .Group,
		shapes = []Vector_Shape{child},
		transform = Vector_Transform{translate = Vec2{8, 0}, rotate = 90, scale = Vec2{1, 1}},
	}
	part := _vector_test_part(Vec2{8, 8}, []Vector_Shape{group})

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then scale, rotate, and translate applied in that order put the child at
	// the right edge
	testing.expect_value(t, _vector_test_color(t, &image, 7, 2)[0], u8(255))
	testing.expect_value(t, _vector_test_color(t, &image, 7, 2)[3], u8(255))
	testing.expect_value(t, _vector_test_color(t, &image, 3, 2)[3], u8(0))
}

@(test)
vector_part_render_draws_fill_then_stroke :: proc(t: ^testing.T) {
	// Given a white rect with a wide black stroke
	shape := _vector_test_rect_shape(
		Rect{x = 2, y = 2, w = 4, h = 4},
		RGBA_Pixel{255, 255, 255, 255},
	)
	shape.has_stroke = true
	shape.stroke = Vector_Stroke {
		color = RGBA_Pixel{0, 0, 0, 255},
		width = 2,
		cap   = .Butt,
		join  = .Miter,
	}
	part := _vector_test_part(Vec2{8, 8}, []Vector_Shape{shape})

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the stroke ring is black, the middle is white, and the outside is
	// clear
	testing.expect_value(t, _vector_test_color(t, &image, 1, 4), RGBA_Pixel{0, 0, 0, 255})
	testing.expect_value(t, _vector_test_color(t, &image, 4, 4), RGBA_Pixel{255, 255, 255, 255})
	testing.expect_value(t, _vector_test_color(t, &image, 0, 4)[3], u8(0))
}

@(test)
vector_part_render_maps_a_linear_gradient :: proc(t: ^testing.T) {
	// Given a black-to-white gradient across eight pixels
	shape := _vector_test_rect_shape(Rect{w = 8, h = 1}, RGBA_Pixel{0, 0, 0, 255})
	shape.fill = Vector_Fill {
		kind   = .Linear,
		color  = RGBA_Pixel{0, 0, 0, 255},
		color2 = RGBA_Pixel{255, 255, 255, 255},
		from   = Vec2{0, 0},
		to     = Vec2{8, 0},
	}
	part := _vector_test_part(Vec2{8, 1}, []Vector_Shape{shape})

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the left pixel is dark and the right pixel is light
	left := _vector_test_color(t, &image, 0, 0)
	right := _vector_test_color(t, &image, 7, 0)
	testing.expectf(t, left[0] < 30, "left red is %d", left[0])
	testing.expectf(t, right[0] > 225, "right red is %d", right[0])
	testing.expect_value(t, left[3], u8(255))
	testing.expect_value(t, right[3], u8(255))
}

@(test)
vector_part_render_maps_a_radial_gradient :: proc(t: ^testing.T) {
	// Given a red-to-blue radial gradient in a nine pixel square
	shape := _vector_test_rect_shape(Rect{w = 9, h = 9}, RGBA_Pixel{255, 0, 0, 255})
	shape.fill = Vector_Fill {
		kind   = .Radial,
		color  = RGBA_Pixel{255, 0, 0, 255},
		color2 = RGBA_Pixel{0, 0, 255, 255},
		from   = Vec2{4.5, 4.5},
		radius = 4,
	}
	part := _vector_test_part(Vec2{9, 9}, []Vector_Shape{shape})

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the center is red and the corner is blue
	testing.expect_value(t, _vector_test_color(t, &image, 4, 4), RGBA_Pixel{255, 0, 0, 255})
	testing.expect_value(t, _vector_test_color(t, &image, 0, 0), RGBA_Pixel{0, 0, 255, 255})
}

@(test)
vector_part_render_rejects_a_radial_gradient_under_non_uniform_scale :: proc(t: ^testing.T) {
	// Given a radial gradient shape scaled by two on x and one on y
	shape := _vector_test_rect_shape(Rect{w = 4, h = 4}, RGBA_Pixel{255, 0, 0, 255})
	shape.fill = Vector_Fill {
		kind   = .Radial,
		color  = RGBA_Pixel{255, 0, 0, 255},
		color2 = RGBA_Pixel{0, 0, 255, 255},
		from   = Vec2{2, 2},
		radius = 2,
	}
	shape.transform = Vector_Transform {
		scale = Vec2{2, 1},
	}
	part := _vector_test_part(Vec2{8, 4}, []Vector_Shape{shape})
	report := report_init()
	defer report_destroy(&report)

	// When it is rendered
	_, err := vector_part_render(part, Vector_Render_Options{scale = 1, report = &report})

	// Then the unsupported transform is rejected with a diagnostic
	testing.expect_value(t, err, Vector_Error.Invalid_Field)
	if testing.expect(t, report_error_count(&report) > 0, "the transform was not reported") {
		testing.expect(
			t,
			strings.contains(report.diagnostics[0].message, "radial"),
			"the diagnostic does not mention the radial gradient",
		)
	}
}

@(test)
vector_part_render_pixel_mode_snaps_to_the_palette :: proc(t: ^testing.T) {
	// Given a black-to-white gradient and a two color palette
	palette, palette_err := palette_parse_json(
		_vector_test_bytes(
			`{"colors":[{"name":"black","hex":"#000000"},{"name":"white","hex":"#FFFFFF"}]}`,
		),
	)
	if !testing.expect_value(t, palette_err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)
	shape := _vector_test_rect_shape(Rect{w = 4, h = 1}, RGBA_Pixel{0, 0, 0, 255})
	shape.fill = Vector_Fill {
		kind   = .Linear,
		color  = RGBA_Pixel{0, 0, 0, 255},
		color2 = RGBA_Pixel{255, 255, 255, 255},
		from   = Vec2{0, 0},
		to     = Vec2{4, 0},
	}
	part := _vector_test_part(Vec2{4, 1}, []Vector_Shape{shape})

	// When it is rendered in pixel mode
	image, err := vector_part_render(
		part,
		Vector_Render_Options{mode = .Pixel, scale = 1, palette = &palette},
	)
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then every visible pixel is an opaque palette color
	for x in 0 ..< 4 {
		color := _vector_test_color(t, &image, x, 0)
		testing.expect_value(t, color[3], u8(255))
		testing.expectf(
			t,
			color == RGBA_Pixel{0, 0, 0, 255} || color == RGBA_Pixel{255, 255, 255, 255},
			"pixel %d is %v, not a palette color",
			x,
			color,
		)
	}
	testing.expect_value(t, _vector_test_color(t, &image, 3, 0), RGBA_Pixel{255, 255, 255, 255})
}

@(test)
vector_part_render_pixel_mode_drops_low_alpha :: proc(t: ^testing.T) {
	// Given a shape that covers a quarter of one pixel
	shape := _vector_test_rect_shape(Rect{w = 0.25, h = 1}, RGBA_Pixel{255, 255, 255, 255})
	part := _vector_test_part(Vec2{1, 1}, []Vector_Shape{shape})
	palette, palette_err := palette_parse_json(
		_vector_test_bytes(`{"colors":[{"name":"white","hex":"#FFFFFF"}]}`),
	)
	if !testing.expect_value(t, palette_err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)

	// When it is rendered in pixel mode
	image, err := vector_part_render(
		part,
		Vector_Render_Options{mode = .Pixel, scale = 1, palette = &palette},
	)
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the low alpha pixel is fully transparent
	testing.expect_value(t, _vector_test_color(t, &image, 0, 0)[3], u8(0))
}

@(test)
vector_part_render_pixel_mode_uses_the_alpha_cutoff :: proc(t: ^testing.T) {
	// Given a one pixel white shape and a white palette
	palette, palette_err := palette_parse_json(
		_vector_test_bytes(`{"colors":[{"name":"white","hex":"#FFFFFF"}]}`),
	)
	if !testing.expect_value(t, palette_err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)
	shape := _vector_test_rect_shape(Rect{w = 1, h = 1}, RGBA_Pixel{255, 255, 255, 255})
	part := _vector_test_part(Vec2{1, 1}, []Vector_Shape{shape})

	// When opacity 127 is rendered
	part.shapes[0].opacity = 127
	below, below_err := vector_part_render(
		part,
		Vector_Render_Options{mode = .Pixel, scale = 1, palette = &palette},
	)
	if !testing.expect_value(t, below_err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&below)

	// Then the pixel is transparent
	testing.expect_value(t, _vector_test_color(t, &below, 0, 0)[3], u8(0))

	// When opacity 128 is rendered
	part.shapes[0].opacity = 128
	at_limit, at_limit_err := vector_part_render(
		part,
		Vector_Render_Options{mode = .Pixel, scale = 1, palette = &palette},
	)
	if !testing.expect_value(t, at_limit_err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&at_limit)

	// Then the pixel takes the palette color
	testing.expect_value(t, _vector_test_color(t, &at_limit, 0, 0), RGBA_Pixel{255, 255, 255, 255})
}

@(test)
vector_part_render_pixel_mode_keeps_a_translucent_palette_alpha :: proc(t: ^testing.T) {
	// Given a palette entry that is half transparent
	palette, palette_err := palette_parse_json(
		_vector_test_bytes(`{"colors":[{"name":"red","hex":"#FF000080"}]}`),
	)
	if !testing.expect_value(t, palette_err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)
	shape := _vector_test_rect_shape(Rect{w = 2, h = 2}, RGBA_Pixel{255, 0, 0, 255})
	part := _vector_test_part(Vec2{2, 2}, []Vector_Shape{shape})

	// When it is rendered in pixel mode
	image, err := vector_part_render(
		part,
		Vector_Render_Options{mode = .Pixel, scale = 1, palette = &palette},
	)
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the palette alpha is kept
	testing.expect_value(t, _vector_test_color(t, &image, 0, 0), RGBA_Pixel{255, 0, 0, 128})
}

@(test)
vector_part_render_pixel_mode_breaks_ties_by_palette_order :: proc(t: ^testing.T) {
	// Given red and blue palette entries at equal distance from the fill
	palette, palette_err := palette_parse_json(
		_vector_test_bytes(
			`{"colors":[{"name":"red","hex":"#FF0000"},{"name":"blue","hex":"#0000FF"}]}`,
		),
	)
	if !testing.expect_value(t, palette_err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)
	shape := _vector_test_rect_shape(Rect{w = 2, h = 2}, RGBA_Pixel{128, 0, 128, 255})
	part := _vector_test_part(Vec2{2, 2}, []Vector_Shape{shape})

	// When it is rendered in pixel mode
	image, err := vector_part_render(
		part,
		Vector_Render_Options{mode = .Pixel, scale = 1, palette = &palette},
	)
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the first palette entry wins
	testing.expect_value(t, _vector_test_color(t, &image, 0, 0), RGBA_Pixel{255, 0, 0, 255})
	testing.expect_value(t, _vector_test_color(t, &image, 1, 1), RGBA_Pixel{255, 0, 0, 255})
}

@(test)
vector_part_render_pixel_mode_applies_scale :: proc(t: ^testing.T) {
	// Given a two pixel square rendered at scale two
	shapes := []Vector_Shape {
		_vector_test_rect_shape(Rect{w = 2, h = 2}, RGBA_Pixel{255, 0, 0, 255}),
	}
	part := _vector_test_part(Vec2{2, 2}, shapes)
	palette, palette_err := palette_parse_json(
		_vector_test_bytes(`{"colors":[{"name":"red","hex":"#FF0000"}]}`),
	)
	if !testing.expect_value(t, palette_err, Palette_Error.None) {
		return
	}
	defer palette_destroy(&palette)

	// When it is rendered
	image, err := vector_part_render(
		part,
		Vector_Render_Options{mode = .Pixel, scale = 2, palette = &palette},
	)
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the image is four pixels wide and the corners are filled
	testing.expect_value(t, image.width, 4)
	testing.expect_value(t, image.height, 4)
	testing.expect_value(t, _vector_test_color(t, &image, 0, 0), RGBA_Pixel{255, 0, 0, 255})
	testing.expect_value(t, _vector_test_color(t, &image, 3, 3), RGBA_Pixel{255, 0, 0, 255})
}

@(test)
vector_part_render_smooth_mode_keeps_alpha :: proc(t: ^testing.T) {
	// Given an opaque rect drawn at half opacity
	shape := _vector_test_rect_shape(Rect{w = 2, h = 2}, RGBA_Pixel{255, 0, 0, 255})
	shape.opacity = 128
	part := _vector_test_part(Vec2{2, 2}, []Vector_Shape{shape})

	// When it is rendered in smooth mode
	image, err := vector_part_render(part, Vector_Render_Options{mode = .Smooth, scale = 1})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the rendered alpha is kept instead of being snapped
	color := _vector_test_color(t, &image, 0, 0)
	testing.expect_value(t, color[3], u8(128))
	testing.expect_value(t, color[0], u8(255))
}

@(test)
vector_part_render_warns_on_an_empty_part :: proc(t: ^testing.T) {
	// Given a part with no shapes
	part := _vector_test_part(Vec2{4, 4}, nil)
	report := report_init()
	defer report_destroy(&report)

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1, report = &report})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the render succeeds with a warning and a transparent image
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 1)
	testing.expect(t, !vector_image_has_visible_pixels(image), "the image has visible pixels")
}

@(test)
vector_part_render_is_deterministic :: proc(t: ^testing.T) {
	// Given a circle with a gradient fill
	shape := Vector_Shape {
		kind = .Circle,
		center = Vec2{8, 8},
		radius_x = 6,
		radius_y = 6,
		has_fill = true,
		fill = Vector_Fill {
			kind = .Linear,
			color = RGBA_Pixel{255, 0, 0, 255},
			color2 = RGBA_Pixel{0, 0, 255, 255},
			from = Vec2{2, 8},
			to = Vec2{14, 8},
		},
		opacity = 255,
		transform = vector_transform_identity(),
	}
	part := _vector_test_part(Vec2{16, 16}, []Vector_Shape{shape})

	// When the same part is rendered twice
	first, first_err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, first_err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&first)
	second, second_err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, second_err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&second)

	// Then the pixels match exactly
	testing.expect(t, slice.equal(first.pixels, second.pixels), "pixels differ between renders")
}

@(test)
vector_part_render_rejects_bad_options :: proc(t: ^testing.T) {
	// Given a normal part
	shapes := []Vector_Shape {
		_vector_test_rect_shape(Rect{w = 2, h = 2}, RGBA_Pixel{255, 0, 0, 255}),
	}
	part := _vector_test_part(Vec2{2, 2}, shapes)

	// When the scale is outside the range
	_, low_err := vector_part_render(part, Vector_Render_Options{scale = 0})
	_, high_err := vector_part_render(part, Vector_Render_Options{scale = 5})

	// Then the scale is rejected
	testing.expect_value(t, low_err, Vector_Error.Invalid_Style)
	testing.expect_value(t, high_err, Vector_Error.Invalid_Style)

	// When pixel mode has no palette
	_, palette_err := vector_part_render(part, Vector_Render_Options{mode = .Pixel, scale = 1})

	// Then the missing palette is reported
	testing.expect_value(t, palette_err, Vector_Error.Missing_Palette)
}

@(test)
vector_part_render_limits_the_image_size :: proc(t: ^testing.T) {
	// Given parts whose scaled size exceeds the maximum
	shapes := []Vector_Shape {
		_vector_test_rect_shape(Rect{w = 1, h = 1}, RGBA_Pixel{255, 0, 0, 255}),
	}
	sizes := []f64{f64(VECTOR_MAX_DIMENSION + 1), 1e18, 1e300, 1e308}

	// When each is rendered
	for size in sizes {
		part := _vector_test_part(Vec2{size, 1}, shapes)
		_, err := vector_part_render(part, Vector_Render_Options{scale = 1})

		// Then the size is rejected instead of becoming one pixel
		testing.expectf(t, err == Vector_Error.Image_Too_Large, "size %v gave %v", size, err)
	}

	// Given a part exactly at the maximum
	limit_part := _vector_test_part(Vec2{f64(VECTOR_MAX_DIMENSION), 1}, shapes)

	// When it is rendered
	image, limit_err := vector_part_render(limit_part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, limit_err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the large image is produced
	testing.expect_value(t, image.width, VECTOR_MAX_DIMENSION)
	testing.expect_value(t, image.height, 1)
}

@(test)
vector_part_render_clamps_an_empty_size_to_one_pixel :: proc(t: ^testing.T) {
	// Given a part with a zero size
	part := _vector_test_part(Vec2{0, 0}, nil)

	// When it is rendered
	image, err := vector_part_render(part, Vector_Render_Options{scale = 1})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the image is one pixel square and transparent
	testing.expect_value(t, image.width, 1)
	testing.expect_value(t, image.height, 1)
	testing.expect_value(t, _vector_test_color(t, &image, 0, 0)[3], u8(0))
}

@(test)
vector_part_render_scales_geometry :: proc(t: ^testing.T) {
	// Given a one pixel rect at scale four
	shapes := []Vector_Shape {
		_vector_test_rect_shape(Rect{w = 1, h = 1}, RGBA_Pixel{255, 0, 0, 255}),
	}
	part := _vector_test_part(Vec2{1, 1}, shapes)

	// When it is rendered in smooth mode
	image, err := vector_part_render(part, Vector_Render_Options{scale = 4})
	if !testing.expect_value(t, err, Vector_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// Then the output is four pixels wide and fully covered
	testing.expect_value(t, image.width, 4)
	testing.expect_value(t, image.height, 4)
	testing.expect_value(t, _vector_test_color(t, &image, 3, 3)[3], u8(255))
}

@(test)
vector_parse_rejects_unknown_fields :: proc(t: ^testing.T) {
	// Given a valid sheet with one extra key at each object level
	cases := []struct {
		name:   string,
		source: string,
		field:  string,
	} {
		{
			"sheet",
			`{"version":1,"name":"test","extra":1,"parts":[{"name":"p","size":[16,16],"shapes":[{"type":"rect","x":0,"y":0,"w":8,"h":8,"fill":"palette:ink"}]}]}`,
			"extra",
		},
		{
			"part",
			`{"version":1,"name":"test","parts":[{"name":"p","size":[16,16],"extra":1,"shapes":[{"type":"rect","x":0,"y":0,"w":8,"h":8,"fill":"palette:ink"}]}]}`,
			"parts[0].extra",
		},
		{
			"shape",
			`{"version":1,"name":"test","parts":[{"name":"p","size":[16,16],"shapes":[{"type":"rect","x":0,"y":0,"w":8,"h":8,"fil":1}]}]}`,
			"parts[0].shapes[0].fil",
		},
		{
			"fill",
			`{"version":1,"name":"test","parts":[{"name":"p","size":[16,16],"shapes":[{"type":"rect","x":0,"y":0,"w":8,"h":8,"fill":{"type":"linear","color":"palette:ink","color2":"palette:red","from":[0,0],"to":[8,8],"extra":1}}]}]}`,
			"parts[0].shapes[0].fill.extra",
		},
		{
			"stroke",
			`{"version":1,"name":"test","parts":[{"name":"p","size":[16,16],"shapes":[{"type":"rect","x":0,"y":0,"w":8,"h":8,"stroke":{"color":"palette:ink","extra":1}}]}]}`,
			"parts[0].shapes[0].stroke.extra",
		},
		{
			"transform",
			`{"version":1,"name":"test","parts":[{"name":"p","size":[16,16],"shapes":[{"type":"rect","x":0,"y":0,"w":8,"h":8,"fill":"palette:ink","transform":{"translate":[0,0],"extra":1}}]}]}`,
			"parts[0].shapes[0].transform.extra",
		},
	}

	// When each sheet is parsed
	for test_case in cases {
		_, report, err := _vector_test_parse(t, test_case.source)

		// Then the unknown field is rejected with its full path
		testing.expectf(t, err == Vector_Error.Invalid_Field, "%s gave %v", test_case.name, err)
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
