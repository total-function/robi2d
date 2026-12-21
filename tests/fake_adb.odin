// fake_adb stands in for adb in the tools/smoke Android test.
//
// It walks a probe APK through a scripted device lifecycle. The state file
// path and screenshot PNG path come from ROBI2D_FAKE_ADB_STATE and
// ROBI2D_FAKE_ADB_PNG.
package main

import "core:fmt"
import "core:os"
import "core:strings"

FAKE_STATE_ENV :: "ROBI2D_FAKE_ADB_STATE"
FAKE_PNG_ENV :: "ROBI2D_FAKE_ADB_PNG"
FAKE_PACKAGE :: "com.karl2d.smoke_probe"

fake_read_state :: proc(path: string) -> string {
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if read_err != nil {
		return ""
	}
	return strings.trim_space(string(data))
}

fake_write_state :: proc(path, state: string) {
	_ = os.write_entire_file(path, state)
}

fake_print_logcat :: proc(state: string) {
	if state == "" || state == "installed" {
		return
	}
	lines := make([dynamic]string)
	defer delete(lines)
	append(
		&lines,
		"12-21 10:00:00 I smoke_probe: smoke ready",
		"12-21 10:00:00 I smoke_probe: smoke image ok",
		"12-21 10:00:00 I smoke_probe: smoke audio ok",
		"12-21 10:00:00 I smoke_probe: smoke save ok: .saves/smoke_probe/probe.json cwd=/data/user/0/com.karl2d.smoke_probe/files",
		"12-21 10:00:00 I smoke_probe: smoke frame ok: 720.0x1280.0",
	)
	if state == "touched" || state == "escaped" || state == "paused" || state == "resumed" {
		append(&lines, "12-21 10:00:01 I smoke_probe: smoke touch ok: 540.0 1170.0")
	}
	if state == "escaped" || state == "paused" || state == "resumed" {
		append(&lines, "12-21 10:00:01 I smoke_probe: smoke escape ok")
	}
	if state == "quit" || state == "stopped" {
		append(&lines, "12-21 10:00:02 I smoke_probe: smoke quit ok")
		append(&lines, "12-21 10:00:02 I smoke_probe: smoke shutdown ok")
	}
	for line in lines {
		fmt.println(line)
	}
}

fake_running :: proc(state: string) -> bool {
	switch state {
	case "started", "touched", "escaped", "paused", "resumed":
		return true
	}
	return false
}

fake_capture_png :: proc() -> bool {
	path := os.get_env(FAKE_PNG_ENV, context.temp_allocator)
	if path == "" {
		return false
	}
	data, read_err := os.read_entire_file(path, context.temp_allocator)
	if read_err != nil {
		return false
	}
	_, write_err := os.write(os.stdout, data)
	return write_err == nil
}

main :: proc() {
	state_path := os.get_env(FAKE_STATE_ENV, context.temp_allocator)
	if state_path == "" {
		os.exit(2)
	}
	state := fake_read_state(state_path)
	args := os.args[1:]
	if len(args) == 0 {
		os.exit(2)
	}

	switch args[0] {
	case "wait-for-device":
		os.exit(0)
	case "install":
		fake_write_state(state_path, "installed")
		os.exit(0)
	case "uninstall":
		fake_write_state(state_path, "")
		os.exit(0)
	case "logcat":
		if len(args) > 1 && args[1] == "-c" {
			os.exit(0)
		}
		fake_print_logcat(state)
		os.exit(0)
	case "exec-out":
		if !fake_capture_png() {
			os.exit(1)
		}
		os.exit(0)
	case "shell":
		if len(args) < 2 {
			os.exit(1)
		}
		fake_shell(state_path, state, args[1:])
		os.exit(0)
	}
	os.exit(1)
}

fake_shell :: proc(state_path, state: string, args: []string) {
	if len(args) == 0 {
		return
	}
	switch args[0] {
	case "getprop":
		if len(args) > 1 && args[1] == "sys.boot_completed" {
			fmt.println("1")
		}
	case "ps":
		if fake_running(state) {
			fmt.printfln("u0_a42 1234 1 0 0 com.karl2d.smoke_probe")
		}
	case "cmd":
		if len(args) > 1 && args[1] == "package" {
			fmt.printfln("%s/.MainActivity", FAKE_PACKAGE)
		}
	case "am":
		if len(args) > 1 && args[1] == "force-stop" {
			fake_write_state(state_path, "stopped")
		} else if len(args) > 1 && args[1] == "start" {
			if state == "" || state == "installed" {
				fake_write_state(state_path, "started")
			} else if state == "paused" {
				fake_write_state(state_path, "resumed")
			}
		}
	case "wm":
		if len(args) > 1 && args[1] == "size" {
			fmt.println("Physical size: 1080x2340")
		}
	case "input":
		if len(args) < 2 {
			return
		}
		if args[1] == "tap" {
			fake_write_state(state_path, "touched")
		} else if args[1] == "keyevent" && len(args) > 2 {
			switch args[2] {
			case "KEYCODE_HOME":
				fake_write_state(state_path, "paused")
			case "KEYCODE_BACK":
				if state == "escaped" || state == "resumed" {
					fake_write_state(state_path, "quit")
				} else {
					fake_write_state(state_path, "escaped")
				}
			}
		}
	}
}
