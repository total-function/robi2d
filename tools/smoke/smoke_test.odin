package main

import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:testing"

import assetlib "../assetlib"

@(private = "file")
_smoke_test_fill_quadrants :: proc(image: ^assetlib.RGBA_Image) {
	half_width := image.width / 2
	half_height := image.height / 2
	for y in 0 ..< image.height {
		for x in 0 ..< image.width {
			color := assetlib.RGBA_Pixel{0, 0, 0, 255}
			switch {
			case x < half_width && y < half_height:
				color = {255, 0, 0, 255}
			case x >= half_width && y < half_height:
				color = {0, 255, 0, 255}
			case x < half_width && y >= half_height:
				color = {0, 0, 255, 255}
			case:
				color = {255, 255, 255, 255}
			}
			_ = assetlib.png_write_image_set(image, x, y, color)
		}
	}
}

@(private = "file")
_smoke_test_png :: proc(t: ^testing.T, fill: string) -> []u8 {
	image, create_err := assetlib.png_write_image_create(80, 60)
	if !testing.expect_value(t, create_err, assetlib.Png_Write_Error.None) {
		return nil
	}
	defer assetlib.png_write_image_destroy(&image)
	if fill == "quadrants" {
		_smoke_test_fill_quadrants(&image)
	} else {
		for y in 0 ..< image.height {
			for x in 0 ..< image.width {
				color := assetlib.RGBA_Pixel{0, 0, 0, 255}
				switch fill {
				case "red":
					color = {255, 0, 0, 255}
				case "white":
					color = {255, 255, 255, 255}
				}
				_ = assetlib.png_write_image_set(&image, x, y, color)
			}
		}
	}
	data, encode_err := assetlib.png_write_encode(image)
	if !testing.expect_value(t, encode_err, assetlib.Png_Write_Error.None) {
		return nil
	}
	return data
}

@(test)
smoke_parse_reads_commands_flags_and_help :: proc(t: ^testing.T) {
	// Given default config
	config := Smoke_Config {
		native_binary   = "bin/smoke_probe",
		web_dir         = "bin/web",
		web_port        = 8731,
		apk             = "bin/android/smoke_probe.apk",
		package_name    = "com.karl2d.smoke_probe",
		adb             = "adb",
		timeout_seconds = 60,
	}

	// When a command with overrides is parsed
	parsed, ok := _smoke_parse(
		[]string {
			"android",
			"--apk",
			"out/probe.apk",
			"--package",
			"com.example.smoke",
			"--adb",
			"/tmp/adb",
			"--timeout",
			"12",
		},
		&config,
	)

	// Then the command and flags are applied
	testing.expect(t, ok)
	testing.expect(t, !parsed.help)
	testing.expect_value(t, config.command, "android")
	testing.expect_value(t, config.apk, "out/probe.apk")
	testing.expect_value(t, config.package_name, "com.example.smoke")
	testing.expect_value(t, config.adb, "/tmp/adb")
	testing.expect_value(t, config.timeout_seconds, 12)

	// And server mode is accepted only for web
	parsed, ok = _smoke_parse([]string{"web", "--serve", "--port", "9000"}, &config)
	testing.expect(t, ok && config.serve && config.web_port == 9000)
	parsed, ok = _smoke_parse([]string{"native", "--help"}, &config)
	testing.expect(t, ok && parsed.help && config.command == "native")
}

@(test)
smoke_parse_rejects_bad_usage :: proc(t: ^testing.T) {
	// Given default config
	config := Smoke_Config{}

	// When the arguments are empty or malformed
	_, empty_ok := _smoke_parse(nil, &config)
	_, unknown_ok := _smoke_parse([]string{"browser"}, &config)
	_, missing_ok := _smoke_parse([]string{"native", "--binary"}, &config)
	_, port_ok := _smoke_parse([]string{"web", "--port", "0"}, &config)
	_, serve_ok := _smoke_parse([]string{"android", "--serve"}, &config)

	// Then every form is rejected
	testing.expect(t, !empty_ok)
	testing.expect(t, !unknown_ok)
	testing.expect(t, !missing_ok)
	testing.expect(t, !port_ok)
	testing.expect(t, !serve_ok)
}

