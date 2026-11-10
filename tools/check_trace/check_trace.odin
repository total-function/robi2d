package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// CHECK_TRACE_GROUPS names the expect groups in check order.
CHECK_TRACE_GROUPS :: [?]string{"final", "min", "max", "reached"}

// Check_Trace_Number is a JSON number kept as f64. `integer` records the source
// form, so a message prints `2` for a JSON integer and `2.0` for a JSON float.
Check_Trace_Number :: struct {
	value:   f64,
	integer: bool,
}

// Check_Trace_Field is the result of looking up one key in one frame.
Check_Trace_Field :: enum {
	Missing, // The key is absent, which counts as 0 for an extrema check.
	Number, // The key holds a number or a boolean.
	Other, // The key holds a value that is not a number.
}

// check_trace_run checks one trace against one scenario and returns the exit
// code: 0 pass, 1 check failure, 2 usage error.
check_trace_run :: proc(args: []string) -> int {
	if len(args) != 2 {
		fmt.eprintln("usage: check_trace <trace.jsonl> <scenario.json>")
		return 2
	}

	trace_path := args[0]
	scenario_path := args[1]

	frames, frames_error := _check_trace_load_frames(trace_path)
	if frames_error != "" {
		fmt.eprintf("check-trace: %s: %s\n", trace_path, frames_error)
		return 1
	}
	defer _check_trace_free_frames(frames)

	scenario, scenario_error := _check_trace_load_scenario(scenario_path)
	if scenario_error != "" {
		fmt.eprintf("check-trace: %s: %s\n", scenario_path, scenario_error)
		return 1
	}
	defer json.destroy_value(scenario)

	if len(frames) == 0 {
		fmt.eprintf("check-trace: %s has no frames\n", trace_path)
		return 1
	}

	if validation_error := _check_trace_validate_scenario(scenario); validation_error != "" {
		fmt.eprintf("check-trace: %s: %s\n", scenario_path, validation_error)
		return 1
	}

	errors := _check_trace_expect(frames[:], scenario)
	defer delete(errors)
	if len(errors) > 0 {
		for message in errors {
			fmt.eprintf("check-trace: %s\n", message)
		}
		return 1
	}

	fmt.printf("check-trace: %s passed (%d frames)\n", scenario_path, len(frames))
	return 0
}

// _check_trace_load_frames reads one JSON value per non-blank line.
@(private)
_check_trace_load_frames :: proc(path: string) -> (frames: [dynamic]json.Value, err: string) {
	data, read_error := os.read_entire_file(path, context.allocator)
	if read_error != nil {
		return nil, fmt.tprintf("cannot read: %v", read_error)
	}
	defer delete(data)

	return _check_trace_load_frames_text(string(data))
}

// _check_trace_load_frames_text parses JSONL text. `err` is empty on success and
// names the 1-based file line when a line is malformed.
@(private)
_check_trace_load_frames_text :: proc(text: string) -> (frames: [dynamic]json.Value, err: string) {
	lines := strings.split_lines(text)
	defer delete(lines)

	for line, index in lines {
		trimmed := strings.trim_space(line)
		if trimmed == "" {
			continue
		}

		frame, position, parse_error, trailing := _check_trace_parse_value_exact(trimmed)
		if parse_error != .None || trailing {
			_check_trace_free_frames(frames)
			return nil, _check_trace_frame_parse_error(index + 1, position, parse_error, trailing)
		}
		if _, is_object := frame.(json.Object); !is_object {
			message := fmt.tprintf(
				"line %d: frame must be a JSON object, got %s",
				index + 1,
				_check_trace_repr(frame),
			)
			json.destroy_value(frame)
			_check_trace_free_frames(frames)
			return nil, message
		}

		append(&frames, frame)
	}

	return frames, ""
}

// _check_trace_frame_parse_error builds the message for one bad JSONL line.
@(private)
_check_trace_frame_parse_error :: proc(
	line_number: int,
	position: json.Pos,
	parse_error: json.Error,
	trailing: bool,
) -> string {
	if trailing {
		return fmt.tprintf(
			"line %d: invalid JSON at column %d: unexpected trailing data",
			line_number,
			position.column,
		)
	}
	return fmt.tprintf(
		"line %d: invalid JSON at column %d: %v",
		line_number,
		position.column,
		parse_error,
	)
}

// _check_trace_load_scenario reads the scenario object.
@(private)
_check_trace_load_scenario :: proc(path: string) -> (scenario: json.Value, err: string) {
	data, read_error := os.read_entire_file(path, context.allocator)
	if read_error != nil {
		return {}, fmt.tprintf("cannot read: %v", read_error)
	}
	defer delete(data)

	return _check_trace_parse_scenario_text(string(data))
}

