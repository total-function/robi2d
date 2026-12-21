// Android smoke check.
//
// Installs the shared probe APK on a booted emulator or device, checks the
// probe's markers and rendered frame, and exercises touch, Back, pause/resume,
// clean shutdown, and the debug leak report.
package main

import "core:fmt"
import "core:mem"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"

// _android_command joins adb and its arguments into one command slice.
@(private = "file")
_android_command :: proc(
	adb: string,
	prefix, arguments: []string,
	allocator: mem.Allocator,
) -> []string {
	command := make([]string, 1 + len(prefix) + len(arguments), allocator)
	command[0] = adb
	copy(command[1:], prefix)
	copy(command[1 + len(prefix):], arguments)
	return command
}

// _android_exec runs adb with a subcommand and arguments.
@(private = "file")
_android_exec :: proc(
	adb: string,
	prefix, arguments: []string,
	allocator: mem.Allocator,
) -> _Smoke_Exec_Result {
	command := _android_command(adb, prefix, arguments, allocator)
	return _smoke_exec(command, allocator)
}

// _android_shell_output runs adb shell and returns trimmed stdout.
@(private = "file")
_android_shell_output :: proc(
	adb: string,
	arguments: []string,
	allocator: mem.Allocator,
) -> (
	text: string,
	ok: bool,
) {
	result := _android_exec(adb, []string{"shell"}, arguments, allocator)
	if !_smoke_exec_succeeded(result) {
		return "", false
	}
	return strings.trim_space(string(result.stdout)), true
}

// _android_shell_run runs adb shell and reports whether the command succeeded.
@(private = "file")
_android_shell_run :: proc(adb: string, arguments: []string) -> bool {
	result := _android_exec(adb, []string{"shell"}, arguments, context.temp_allocator)
	ok := _smoke_exec_succeeded(result)
	free_all(context.temp_allocator)
	return ok
}

// _android_ignore_shell runs a best-effort adb shell command.
@(private = "file")
_android_ignore_shell :: proc(adb: string, arguments: []string) {
	_ = _android_shell_run(adb, arguments)
}

// _android_logcat returns the full logcat buffer.
@(private = "file")
_android_logcat :: proc(adb: string, allocator: mem.Allocator) -> (text: string, ok: bool) {
	result := _android_exec(adb, []string{"logcat", "-d", "-v", "brief"}, nil, allocator)
	if !_smoke_exec_succeeded(result) {
		return "", false
	}
	return string(result.stdout), true
}

// _android_capture takes a device screenshot and returns its PNG bytes.
@(private = "file")
_android_capture :: proc(adb: string, allocator: mem.Allocator) -> (png: []u8, ok: bool) {
	result := _android_exec(adb, []string{"exec-out", "screencap", "-p"}, nil, allocator)
	if !_smoke_exec_succeeded(result) || len(result.stdout) == 0 {
		return nil, false
	}
	return result.stdout, true
}

// _android_wait_log polls logcat for a marker.
@(private = "file")
_android_wait_log :: proc(adb, marker: string, seconds: int) -> bool {
	for _ in 0 ..< seconds {
		text, ok := _android_logcat(adb, context.temp_allocator)
		found := ok && _smoke_has_marker(text, marker)
		free_all(context.temp_allocator)
		if found {
			return true
		}
		time.sleep(time.Second)
	}
	return false
}

// _android_package_short returns the 15-character process name fragment that
// Android ps reports.
@(private = "file")
_android_package_short :: proc(package_name: string) -> string {
	return package_name[:min(len(package_name), 15)]
}

// _android_app_running reports whether the package process is listed by ps.
@(private = "file")
_android_app_running :: proc(adb, package_name: string) -> bool {
	text, ok := _android_shell_output(adb, []string{"ps", "-A"}, context.temp_allocator)
	running := ok && strings.contains(text, _android_package_short(package_name))
	free_all(context.temp_allocator)
	return running
}

// _android_wait_not_running polls until the app process disappears.
@(private = "file")
_android_wait_not_running :: proc(adb, package_name: string, seconds: int) -> bool {
	for _ in 0 ..< seconds {
		if !_android_app_running(adb, package_name) {
			return true
		}
		time.sleep(time.Second)
	}
	return false
}

// _android_pick_component returns the last line with a slash from
// resolve-activity output.
@(private)
_android_pick_component :: proc(output: string) -> (component: string, ok: bool) {
	line := output
	for len(line) > 0 {
		end := strings.index_byte(line, '\n')
		part := line
		if end >= 0 {
			part = line[:end]
			line = line[end + 1:]
		} else {
			line = ""
		}
		part = strings.trim_space(part)
		if strings.contains(part, "/") {
			component = part
			ok = true
		}
	}
	return component, ok
}

