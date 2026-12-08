#+build !js
package engine

import "base:runtime"
import "core:os"
import "core:strings"
import "core:testing"

@(private)
MISSING_ASSET_PATH :: "assets/this_asset_does_not_exist.png"

// karl2d logs every failed decode at error level, and the test runner counts a
// log error as a test failure. Silence the logger while a test expects a
// failure on purpose.
@(private)
_asset_test_quiet_logger :: proc(
	_: rawptr,
	_: runtime.Logger_Level,
	_: string,
	_: runtime.Logger_Options,
	_ := #caller_location,
) {}

@(private)
_asset_test_quiet_logger_value :: proc() -> runtime.Logger {
	return {procedure = _asset_test_quiet_logger}
}

@(test)
asset_error_when_file_missing_reports_not_found :: proc(t: ^testing.T) {
	// Given a path that does not exist
	// When
	texture, err := texture_load_from_file(MISSING_ASSET_PATH)

	// Then the load fails, names the path, and returns the zero value
	testing.expect_value(t, err.kind, Asset_Error_Kind.File_Not_Found)
	testing.expect_value(t, err.path, MISSING_ASSET_PATH)
	testing.expect(t, texture == {}, "expected the zero texture on failure")
}

@(test)
asset_error_from_os_when_not_exist_reports_not_found :: proc(t: ^testing.T) {
	// Given a missing file error from core:os
	// When
	err := _asset_error_from_os("player.png", os.General_Error.Not_Exist)

	// Then the path stays as given
	testing.expect_value(t, err.kind, Asset_Error_Kind.File_Not_Found)
	testing.expect_value(t, err.path, "player.png")
}

@(test)
asset_error_from_os_when_other_error_reports_unreadable :: proc(t: ^testing.T) {
	// Given an OS error that is not a missing file
	// When
	err := _asset_error_from_os("player.png", os.General_Error.Exist)

	// Then
	testing.expect_value(t, err.kind, Asset_Error_Kind.File_Unreadable)
}

@(test)
asset_error_when_stream_file_missing_reports_not_found :: proc(t: ^testing.T) {
	// Given a path that does not exist
	// When
	stream, err := audio_stream_load_from_file("assets/this_sound_does_not_exist.ogg")

	// Then
	testing.expect_value(t, err.kind, Asset_Error_Kind.File_Not_Found)
	testing.expect_value(t, stream, Audio_Stream_None)
}

@(test)
asset_error_when_shader_file_missing_reports_not_found :: proc(t: ^testing.T) {
	// Given two paths that do not exist
	// When
	shader, err := shader_load_from_file(
		"assets/this_shader_does_not_exist.vert",
		"assets/this_shader_does_not_exist.frag",
	)

	// Then the vertex file is reported first
	testing.expect_value(t, err.kind, Asset_Error_Kind.File_Not_Found)
	testing.expect_value(t, err.path, "assets/this_shader_does_not_exist.vert")
	testing.expect_value(t, shader.handle, SHADER_NONE)
}

// A texture cannot be tested here: karl2d decodes through its frame allocator,
// which only `karl2d.init` sets, and that needs a real window. The audio clip
// decoder fails before it allocates, so it covers the invalid-data path.
@(test)
asset_error_when_audio_clip_bytes_invalid_reports_invalid_data :: proc(t: ^testing.T) {
	// Given bytes that are neither WAV nor OGG
	bytes := []u8{1, 2, 3, 4, 5, 6, 7, 8}
	previous_logger := context.logger
	context.logger = _asset_test_quiet_logger_value()
	defer context.logger = previous_logger

	// When
	clip, err := audio_clip_load_from_bytes(bytes)

	// Then
	testing.expect_value(t, err.kind, Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, clip, Audio_Clip_None)
}

@(test)
asset_error_when_audio_sound_bytes_invalid_reports_invalid_data :: proc(t: ^testing.T) {
	// Given bytes that are neither WAV nor OGG
	bytes := []u8{1, 2, 3, 4, 5, 6, 7, 8}
	previous_logger := context.logger
	context.logger = _asset_test_quiet_logger_value()
	defer context.logger = previous_logger

	// When
	sound, err := audio_sound_load_from_bytes(bytes)

	// Then the failure comes from the clip, and no sound is created
	testing.expect_value(t, err.kind, Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, sound, Audio_Sound_None)
}

@(test)
asset_error_ok_when_zero_value :: proc(t: ^testing.T) {
	// Given/When/Then
	testing.expect(t, asset_error_ok({}), "expected the zero error to mean success")
	testing.expect(
		t,
		!asset_error_ok({kind = .Invalid_Data}),
		"expected a failure kind to not be ok",
	)
}

@(test)
asset_error_format_when_path_and_kind_names_both :: proc(t: ^testing.T) {
	// Given
	err := Asset_Error {
		kind = .File_Not_Found,
		path = "player.png",
	}
	buf: [128]u8

	// When
	message := asset_error_format(err, buf[:])

	// Then
	testing.expectf(t, strings.contains(message, "player.png"), "expected the path in %q", message)
	testing.expectf(
		t,
		strings.contains(message, "does not exist"),
		"expected the kind text in %q",
		message,
	)
}

@(test)
asset_error_format_when_no_path_names_the_kind_only :: proc(t: ^testing.T) {
	// Given
	err := Asset_Error {
		kind = .Create_Failed,
	}
	buf: [128]u8

	// When
	message := asset_error_format(err, buf[:])

	// Then
	testing.expect_value(t, message, "resource creation failed")
}

@(test)
asset_error_format_when_ok_is_empty :: proc(t: ^testing.T) {
	// Given
	buf: [128]u8

	// When
	message := asset_error_format({}, buf[:])

	// Then
	testing.expect_value(t, message, "")
}