// _check_trace_parse_scenario_text parses a scenario and requires the whole
// file to hold one JSON value.
@(private)
_check_trace_parse_scenario_text :: proc(text: string) -> (scenario: json.Value, err: string) {
	parsed, position, parse_error, trailing := _check_trace_parse_value_exact(text)
	if parse_error != .None {
		return {}, fmt.tprintf("invalid JSON at line %d, column %d: %v", position.line, position.column, parse_error)
	}
	if trailing {
		return {}, fmt.tprintf("invalid JSON at line %d, column %d: unexpected trailing data", position.line, position.column)
	}
	return parsed, ""
}

// _check_trace_parse_value_exact parses one JSON value and requires the parser
// to reach EOF. It destroys the value when the parse fails or trailing data
// remains, so the caller owns `value` only on success.
@(private)
_check_trace_parse_value_exact :: proc(
	text: string,
) -> (
	value: json.Value,
	position: json.Pos,
	parse_error: json.Error,
	trailing: bool,
) {
	parser := json.make_parser_from_string(text, .JSON, true, context.allocator)
	value, parse_error = json.parse_value(&parser)
	if parse_error != .None {
		position = _check_trace_parser_error_position(parser)
		json.destroy_value(value)
		return {}, position, parse_error, false
	}
	if parser.curr_token.kind != .EOF {
		position = json.Pos {
			line   = parser.curr_token.line,
			column = parser.curr_token.column + 1,
		}
		json.destroy_value(value)
		return {}, position, .None, true
	}
	return value, {}, .None, false
}

// _check_trace_parser_error_position names the token that failed. The parser
// advances past the bad token before it returns, so `prev_token` holds it.
@(private)
_check_trace_parser_error_position :: proc(parser: json.Parser) -> (position: json.Pos) {
	token := parser.curr_token
	if parser.prev_token.kind != .Invalid && parser.prev_token.line > 0 {
		token = parser.prev_token
	}
	return json.Pos{line = token.line, column = token.column + 1}
}

// _check_trace_validate_scenario reports the first structural error. Missing
// fields are fine; a present field with the wrong shape is an error.
@(private)
_check_trace_validate_scenario :: proc(scenario: json.Value) -> string {
	root, is_object := scenario.(json.Object)
	if !is_object {
		return fmt.tprintf(
			"scenario root must be a JSON object, got %s",
			_check_trace_repr(scenario),
		)
	}

	expect_value, has_expect := root["expect"]
	if !has_expect {
		return ""
	}
	expect_object, is_expect_object := expect_value.(json.Object)
	if !is_expect_object {
		return fmt.tprintf("expect must be a JSON object, got %s", _check_trace_repr(expect_value))
	}

	for group in CHECK_TRACE_GROUPS {
		group_value, has_group := expect_object[group]
		if !has_group {
			continue
		}
		if _, is_group_object := group_value.(json.Object); !is_group_object {
			return fmt.tprintf(
				"expect.%s must be a JSON object, got %s",
				group,
				_check_trace_repr(group_value),
			)
		}
	}

	return ""
}

// _check_trace_expect returns one message for each failed check. An empty slice
// means the scenario passed.
@(private)
_check_trace_expect :: proc(frames: []json.Value, scenario: json.Value) -> [dynamic]string {
	errors: [dynamic]string
	expect_value, has_expect := _check_trace_member(scenario, "expect")
	if !has_expect {
		return errors
	}
	expect_object, is_object := expect_value.(json.Object)
	if !is_object {
		return errors
	}

	if final_value, has_final := expect_object["final"]; has_final {
		if final_object, is_final := final_value.(json.Object); is_final {
			last := frames[len(frames) - 1]
			for key in _check_trace_sorted_keys(final_object) {
				expected := final_object[key]
				observed, found := _check_trace_member(last, key)
				if !_check_trace_value_equal(observed, found, expected) {
					append(
						&errors,
						fmt.aprintf(
							"final %s: expected %s, got %s",
							key,
							_check_trace_repr(expected),
							_check_trace_repr_found(observed, found),
							allocator = context.temp_allocator,
						),
					)
				}
			}
		}
	}

	_check_trace_add_extreme_errors(&errors, frames, "min", expect_object, true, true)
	_check_trace_add_extreme_errors(&errors, frames, "max", expect_object, false, false)
	_check_trace_add_extreme_errors(&errors, frames, "reached", expect_object, false, true)

	return errors
}

