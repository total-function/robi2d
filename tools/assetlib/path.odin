package assetlib

import "base:runtime"
import "core:math"
import "core:strconv"

// PATH_DEFAULT_TOLERANCE is the flattening tolerance in path units. A smaller
// value makes smoother curves and more points.
PATH_DEFAULT_TOLERANCE :: 0.25

// PATH_MAX_SUBDIVISION limits recursive curve subdivision. It guards against a
// pathological tolerance rather than shaping normal curves.
PATH_MAX_SUBDIVISION :: 20

// PATH_MAX_ARC_SEGMENTS limits sampled arc segments for one arc command.
PATH_MAX_ARC_SEGMENTS :: 4096

// Path_Command_Kind is the operation stored in a Path_Command.
Path_Command_Kind :: enum {
	Move,
	Line,
	Cubic,
	Quad,
	Arc,
	Close,
}

// Path_Command is one SVG path command.
//
// to is the endpoint for every kind except Close. control1 is the single
// quadratic control point or the first cubic control point. control2 is the
// second cubic control point. The arc fields hold the SVG endpoint-arc
// parameters: radius_x, radius_y, rotation_degrees, large_arc, and sweep.
// Close ignores to and the control points.
Path_Command :: struct {
	kind:             Path_Command_Kind,
	to:               Vec2,
	control1:         Vec2,
	control2:         Vec2,
	radius_x:         f64,
	radius_y:         f64,
	rotation_degrees: f64,
	large_arc:        bool,
	sweep:            bool,
}

// Path is a parsed SVG path.
//
// commands is owned by the caller and is freed with delete(commands, allocator)
// or path_destroy.
Path :: struct {
	commands: []Path_Command,
}

// Path_Error names a recoverable path parse, flatten, or transform failure.
Path_Error :: enum {
	None,
	Unexpected_Character,
	Missing_Number,
	Invalid_Number,
	Missing_Command,
	Unknown_Command,
	Invalid_Arc,
	Invalid_Argument,
	Invalid_Tolerance,
	Allocation_Failed,
}

// Path_Error_Info describes where a parse error happened.
//
// position is a zero-based byte offset into the input text. message is a short
// static description of the problem. A successful parse sets both to zero.
Path_Error_Info :: struct {
	position: int,
	message:  string,
}

// path_error_string returns a short message for a path error.
path_error_string :: proc(err: Path_Error) -> string {
	switch err {
	case .None:
		return "none"
	case .Unexpected_Character:
		return "unexpected character in path data"
	case .Missing_Number:
		return "path command is missing a number"
	case .Invalid_Number:
		return "malformed number in path data"
	case .Missing_Command:
		return "path data does not start with a moveto command"
	case .Unknown_Command:
		return "unknown path command"
	case .Invalid_Arc:
		return "malformed elliptical arc command"
	case .Invalid_Argument:
		return "invalid path argument"
	case .Invalid_Tolerance:
		return "flattening tolerance must be finite and greater than zero"
	case .Allocation_Failed:
		return "allocation failed"
	}
	return "unknown path error"
}

// path_parse_svg parses SVG path data.
//
// It accepts absolute and relative M, L, H, V, C, S, Q, T, A, and Z commands and
// repeated coordinate sets after one command letter. The caller owns the result
// and frees it with path_destroy, using the same allocator. An empty input is a
// valid empty path. The result is zero when err is not .None.
path_parse_svg :: proc(
	text: string,
	allocator := context.allocator,
) -> (
	path: Path,
	err: Path_Error,
) {
	return path_parse_svg_with_info(text, nil, allocator)
}

// path_parse_svg_with_info parses SVG path data and reports an error position.
//
// info, when not nil, receives the byte offset and a short message on failure.
// The caller owns the result and frees it with path_destroy, using the same
// allocator.
path_parse_svg_with_info :: proc(
	text: string,
	info: ^Path_Error_Info,
	allocator := context.allocator,
) -> (
	path: Path,
	err: Path_Error,
) {
	if info != nil {
		info^ = {}
	}
	parser := _Path_Parser {
		text = text,
	}
	commands, alloc_err := make([dynamic]Path_Command, 0, 32, allocator)
	if alloc_err != nil {
		return {}, .Allocation_Failed
	}
	parser.commands = commands

	if !_path_parse_commands(&parser) {
		delete(parser.commands)
		if info != nil {
			info^ = Path_Error_Info {
				position = parser.error_position,
				message  = parser.error_message,
			}
		}
		return {}, parser.error
	}

	result, result_err := make([]Path_Command, len(parser.commands), allocator)
	if result_err != nil {
		delete(parser.commands)
		return {}, .Allocation_Failed
	}
	copy(result, parser.commands[:])
	delete(parser.commands)
	return Path{commands = result}, .None
}

// path_destroy frees the command buffer of a path.
path_destroy :: proc(path: ^Path, allocator := context.allocator) {
	if path == nil {
		return
	}
	delete(path.commands, allocator)
	path^ = {}
}

