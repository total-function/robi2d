// Web smoke check.
//
// Serves the probe build on loopback, loads it in headless Chromium, and
// checks that the shared probe drew its color quadrants.
package main

import "core:fmt"
import "core:mem"
import "core:net"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:time"

// _web_smoke_find_chrome returns the browser path from --chrome, CHROME_BIN,
// PATH, or the standard install locations.
@(private)
_web_smoke_find_chrome :: proc(
	config: ^Smoke_Config,
	allocator: mem.Allocator,
) -> (
	path: string,
	ok: bool,
) {
	if config.chrome != "" {
		if os.exists(config.chrome) {
			return config.chrome, true
		}
		return "", false
	}
	path_env := os.get_env("PATH", allocator)
	if path_env != "" {
		directory_start := 0
		for index := 0; index <= len(path_env); index += 1 {
			if index < len(path_env) && path_env[index] != os.Path_List_Separator {
				continue
			}
			directory := path_env[directory_start:index]
			directory_start = index + 1
			if directory == "" {
				continue
			}
			if candidate, found := _web_smoke_search_directory(directory, allocator); found {
				return candidate, true
			}
		}
	}
	return _web_smoke_standard_chrome(allocator)
}

// _web_smoke_search_directory checks the common browser names in one directory.
@(private)
_web_smoke_search_directory :: proc(
	directory: string,
	allocator: mem.Allocator,
) -> (
	path: string,
	ok: bool,
) {
	names := []string{"google-chrome", "google-chrome-stable", "chromium", "chromium-browser"}
	when ODIN_OS == .Windows {
		names = []string{"chrome.exe", "google-chrome.exe", "chromium.exe", "chromium-browser.exe"}
	}
	for name in names {
		candidate, join_err := filepath.join({directory, name}, allocator)
		if join_err != nil {
			continue
		}
		if os.exists(candidate) {
			return candidate, true
		}
	}
	return "", false
}

// _web_smoke_standard_chrome checks the default application paths.
@(private)
_web_smoke_standard_chrome :: proc(allocator: mem.Allocator) -> (path: string, ok: bool) {
	when ODIN_OS == .Darwin {
		paths := []string {
			"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
			"/Applications/Chromium.app/Contents/MacOS/Chromium",
		}
		for candidate in paths {
			if os.exists(candidate) {
				return candidate, true
			}
		}
	} else when ODIN_OS == .Windows {
		roots := []string {
			os.get_env("PROGRAMFILES", allocator),
			os.get_env("PROGRAMFILES(X86)", allocator),
			os.get_env("LOCALAPPDATA", allocator),
		}
		for root in roots {
			if root == "" {
				continue
			}
			candidates := []string {
				"Google/Chrome/Application/chrome.exe",
				"Chromium/Application/chrome.exe",
			}
			for candidate in candidates {
				joined, join_err := filepath.join({root, candidate}, allocator)
				if join_err == nil && os.exists(joined) {
					return joined, true
				}
			}
		}
	}
	return "", false
}

// _web_smoke_server_ready tries to connect to the local HTTP server.
@(private)
_web_smoke_server_ready :: proc(port: int) -> bool {
	socket, dial_err := net.dial_tcp_from_endpoint(
		net.Endpoint{address = net.IP4_Loopback, port = port},
	)
	if dial_err != nil {
		return false
	}
	net.close(socket)
	return true
}

