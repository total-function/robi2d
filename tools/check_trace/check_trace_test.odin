package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

// check_trace_test_errors runs the checker on in-memory text and returns the
// messages. The frames and scenario are freed before the messages are returned.
@(private)
check_trace_test_errors :: proc(
	t: ^testing.T,
	trace_text: string,
	scenario_text: string,
) -> [dynamic]string {
	frames, frames_error := _check_trace_load_frames_text(trace_text)
	testing.expect_value(t, frames_error, "")
	defer _check_trace_free_frames(frames)

	scenario, scenario_error := _check_trace_parse_scenario_text(scenario_text)
	testing.expect_value(t, scenario_error, "")
	defer json.destroy_value(scenario)

	return _check_trace_expect(frames[:], scenario)
}

// check_trace_test_validation_error parses a scenario and validates its shape.
@(private)
check_trace_test_validation_error :: proc(scenario_text: string) -> string {
	scenario, parse_error := _check_trace_parse_scenario_text(scenario_text)
	if parse_error != "" {
		return parse_error
	}
	defer json.destroy_value(scenario)
	return _check_trace_validate_scenario(scenario)
}

// check_trace_test_run writes both files to a temporary directory, runs the
// checker, and removes the directory.
@(private)
check_trace_test_run :: proc(t: ^testing.T, trace_text: string, scenario_text: string) -> int {
	directory, directory_error := os.make_directory_temp(
		"",
		"robi2d_check_trace_*",
		context.temp_allocator,
	)
	testing.expectf(t, directory_error == nil, "make temp directory: %v", directory_error)
	defer os.remove_all(directory)

	trace_path := fmt.tprintf("%s/trace.jsonl", directory)
	scenario_path := fmt.tprintf("%s/scenario.json", directory)
	testing.expect_value(t, os.write_entire_file(trace_path, trace_text), os.ERROR_NONE)
	testing.expect_value(t, os.write_entire_file(scenario_path, scenario_text), os.ERROR_NONE)

	return check_trace_run([]string{trace_path, scenario_path})
}

@(test)
check_trace_final_compares_last_frame :: proc(t: ^testing.T) {
	// Given x rises across the frames and the last frame holds 9
	trace_text := `{"x": 1}
{"x": 9}
`
	scenario_text := `{"expect": {"final": {"x": 9}}}`

	// When the scenario checks the final frame
	errors := check_trace_test_errors(t, trace_text, scenario_text)
	defer delete(errors)

	// Then it passes, because final reads only the last frame
	testing.expect_value(t, len(errors), 0)
}

@(test)
check_trace_final_reports_mismatch :: proc(t: ^testing.T) {
	// Given the last frame holds 9
	trace_text := `{"x": 1}
{"x": 9}
`
	scenario_text := `{"expect": {"final": {"x": 2}}}`

	// When the scenario wants 2
	errors := check_trace_test_errors(t, trace_text, scenario_text)
	defer delete(errors)

	// Then it reports the mismatch
	testing.expect_value(t, len(errors), 1)
	testing.expect(t, strings.contains(errors[0], "final x: expected 2, got 9"))
}

@(test)
check_trace_final_compares_numbers_across_types :: proc(t: ^testing.T) {
	// Given the last frame holds a float and a boolean
	trace_text := `{"x": 1.0, "done": true}`

	// When the scenario expects an integer and a one
	errors := check_trace_test_errors(t, trace_text, `{"expect": {"final": {"x": 1, "done": 1}}}`)
	defer delete(errors)

	// Then both compare equal, as Python `==` does
	testing.expect_value(t, len(errors), 0)
}

@(test)
check_trace_final_missing_key_matches_null :: proc(t: ^testing.T) {
	// Given the last frame has no x key
	// When the scenario expects final x null
	errors := check_trace_test_errors(t, `{"y": 2}`, `{"expect": {"final": {"x": null}}}`)
	defer delete(errors)

	// Then it passes, because a missing key reads as null
	testing.expect_value(t, len(errors), 0)
}

