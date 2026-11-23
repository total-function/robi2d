#+build !js
package engine

import "core:fmt"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:testing"

@(private)
SAVE_TEST_DIRECTORY :: "bin"

@(private)
Save_Test_Inner :: struct {
	width:  int,
	height: int,
}

@(private)
Save_Test_Mode :: enum {
	Slow,
	Normal,
	Fast,
}

@(private)
Save_Test_Data :: struct {
	id:      u32,
	volume:  f32,
	enabled: bool,
	mode:    Save_Test_Mode,
	inner:   Save_Test_Inner,
	values:  [3]i32,
}

@(private)
_save_test_path :: proc(name: string) -> string {
	_ = os.make_directory(SAVE_TEST_DIRECTORY)
	return fmt.tprintf("%s/%s", SAVE_TEST_DIRECTORY, name)
}

@(private)
_save_test_remove :: proc(path: string) {
	_ = os.remove(path)
}

@(test)
save_round_trips_through_bytes :: proc(t: ^testing.T) {
	// Given a nested struct and the current version
	data := Save_Test_Data {
		id = 42,
		volume = 0.75,
		enabled = true,
		mode = .Fast,
		inner = {width = 1280, height = 720},
		values = {1, -2, 3},
	}
	version: u32 = 2

	// When the engine encodes and decodes it
	bytes, encode_error := save_encode(data, version, context.temp_allocator)
	defer delete(bytes, context.temp_allocator)
	testing.expect(t, save_error_ok(encode_error))

	decoded: Save_Test_Data
	saved_version, decode_error := save_decode(bytes, &decoded, version, context.temp_allocator)

	// Then the data and version survive the round trip
	testing.expect(t, save_error_ok(decode_error))
	testing.expect_value(t, saved_version, version)
	testing.expect_value(t, decoded, data)
}

@(test)
save_round_trips_through_file :: proc(t: ^testing.T) {
	// Given a nested struct and a temporary file under bin/
	data := Save_Test_Data {
		id = 7,
		volume = 0.25,
		enabled = false,
		mode = .Slow,
		inner = {width = 800, height = 600},
		values = {4, 5, 6},
	}
	version: u32 = 2
	path := _save_test_path("save_test_round_trip.json")
	defer _save_test_remove(path)

	// When the engine writes and reads it
	write_error := save_write_file(path, data, version, context.temp_allocator)
	testing.expect(t, save_error_ok(write_error))

	decoded: Save_Test_Data
	saved_version, read_error := save_read_file(path, &decoded, version, context.temp_allocator)

	// Then the file holds the data and the saved version
	testing.expect(t, save_error_ok(read_error))
	testing.expect_value(t, saved_version, version)
	testing.expect_value(t, decoded, data)
	testing.expect(t, !os.exists(fmt.tprintf("%s.tmp", path)), "expected no temp file")
}

@(test)
save_newer_version_is_rejected_with_both_versions :: proc(t: ^testing.T) {
	// Given bytes written with a newer version
	data := Save_Test_Data {
		id = 1,
	}
	bytes, encode_error := save_encode(data, 3, context.temp_allocator)
	defer delete(bytes, context.temp_allocator)
	testing.expect(t, save_error_ok(encode_error))

	// When the engine decodes them with the current version 2
	decoded := Save_Test_Data {
		id = 99,
	}
	saved_version, err := save_decode(bytes, &decoded, 2, context.temp_allocator)

	// Then the decode fails, names both versions, and leaves the destination zero
	testing.expect_value(t, err.kind, Save_Error_Kind.Version_Too_New)
	testing.expect_value(t, err.saved_version, u32(3))
	testing.expect_value(t, err.current_version, u32(2))
	testing.expect_value(t, saved_version, u32(3))
	testing.expect_value(t, decoded, Save_Test_Data{})

	message_buf: [128]u8
	message := save_error_format(err, message_buf[:])
	testing.expect_value(t, message, "save data: version 3 is newer than supported version 2")
}

@(test)
save_older_version_is_accepted_and_reports_its_version :: proc(t: ^testing.T) {
	// Given bytes written with an older version
	data := Save_Test_Data {
		id = 5,
		inner = {width = 320, height = 240},
	}
	bytes, encode_error := save_encode(data, 1, context.temp_allocator)
	defer delete(bytes, context.temp_allocator)
	testing.expect(t, save_error_ok(encode_error))

	// When the engine decodes them with the current version 2
	decoded: Save_Test_Data
	saved_version, err := save_decode(bytes, &decoded, 2, context.temp_allocator)

	// Then the data loads and the older version is reported so the game can migrate
	testing.expect(t, save_error_ok(err))
	testing.expect_value(t, saved_version, u32(1))
	testing.expect_value(t, decoded, data)
}

@(test)
save_missing_file_returns_not_found_and_a_zero_value :: proc(t: ^testing.T) {
	// Given a path that does not exist
	path := _save_test_path("save_test_missing.json")
	_save_test_remove(path)
	decoded := Save_Test_Data {
		id = 99,
	}

	// When the engine reads it
	saved_version, err := save_read_file(path, &decoded, 2, context.temp_allocator)

	// Then the read reports Not_Found instead of asserting
	testing.expect_value(t, err.kind, Save_Error_Kind.Not_Found)
	testing.expect_value(t, err.path, path)
	testing.expect_value(t, saved_version, u32(0))
	testing.expect_value(t, decoded, Save_Test_Data{})
}