// _web_smoke_run starts the local server, runs headless Chromium, and checks
// the probe frame.
@(private)
_web_smoke_run :: proc(config: ^Smoke_Config, allocator: mem.Allocator) -> int {
	index_path, index_join_err := filepath.join({config.web_dir, "index.html"}, allocator)
	if index_join_err != nil || !os.exists(index_path) {
		fmt.eprintfln(
			"smoke: %s/index.html is missing; run make build TARGET=web GAME=smoke_probe",
			config.web_dir,
		)
		return EXIT_FAIL
	}
	chrome, chrome_ok := _web_smoke_find_chrome(config, allocator)
	if !chrome_ok {
		fmt.eprintln("smoke: no Chromium or Chrome found; set CHROME_BIN or pass --chrome")
		return EXIT_FAIL
	}

	executable, executable_err := os.get_executable_path(allocator)
	if executable_err != nil {
		fmt.eprintln("smoke: cannot locate the smoke executable")
		return EXIT_FAIL
	}
	port_buf: [32]u8
	port_text := strconv.write_int(port_buf[:], i64(config.web_port), 10)
	server_args := []string {
		executable,
		"web",
		"--serve",
		"--dir",
		config.web_dir,
		"--port",
		port_text,
	}
	server_process, server_start_err := os.process_start(
		{command = server_args, stdout = os.stdout, stderr = os.stderr},
	)
	if server_start_err != nil {
		fmt.eprintfln("smoke: cannot start the local web server: %v", server_start_err)
		return EXIT_FAIL
	}
	defer {
		_ = os.process_kill(server_process)
		_, _ = os.process_wait(server_process)
	}

	server_ready := false
	for _ in 0 ..< 50 {
		if _web_smoke_server_ready(config.web_port) {
			server_ready = true
			break
		}
		time.sleep(100 * time.Millisecond)
	}
	if !server_ready {
		fmt.eprintln("smoke: the local web server did not start")
		return EXIT_FAIL
	}

	directory, directory_err := os.make_directory_temp("", "robi2d_smoke_web_*", allocator)
	if directory_err != nil {
		fmt.eprintln("smoke: cannot create a temporary directory")
		return EXIT_FAIL
	}
	defer os.remove_all(directory)

	url := fmt.aprintf("http://127.0.0.1:%d/", config.web_port, allocator = allocator)
	rendered := false
	for attempt in 1 ..= 3 {
		profile := fmt.aprintf("profile-%d", attempt, allocator = allocator)
		profile_path, profile_join_err := filepath.join({directory, profile}, allocator)
		shot_name := fmt.aprintf("shot-%d.png", attempt, allocator = allocator)
		shot_path, shot_join_err := filepath.join({directory, shot_name}, allocator)
		if profile_join_err != nil || shot_join_err != nil {
			fmt.eprintln("smoke: cannot build the browser paths")
			return EXIT_FAIL
		}
		profile_arg := fmt.aprintf("--user-data-dir=%s", profile_path, allocator = allocator)
		shot_arg := fmt.aprintf("--screenshot=%s", shot_path, allocator = allocator)
		command := []string {
			chrome,
			"--headless=new",
			"--no-sandbox",
			"--no-first-run",
			"--no-default-browser-check",
			"--disable-gpu",
			"--disable-dev-shm-usage",
			"--enable-unsafe-swiftshader",
			profile_arg,
			"--virtual-time-budget=20000",
			"--window-size=1280,720",
			"--run-all-compositor-stages-before-draw",
			"--dump-dom",
			shot_arg,
			url,
		}
		result := _smoke_exec(command, context.temp_allocator)
		if !_smoke_exec_succeeded(result) {
			fmt.eprintf("smoke: web attempt %d: %s\n", attempt, _smoke_exec_failure_text(result))
			_smoke_print_tail("smoke web browser", string(result.stderr), 40)
			free_all(context.temp_allocator)
			continue
		}
		if !_smoke_has_marker(string(result.stdout), "webgl-canvas") {
			fmt.eprintfln("smoke: web attempt %d loaded no WebGL canvas", attempt)
			free_all(context.temp_allocator)
			continue
		}
		if !os.exists(shot_path) {
			fmt.eprintfln("smoke: web attempt %d wrote no screenshot", attempt)
			free_all(context.temp_allocator)
			continue
		}
		frame_error := _png_check_file(shot_path)
		if frame_error == .None {
			rendered = true
			free_all(context.temp_allocator)
			break
		}
		_ = _smoke_save_failure_file(shot_path, "bin/smoke-web-failure.png", allocator)
		fmt.eprintfln(
			"smoke: web attempt %d frame check failed: %s",
			attempt,
			png_check_error_string(frame_error),
		)
		_smoke_print_tail("smoke web browser", string(result.stderr), 40)
		free_all(context.temp_allocator)
	}
	if !rendered {
		fmt.eprintln("smoke: the headless browser did not render the probe after 3 attempts")
		return EXIT_FAIL
	}
	fmt.println("smoke: web probe rendered")
	return EXIT_OK
}