@(test)
png_check_accepts_the_probe_quadrants :: proc(t: ^testing.T) {
	// Given a PNG with the four probe quadrants
	data := _smoke_test_png(t, "quadrants")
	if data == nil {
		return
	}
	defer delete(data)

	// When the bytes and a written file are checked
	bytes_error := _png_check_bytes(data)
	directory, directory_err := os.make_directory_temp(
		"",
		"robi2d_smoke_png_*",
		context.temp_allocator,
	)
	if !testing.expect(t, directory_err == nil, "cannot create the test directory") {
		return
	}
	defer os.remove_all(directory)
	path := strings.concatenate({directory, "/frame.png"}, context.temp_allocator)
	if !testing.expect(t, os.write_entire_file(path, data) == nil, "cannot write the PNG") {
		return
	}
	file_error := _png_check_file(path)

	// Then both pass
	testing.expect_value(t, bytes_error, Png_Check_Error.None)
	testing.expect_value(t, file_error, Png_Check_Error.None)
}

@(test)
png_check_rejects_blank_and_failed_frames :: proc(t: ^testing.T) {
	// Given a failed red frame, a black frame, and a white frame
	red := _smoke_test_png(t, "red")
	if red == nil {
		return
	}
	defer delete(red)
	black := _smoke_test_png(t, "black")
	if black == nil {
		return
	}
	defer delete(black)
	white := _smoke_test_png(t, "white")
	if white == nil {
		return
	}
	defer delete(white)

	// When each frame and a missing file are checked
	// Then each returns the expected quadrant failure
	testing.expect_value(t, _png_check_bytes(red), Png_Check_Error.Green_Quadrant)
	testing.expect_value(t, _png_check_bytes(black), Png_Check_Error.Red_Quadrant)
	testing.expect_value(t, _png_check_bytes(white), Png_Check_Error.Red_Quadrant)
	testing.expect_value(
		t,
		_png_check_file("bin/no_such_smoke_frame.png"),
		Png_Check_Error.Unreadable,
	)
}

@(test)
web_server_serves_build_files_and_rejects_traversal :: proc(t: ^testing.T) {
	// Given a web build directory with an index page and a wasm file
	directory, directory_err := os.make_directory_temp(
		"",
		"robi2d_smoke_web_*",
		context.temp_allocator,
	)
	if !testing.expect(t, directory_err == nil, "cannot create the web directory") {
		return
	}
	defer os.remove_all(directory)
	index_path := strings.concatenate({directory, "/index.html"}, context.temp_allocator)
	wasm_path := strings.concatenate({directory, "/main.wasm"}, context.temp_allocator)
	testing.expect(
		t,
		os.write_entire_file(index_path, "<canvas id=\"webgl-canvas\"></canvas>") == nil,
	)
	testing.expect(t, os.write_entire_file(wasm_path, []byte{0, 97, 115, 109}) == nil)

	// When the index, a wasm file with a query, a missing path, and a
	// traversal request are handled
	index_response := _web_server_handle_request(directory, "GET / HTTP/1.1\r\nHost: x\r\n\r\n")
	defer delete(index_response)
	wasm_response := _web_server_handle_request(directory, "GET /main.wasm?v=1 HTTP/1.1\r\n\r\n")
	defer delete(wasm_response)
	missing_response := _web_server_handle_request(directory, "GET /missing.js HTTP/1.1\r\n\r\n")
	defer delete(missing_response)
	traversal_response := _web_server_handle_request(directory, "GET /../secret HTTP/1.1\r\n\r\n")
	defer delete(traversal_response)
	post_response := _web_server_handle_request(directory, "POST / HTTP/1.1\r\n\r\n")
	defer delete(post_response)

	// Then the files have status, type, and content, and bad requests fail
	testing.expect(t, strings.contains(index_response, "HTTP/1.1 200 OK"))
	testing.expect(t, strings.contains(index_response, "Content-Type: text/html"))
	testing.expect(t, strings.contains(index_response, "webgl-canvas"))
	testing.expect(t, strings.contains(wasm_response, "HTTP/1.1 200 OK"))
	testing.expect(t, strings.contains(wasm_response, "Content-Type: application/wasm"))
	testing.expect(t, strings.contains(missing_response, "HTTP/1.1 404 Not Found"))
	testing.expect(t, strings.contains(traversal_response, "HTTP/1.1 404 Not Found"))
	testing.expect(t, strings.contains(post_response, "HTTP/1.1 405 Method Not Allowed"))
}