// path_flatten converts a path to polylines with no curve commands.
//
// tolerance is the maximum distance between a curve and its flattened line, in
// path units. It must be finite and greater than zero. The caller owns the
// result and frees every point buffer with path_polylines_destroy, using the
// same allocator. Each subpath becomes one polyline.
path_flatten :: proc(
	path: Path,
	tolerance := PATH_DEFAULT_TOLERANCE,
	allocator := context.allocator,
) -> (
	polylines: []Polyline,
	err: Path_Error,
) {
	if !_geom_is_finite(tolerance) || tolerance <= 0 {
		return nil, .Invalid_Tolerance
	}
	flattener := _Path_Flattener {
		tolerance = tolerance,
		allocator = allocator,
	}
	points, points_err := make([dynamic]Vec2, 0, 64, allocator)
	if points_err != nil {
		return nil, .Allocation_Failed
	}
	flattener.points = points
	polylines_dynamic, polylines_err := make([dynamic]Polyline, 0, 8, allocator)
	if polylines_err != nil {
		delete(flattener.points)
		return nil, .Allocation_Failed
	}
	flattener.polylines = polylines_dynamic

	ok := true
	for command in path.commands {
		switch command.kind {
		case .Move:
			ok = _path_flatten_move(&flattener, command.to)
		case .Line:
			ok = _path_flatten_line(&flattener, command.to)
		case .Cubic:
			ok = _path_flatten_cubic_command(&flattener, command)
		case .Quad:
			ok = _path_flatten_quad_command(&flattener, command)
		case .Arc:
			ok = _path_flatten_arc(&flattener, command)
		case .Close:
			ok = _path_flatten_close(&flattener)
		}
		if !ok {
			break
		}
	}
	if ok {
		ok = _path_flattener_finish(&flattener, false)
	}
	if !ok {
		result_err := flattener.error
		_path_flattener_destroy(&flattener)
		if result_err == .None {
			result_err = .Allocation_Failed
		}
		return nil, result_err
	}

	result, result_err := make([]Polyline, len(flattener.polylines), allocator)
	if result_err != nil {
		_path_flattener_destroy(&flattener)
		return nil, .Allocation_Failed
	}
	copy(result, flattener.polylines[:])
	delete(flattener.polylines)
	delete(flattener.points)
	return result, .None
}

// path_polylines_destroy frees every polyline and its points.
//
// Pass the allocator that path_flatten used.
path_polylines_destroy :: proc(polylines: []Polyline, allocator := context.allocator) {
	for polyline, index in polylines {
		delete(polyline.points, allocator)
		polylines[index] = {}
	}
	delete(polylines, allocator)
}

// path_transform applies an affine transform to every command.
//
// Arc commands become cubic commands so the result is exact for any affine
// transform. The caller owns the result and frees it with path_destroy, using
// the same allocator.
path_transform :: proc(
	path: Path,
	transform: Transform,
	allocator := context.allocator,
) -> (
	transformed: Path,
	err: Path_Error,
) {
	if !_path_transform_is_finite(transform) {
		return {}, .Invalid_Argument
	}
	output, output_err := make([dynamic]Path_Command, 0, len(path.commands), allocator)
	if output_err != nil {
		return {}, .Allocation_Failed
	}
	current := Vec2{}
	transformed_current := Vec2{}
	ok := true
	for command in path.commands {
		switch command.kind {
		case .Arc:
			ok = _path_append_transformed_arc_cubics(&output, current, command, transform)
			if ok {
				current = command.to
				transformed_current = geom_apply(transform, command.to)
			}
		case .Move, .Line, .Cubic, .Quad, .Close:
			appended := command
			appended.to = geom_apply(transform, command.to)
			if command.kind == .Cubic || command.kind == .Quad {
				appended.control1 = geom_apply(transform, command.control1)
			}
			if command.kind == .Cubic {
				appended.control2 = geom_apply(transform, command.control2)
			}
			if command.kind == .Line && appended.to == transformed_current {
				current = command.to
				continue
			}
			if _, append_err := append(&output, appended); append_err != nil {
				ok = false
				break
			}
			current = command.to
			transformed_current = appended.to
		}
		if !ok {
			break
		}
	}
	if !ok {
		delete(output)
		return {}, .Allocation_Failed
	}
	result, result_err := make([]Path_Command, len(output), allocator)
	if result_err != nil {
		delete(output)
		return {}, .Allocation_Failed
	}
	copy(result, output[:])
	delete(output)
	return Path{commands = result}, .None
}

// path_rect builds a closed rectangle path.
//
// rect.w and rect.h must not be negative. The caller owns the result and frees
// it with path_destroy.
path_rect :: proc(rect: Rect, allocator := context.allocator) -> (path: Path, err: Path_Error) {
	if !_geom_is_finite(rect.x) ||
	   !_geom_is_finite(rect.y) ||
	   !_geom_is_finite(rect.w) ||
	   !_geom_is_finite(rect.h) ||
	   rect.w < 0 ||
	   rect.h < 0 {
		return {}, .Invalid_Argument
	}
	commands, commands_err := make([]Path_Command, 5, allocator)
	if commands_err != nil {
		return {}, .Allocation_Failed
	}
	left := rect.x
	top := rect.y
	right := rect.x + rect.w
	bottom := rect.y + rect.h
	commands[0] = Path_Command {
		kind = .Move,
		to   = Vec2{left, top},
	}
	commands[1] = Path_Command {
		kind = .Line,
		to   = Vec2{right, top},
	}
	commands[2] = Path_Command {
		kind = .Line,
		to   = Vec2{right, bottom},
	}
	commands[3] = Path_Command {
		kind = .Line,
		to   = Vec2{left, bottom},
	}
	commands[4] = Path_Command {
		kind = .Close,
		to   = Vec2{left, top},
	}
	return Path{commands = commands}, .None
}