@(test)
check_trace_min_checks_every_frame :: proc(t: ^testing.T) {
	// Given one frame drops to 1
	trace_text := `{"x": 3}
{"x": 1}
{"x": 4}
`
	// When min wants 2
	errors := check_trace_test_errors(t, trace_text, `{"expect": {"min": {"x": 2}}}`)
	defer delete(errors)

	// Then the lowest frame fails
	testing.expect_value(t, len(errors), 1)
	testing.expect(t, strings.contains(errors[0], "min x: expected >= 2, got 1"))
}

@(test)
check_trace_max_checks_every_frame :: proc(t: ^testing.T) {
	// Given one frame rises to 5
	trace_text := `{"x": 1}
{"x": 5}
`
	// When max wants 4
	errors := check_trace_test_errors(t, trace_text, `{"expect": {"max": {"x": 4}}}`)
	defer delete(errors)

	// Then the highest frame fails
	testing.expect_value(t, len(errors), 1)
	testing.expect(t, strings.contains(errors[0], "max x: expected <= 4, got 5"))
}

@(test)
check_trace_reached_needs_one_frame :: proc(t: ^testing.T) {
	// Given the highest value is 4
	trace_text := `{"x": 1}
{"x": 4}
`
	// When reached wants 5
	errors := check_trace_test_errors(t, trace_text, `{"expect": {"reached": {"x": 5}}}`)
	defer delete(errors)

	// Then it fails with the highest value
	testing.expect_value(t, len(errors), 1)
	testing.expect(t, strings.contains(errors[0], "reached x: expected >= 5, got 4"))
}

@(test)
check_trace_reached_passes_on_one_frame :: proc(t: ^testing.T) {
	// Given the middle frame reaches 5
	trace_text := `{"x": 1}
{"x": 5}
{"x": 2}
`
	// When reached wants 5
	errors := check_trace_test_errors(t, trace_text, `{"expect": {"reached": {"x": 5}}}`)
	defer delete(errors)

	// Then it passes
	testing.expect_value(t, len(errors), 0)
}

@(test)
check_trace_missing_key_counts_as_zero_for_extrema :: proc(t: ^testing.T) {
	// Given no frame has an x key
	trace_text := `{"y": 1}
{"y": 2}
`
	// When min wants -1 and max wants 0
	errors := check_trace_test_errors(
		t,
		trace_text,
		`{"expect": {"min": {"x": -1}, "max": {"x": 0}}}`,
	)
	defer delete(errors)

	// Then the missing key counts as 0 and both pass
	testing.expect_value(t, len(errors), 0)
}

@(test)
check_trace_missing_key_fails_reached :: proc(t: ^testing.T) {
	// Given no frame has an x key
	trace_text := `{"y": 1}`
	// When reached wants 1
	errors := check_trace_test_errors(t, trace_text, `{"expect": {"reached": {"x": 1}}}`)
	defer delete(errors)

	// Then the missing key counts as 0 and fails
	testing.expect_value(t, len(errors), 1)
	testing.expect(t, strings.contains(errors[0], "reached x: expected >= 1, got 0"))
}

@(test)
check_trace_non_numeric_frame_value_fails :: proc(t: ^testing.T) {
	// Given a string in a numeric field
	trace_text := `{"x": "9"}`

	// When each extrema group checks x
	scenarios := [?]struct {
		group:    string,
		scenario: string,
	} {
		{"min", `{"expect": {"min": {"x": 5}}}`},
		{"max", `{"expect": {"max": {"x": 5}}}`},
		{"reached", `{"expect": {"reached": {"x": 5}}}`},
	}
	for check in scenarios {
		errors := check_trace_test_errors(t, trace_text, check.scenario)

		// Then it fails and names the group, key, and frame
		testing.expect_value(t, len(errors), 1)
		testing.expectf(
			t,
			strings.contains(errors[0], fmt.tprintf("%s x: frame 0:", check.group)),
			"message: %s",
			errors[0],
		)
		testing.expectf(t, strings.contains(errors[0], "'9'"), "message: %s", errors[0])
		delete(errors)
	}
}

@(test)
check_trace_blank_lines_are_skipped :: proc(t: ^testing.T) {
	// Given a trace with blank lines around the frames
	trace_text := `
{"x": 1}

{"x": 2}

`
	// When it is parsed
	frames, frames_error := _check_trace_load_frames_text(trace_text)
	defer _check_trace_free_frames(frames)

	// Then only the two non-blank lines become frames
	testing.expect_value(t, frames_error, "")
	testing.expect_value(t, len(frames), 2)
}