@(test)
save_corrupt_file_returns_invalid_data_and_a_zero_value :: proc(t: ^testing.T) {
	// Given a file that is not JSON
	path := _save_test_path("save_test_corrupt.json")
	defer _save_test_remove(path)
	write_error := os.write_entire_file(path, "{ this is not json")
	testing.expect(t, write_error == nil)
	decoded := Save_Test_Data {
		id = 99,
	}

	// When the engine reads it
	_, err := save_read_file(path, &decoded, 2, context.temp_allocator)

	// Then the read reports Invalid_Data and leaves the destination zero
	testing.expect_value(t, err.kind, Save_Error_Kind.Invalid_Data)
	testing.expect_value(t, err.path, path)
	testing.expect_value(t, decoded, Save_Test_Data{})
}

@(test)
save_empty_file_returns_invalid_data_and_a_zero_value :: proc(t: ^testing.T) {
	// Given an empty file
	path := _save_test_path("save_test_empty.json")
	defer _save_test_remove(path)
	write_error := os.write_entire_file(path, "")
	testing.expect(t, write_error == nil)
	decoded := Save_Test_Data {
		id = 99,
	}

	// When the engine reads it
	_, err := save_read_file(path, &decoded, 2, context.temp_allocator)

	// Then the read reports Invalid_Data and leaves the destination zero
	testing.expect_value(t, err.kind, Save_Error_Kind.Invalid_Data)
	testing.expect_value(t, err.path, path)
	testing.expect_value(t, decoded, Save_Test_Data{})
}

@(test)
save_path_joins_root_app_and_file :: proc(t: ^testing.T) {
	// Given a root, an app name, and a file name
	root := ".saves"
	app_name := "examples"
	file_name := "settings.json"

	// When the path is joined
	path, err := _save_path_join(root, app_name, file_name, context.temp_allocator)

	// Then the path names the app directory and the file
	expected, _ := filepath.join({root, app_name, file_name}, context.temp_allocator)
	testing.expect(t, save_error_ok(err))
	testing.expect_value(t, path, expected)
}

@(test)
save_arg_value_reads_both_flag_forms :: proc(t: ^testing.T) {
	// Given a flag followed by a value
	value, found := _save_arg_value({"game", SAVE_DIR_FLAG, "/tmp/saves"}, SAVE_DIR_FLAG)
	testing.expect(t, found)
	testing.expect_value(t, value, "/tmp/saves")

	// When the value uses an equals sign
	value, found = _save_arg_value({"game", "--save-dir=/tmp/saves"}, SAVE_DIR_FLAG)

	// Then the value is read the same way
	testing.expect(t, found)
	testing.expect_value(t, value, "/tmp/saves")

	// When the flag has no value, it is still reported as present
	value, found = _save_arg_value({"game", SAVE_DIR_FLAG}, SAVE_DIR_FLAG)
	testing.expect(t, found)
	testing.expect_value(t, value, "")

	// When the flag is absent, it is not found
	_, found = _save_arg_value({"game"}, SAVE_DIR_FLAG)
	testing.expect(t, !found)
}

@(test)
save_path_frees_the_env_root_with_the_caller_allocator :: proc(t: ^testing.T) {
	// Given an env override and a tracking allocator
	_ = os.set_env(SAVE_ROOT_ENV, "bin/save_test_env_root")
	defer _ = os.unset_env(SAVE_ROOT_ENV)

	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)

	// When save_path builds a path with that allocator
	path, err := save_path("app", "settings.json", allocator)
	testing.expect(t, save_error_ok(err))
	testing.expect(t, strings.contains(path, "save_test_env_root"), "the env root should be used")
	delete(path, allocator)

	// Then the env clone is freed too, so no allocation is left tracked
	testing.expect(
		t,
		len(tracker.allocation_map) == 0,
		"save_path should free the env root with the caller allocator",
	)
}

@(test)
save_write_file_creates_parent_directories :: proc(t: ^testing.T) {
	// Given a nested directory that does not exist
	directory := "bin/save_test_nested"
	_ = os.remove_all(directory)
	defer _ = os.remove_all(directory)
	path := fmt.tprintf("%s/settings.json", directory)
	data := Save_Test_Data {
		id = 11,
	}

	// When the engine writes the file
	write_error := save_write_file(path, data, 1, context.temp_allocator)

	// Then it creates the directory and the file can be read back
	testing.expect(t, save_error_ok(write_error))
	decoded: Save_Test_Data
	_, read_error := save_read_file(path, &decoded, 1, context.temp_allocator)
	testing.expect(t, save_error_ok(read_error))
	testing.expect_value(t, decoded, data)
}

@(test)
save_error_format_names_the_path_and_kind :: proc(t: ^testing.T) {
	// Given a write failure with a path
	err := Save_Error {
		kind = .Write_Failed,
		path = "settings.json",
	}

	// When the error is formatted
	message_buf: [128]u8
	message := save_error_format(err, message_buf[:])

	// Then the message names the path and the failure in one line
	testing.expect_value(t, message, "save \"settings.json\": file cannot be written")
	testing.expect(t, !strings.contains(message, "\n"), "expected a single-line save error")
}