// path_ellipse builds a closed ellipse path from four cubic curves.
//
// center is the ellipse center. radius_x and radius_y must be finite and
// greater than zero. The caller owns the result and frees it with
// path_destroy.
path_ellipse :: proc(
	center: Vec2,
	radius_x, radius_y: f64,
	allocator := context.allocator,
) -> (
	path: Path,
	err: Path_Error,
) {
	if !_geom_is_finite(center.x) ||
	   !_geom_is_finite(center.y) ||
	   !_geom_is_finite(radius_x) ||
	   !_geom_is_finite(radius_y) ||
	   radius_x <= 0 ||
	   radius_y <= 0 {
		return {}, .Invalid_Argument
	}
	commands, commands_err := make([]Path_Command, 6, allocator)
	if commands_err != nil {
		return {}, .Allocation_Failed
	}
	// 4/3 * tan(pi/8) is the standard circle-to-cubic constant.
	k := 0.5522847498307936
	x := center.x
	y := center.y
	commands[0] = Path_Command {
		kind = .Move,
		to   = Vec2{x + radius_x, y},
	}
	commands[1] = Path_Command {
		kind     = .Cubic,
		control1 = Vec2{x + radius_x, y + k * radius_y},
		control2 = Vec2{x + k * radius_x, y + radius_y},
		to       = Vec2{x, y + radius_y},
	}
	commands[2] = Path_Command {
		kind     = .Cubic,
		control1 = Vec2{x - k * radius_x, y + radius_y},
		control2 = Vec2{x - radius_x, y + k * radius_y},
		to       = Vec2{x - radius_x, y},
	}
	commands[3] = Path_Command {
		kind     = .Cubic,
		control1 = Vec2{x - radius_x, y - k * radius_y},
		control2 = Vec2{x - k * radius_x, y - radius_y},
		to       = Vec2{x, y - radius_y},
	}
	commands[4] = Path_Command {
		kind     = .Cubic,
		control1 = Vec2{x + k * radius_x, y - radius_y},
		control2 = Vec2{x + radius_x, y - k * radius_y},
		to       = Vec2{x + radius_x, y},
	}
	commands[5] = Path_Command {
		kind = .Close,
		to   = Vec2{x + radius_x, y},
	}
	return Path{commands = commands}, .None
}

// path_circle builds a closed circle path from four cubic curves.
//
// radius must be finite and greater than zero. The caller owns the result and
// frees it with path_destroy.
path_circle :: proc(
	center: Vec2,
	radius: f64,
	allocator := context.allocator,
) -> (
	path: Path,
	err: Path_Error,
) {
	return path_ellipse(center, radius, radius, allocator)
}

// path_polygon builds a closed polygon path.
//
// points must hold at least three finite points. The caller owns the result and
// frees it with path_destroy.
path_polygon :: proc(
	points: []Vec2,
	allocator := context.allocator,
) -> (
	path: Path,
	err: Path_Error,
) {
	if len(points) < 3 {
		return {}, .Invalid_Argument
	}
	for point in points {
		if !_geom_is_finite(point.x) || !_geom_is_finite(point.y) {
			return {}, .Invalid_Argument
		}
	}
	commands, commands_err := make([]Path_Command, len(points) + 1, allocator)
	if commands_err != nil {
		return {}, .Allocation_Failed
	}
	commands[0] = Path_Command {
		kind = .Move,
		to   = points[0],
	}
	for point, index in points[1:] {
		commands[index + 1] = Path_Command {
			kind = .Line,
			to   = point,
		}
	}
	commands[len(points)] = Path_Command {
		kind = .Close,
		to   = points[0],
	}
	return Path{commands = commands}, .None
}

// path_bounds returns a conservative bounding rectangle for a path.
//
// The result is the flattened polyline bounds inflated by tolerance, so a
// curve or arc stays inside the rectangle even when its extreme point falls
// between flattened vertices. tolerance has the same meaning as in
// path_flatten and must be finite and greater than zero. An empty path returns
// the zero rectangle and .None. A flatten failure returns the zero rectangle
// and the Path_Error. Scratch memory uses allocator and is freed before the
// call returns.
path_bounds :: proc(
	path: Path,
	tolerance := PATH_DEFAULT_TOLERANCE,
	allocator := context.allocator,
) -> (
	bounds: Rect,
	err: Path_Error,
) {
	polylines, flatten_err := path_flatten(path, tolerance, allocator)
	if flatten_err != .None {
		return {}, flatten_err
	}
	defer path_polylines_destroy(polylines, allocator)
	has_bounds := false
	for polyline in polylines {
		if len(polyline.points) == 0 {
			continue
		}
		current := polyline_bounds(polyline)
		if !has_bounds {
			bounds = current
			has_bounds = true
			continue
		}
		bounds = geom_rect_union(bounds, current)
	}
	if !has_bounds {
		return {}, .None
	}
	return Rect {
			x = bounds.x - tolerance,
			y = bounds.y - tolerance,
			w = bounds.w + 2 * tolerance,
			h = bounds.h + 2 * tolerance,
		},
		.None
}