@(test)
check_trace_malformed_json_names_trace_line :: proc(t: ^testing.T) {
	// Given the third line is malformed and line two is blank
	trace_text := `{"x": 1}

{"x": }
`
	// When it is parsed
	_, frames_error := _check_trace_load_frames_text(trace_text)

	// Then the error names the file line
	testing.expect(t, strings.contains(frames_error, "line 3"))
	testing.expect(t, strings.contains(frames_error, "invalid JSON"))
}

@(test)
check_trace_malformed_scenario_names_position :: proc(t: ^testing.T) {
	// Given a scenario with a missing value
	// When it is parsed
	_, scenario_error := _check_trace_parse_scenario_text(`{"expect": }`)

	// Then the error names the parser position
	testing.expect(t, strings.contains(scenario_error, "invalid JSON"))
	testing.expect(t, strings.contains(scenario_error, "line 1"))
	testing.expect(t, strings.contains(scenario_error, "column"))
}

@(test)
check_trace_trace_line_with_trailing_text_fails :: proc(t: ^testing.T) {
	// Given a frame followed by extra text on the same line
	// When it is parsed
	_, frames_error := _check_trace_load_frames_text(`{"x": 1} trailing`)

	// Then the error names the line, invalid JSON, and the trailing data
	testing.expect(t, strings.contains(frames_error, "line 1"))
	testing.expect(t, strings.contains(frames_error, "invalid JSON"))
	testing.expect(t, strings.contains(frames_error, "trailing data"))
}

@(test)
check_trace_two_values_on_one_trace_line_fails :: proc(t: ^testing.T) {
	// Given two JSON objects on one line
	// When it is parsed
	_, frames_error := _check_trace_load_frames_text(`{"x":1}{"y":2}`)

	// Then the second value counts as trailing data
	testing.expect(t, strings.contains(frames_error, "line 1"))
	testing.expect(t, strings.contains(frames_error, "invalid JSON"))
	testing.expect(t, strings.contains(frames_error, "trailing data"))
}

@(test)
check_trace_scenario_with_trailing_data_fails :: proc(t: ^testing.T) {
	// Given scenarios with a valid object followed by another value
	scenario_texts := [?]string{`{"expect": {}} []`, `{"expect": {}} trailing`}
	for scenario_text in scenario_texts {
		// When each scenario is parsed
		_, scenario_error := _check_trace_parse_scenario_text(scenario_text)

		// Then the error names the position and the trailing data
		testing.expect(t, strings.contains(scenario_error, "invalid JSON"))
		testing.expect(t, strings.contains(scenario_error, "line 1"))
		testing.expect(t, strings.contains(scenario_error, "column"))
		testing.expect(t, strings.contains(scenario_error, "trailing data"))
	}
}

@(test)
check_trace_trailing_data_exits_one :: proc(t: ^testing.T) {
	// Given a trace with trailing data and a scenario with a trailing array
	// When the checker runs each pair
	trace_code := check_trace_test_run(t, `{"x": 1} trailing`, `{"expect": {}}`)
	scenario_code := check_trace_test_run(t, `{"x": 1}`, `{"expect": {}} []`)

	// Then both exit 1
	testing.expect_value(t, trace_code, 1)
	testing.expect_value(t, scenario_code, 1)
}

@(test)
check_trace_exact_parse_accepts_one_value :: proc(t: ^testing.T) {
	// Given a valid trace line and a valid scenario
	// When each is parsed
	frames, frames_error := _check_trace_load_frames_text(`{"x": 1}`)
	defer _check_trace_free_frames(frames)
	scenario, scenario_error := _check_trace_parse_scenario_text(`{"expect": {"final": {"x": 1}}}`)
	defer json.destroy_value(scenario)

	// Then both parse without an error
	testing.expect_value(t, frames_error, "")
	testing.expect_value(t, len(frames), 1)
	testing.expect_value(t, scenario_error, "")
}

