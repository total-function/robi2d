// Child process helpers for the smoke checks.
package main

import "core:fmt"
import "core:os"
import "core:strings"

// _Smoke_Exec_Result holds one finished or failed child process.
_Smoke_Exec_Result :: struct {
	started:   bool,
	exited:    bool,
	exit_code: int,
	stdout:    []u8,
	stderr:    []u8,
	err:       os.Error,
}

// _smoke_exec runs a command and captures both streams into allocator.
@(private)
_smoke_exec :: proc(
	command: []string,
	allocator := context.temp_allocator,
) -> (
	result: _Smoke_Exec_Result,
) {
	if len(command) == 0 {
		return result
	}
	state, stdout, stderr, exec_err := os.process_exec({command = command}, allocator)
	result.stdout = stdout
	result.stderr = stderr
	result.err = exec_err
	if exec_err != nil {
		return result
	}
	result.started = true
	result.exited = state.exited
	result.exit_code = state.exit_code
	return result
}

// _smoke_exec_succeeded reports whether the child started, exited, and returned
// status zero.
@(private)
_smoke_exec_succeeded :: proc(result: _Smoke_Exec_Result) -> bool {
	return result.started && result.exited && result.exit_code == 0
}

// _smoke_exec_failure_text returns a short message for a failed child process.
@(private)
_smoke_exec_failure_text :: proc(result: _Smoke_Exec_Result) -> string {
	if !result.started {
		return "the command could not start"
	}
	if !result.exited {
		return "the command did not exit"
	}
	if result.exit_code != 0 {
		return fmt.tprintf("the command exited with status %d", result.exit_code)
	}
	return ""
}

// _smoke_print_result writes the child's streams to stderr for diagnostics.
@(private)
_smoke_print_result :: proc(label: string, result: _Smoke_Exec_Result, max_lines := 100) {
	_smoke_print_tail(label, string(result.stdout), max_lines)
	_smoke_print_tail(label, string(result.stderr), max_lines)
}

// _smoke_result_text returns stdout and stderr as string views.
@(private)
_smoke_result_text :: proc(result: _Smoke_Exec_Result) -> string {
	return strings.concatenate(
		{string(result.stdout), string(result.stderr)},
		context.temp_allocator,
	)
}