@(private)
_Path_Parser :: struct {
	text:              string,
	pos:               int,
	commands:          [dynamic]Path_Command,
	current:           Vec2,
	start:             Vec2,
	cubic_control:     Vec2,
	quad_control:      Vec2,
	has_cubic_control: bool,
	has_quad_control:  bool,
	error:             Path_Error,
	error_position:    int,
	error_message:     string,
}

@(private)
_path_parser_fail :: proc(
	parser: ^_Path_Parser,
	kind: Path_Error,
	position: int,
	message: string,
) -> bool {
	parser.error = kind
	parser.error_position = position
	parser.error_message = message
	return false
}

@(private)
_path_is_separator :: proc(character: byte) -> bool {
	switch character {
	case ' ', '\t', '\n', '\r', '\f', ',':
		return true
	}
	return false
}

@(private)
_path_is_digit :: proc(character: byte) -> bool {
	return character >= '0' && character <= '9'
}

@(private)
_path_is_ascii_letter :: proc(character: byte) -> bool {
	return (character >= 'a' && character <= 'z') || (character >= 'A' && character <= 'Z')
}

@(private)
_path_is_number_start :: proc(character: byte) -> bool {
	return _path_is_digit(character) || character == '+' || character == '-' || character == '.'
}

@(private)
_path_is_command :: proc(character: byte) -> bool {
	switch character {
	case 'M',
	     'm',
	     'L',
	     'l',
	     'H',
	     'h',
	     'V',
	     'v',
	     'C',
	     'c',
	     'S',
	     's',
	     'Q',
	     'q',
	     'T',
	     't',
	     'A',
	     'a',
	     'Z',
	     'z':
		return true
	}
	return false
}

@(private)
_path_skip_separators :: proc(parser: ^_Path_Parser) {
	for parser.pos < len(parser.text) && _path_is_separator(parser.text[parser.pos]) {
		parser.pos += 1
	}
}

@(private)
_path_parse_number :: proc(parser: ^_Path_Parser, value: ^f64) -> bool {
	_path_skip_separators(parser)
	start := parser.pos
	if start >= len(parser.text) {
		return _path_parser_fail(parser, .Missing_Number, start, "expected a number")
	}
	if !_path_is_number_start(parser.text[start]) {
		return _path_parser_fail(parser, .Missing_Number, start, "expected a number")
	}

	index := start
	if parser.text[index] == '+' || parser.text[index] == '-' {
		index += 1
	}
	digits := 0
	for index < len(parser.text) && _path_is_digit(parser.text[index]) {
		index += 1
		digits += 1
	}
	if index < len(parser.text) && parser.text[index] == '.' {
		index += 1
		for index < len(parser.text) && _path_is_digit(parser.text[index]) {
			index += 1
			digits += 1
		}
	}
	if digits == 0 {
		return _path_parser_fail(parser, .Invalid_Number, start, "malformed number")
	}
	if index < len(parser.text) && (parser.text[index] == 'e' || parser.text[index] == 'E') {
		index += 1
		if index < len(parser.text) && (parser.text[index] == '+' || parser.text[index] == '-') {
			index += 1
		}
		exponent_digits := 0
		for index < len(parser.text) && _path_is_digit(parser.text[index]) {
			index += 1
			exponent_digits += 1
		}
		if exponent_digits == 0 {
			return _path_parser_fail(parser, .Invalid_Number, start, "malformed exponent")
		}
	}

	parsed, ok := strconv.parse_f64(parser.text[start:index])
	if !ok || !_geom_is_finite(parsed) {
		return _path_parser_fail(parser, .Invalid_Number, start, "malformed number")
	}
	value^ = parsed
	parser.pos = index
	return true
}

@(private)
_path_parse_flag :: proc(parser: ^_Path_Parser, value: ^bool) -> bool {
	_path_skip_separators(parser)
	if parser.pos >= len(parser.text) {
		return _path_parser_fail(parser, .Invalid_Arc, parser.pos, "expected an arc flag")
	}
	character := parser.text[parser.pos]
	if character != '0' && character != '1' {
		return _path_parser_fail(parser, .Invalid_Arc, parser.pos, "arc flags must be 0 or 1")
	}
	value^ = character == '1'
	parser.pos += 1
	return true
}

@(private)
_path_parse_point :: proc(parser: ^_Path_Parser, relative: bool, point: ^Vec2) -> bool {
	x, y: f64
	if !_path_parse_number(parser, &x) {
		return false
	}
	if !_path_parse_number(parser, &y) {
		return false
	}
	result := Vec2{x, y}
	if relative {
		result = _geom_vec2_add(parser.current, result)
	}
	point^ = result
	return true
}

@(private)
_path_has_more_numbers :: proc(parser: ^_Path_Parser) -> bool {
	_path_skip_separators(parser)
	return parser.pos < len(parser.text) && _path_is_number_start(parser.text[parser.pos])
}

@(private)
_path_clear_controls :: proc(parser: ^_Path_Parser) {
	parser.has_cubic_control = false
	parser.has_quad_control = false
}