// _check_trace_add_extreme_errors appends the errors for a min, max, or reached
// group. `minimum` picks the smallest frame value instead of the largest.
// `above` is true when the observed value must be at or above the expected
// value.
@(private)
_check_trace_add_extreme_errors :: proc(
	errors: ^[dynamic]string,
	frames: []json.Value,
	group: string,
	expect_object: json.Object,
	minimum: bool,
	above: bool,
) {
	value, has_group := expect_object[group]
	if !has_group {
		return
	}
	checks, is_object := value.(json.Object)
	if !is_object {
		return
	}

	for key in _check_trace_sorted_keys(checks) {
		expected_value := checks[key]
		expected, is_number := _check_trace_number(expected_value)
		if !is_number {
			append(
				errors,
				fmt.aprintf(
					"%s %s: expected a number, got %s",
					group,
					key,
					_check_trace_repr(expected_value),
					allocator = context.temp_allocator,
				),
			)
			continue
		}

		observed, bad_frame, ok := _check_trace_extreme(frames, key, minimum)
		if !ok {
			bad_value, _ := _check_trace_member(frames[bad_frame], key)
			append(
				errors,
				fmt.aprintf(
					"%s %s: frame %d: expected a number, got %s",
					group,
					key,
					bad_frame,
					_check_trace_repr(bad_value),
					allocator = context.temp_allocator,
				),
			)
			continue
		}

		if above && observed.value < expected.value {
			append(
				errors,
				fmt.aprintf(
					"%s %s: expected >= %s, got %s",
					group,
					key,
					_check_trace_repr(expected_value),
					_check_trace_number_repr(observed),
					allocator = context.temp_allocator,
				),
			)
		} else if !above && observed.value > expected.value {
			append(
				errors,
				fmt.aprintf(
					"%s %s: expected <= %s, got %s",
					group,
					key,
					_check_trace_repr(expected_value),
					_check_trace_number_repr(observed),
					allocator = context.temp_allocator,
				),
			)
		}
	}
}

// _check_trace_extreme returns the smallest or largest value for key across the
// frames. A missing key counts as 0. A non-number fails the check and sets
// `bad_frame` to its index.
@(private)
_check_trace_extreme :: proc(
	frames: []json.Value,
	key: string,
	minimum: bool,
) -> (
	extreme: Check_Trace_Number,
	bad_frame: int,
	ok: bool,
) {
	bad_frame = -1
	seen := false
	for frame, index in frames {
		number, field := _check_trace_frame_number(frame, key)
		switch field {
		case .Other:
			return extreme, index, false
		case .Missing:
			number = Check_Trace_Number {
				integer = true,
			}
		case .Number:
		}

		if !seen ||
		   (minimum && number.value < extreme.value) ||
		   (!minimum && number.value > extreme.value) {
			extreme = number
			seen = true
		}
	}

	return extreme, -1, true
}

// _check_trace_frame_number returns one numeric field of a frame. A missing key
// is reported as `.Missing` and counts as 0. A non-number is `.Other`, which the
// caller must report as an error.
@(private)
_check_trace_frame_number :: proc(
	frame: json.Value,
	key: string,
) -> (
	number: Check_Trace_Number,
	field: Check_Trace_Field,
) {
	value, found := _check_trace_member(frame, key)
	if !found {
		return Check_Trace_Number{integer = true}, .Missing
	}
	parsed, is_number := _check_trace_number(value)
	if !is_number {
		return Check_Trace_Number{}, .Other
	}
	return parsed, .Number
}

// _check_trace_sorted_keys returns an object's keys in sorted order, so error
// output does not depend on map iteration order.
@(private)
_check_trace_sorted_keys :: proc(object: json.Object) -> []string {
	keys := make([]string, len(object), context.temp_allocator)
	index := 0
	for key in object {
		keys[index] = key
		index += 1
	}
	slice.sort(keys)
	return keys
}

// _check_trace_member returns one key from a JSON object.
@(private)
_check_trace_member :: proc(object: json.Value, key: string) -> (value: json.Value, found: bool) {
	fields, is_object := object.(json.Object)
	if !is_object {
		return value, false
	}
	value, found = fields[key]
	return value, found
}

// _check_trace_number reads a JSON value as a number. A boolean is 1 or 0,
// because Python compares `true` as 1.
@(private)
_check_trace_number :: proc(value: json.Value) -> (number: Check_Trace_Number, ok: bool) {
	#partial switch number_value in value {
	case json.Integer:
		return Check_Trace_Number{value = f64(number_value), integer = true}, true
	case json.Float:
		return Check_Trace_Number{value = f64(number_value), integer = false}, true
	case json.Boolean:
		return Check_Trace_Number{value = number_value ? 1 : 0, integer = true}, true
	}
	return Check_Trace_Number{}, false
}