// _android_log_has_crash recognizes fatal signals, process crashes, ANRs, and
// forced finishes for one package.
@(private)
_android_log_has_crash :: proc(logcat, package_name: string) -> bool {
	line := logcat
	for len(line) > 0 {
		end := strings.index_byte(line, '\n')
		part := line
		if end >= 0 {
			part = line[:end]
			line = line[end + 1:]
		} else {
			line = ""
		}
		if strings.contains(part, package_name) &&
		   (strings.contains(part, "Fatal signal") ||
				   strings.contains(part, "Process: ") ||
				   strings.contains(part, "ANR in ") ||
				   strings.contains(part, "Force finishing")) {
			return true
		}
	}
	return false
}

// _android_log_has_save_marker requires the save marker to show a working
// directory under /data with the app's files directory.
@(private)
_android_log_has_save_marker :: proc(logcat: string) -> bool {
	line := logcat
	for len(line) > 0 {
		end := strings.index_byte(line, '\n')
		part := line
		if end >= 0 {
			part = line[:end]
			line = line[end + 1:]
		} else {
			line = ""
		}
		if strings.contains(part, "smoke save ok:") &&
		   strings.contains(part, "cwd=/data/") &&
		   strings.contains(part, "/files") {
			return true
		}
	}
	return false
}

// _android_parse_screen_size reads width and height from `wm size` output.
@(private)
_android_parse_screen_size :: proc(output: string) -> (width, height: int, ok: bool) {
	line := output
	for len(line) > 0 {
		end := strings.index_byte(line, '\n')
		part := line
		if end >= 0 {
			part = line[:end]
			line = line[end + 1:]
		} else {
			line = ""
		}
		part = strings.trim_space(part)
		if !strings.contains(part, "size:") {
			continue
		}
		colon := strings.index_byte(part, ':')
		if colon < 0 {
			continue
		}
		dimensions := strings.trim_space(part[colon + 1:])
		separator := strings.index_byte(dimensions, 'x')
		if separator <= 0 {
			continue
		}
		parsed_width, width_ok := strconv.parse_int(dimensions[:separator])
		parsed_height, height_ok := strconv.parse_int(dimensions[separator + 1:])
		if width_ok && height_ok && parsed_width > 0 && parsed_height > 0 {
			width = parsed_width
			height = parsed_height
			ok = true
		}
	}
	return width, height, ok
}

// _android_screen_size reads the current display size and falls back to the
// emulator profile size when the command cannot answer.
@(private = "file")
_android_screen_size :: proc(adb: string) -> (width, height: int) {
	output, ok := _android_shell_output(adb, []string{"wm", "size"}, context.temp_allocator)
	parsed_width, parsed_height, parsed_ok := _android_parse_screen_size(output)
	free_all(context.temp_allocator)
	if ok && parsed_ok {
		return parsed_width, parsed_height
	}
	return 1080, 2340
}

// _android_no_crash reads logcat and reports whether the package is crash free.
@(private = "file")
_android_no_crash :: proc(adb, package_name: string) -> bool {
	logcat, ok := _android_logcat(adb, context.temp_allocator)
	clean := ok && !_android_log_has_crash(logcat, package_name)
	free_all(context.temp_allocator)
	return clean
}

// _android_has_leaks reports whether the debug build logged unfreed allocations.
@(private = "file")
_android_has_leaks :: proc(adb: string) -> bool {
	logcat, ok := _android_logcat(adb, context.temp_allocator)
	leaked := ok && strings.contains(logcat, "allocations not freed")
	free_all(context.temp_allocator)
	return leaked
}

// _android_dump_logcat writes the logcat tail to stderr for diagnostics.
@(private = "file")
_android_dump_logcat :: proc(adb: string) {
	logcat, ok := _android_logcat(adb, context.temp_allocator)
	if ok {
		_smoke_print_tail("smoke android logcat", logcat, 120)
	}
	free_all(context.temp_allocator)
}

// _android_force_stop stops the package at the end of the check.
@(private = "file")
_android_force_stop :: proc(adb, package_name: string) {
	result := _android_exec(
		adb,
		[]string{"shell", "am", "force-stop", package_name},
		nil,
		context.temp_allocator,
	)
	_ = result
	free_all(context.temp_allocator)
}

// _android_wait_boot waits for the device and then for boot completion.
@(private = "file")
_android_wait_boot :: proc(adb: string, wait_seconds: int) -> bool {
	result := _android_exec(adb, []string{"wait-for-device"}, nil, context.temp_allocator)
	started := _smoke_exec_succeeded(result)
	free_all(context.temp_allocator)
	if !started {
		return false
	}
	// Android boot can take longer than the frame timeout, so allow 120s.
	boot_seconds := max(wait_seconds, 120)
	for _ in 0 ..< boot_seconds {
		text, ok := _android_shell_output(
			adb,
			[]string{"getprop", "sys.boot_completed"},
			context.temp_allocator,
		)
		complete := ok && text == "1"
		free_all(context.temp_allocator)
		if complete {
			return true
		}
		time.sleep(time.Second)
	}
	return false
}