@(private)
_path_parse_commands :: proc(parser: ^_Path_Parser) -> bool {
	_path_skip_separators(parser)
	if parser.pos >= len(parser.text) {
		return true
	}
	for parser.pos < len(parser.text) {
		_path_skip_separators(parser)
		if parser.pos >= len(parser.text) {
			break
		}
		character := parser.text[parser.pos]
		if !_path_is_command(character) {
			if _path_is_ascii_letter(character) {
				return _path_parser_fail(
					parser,
					.Unknown_Command,
					parser.pos,
					"unknown path command",
				)
			}
			return _path_parser_fail(
				parser,
				.Unexpected_Character,
				parser.pos,
				"expected a command letter",
			)
		}
		if len(parser.commands) == 0 && character != 'M' && character != 'm' {
			return _path_parser_fail(
				parser,
				.Missing_Command,
				parser.pos,
				"path data must start with a moveto command",
			)
		}
		parser.pos += 1

		ok := false
		switch character {
		case 'M', 'm':
			ok = _path_parse_move(parser, character == 'm')
		case 'L', 'l':
			ok = _path_parse_line(parser, character == 'l')
		case 'H', 'h':
			ok = _path_parse_horizontal(parser, character == 'h')
		case 'V', 'v':
			ok = _path_parse_vertical(parser, character == 'v')
		case 'C', 'c':
			ok = _path_parse_cubic(parser, character == 'c')
		case 'S', 's':
			ok = _path_parse_smooth_cubic(parser, character == 's')
		case 'Q', 'q':
			ok = _path_parse_quad(parser, character == 'q')
		case 'T', 't':
			ok = _path_parse_smooth_quad(parser, character == 't')
		case 'A', 'a':
			ok = _path_parse_arc(parser, character == 'a')
		case 'Z', 'z':
			ok = _path_parse_close(parser)
		}
		if !ok {
			return false
		}
	}
	return true
}

@(private)
_path_parse_move :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	point: Vec2
	if !_path_parse_point(parser, relative, &point) {
		return false
	}
	kind := Path_Command_Kind.Move
	for {
		if _, append_err := append(&parser.commands, Path_Command{kind = kind, to = point});
		   append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		if kind == .Move {
			parser.start = point
		}
		parser.current = point
		_path_clear_controls(parser)
		if !_path_has_more_numbers(parser) {
			return true
		}
		kind = .Line
		if !_path_parse_point(parser, relative, &point) {
			return false
		}
	}
}

@(private)
_path_parse_line :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		point: Vec2
		if !_path_parse_point(parser, relative, &point) {
			return false
		}
		if _, append_err := append(&parser.commands, Path_Command{kind = .Line, to = point});
		   append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		_path_clear_controls(parser)
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_horizontal :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		value: f64
		if !_path_parse_number(parser, &value) {
			return false
		}
		x := value
		if relative {
			x += parser.current.x
		}
		point := Vec2{x, parser.current.y}
		if _, append_err := append(&parser.commands, Path_Command{kind = .Line, to = point});
		   append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		_path_clear_controls(parser)
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_vertical :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		value: f64
		if !_path_parse_number(parser, &value) {
			return false
		}
		y := value
		if relative {
			y += parser.current.y
		}
		point := Vec2{parser.current.x, y}
		if _, append_err := append(&parser.commands, Path_Command{kind = .Line, to = point});
		   append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		_path_clear_controls(parser)
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_cubic :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		control1, control2, point: Vec2
		if !_path_parse_point(parser, relative, &control1) {
			return false
		}
		if !_path_parse_point(parser, relative, &control2) {
			return false
		}
		if !_path_parse_point(parser, relative, &point) {
			return false
		}
		command := Path_Command {
			kind     = .Cubic,
			control1 = control1,
			control2 = control2,
			to       = point,
		}
		if _, append_err := append(&parser.commands, command); append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		parser.cubic_control = control2
		parser.has_cubic_control = true
		parser.has_quad_control = false
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_smooth_cubic :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		control1 := parser.current
		if parser.has_cubic_control {
			control1 = Vec2 {
				x = 2 * parser.current.x - parser.cubic_control.x,
				y = 2 * parser.current.y - parser.cubic_control.y,
			}
		}
		control2, point: Vec2
		if !_path_parse_point(parser, relative, &control2) {
			return false
		}
		if !_path_parse_point(parser, relative, &point) {
			return false
		}
		command := Path_Command {
			kind     = .Cubic,
			control1 = control1,
			control2 = control2,
			to       = point,
		}
		if _, append_err := append(&parser.commands, command); append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		parser.cubic_control = control2
		parser.has_cubic_control = true
		parser.has_quad_control = false
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_quad :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		control, point: Vec2
		if !_path_parse_point(parser, relative, &control) {
			return false
		}
		if !_path_parse_point(parser, relative, &point) {
			return false
		}
		command := Path_Command {
			kind     = .Quad,
			control1 = control,
			to       = point,
		}
		if _, append_err := append(&parser.commands, command); append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		parser.quad_control = control
		parser.has_quad_control = true
		parser.has_cubic_control = false
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_smooth_quad :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		control := parser.current
		if parser.has_quad_control {
			control = Vec2 {
				x = 2 * parser.current.x - parser.quad_control.x,
				y = 2 * parser.current.y - parser.quad_control.y,
			}
		}
		point: Vec2
		if !_path_parse_point(parser, relative, &point) {
			return false
		}
		command := Path_Command {
			kind     = .Quad,
			control1 = control,
			to       = point,
		}
		if _, append_err := append(&parser.commands, command); append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		parser.quad_control = control
		parser.has_quad_control = true
		parser.has_cubic_control = false
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_arc :: proc(parser: ^_Path_Parser, relative: bool) -> bool {
	for {
		start := parser.pos
		radius_x, radius_y, rotation: f64
		large_arc, sweep: bool
		if !_path_parse_number(parser, &radius_x) {
			return false
		}
		if !_path_parse_number(parser, &radius_y) {
			return false
		}
		if !_path_parse_number(parser, &rotation) {
			return false
		}
		if !_path_parse_flag(parser, &large_arc) {
			return false
		}
		if !_path_parse_flag(parser, &sweep) {
			return false
		}
		point: Vec2
		if !_path_parse_point(parser, relative, &point) {
			return false
		}
		if radius_x < 0 || radius_y < 0 {
			return _path_parser_fail(parser, .Invalid_Arc, start, "arc radii must not be negative")
		}
		command := Path_Command {
			kind             = .Arc,
			to               = point,
			radius_x         = radius_x,
			radius_y         = radius_y,
			rotation_degrees = rotation,
			large_arc        = large_arc,
			sweep            = sweep,
		}
		if _, append_err := append(&parser.commands, command); append_err != nil {
			return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
		}
		parser.current = point
		_path_clear_controls(parser)
		if !_path_has_more_numbers(parser) {
			return true
		}
	}
}

