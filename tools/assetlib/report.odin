package assetlib

import "base:runtime"
import "core:encoding/json"
import "core:slice"
import "core:strings"

// Report_Severity is the level of a report diagnostic.
Report_Severity :: enum {
	Error,
	Warning,
}

// Report_Value is an optional string shown as an expected or actual value.
Report_Value :: struct {
	text:    string,
	present: bool,
}

// report_value marks text as present in a diagnostic.
report_value :: proc(text: string) -> Report_Value {
	return Report_Value{text = text, present = true}
}

// Report_Diagnostic is one issue found by an asset tool.
//
// file is a path. field is a JSON path or a field name, and may be empty.
// expected and actual are optional.
Report_Diagnostic :: struct {
	severity: Report_Severity,
	file:     string,
	field:    string,
	message:  string,
	expected: Report_Value,
	actual:   Report_Value,
}

// Report_Error names a recoverable report serialization failure.
Report_Error :: enum {
	None,
	Allocation_Failed,
	Marshal_Failed,
}

// Report collects diagnostics for one check run.
//
// Initialize it with report_init. The report owns its strings and its
// diagnostic slice. allocator is the allocator that owns every string and the
// diagnostic slice; report_destroy frees them with it. allocation_failed is set
// when report_add could not store a diagnostic, and report_to_json then
// returns .Allocation_Failed instead of a partial document.
Report :: struct {
	diagnostics:       [dynamic]Report_Diagnostic,
	allocator:         runtime.Allocator,
	allocation_failed: bool,
}

// report_init creates an empty report. The caller frees it with report_destroy.
report_init :: proc(allocator := context.allocator) -> (report: Report) {
	report.allocator = allocator
	report.diagnostics.allocator = allocator
	return report
}

// report_destroy frees the report strings and its diagnostic slice.
report_destroy :: proc(report: ^Report) {
	if report == nil {
		return
	}
	allocator := report.allocator
	if allocator.procedure == nil {
		allocator = context.allocator
	}
	for &diagnostic in report.diagnostics {
		_report_diagnostic_destroy(&diagnostic, allocator)
	}
	delete(report.diagnostics)
	report^ = {}
}

// report_add adds a diagnostic at the given severity.
//
// It returns .Allocation_Failed when a string or the diagnostic slice cannot
// be allocated. A failed call leaves the report unchanged and marks it so
// report_to_json cannot hide the loss.
report_add :: proc(
	report: ^Report,
	severity: Report_Severity,
	file, field, message: string,
	expected := Report_Value{},
	actual := Report_Value{},
) -> (
	err: Report_Error,
) {
	allocator := report.allocator
	if allocator.procedure == nil {
		allocator = context.allocator
	}
	diagnostic := Report_Diagnostic {
		severity = severity,
	}
	defer if err != .None {
		_report_diagnostic_destroy(&diagnostic, allocator)
		report.allocation_failed = true
	}

	diagnostic.file, err = _report_clone(file, allocator)
	if err != .None {
		return err
	}
	diagnostic.field, err = _report_clone(field, allocator)
	if err != .None {
		return err
	}
	diagnostic.message, err = _report_clone(message, allocator)
	if err != .None {
		return err
	}
	if expected.present {
		text, expected_err := _report_clone(expected.text, allocator)
		if expected_err != .None {
			err = expected_err
			return err
		}
		diagnostic.expected = Report_Value {
			text    = text,
			present = true,
		}
	}
	if actual.present {
		text, actual_err := _report_clone(actual.text, allocator)
		if actual_err != .None {
			err = actual_err
			return err
		}
		diagnostic.actual = Report_Value {
			text    = text,
			present = true,
		}
	}
	if _, append_err := append(&report.diagnostics, diagnostic); append_err != nil {
		err = .Allocation_Failed
		return err
	}
	err = .None
	return err
}

// report_add_error adds an error diagnostic.
report_add_error :: proc(
	report: ^Report,
	file, field, message: string,
	expected := Report_Value{},
	actual := Report_Value{},
) -> (
	err: Report_Error,
) {
	return report_add(report, .Error, file, field, message, expected, actual)
}

// report_add_warning adds a warning diagnostic.
report_add_warning :: proc(
	report: ^Report,
	file, field, message: string,
	expected := Report_Value{},
	actual := Report_Value{},
) -> (
	err: Report_Error,
) {
	return report_add(report, .Warning, file, field, message, expected, actual)
}

