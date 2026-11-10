package assetlib

import "base:runtime"
import "core:bytes"
import "core:slice"
import "core:testing"

@(test)
report_json_is_stable_and_counts_errors :: proc(t: ^testing.T) {
	// Given a report with one error and one warning
	report := report_init()
	defer report_destroy(&report)
	report_add_error(
		&report,
		"assets/a.png",
		"width",
		"image width is wrong",
		report_value("64"),
		report_value("32"),
	)
	report_add_warning(&report, "assets/b.wav", "peak", "peak is low")

	// Then the counts are correct
	testing.expect(t, report_has_errors(&report))
	testing.expect_value(t, report_error_count(&report), 1)
	testing.expect_value(t, report_warning_count(&report), 1)

	// When the report is serialized twice
	first, first_err := report_to_json(&report)
	if !testing.expect_value(t, first_err, Report_Error.None) {
		return
	}
	defer delete(first)
	second, second_err := report_to_json(&report)
	if !testing.expect_value(t, second_err, Report_Error.None) {
		return
	}
	defer delete(second)

	// Then the bytes are stable and hold the expected fields
	testing.expect(t, slice.equal(first, second), "report JSON is not stable")
	testing.expect(t, bytes.contains(first, _report_test_bytes("\"errors\": 1")))
	testing.expect(t, bytes.contains(first, _report_test_bytes("\"warnings\": 1")))
	testing.expect(
		t,
		bytes.contains(first, _report_test_bytes("\"message\": \"image width is wrong\"")),
	)
	testing.expect(t, bytes.contains(first, _report_test_bytes("\"expected\": \"64\"")))
	testing.expect(t, bytes.contains(first, _report_test_bytes("\"actual\": \"32\"")))
}

@(test)
report_with_only_warnings_has_no_errors :: proc(t: ^testing.T) {
	// Given a report with only a warning
	report := report_init()
	defer report_destroy(&report)
	report_add_warning(&report, "assets/b.wav", "peak", "peak is low")

	// Then errors are absent and the warning is counted
	testing.expect(t, !report_has_errors(&report))
	testing.expect_value(t, report_error_count(&report), 0)
	testing.expect_value(t, report_warning_count(&report), 1)
}

@(test)
report_json_sorts_diagnostics_by_file :: proc(t: ^testing.T) {
	// Given diagnostics added in reverse file order
	report := report_init()
	defer report_destroy(&report)
	report_add_warning(&report, "z.png", "", "last")
	report_add_warning(&report, "a.png", "", "first")

	// When the report is serialized
	data, err := report_to_json(&report)
	if !testing.expect_value(t, err, Report_Error.None) {
		return
	}
	defer delete(data)

	// Then a.png appears before z.png
	first_index := bytes.index(data, _report_test_bytes("\"a.png\""))
	last_index := bytes.index(data, _report_test_bytes("\"z.png\""))
	testing.expect(t, first_index >= 0 && last_index >= 0)
	testing.expect(t, first_index < last_index, "diagnostics are not sorted by file")
}

@(test)
report_json_omits_an_empty_field :: proc(t: ^testing.T) {
	// Given a report with a diagnostic that has no field
	report := report_init()
	defer report_destroy(&report)
	report_add_error(&report, "assets/a.png", "", "file is missing")

	// When the report is serialized
	data, err := report_to_json(&report)
	if !testing.expect_value(t, err, Report_Error.None) {
		return
	}
	defer delete(data)

	// Then the optional field key is absent
	testing.expect(t, !bytes.contains(data, _report_test_bytes("\"field\"")))
	testing.expect(t, bytes.contains(data, _report_test_bytes("\"message\": \"file is missing\"")))
}

@(test)
report_json_keeps_a_present_field :: proc(t: ^testing.T) {
	// Given a report with a diagnostic that names a field
	report := report_init()
	defer report_destroy(&report)
	report_add_error(&report, "assets/a.png", "width", "image width is wrong")

	// When the report is serialized
	data, err := report_to_json(&report)
	if !testing.expect_value(t, err, Report_Error.None) {
		return
	}
	defer delete(data)

	// Then the field key is present with its value
	testing.expect(t, bytes.contains(data, _report_test_bytes("\"field\": \"width\"")))
}

@(test)
report_add_reports_an_allocation_failure :: proc(t: ^testing.T) {
	// Given a report whose allocator always fails
	report := report_init(_report_test_failing_allocator())
	defer report_destroy(&report)

	// When a diagnostic is added
	err := report_add_error(&report, "assets/a.png", "path", "file is missing")

	// Then the call reports the failure and serialization refuses to hide it
	testing.expect_value(t, err, Report_Error.Allocation_Failed)
	testing.expect_value(t, len(report.diagnostics), 0)
	data, json_err := report_to_json(&report)
	testing.expect_value(t, json_err, Report_Error.Allocation_Failed)
	testing.expect(t, data == nil, "a failed report still produced JSON")
}

@(private)
_report_test_failing_allocator :: proc() -> runtime.Allocator {
	return runtime.Allocator{procedure = _report_test_failing_alloc_proc}
}

@(private)
_report_test_failing_alloc_proc :: proc(
	allocator_data: rawptr,
	mode: runtime.Allocator_Mode,
	size, alignment: int,
	old_memory: rawptr,
	old_size: int,
	loc := #caller_location,
) -> (
	[]byte,
	runtime.Allocator_Error,
) {
	return nil, .Out_Of_Memory
}

@(private)
_report_test_bytes :: proc(text: string) -> []byte {
	return transmute([]byte)text
}
