#+build !js
package game

import "../../engine"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:reflect"

// This file holds the scripted-run file IO. A web build has no file system, so
// example_play_io_web.odin supplies the stubs.

// example_play_write_trace saves the collected trace lines.
example_play_write_trace :: proc() {
	if example_play_options.trace == "" {
		return
	}
	if write_error := os.write_entire_file(
		example_play_options.trace,
		example_play_trace_bytes[:],
	); write_error != nil {
		engine.logger_errorf("trace %q: write failed", example_play_options.trace)
		return
	}
	engine.logger_infof("trace: wrote %s", example_play_options.trace)
}

@(private)
example_play_open_trace :: proc() {
	directory := filepath.dir(example_play_options.trace)
	if len(directory) == 0 || directory == "." {
		return
	}
	if directory_error := os.make_directory_all(directory);
	   directory_error != nil && directory_error != .Exist {
		example_play_fail(
			fmt.tprintf("trace %q: cannot create the directory", example_play_options.trace),
		)
	}
}

@(private)
example_play_load_scenario :: proc(path: string) {
	bytes, read_error := os.read_entire_file(path, context.temp_allocator)
	if read_error != nil {
		example_play_fail(fmt.tprintf("scenario %q: cannot read the file", path))
		return
	}

	scenario: Example_Scenario
	if unmarshal_error := json.unmarshal(bytes, &scenario, allocator = context.temp_allocator);
	   unmarshal_error != nil {
		example_play_fail(fmt.tprintf("scenario %q: invalid JSON", path))
		return
	}

	if id, ok := reflect.enum_from_name(Example_Id, scenario.Scene); ok {
		example_play_start_scene = id
		example_play_has_start_scene = true
	} else {
		example_play_fail(fmt.tprintf("scenario %q: unknown scene %q", path, scenario.Scene))
		return
	}
	if scenario.Seed != 0 && !example_play_options.has_seed {
		example_play_options.seed = scenario.Seed
		example_play_options.has_seed = true
	}
	if scenario.Frames > 0 && !example_play_options.frames_set {
		example_play_options.frames = scenario.Frames
		example_play_options.frames_set = true
	}
	example_play_set_steps(scenario.Steps, path)
}

@(private)
example_play_load_script :: proc(path: string) {
	bytes, read_error := os.read_entire_file(path, context.temp_allocator)
	if read_error != nil {
		example_play_fail(fmt.tprintf("script %q: cannot read the file", path))
		return
	}

	script: Example_Script
	if unmarshal_error := json.unmarshal(bytes, &script, allocator = context.temp_allocator);
	   unmarshal_error != nil {
		example_play_fail(fmt.tprintf("script %q: invalid JSON", path))
		return
	}
	example_play_set_steps(script.Steps, path)
}
