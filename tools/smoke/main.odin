// smoke runs the Robi2D smoke checks for desktop, web, and Android.
//
// Usage:
//
//	smoke native [--binary <path>]
//	smoke web [--dir <web_dir>] [--port <n>] [--chrome <path>]
//	smoke android [--apk <path>] [--package <name>] [--adb <command>]
//	              [--timeout <seconds>]
//	smoke --help
//	smoke <command> --help
//
// Exit codes: 0 on success, 1 on a failed smoke check, and 2 on a usage error.
package main

import "core:fmt"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"

// EXIT_OK is the status for a successful smoke check.
EXIT_OK :: 0
// EXIT_FAIL is the status for a failed smoke check.
EXIT_FAIL :: 1
// EXIT_USAGE is the status for a bad command line.
EXIT_USAGE :: 2

// Smoke_Config holds one command line and the environment defaults.
Smoke_Config :: struct {
	command:         string,
	native_binary:   string,
	web_dir:         string,
	web_port:        int,
	chrome:          string,
	apk:             string,
	package_name:    string,
	adb:             string,
	timeout_seconds: int,
	serve:           bool,
}

// Smoke_Arguments is the parsed command line and help state.
Smoke_Arguments :: struct {
	help: bool,
}

main :: proc() {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena)
	allocator := mem.dynamic_arena_allocator(&arena)
	status := smoke_run(os.args[1:], allocator)
	mem.dynamic_arena_destroy(&arena)
	os.exit(status)
}

// smoke_run parses arguments and runs one command. `allocator` owns the
// config, temporary paths, and child process output.
smoke_run :: proc(arguments: []string, allocator: mem.Allocator) -> int {
	config := _smoke_config_from_env(allocator)
	parsed, parsed_ok := _smoke_parse(arguments, &config)
	if !parsed_ok {
		_smoke_print_usage(os.stderr)
		return EXIT_USAGE
	}
	if parsed.help {
		if config.command == "" {
			_smoke_print_usage(os.stdout)
		} else {
			_smoke_print_command_usage(os.stdout, config.command)
		}
		return EXIT_OK
	}

	switch config.command {
	case "native":
		return _native_smoke_run(&config, allocator)
	case "web":
		if config.serve {
			return _web_server_serve(config.web_dir, config.web_port)
		}
		return _web_smoke_run(&config, allocator)
	case "android":
		return _android_smoke_run(&config, allocator)
	}
	return EXIT_USAGE
}

// _smoke_config_from_env builds defaults from the environment and the target
// executable suffix. The allocator owns cloned environment strings.
@(private)
_smoke_config_from_env :: proc(allocator: mem.Allocator) -> Smoke_Config {
	config := Smoke_Config {
		native_binary   = strings.clone("bin/smoke_probe", allocator),
		web_dir         = strings.clone("bin/web", allocator),
		web_port        = 8731,
		apk             = strings.clone("bin/android/smoke_probe.apk", allocator),
		timeout_seconds = 60,
	}
	when ODIN_OS == .Windows {
		config.native_binary = strings.clone("bin/smoke_probe.exe", allocator)
	}
	if value := os.get_env("CHROME_BIN", allocator); value != "" {
		config.chrome = value
	}
	if value := os.get_env("ROBI2D_WEB_PORT", allocator); value != "" {
		if port, ok := strconv.parse_int(strings.trim_space(value));
		   ok && port > 0 && port < 65536 {
			config.web_port = port
		}
	}
	if value := os.get_env("ANDROID_PACKAGE", allocator); value != "" {
		config.package_name = value
	} else {
		config.package_name = strings.clone("com.karl2d.smoke_probe", allocator)
	}
	if value := os.get_env("ADB", allocator); value != "" {
		config.adb = value
	} else {
		config.adb = strings.clone("adb", allocator)
	}
	if value := os.get_env("ANDROID_TIMEOUT", allocator); value != "" {
		if seconds, ok := strconv.parse_int(strings.trim_space(value)); ok && seconds > 0 {
			config.timeout_seconds = seconds
		}
	}
	return config
}