@(test)
android_helpers_read_logs_and_device_output :: proc(t: ^testing.T) {
	// Given resolve-activity output with noise and a component line
	component, component_ok := _android_pick_component(
		"priority=0 preferredOrder=0\ncom.karl2d.smoke_probe/.MainActivity\n",
	)
	testing.expect(t, component_ok)
	testing.expect_value(t, component, "com.karl2d.smoke_probe/.MainActivity")

	// When screen size output has physical and override lines
	width, height, size_ok := _android_parse_screen_size(
		"Physical size: 1080x2340\nOverride size: 720x1280\n",
	)
	// Then the last size wins
	testing.expect(t, size_ok)
	testing.expect_value(t, width, 720)
	testing.expect_value(t, height, 1280)

	// And log checks recognize crashes and saves under app storage
	crash_log := "12-21 10:00:00 E AndroidRuntime: Process: com.karl2d.smoke_probe, PID: 42\n"
	testing.expect(t, _android_log_has_crash(crash_log, "com.karl2d.smoke_probe"))
	testing.expect(t, !_android_log_has_crash("all good\n", "com.karl2d.smoke_probe"))
	save_log := "12-21 10:00:00 I flutter : smoke save ok: .saves/smoke_probe/probe.json cwd=/data/user/0/com.karl2d.smoke_probe/files\n"
	testing.expect(t, _android_log_has_save_marker(save_log))
	bad_save_log := "12-21 10:00:00 I flutter : smoke save ok: probe.json cwd=/tmp/files\n"
	testing.expect(t, !_android_log_has_save_marker(bad_save_log))
}

@(private = "file")
_smoke_test_fake_adb :: proc(t: ^testing.T) -> string {
	if configured := os.get_env("ROBI2D_FAKE_ADB", context.temp_allocator); configured != "" {
		return configured
	}
	suffix := ".exe" when ODIN_OS == .Windows else ""
	name := strings.concatenate({"fake_adb", suffix}, context.temp_allocator)
	path, join_err := filepath.join({filepath.dir(os.args[0]), name}, context.temp_allocator)
	if join_err != nil || !os.exists(path) {
		testing.expectf(t, false, "fake_adb is missing; run make test-tools")
		return ""
	}
	return path
}

@(test)
android_smoke_runs_the_probe_lifecycle :: proc(t: ^testing.T) {
	// Given a scripted adb, a probe APK, and a quadrant screenshot
	fake_adb := _smoke_test_fake_adb(t)
	if fake_adb == "" {
		return
	}
	directory, directory_err := os.make_directory_temp(
		"",
		"robi2d_smoke_android_*",
		context.temp_allocator,
	)
	if !testing.expect(t, directory_err == nil, "cannot create the test directory") {
		return
	}
	defer os.remove_all(directory)
	apk_path := strings.concatenate({directory, "/smoke_probe.apk"}, context.temp_allocator)
	if !testing.expect(
		t,
		os.write_entire_file(apk_path, []byte{80, 75, 3, 4}) == nil,
		"cannot write the APK",
	) {
		return
	}
	png_path := strings.concatenate({directory, "/frame.png"}, context.temp_allocator)
	png := _smoke_test_png(t, "quadrants")
	if png == nil {
		return
	}
	defer delete(png)
	if !testing.expect(t, os.write_entire_file(png_path, png) == nil, "cannot write the frame") {
		return
	}
	state_path := strings.concatenate({directory, "/state"}, context.temp_allocator)
	_ = os.set_env("ROBI2D_FAKE_ADB_STATE", state_path)
	_ = os.set_env("ROBI2D_FAKE_ADB_PNG", png_path)
	defer {
		_ = os.unset_env("ROBI2D_FAKE_ADB_STATE")
		_ = os.unset_env("ROBI2D_FAKE_ADB_PNG")
	}

	// When the Android smoke check runs against the scripted adb
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena)
	defer mem.dynamic_arena_destroy(&arena)
	arena_allocator := mem.dynamic_arena_allocator(&arena)
	config := Smoke_Config {
		apk             = strings.clone(apk_path, arena_allocator),
		package_name    = "com.karl2d.smoke_probe",
		adb             = strings.clone(fake_adb, arena_allocator),
		timeout_seconds = 5,
	}
	status := _android_smoke_run(&config, arena_allocator)

	// Then the full render, touch, Back, pause/resume, and quit flow passes
	testing.expect_value(t, status, EXIT_OK)
}