@(private)
_path_parse_close :: proc(parser: ^_Path_Parser) -> bool {
	if _, append_err := append(&parser.commands, Path_Command{kind = .Close, to = parser.start});
	   append_err != nil {
		return _path_parser_fail(parser, .Allocation_Failed, parser.pos, "allocation failed")
	}
	parser.current = parser.start
	_path_clear_controls(parser)
	return true
}

@(private)
_Path_Flattener :: struct {
	tolerance: f64,
	polylines: [dynamic]Polyline,
	points:    [dynamic]Vec2,
	current:   Vec2,
	start:     Vec2,
	started:   bool,
	allocator: runtime.Allocator,
	error:     Path_Error,
}

@(private)
_path_flattener_fail :: proc(flattener: ^_Path_Flattener, err: Path_Error) -> bool {
	flattener.error = err
	return false
}

@(private)
_path_flattener_append_point :: proc(flattener: ^_Path_Flattener, point: Vec2) -> bool {
	if _, append_err := append(&flattener.points, point); append_err != nil {
		return _path_flattener_fail(flattener, .Allocation_Failed)
	}
	return true
}

// _path_flattener_finish stores the current point buffer as one polyline.
@(private)
_path_flattener_finish :: proc(flattener: ^_Path_Flattener, closed: bool) -> bool {
	if !flattener.started {
		return true
	}
	if len(flattener.points) > 0 {
		points, alloc_err := make([]Vec2, len(flattener.points), flattener.allocator)
		if alloc_err != nil {
			return _path_flattener_fail(flattener, .Allocation_Failed)
		}
		copy(points, flattener.points[:])
		if _, append_err := append(
			&flattener.polylines,
			Polyline{points = points, closed = closed},
		); append_err != nil {
			delete(points, flattener.allocator)
			return _path_flattener_fail(flattener, .Allocation_Failed)
		}
	}
	clear(&flattener.points)
	flattener.started = false
	return true
}

@(private)
_path_flattener_ensure_started :: proc(flattener: ^_Path_Flattener) -> bool {
	if flattener.started {
		return true
	}
	flattener.started = true
	flattener.start = flattener.current
	return _path_flattener_append_point(flattener, flattener.current)
}

@(private)
_path_flatten_move :: proc(flattener: ^_Path_Flattener, point: Vec2) -> bool {
	if !_path_flattener_finish(flattener, false) {
		return false
	}
	flattener.current = point
	flattener.start = point
	flattener.started = true
	return _path_flattener_append_point(flattener, point)
}

@(private)
_path_flatten_line :: proc(flattener: ^_Path_Flattener, point: Vec2) -> bool {
	if !_path_flattener_ensure_started(flattener) {
		return false
	}
	if !_path_flattener_append_point(flattener, point) {
		return false
	}
	flattener.current = point
	return true
}

@(private)
_path_flatten_cubic_command :: proc(flattener: ^_Path_Flattener, command: Path_Command) -> bool {
	if !_path_flattener_ensure_started(flattener) {
		return false
	}
	start := flattener.current
	if !_path_flatten_cubic(flattener, start, command.control1, command.control2, command.to, 0) {
		return false
	}
	flattener.current = command.to
	return true
}

@(private)
_path_flatten_quad_command :: proc(flattener: ^_Path_Flattener, command: Path_Command) -> bool {
	if !_path_flattener_ensure_started(flattener) {
		return false
	}
	start := flattener.current
	if !_path_flatten_quad(flattener, start, command.control1, command.to, 0) {
		return false
	}
	flattener.current = command.to
	return true
}

