// Native desktop smoke check.
//
// Runs the shared probe with a screenshot request. The probe exits after the
// capture, prints its check markers, and reports clean shutdown.
package main

import "core:fmt"
import "core:mem"
import "core:os"
import "core:path/filepath"

// _native_smoke_required_markers lists markers every native probe run prints.
@(private = "file")
_NATIVE_SMOKE_REQUIRED_MARKERS :: []string {
	"smoke ready",
	"smoke image ok",
	"smoke audio ok",
	"smoke save ok:",
	"smoke frame ok:",
	"smoke shutdown ok",
}

// _native_smoke_run executes the probe and checks its output and screenshot.
@(private)
_native_smoke_run :: proc(config: ^Smoke_Config, allocator: mem.Allocator) -> int {
	if !os.exists(config.native_binary) {
		fmt.eprintfln(
			"smoke: %s is missing; run make build GAME=smoke_probe",
			config.native_binary,
		)
		return EXIT_FAIL
	}
	directory, directory_err := os.make_directory_temp("", "robi2d_smoke_native_*", allocator)
	if directory_err != nil {
		fmt.eprintln("smoke: cannot create a temporary directory")
		return EXIT_FAIL
	}
	defer os.remove_all(directory)

	screenshot, screenshot_join_err := filepath.join({directory, "frame.png"}, allocator)
	save_dir, save_join_err := filepath.join({directory, "saves"}, allocator)
	if screenshot_join_err != nil || save_join_err != nil {
		fmt.eprintln("smoke: cannot build the probe paths")
		return EXIT_FAIL
	}

	command := []string {
		config.native_binary,
		"--shot",
		screenshot,
		"--shot-frame",
		"10",
		"--save-dir",
		save_dir,
	}
	result := _smoke_exec(command, context.temp_allocator)
	defer free_all(context.temp_allocator)
	if !_smoke_exec_succeeded(result) {
		_smoke_print_result("smoke native output", result)
		fmt.eprintln("smoke: the native probe did not exit cleanly")
		return EXIT_FAIL
	}

	stdout := string(result.stdout)
	stderr := string(result.stderr)
	for marker in _NATIVE_SMOKE_REQUIRED_MARKERS {
		if !_smoke_has_marker(stdout, marker) && !_smoke_has_marker(stderr, marker) {
			_smoke_print_result("smoke native output", result)
			fmt.eprintfln("smoke: the native probe did not print %q", marker)
			return EXIT_FAIL
		}
	}
	if _smoke_has_marker(stdout, "smoke failure:") || _smoke_has_marker(stderr, "smoke failure:") {
		_smoke_print_result("smoke native output", result)
		fmt.eprintln("smoke: the native probe reported a failed check")
		return EXIT_FAIL
	}

	frame_error := _png_check_file(screenshot)
	if frame_error != .None {
		_ = _smoke_save_failure_file(screenshot, "bin/smoke-native-failure.png", allocator)
		_smoke_print_result("smoke native output", result)
		fmt.eprintfln("smoke: native frame check failed: %s", png_check_error_string(frame_error))
		return EXIT_FAIL
	}

	fmt.println("smoke: native probe rendered and exited cleanly")
	return EXIT_OK
}