// _smoke_parse reads the command and flags into config.
@(private)
_smoke_parse :: proc(
	arguments: []string,
	config: ^Smoke_Config,
) -> (
	parsed: Smoke_Arguments,
	ok: bool,
) {
	if len(arguments) == 0 {
		fmt.eprintln("smoke: a command is required")
		return parsed, false
	}
	first := arguments[0]
	if first == "--help" || first == "-h" {
		parsed.help = true
		return parsed, true
	}
	if first != "native" && first != "web" && first != "android" {
		fmt.eprintf("smoke: unknown command %q\n", first)
		return parsed, false
	}
	config.command = first

	index := 1
	for index < len(arguments) {
		argument := arguments[index]
		if argument == "--help" || argument == "-h" {
			parsed.help = true
			return parsed, true
		}
		if argument == "--serve" {
			if config.command != "web" {
				fmt.eprintln("smoke: --serve is only valid for web")
				return parsed, false
			}
			config.serve = true
			index += 1
			continue
		}
		value, has_value := _smoke_next_value(arguments, &index)
		if !has_value {
			fmt.eprintf("smoke: %s needs a value\n", argument)
			return parsed, false
		}
		switch argument {
		case "--binary":
			config.native_binary = value
		case "--dir":
			config.web_dir = value
		case "--chrome":
			config.chrome = value
		case "--apk":
			config.apk = value
		case "--package":
			config.package_name = value
		case "--adb":
			config.adb = value
		case "--port":
			port, port_ok := strconv.parse_int(value)
			if !port_ok || port <= 0 || port > 65535 {
				fmt.eprintf("smoke: invalid port %q\n", value)
				return parsed, false
			}
			config.web_port = port
		case "--timeout":
			seconds, timeout_ok := strconv.parse_int(value)
			if !timeout_ok || seconds <= 0 {
				fmt.eprintf("smoke: invalid timeout %q\n", value)
				return parsed, false
			}
			config.timeout_seconds = seconds
		case:
			fmt.eprintf("smoke: unknown option %q\n", argument)
			return parsed, false
		}
	}
	return parsed, true
}

// _smoke_next_value advances past an option and returns its value.
@(private)
_smoke_next_value :: proc(arguments: []string, index: ^int) -> (value: string, ok: bool) {
	next := index^ + 1
	if next >= len(arguments) {
		return "", false
	}
	index^ = next + 1
	return arguments[next], true
}

// _smoke_print_usage writes the top-level usage text.
@(private)
_smoke_print_usage :: proc(file: ^os.File) {
	fmt.fprintln(
		file,
		`Usage:
  smoke native [--binary <path>]
  smoke web [--dir <web_dir>] [--port <n>] [--chrome <path>]
  smoke android [--apk <path>] [--package <name>] [--adb <command>] [--timeout <seconds>]
  smoke --help
  smoke <command> --help

Environment:
  CHROME_BIN       Chrome or Chromium path for the web check
  ROBI2D_WEB_PORT  local port for the web check (default 8731)
  ADB              adb command for the Android check (default adb)
  ANDROID_PACKAGE  Android package name (default com.karl2d.smoke_probe)
  ANDROID_TIMEOUT  seconds to wait for an Android frame (default 60)`,
	)
}

// _smoke_print_command_usage writes help for one command.
@(private)
_smoke_print_command_usage :: proc(file: ^os.File, command: string) {
	switch command {
	case "native":
		fmt.fprintln(
			file,
			`Usage: smoke native [--binary <path>]

Runs the shared smoke probe, checks its markers and screenshot, and requires a
zero exit code. The build must already be in bin/smoke_probe.`,
		)
	case "web":
		fmt.fprintln(
			file,
			`Usage: smoke web [--dir <web_dir>] [--port <n>] [--chrome <path>]

Serves the web build on loopback, loads it in headless Chromium, and checks
that the shared smoke probe drew its color pattern. The build must already be
in bin/web. Set CHROME_BIN or pass --chrome when Chrome is not on PATH.`,
		)
	case "android":
		fmt.fprintln(
			file,
			`Usage: smoke android [--apk <path>] [--package <name>] [--adb <command>] [--timeout <seconds>]

Installs the shared smoke probe APK on a device or emulator, starts it, and
checks its markers, screenshots, touch, Back button, pause/resume, clean
shutdown, and debug leak report. The APK must already be in
bin/android/smoke_probe.apk.`,
		)
	}
}

// _smoke_save_failure_screenshot copies the last captured frame to a stable
// path for CI artifacts. It returns true when the file was written.
@(private)
_smoke_save_failure_screenshot :: proc(data: []u8, destination: string) -> bool {
	if len(data) == 0 {
		return false
	}
	directory := filepath.dir(destination)
	if directory != "" {
		_ = os.make_directory_all(directory)
	}
	return os.write_entire_file(destination, data) == nil
}

// _smoke_save_failure_file copies an existing screenshot for CI artifacts.
@(private)
_smoke_save_failure_file :: proc(
	source: string,
	destination: string,
	allocator: mem.Allocator,
) -> bool {
	data, read_err := os.read_entire_file(source, allocator)
	if read_err != nil {
		return false
	}
	defer delete(data, allocator)
	return _smoke_save_failure_screenshot(data, destination)
}

// _smoke_print_tail writes the last lines of child output to stderr.
@(private)
_smoke_print_tail :: proc(label, text: string, max_lines: int) {
	trimmed := strings.trim_space(text)
	if len(trimmed) == 0 {
		return
	}
	start := 0
	lines := 0
	for index := len(trimmed) - 1; index >= 0; index -= 1 {
		if trimmed[index] != '\n' {
			continue
		}
		lines += 1
		if lines >= max_lines {
			start = index + 1
			break
		}
	}
	fmt.eprintf("%s:\n%s\n", label, trimmed[start:])
}

// _smoke_has_marker reports whether text contains marker as a marker line.
@(private)
_smoke_has_marker :: proc(text: string, marker: string) -> bool {
	return strings.contains(text, marker)
}