// report_has_errors reports whether the report holds at least one error.
report_has_errors :: proc(report: ^Report) -> bool {
	for diagnostic in report.diagnostics {
		if diagnostic.severity == .Error {
			return true
		}
	}
	return false
}

// report_error_count returns the number of error diagnostics.
report_error_count :: proc(report: ^Report) -> int {
	count := 0
	for diagnostic in report.diagnostics {
		if diagnostic.severity == .Error {
			count += 1
		}
	}
	return count
}

// report_warning_count returns the number of warning diagnostics.
report_warning_count :: proc(report: ^Report) -> int {
	count := 0
	for diagnostic in report.diagnostics {
		if diagnostic.severity == .Warning {
			count += 1
		}
	}
	return count
}

// report_to_json returns a canonical JSON document. The caller owns the data.
//
// Diagnostics are sorted by file, field, and message. A newline ends the
// document. Optional fields are omitted when they are not set. The call
// returns .Allocation_Failed when an earlier report_add could not store a
// diagnostic.
report_to_json :: proc(
	report: ^Report,
	allocator := context.allocator,
) -> (
	data: []byte,
	err: Report_Error,
) {
	if report.allocation_failed {
		return nil, .Allocation_Failed
	}
	diagnostics, alloc_err := make([]_Report_JSON_Diagnostic, len(report.diagnostics), allocator)
	if alloc_err != nil {
		return nil, .Allocation_Failed
	}
	defer delete(diagnostics, allocator)

	for diagnostic, index in report.diagnostics {
		diagnostics[index] = _Report_JSON_Diagnostic {
			severity = _report_severity_name(diagnostic.severity),
			file     = diagnostic.file,
			field    = diagnostic.field,
			message  = diagnostic.message,
			expected = diagnostic.expected.text if diagnostic.expected.present else "",
			actual   = diagnostic.actual.text if diagnostic.actual.present else "",
		}
	}

	slice.stable_sort_by(diagnostics, proc(a, b: _Report_JSON_Diagnostic) -> bool {
		if a.file != b.file {
			return a.file < b.file
		}
		if a.field != b.field {
			return a.field < b.field
		}
		if a.message != b.message {
			return a.message < b.message
		}
		return a.severity < b.severity
	})

	document := _Report_JSON {
		errors      = report_error_count(report),
		warnings    = report_warning_count(report),
		diagnostics = diagnostics,
	}
	options := json.Marshal_Options {
		spec             = .JSON,
		pretty           = true,
		use_spaces       = true,
		spaces           = 2,
		sort_maps_by_key = true,
	}
	encoded, marshal_err := json.marshal(document, options, allocator)
	if marshal_err != nil {
		return nil, .Marshal_Failed
	}
	with_newline, newline_err := make([]u8, len(encoded) + 1, allocator)
	if newline_err != nil {
		delete(encoded, allocator)
		return nil, .Allocation_Failed
	}
	copy(with_newline, encoded)
	with_newline[len(encoded)] = '\n'
	delete(encoded, allocator)
	return with_newline, .None
}

@(private)
_Report_JSON_Diagnostic :: struct {
	severity: string,
	file:     string,
	field:    string `json:",omitempty"`,
	message:  string,
	expected: string `json:",omitempty"`,
	actual:   string `json:",omitempty"`,
}

@(private)
_Report_JSON :: struct {
	errors:      int,
	warnings:    int,
	diagnostics: []_Report_JSON_Diagnostic,
}

@(private)
_report_diagnostic_destroy :: proc(diagnostic: ^Report_Diagnostic, allocator: runtime.Allocator) {
	if diagnostic == nil {
		return
	}
	delete(diagnostic.file, allocator)
	delete(diagnostic.field, allocator)
	delete(diagnostic.message, allocator)
	if diagnostic.expected.present {
		delete(diagnostic.expected.text, allocator)
	}
	if diagnostic.actual.present {
		delete(diagnostic.actual.text, allocator)
	}
	diagnostic^ = {}
}

@(private)
_report_clone :: proc(
	text: string,
	allocator: runtime.Allocator,
) -> (
	cloned: string,
	err: Report_Error,
) {
	if text == "" {
		return "", .None
	}
	result, clone_err := strings.clone(text, allocator)
	if clone_err != nil {
		return "", .Allocation_Failed
	}
	return result, .None
}

@(private)
_report_severity_name :: proc(severity: Report_Severity) -> string {
	if severity == .Error {
		return "error"
	}
	return "warning"
}