// _android_save_frame copies a PNG into a stable scratch buffer for a failure
// artifact.
@(private = "file")
_android_save_frame :: proc(frame: []u8) {
	if len(frame) == 0 {
		return
	}
	_ = _smoke_save_failure_screenshot(frame, "bin/smoke-android-failure.png")
}

// _android_run performs the full emulator check.
@(private)
_android_smoke_run :: proc(config: ^Smoke_Config, allocator: mem.Allocator) -> int {
	if !os.exists(config.apk) {
		fmt.eprintfln("smoke: %s is missing; run make android GAME=smoke_probe", config.apk)
		return EXIT_FAIL
	}
	wait_seconds := max(config.timeout_seconds, 1)

	fmt.println("smoke: waiting for the Android device")
	if !_android_wait_boot(config.adb, wait_seconds) {
		fmt.eprintln("smoke: the Android device did not finish booting")
		return EXIT_FAIL
	}
	_android_ignore_shell(
		config.adb,
		[]string{"settings", "put", "global", "hide_error_dialogs", "1"},
	)
	_android_ignore_shell(config.adb, []string{"input", "keyevent", "KEYCODE_WAKEUP"})
	_android_ignore_shell(config.adb, []string{"wm", "dismiss-keyguard"})
	defer _android_force_stop(config.adb, config.package_name)

	fmt.printfln("smoke: installing %s", config.apk)
	uninstall := _android_exec(
		config.adb,
		[]string{"uninstall", config.package_name},
		nil,
		context.temp_allocator,
	)
	_ = uninstall
	free_all(context.temp_allocator)
	install := _android_exec(
		config.adb,
		[]string{"install", config.apk},
		nil,
		context.temp_allocator,
	)
	install_ok := _smoke_exec_succeeded(install)
	if !install_ok {
		_smoke_print_result("smoke android install", install)
	}
	free_all(context.temp_allocator)
	if !install_ok {
		fmt.eprintln("smoke: the APK did not install")
		return EXIT_FAIL
	}
	clear := _android_exec(config.adb, []string{"logcat", "-c"}, nil, context.temp_allocator)
	_ = clear
	free_all(context.temp_allocator)

	resolve := _android_exec(
		config.adb,
		[]string{"shell", "cmd", "package", "resolve-activity", "--brief", config.package_name},
		nil,
		context.temp_allocator,
	)
	component, component_ok := _android_pick_component(string(resolve.stdout))
	component_copy := strings.clone(component, allocator)
	free_all(context.temp_allocator)
	if !component_ok || component_copy == "" {
		fmt.eprintln("smoke: cannot resolve the Android activity")
		return EXIT_FAIL
	}

	fmt.printfln("smoke: starting %s", component_copy)
	start_result := _android_exec(
		config.adb,
		[]string{"shell", "am", "start", "-W", "-n", component_copy},
		nil,
		context.temp_allocator,
	)
	start_ok := _smoke_exec_succeeded(start_result)
	if !start_ok {
		_smoke_print_result("smoke android start", start_result)
	}
	free_all(context.temp_allocator)
	if !start_ok {
		fmt.eprintln("smoke: the Android app did not start")
		return EXIT_FAIL
	}

	if !_android_wait_log(config.adb, "smoke ready", wait_seconds) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android probe did not reach ready")
		return EXIT_FAIL
	}
	if !_android_wait_log(config.adb, "smoke frame ok:", wait_seconds) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android probe did not present a frame")
		return EXIT_FAIL
	}
	if !_android_wait_log(config.adb, "smoke image ok", 5) ||
	   !_android_wait_log(config.adb, "smoke audio ok", 5) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android probe did not finish its startup checks")
		return EXIT_FAIL
	}
	logcat, logcat_ok := _android_logcat(config.adb, context.temp_allocator)
	save_ok := logcat_ok && _android_log_has_save_marker(logcat)
	failed_check := logcat_ok && strings.contains(logcat, "smoke failure:")
	if failed_check {
		_smoke_print_tail("smoke android logcat", logcat, 120)
	}
	free_all(context.temp_allocator)
	if failed_check {
		fmt.eprintln("smoke: the Android probe reported a failed check")
		return EXIT_FAIL
	}
	if !save_ok {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: saves are not under the Android app files directory")
		return EXIT_FAIL
	}

	seen := false
	rendered := false
	last_frame: []u8
	defer if len(last_frame) > 0 {
		delete(last_frame)
	}
	frame_error := Png_Check_Error.None
	for _ in 0 ..< wait_seconds {
		if !_android_app_running(config.adb, config.package_name) {
			time.sleep(time.Second)
			continue
		}
		seen = true
		png, capture_ok := _android_capture(config.adb, context.temp_allocator)
		if capture_ok && len(png) > 0 {
			if len(last_frame) > 0 {
				delete(last_frame)
			}
			last_frame = make([]u8, len(png))
			copy(last_frame, png)
			frame_error = _png_check_bytes(png)
		} else {
			frame_error = .Unreadable
		}
		free_all(context.temp_allocator)
		if frame_error == .None {
			rendered = true
			break
		}
		time.sleep(time.Second)
	}
	if !seen {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android app is not running")
		return EXIT_FAIL
	}
	if !rendered {
		_android_save_frame(last_frame)
		_android_dump_logcat(config.adb)
		fmt.eprintfln(
			"smoke: the Android frame check failed: %s",
			png_check_error_string(frame_error),
		)
		return EXIT_FAIL
	}
	if !_android_no_crash(config.adb, config.package_name) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android app crashed")
		return EXIT_FAIL
	}
	fmt.println("smoke: the Android probe rendered")

	width, height := _android_screen_size(config.adb)
	x_buf: [32]u8
	y_buf: [32]u8
	x_text := strconv.write_int(x_buf[:], i64(width / 2), 10)
	y_text := strconv.write_int(y_buf[:], i64(height / 2), 10)
	fmt.printfln("smoke: tapping %dx%d", width, height)
	_android_ignore_shell(config.adb, []string{"input", "tap", x_text, y_text})
	if !_android_wait_log(config.adb, "smoke touch ok", 10) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android probe did not receive the tap")
		return EXIT_FAIL
	}

	fmt.println("smoke: pressing Back for Escape")
	_android_ignore_shell(config.adb, []string{"input", "keyevent", "KEYCODE_BACK"})
	if !_android_wait_log(config.adb, "smoke escape ok", 10) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android probe did not receive Escape from Back")
		return EXIT_FAIL
	}
	if !_android_app_running(config.adb, config.package_name) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: Back ended the Android app in Escape mode")
		return EXIT_FAIL
	}

	fmt.println("smoke: pausing and resuming")
	_android_ignore_shell(config.adb, []string{"input", "keyevent", "KEYCODE_HOME"})
	time.sleep(2 * time.Second)
	resume := _android_exec(
		config.adb,
		[]string{"shell", "am", "start", "-W", "-n", component_copy},
		nil,
		context.temp_allocator,
	)
	resume_ok := _smoke_exec_succeeded(resume)
	free_all(context.temp_allocator)
	if !resume_ok {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android activity did not resume")
		return EXIT_FAIL
	}
	resumed := false
	for _ in 0 ..< wait_seconds {
		if _android_app_running(config.adb, config.package_name) {
			resumed = true
			break
		}
		time.sleep(time.Second)
	}
	if !resumed {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android app did not resume")
		return EXIT_FAIL
	}
	time.sleep(time.Second)
	resume_png, resume_capture_ok := _android_capture(config.adb, context.temp_allocator)
	resume_frame_ok := false
	resume_frame_error := Png_Check_Error.Unreadable
	if resume_capture_ok {
		if len(last_frame) > 0 {
			delete(last_frame)
		}
		last_frame = make([]u8, len(resume_png))
		copy(last_frame, resume_png)
		resume_frame_error = _png_check_bytes(resume_png)
		resume_frame_ok = resume_frame_error == .None
	}
	free_all(context.temp_allocator)
	if !resume_frame_ok {
		_android_save_frame(last_frame)
		_android_dump_logcat(config.adb)
		fmt.eprintfln(
			"smoke: the Android frame after resume failed: %s",
			png_check_error_string(resume_frame_error),
		)
		return EXIT_FAIL
	}
	if !_android_no_crash(config.adb, config.package_name) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android app crashed after resume")
		return EXIT_FAIL
	}

	fmt.println("smoke: pressing Back to quit")
	_android_ignore_shell(config.adb, []string{"input", "keyevent", "KEYCODE_BACK"})
	if !_android_wait_log(config.adb, "smoke quit ok", 10) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android probe did not receive the second Escape")
		return EXIT_FAIL
	}
	if !_android_wait_not_running(config.adb, config.package_name, 15) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android app did not quit after the second Escape")
		return EXIT_FAIL
	}
	if !_android_wait_log(config.adb, "smoke shutdown ok", 5) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android probe did not shut down cleanly")
		return EXIT_FAIL
	}
	if !_android_no_crash(config.adb, config.package_name) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the Android app crashed during shutdown")
		return EXIT_FAIL
	}
	if _android_has_leaks(config.adb) {
		_android_dump_logcat(config.adb)
		fmt.eprintln("smoke: the debug Android build reported leaked allocations")
		return EXIT_FAIL
	}

	fmt.println("smoke: android probe passed checks, input, render, and shutdown")
	return EXIT_OK
}