@(private)
_path_flatten_arc :: proc(flattener: ^_Path_Flattener, command: Path_Command) -> bool {
	start := flattener.current
	if !_path_flattener_ensure_started(flattener) {
		return false
	}
	parameters, ok := _path_arc_parameters(start, command)
	if !ok {
		if command.to == flattener.current {
			return true
		}
		if !_path_flattener_append_point(flattener, command.to) {
			return false
		}
		flattener.current = command.to
		return true
	}
	radius := max(parameters.radius_x, parameters.radius_y)
	step := math.PI / 2
	if radius > 0 && flattener.tolerance < radius {
		step = 2 * math.acos(1 - flattener.tolerance / radius)
	}
	if !_geom_is_finite(step) || step <= 0 {
		step = math.PI / 2
	}
	step = min(step, math.PI / 2)
	segments := int(math.ceil(math.abs(parameters.delta_angle) / step))
	if segments < 1 {
		segments = 1
	}
	segments = min(segments, PATH_MAX_ARC_SEGMENTS)
	for index in 1 ..= segments {
		angle := parameters.start_angle + parameters.delta_angle * f64(index) / f64(segments)
		point := _path_arc_point(parameters, angle)
		if index == segments {
			point = command.to
		}
		if !_path_flattener_append_point(flattener, point) {
			return false
		}
	}
	flattener.current = command.to
	return true
}

@(private)
_path_flatten_close :: proc(flattener: ^_Path_Flattener) -> bool {
	if !flattener.started {
		flattener.current = flattener.start
		return true
	}
	if len(flattener.points) == 0 ||
	   flattener.points[len(flattener.points) - 1] != flattener.start {
		if !_path_flattener_append_point(flattener, flattener.start) {
			return false
		}
	}
	if !_path_flattener_finish(flattener, true) {
		return false
	}
	flattener.current = flattener.start
	return true
}

@(private)
_path_flatten_cubic :: proc(
	flattener: ^_Path_Flattener,
	p0, p1, p2, p3: Vec2,
	depth: int,
) -> bool {
	if depth >= PATH_MAX_SUBDIVISION || _path_cubic_is_flat(p0, p1, p2, p3, flattener.tolerance) {
		return _path_flattener_append_point(flattener, p3)
	}
	p01 := _path_midpoint(p0, p1)
	p12 := _path_midpoint(p1, p2)
	p23 := _path_midpoint(p2, p3)
	p012 := _path_midpoint(p01, p12)
	p123 := _path_midpoint(p12, p23)
	p0123 := _path_midpoint(p012, p123)
	if !_path_flatten_cubic(flattener, p0, p01, p012, p0123, depth + 1) {
		return false
	}
	return _path_flatten_cubic(flattener, p0123, p123, p23, p3, depth + 1)
}

@(private)
_path_flatten_quad :: proc(flattener: ^_Path_Flattener, p0, p1, p2: Vec2, depth: int) -> bool {
	if depth >= PATH_MAX_SUBDIVISION || _path_quad_is_flat(p0, p1, p2, flattener.tolerance) {
		return _path_flattener_append_point(flattener, p2)
	}
	p01 := _path_midpoint(p0, p1)
	p12 := _path_midpoint(p1, p2)
	p012 := _path_midpoint(p01, p12)
	if !_path_flatten_quad(flattener, p0, p01, p012, depth + 1) {
		return false
	}
	return _path_flatten_quad(flattener, p012, p12, p2, depth + 1)
}

@(private)
_path_midpoint :: proc(a, b: Vec2) -> Vec2 {
	return Vec2{(a.x + b.x) / 2, (a.y + b.y) / 2}
}

@(private)
_path_point_line_distance :: proc(point, start, end: Vec2) -> f64 {
	delta := _geom_vec2_sub(end, start)
	length_squared := _geom_vec2_dot(delta, delta)
	if length_squared <= 0 {
		return _geom_vec2_length(_geom_vec2_sub(point, start))
	}
	to_point := _geom_vec2_sub(point, start)
	cross := to_point.x * delta.y - to_point.y * delta.x
	return math.abs(cross) / math.sqrt(length_squared)
}

@(private)
_path_cubic_is_flat :: proc(p0, p1, p2, p3: Vec2, tolerance: f64) -> bool {
	return(
		_path_point_line_distance(p1, p0, p3) <= tolerance &&
		_path_point_line_distance(p2, p0, p3) <= tolerance \
	)
}

@(private)
_path_quad_is_flat :: proc(p0, p1, p2: Vec2, tolerance: f64) -> bool {
	return _path_point_line_distance(p1, p0, p2) <= tolerance
}

@(private)
_Path_Arc_Parameters :: struct {
	center:       Vec2,
	radius_x:     f64,
	radius_y:     f64,
	cos_rotation: f64,
	sin_rotation: f64,
	start_angle:  f64,
	delta_angle:  f64,
}

@(private)
_path_vector_angle :: proc(ux, uy, vx, vy: f64) -> f64 {
	return math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
}