@(test)
check_trace_malformed_scenario_fields_fail :: proc(t: ^testing.T) {
	// Given scenarios whose root or group has the wrong shape
	scenario_texts := [?]string {
		`[]`,
		`{"expect": []}`,
		`{"expect": {"final": []}}`,
		`{"expect": {"min": 1}}`,
		`{"expect": {"max": null}}`,
		`{"expect": {"reached": "x"}}`,
	}
	for scenario_text in scenario_texts {
		// When each scenario is validated
		validation_error := check_trace_test_validation_error(scenario_text)

		// Then it reports an error
		testing.expectf(t, validation_error != "", "expected an error for %s", scenario_text)
	}
}

@(test)
check_trace_malformed_scenario_exits_one :: proc(t: ^testing.T) {
	// Given a valid trace and a scenario whose expect is not an object
	// When the checker runs
	exit_code := check_trace_test_run(t, `{"x": 1}`, `{"expect": []}`)

	// Then it exits 1
	testing.expect_value(t, exit_code, 1)
}

@(test)
check_trace_non_object_frame_exits_one :: proc(t: ^testing.T) {
	// Given a trace line that is not an object
	// When the checker runs
	exit_code := check_trace_test_run(t, `5`, `{"expect": {}}`)

	// Then it exits 1
	testing.expect_value(t, exit_code, 1)
}

@(test)
check_trace_empty_trace_exits_one :: proc(t: ^testing.T) {
	// Given an empty trace
	// When the checker runs
	exit_code := check_trace_test_run(t, "", `{"expect": {}}`)

	// Then it exits 1
	testing.expect_value(t, exit_code, 1)
}

@(test)
check_trace_malformed_trace_exits_one :: proc(t: ^testing.T) {
	// Given malformed JSON
	// When the checker runs
	exit_code := check_trace_test_run(t, `{bad`, `{"expect": {}}`)

	// Then it exits 1
	testing.expect_value(t, exit_code, 1)
}

@(test)
check_trace_usage_exits_two :: proc(t: ^testing.T) {
	// Given the wrong argument count
	// When the checker runs
	// Then it exits 2 for each count
	testing.expect_value(t, check_trace_run(nil), 2)
	testing.expect_value(t, check_trace_run([]string{"one"}), 2)
	testing.expect_value(t, check_trace_run([]string{"one", "two", "three"}), 2)
}

@(test)
check_trace_exit_codes_follow_the_result :: proc(t: ^testing.T) {
	// Given a trace with x at 9
	trace_text := `{"x": 9}`

	// When the scenario passes
	pass_code := check_trace_test_run(t, trace_text, `{"expect": {"final": {"x": 9}}}`)

	// Then it exits 0
	testing.expect_value(t, pass_code, 0)

	// When the scenario fails
	fail_code := check_trace_test_run(t, trace_text, `{"expect": {"final": {"x": 8}}}`)

	// Then it exits 1
	testing.expect_value(t, fail_code, 1)
}

@(test)
check_trace_errors_are_sorted_and_stable :: proc(t: ^testing.T) {
	// Given failing checks whose JSON keys are in reverse order
	trace_text := `{"a": 0, "b": 0, "c": 0, "m": 0, "n": 0, "p": 0, "q": 0, "x": 5, "z": 5}`
	scenario_text := `{"expect": {"final": {"c": 1, "a": 1, "b": 1}, "min": {"q": 9, "p": 9}, "max": {"z": 0, "x": 4}, "reached": {"n": 9, "m": 9}}}`

	// When the same scenario runs several times
	first := check_trace_test_errors(t, trace_text, scenario_text)
	defer delete(first)

	prefixes := [?]string {
		"final a:",
		"final b:",
		"final c:",
		"min p:",
		"min q:",
		"max x:",
		"max z:",
		"reached m:",
		"reached n:",
	}
	testing.expect_value(t, len(first), len(prefixes))

	// Then the order is sorted the first time
	for prefix, index in prefixes {
		testing.expectf(
			t,
			strings.has_prefix(first[index], prefix),
			"message %d: %s",
			index,
			first[index],
		)
	}

	// And every later run prints the same order
	for _ in 0 ..< 4 {
		errors := check_trace_test_errors(t, trace_text, scenario_text)
		testing.expect_value(t, len(errors), len(first))
		for message, index in errors {
			testing.expect_value(t, message, first[index])
		}
		delete(errors)
	}
}