// _check_trace_value_equal follows Python `==` for JSON values: numbers compare
// by value, a boolean compares as 0 or 1, and arrays and objects compare deeply.
// A missing key is the JSON null value.
@(private)
_check_trace_value_equal :: proc(observed: json.Value, found: bool, expected: json.Value) -> bool {
	if !found {
		_, is_null := expected.(json.Null)
		return is_null
	}

	observed_number, observed_is_number := _check_trace_number(observed)
	expected_number, expected_is_number := _check_trace_number(expected)
	if observed_is_number && expected_is_number {
		return observed_number.value == expected_number.value
	}

	#partial switch observed_value in observed {
	case json.Null:
		_, is_null := expected.(json.Null)
		return is_null
	case json.String:
		expected_string, is_string := expected.(json.String)
		return is_string && observed_value == expected_string
	case json.Array:
		expected_array, is_array := expected.(json.Array)
		if !is_array || len(observed_value) != len(expected_array) {
			return false
		}
		for element, index in observed_value {
			if !_check_trace_value_equal(element, true, expected_array[index]) {
				return false
			}
		}
		return true
	case json.Object:
		expected_object, is_object := expected.(json.Object)
		if !is_object || len(observed_value) != len(expected_object) {
			return false
		}
		for key, element in observed_value {
			expected_element, has := expected_object[key]
			if !has || !_check_trace_value_equal(element, true, expected_element) {
				return false
			}
		}
		return true
	}
	return false
}

// _check_trace_repr formats a value the way Python's `repr` does for a scenario.
@(private)
_check_trace_repr :: proc(value: json.Value) -> string {
	switch inner in value {
	case json.Null:
		return "None"
	case json.Boolean:
		return inner ? "True" : "False"
	case json.Integer:
		return fmt.tprintf("%d", i64(inner))
	case json.Float:
		return _check_trace_float_repr(f64(inner))
	case json.String:
		return _check_trace_string_repr(string(inner))
	case json.Array:
		builder := strings.builder_make(context.temp_allocator)
		strings.write_byte(&builder, '[')
		for element, index in inner {
			if index > 0 {
				strings.write_string(&builder, ", ")
			}
			strings.write_string(&builder, _check_trace_repr(element))
		}
		strings.write_byte(&builder, ']')
		return strings.to_string(builder)
	case json.Object:
		builder := strings.builder_make(context.temp_allocator)
		strings.write_byte(&builder, '{')
		first := true
		for key in _check_trace_sorted_keys(inner) {
			if !first {
				strings.write_string(&builder, ", ")
			}
			first = false
			strings.write_string(&builder, _check_trace_string_repr(key))
			strings.write_string(&builder, ": ")
			strings.write_string(&builder, _check_trace_repr(inner[key]))
		}
		strings.write_byte(&builder, '}')
		return strings.to_string(builder)
	}
	return "?"
}

// _check_trace_repr_found is `_check_trace_repr` for a key that may be missing.
@(private)
_check_trace_repr_found :: proc(value: json.Value, found: bool) -> string {
	if !found {
		return "None"
	}
	return _check_trace_repr(value)
}

// _check_trace_float_repr prints the shortest round-trip form and keeps the
// `.0` that Python adds to an integral float.
@(private)
_check_trace_float_repr :: proc(value: f64) -> string {
	text := fmt.tprintf("%v", value)
	for character in text {
		if character == '.' || character == 'e' || character == 'E' {
			return text
		}
	}
	return fmt.tprintf("%s.0", text)
}

// _check_trace_string_repr wraps a string in single quotes like Python.
@(private)
_check_trace_string_repr :: proc(text: string) -> string {
	builder := strings.builder_make(context.temp_allocator)
	strings.write_byte(&builder, '\'')
	for character in text {
		switch character {
		case '\'':
			strings.write_string(&builder, "\\'")
		case '\\':
			strings.write_string(&builder, "\\\\")
		case '\n':
			strings.write_string(&builder, "\\n")
		case '\r':
			strings.write_string(&builder, "\\r")
		case '\t':
			strings.write_string(&builder, "\\t")
		case:
			strings.write_rune(&builder, character)
		}
	}
	strings.write_byte(&builder, '\'')
	return strings.to_string(builder)
}

// _check_trace_number_repr prints a number in its source form.
@(private)
_check_trace_number_repr :: proc(number: Check_Trace_Number) -> string {
	if number.integer {
		return fmt.tprintf("%d", i64(number.value))
	}
	return _check_trace_float_repr(number.value)
}

// _check_trace_free_frames releases parsed frames, including a partial list.
@(private)
_check_trace_free_frames :: proc(frames: [dynamic]json.Value) {
	for frame in frames {
		json.destroy_value(frame)
	}
	delete(frames)
}