@(private)
_path_arc_parameters :: proc(
	from: Vec2,
	command: Path_Command,
) -> (
	parameters: _Path_Arc_Parameters,
	ok: bool,
) {
	radius_x := math.abs(command.radius_x)
	radius_y := math.abs(command.radius_y)
	if radius_x <= 0 || radius_y <= 0 {
		return {}, false
	}
	rotation := command.rotation_degrees * math.PI / 180
	cos_rotation := math.cos(rotation)
	sin_rotation := math.sin(rotation)
	half_delta := Vec2{(from.x - command.to.x) / 2, (from.y - command.to.y) / 2}
	x1 := cos_rotation * half_delta.x + sin_rotation * half_delta.y
	y1 := -sin_rotation * half_delta.x + cos_rotation * half_delta.y

	lambda := (x1 * x1) / (radius_x * radius_x) + (y1 * y1) / (radius_y * radius_y)
	if lambda > 1 {
		scale := math.sqrt(lambda)
		radius_x *= scale
		radius_y *= scale
	}

	numerator :=
		radius_x * radius_x * radius_y * radius_y -
		radius_x * radius_x * y1 * y1 -
		radius_y * radius_y * x1 * x1
	denominator := radius_x * radius_x * y1 * y1 + radius_y * radius_y * x1 * x1
	if denominator <= 0 {
		return {}, false
	}
	ratio := max(0, numerator / denominator)
	sign := f64(1)
	if command.large_arc == command.sweep {
		sign = -1
	}
	coefficient := sign * math.sqrt(ratio)
	center_x_local := coefficient * radius_x * y1 / radius_y
	center_y_local := -coefficient * radius_y * x1 / radius_x
	center := Vec2 {
		x = cos_rotation *
			center_x_local - sin_rotation * center_y_local + (from.x + command.to.x) / 2,
		y = sin_rotation *
			center_x_local + cos_rotation * center_y_local + (from.y + command.to.y) / 2,
	}

	ux := (x1 - center_x_local) / radius_x
	uy := (y1 - center_y_local) / radius_y
	vx := (-x1 - center_x_local) / radius_x
	vy := (-y1 - center_y_local) / radius_y
	start_angle := math.atan2(uy, ux)
	delta := _path_vector_angle(ux, uy, vx, vy)
	if !command.sweep && delta > 0 {
		delta -= 2 * math.PI
	} else if command.sweep && delta < 0 {
		delta += 2 * math.PI
	}

	return _Path_Arc_Parameters {
			center = center,
			radius_x = radius_x,
			radius_y = radius_y,
			cos_rotation = cos_rotation,
			sin_rotation = sin_rotation,
			start_angle = start_angle,
			delta_angle = delta,
		},
		true
}

@(private)
_path_arc_point :: proc(parameters: _Path_Arc_Parameters, angle: f64) -> Vec2 {
	local_x := parameters.radius_x * math.cos(angle)
	local_y := parameters.radius_y * math.sin(angle)
	return Vec2 {
		x = parameters.center.x +
		parameters.cos_rotation * local_x -
		parameters.sin_rotation * local_y,
		y = parameters.center.y +
		parameters.sin_rotation * local_x +
		parameters.cos_rotation * local_y,
	}
}

@(private)
_path_arc_local_point :: proc(parameters: _Path_Arc_Parameters, local: Vec2) -> Vec2 {
	scaled_x := parameters.radius_x * local.x
	scaled_y := parameters.radius_y * local.y
	return Vec2 {
		x = parameters.center.x +
		parameters.cos_rotation * scaled_x -
		parameters.sin_rotation * scaled_y,
		y = parameters.center.y +
		parameters.sin_rotation * scaled_x +
		parameters.cos_rotation * scaled_y,
	}
}

@(private)
_path_append_transformed_arc_cubics :: proc(
	output: ^[dynamic]Path_Command,
	from: Vec2,
	command: Path_Command,
	transform: Transform,
) -> bool {
	parameters, ok := _path_arc_parameters(from, command)
	if !ok {
		if _, append_err := append(
			output,
			Path_Command{kind = .Line, to = geom_apply(transform, command.to)},
		); append_err != nil {
			return false
		}
		return true
	}
	segments := int(math.ceil(math.abs(parameters.delta_angle) / (math.PI / 2)))
	if segments < 1 {
		segments = 1
	}
	segments = min(segments, PATH_MAX_ARC_SEGMENTS)
	for index in 0 ..< segments {
		start_angle := parameters.start_angle + parameters.delta_angle * f64(index) / f64(segments)
		end_angle :=
			parameters.start_angle + parameters.delta_angle * f64(index + 1) / f64(segments)
		segment_angle := end_angle - start_angle
		alpha := 4.0 / 3.0 * math.tan(segment_angle / 4)
		start_local := Vec2{math.cos(start_angle), math.sin(start_angle)}
		end_local := Vec2{math.cos(end_angle), math.sin(end_angle)}
		control1_local := Vec2 {
			start_local.x - alpha * start_local.y,
			start_local.y + alpha * start_local.x,
		}
		control2_local := Vec2 {
			end_local.x + alpha * end_local.y,
			end_local.y - alpha * end_local.x,
		}
		point_control1 := _path_arc_local_point(parameters, control1_local)
		point_control2 := _path_arc_local_point(parameters, control2_local)
		point_end := _path_arc_local_point(parameters, end_local)
		cubic := Path_Command {
			kind     = .Cubic,
			control1 = geom_apply(transform, point_control1),
			control2 = geom_apply(transform, point_control2),
			to       = geom_apply(transform, point_end),
		}
		if _, append_err := append(output, cubic); append_err != nil {
			return false
		}
	}
	return true
}

@(private)
_path_transform_is_finite :: proc(transform: Transform) -> bool {
	return(
		_geom_is_finite(transform.a) &&
		_geom_is_finite(transform.b) &&
		_geom_is_finite(transform.c) &&
		_geom_is_finite(transform.d) &&
		_geom_is_finite(transform.e) &&
		_geom_is_finite(transform.f) \
	)
}

@(private)
_path_flattener_destroy :: proc(flattener: ^_Path_Flattener) {
	for &polyline in flattener.polylines {
		delete(polyline.points, flattener.allocator)
	}
	delete(flattener.polylines)
	delete(flattener.points)
	flattener^ = {}
}
