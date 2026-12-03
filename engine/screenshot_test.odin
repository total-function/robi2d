#+build !js
package engine

import "core:os"
import "core:testing"

@(test)
screenshot_parse_args_reads_path_and_frame :: proc(t: ^testing.T) {
	// Given a command line with a shot request
	args := []string{"game", "--shot", "shots/a.png", "--shot-frame", "42"}

	// When
	result := screenshot_parse_args(args)

	// Then
	testing.expect(t, result.enabled, "expected the request to be enabled")
	testing.expect_value(t, result.path, "shots/a.png")
	testing.expect_value(t, result.frame, 42)
}

@(test)
screenshot_parse_args_defaults_to_a_settle_frame :: proc(t: ^testing.T) {
	// Given only a path
	args := []string{"game", "--shot", "shot.png"}

	// When
	result := screenshot_parse_args(args)

	// Then
	testing.expect(t, result.enabled, "expected the request to be enabled")
	testing.expect_value(t, result.frame, SCREENSHOT_DEFAULT_FRAME)
}

@(test)
screenshot_prepare_path_creates_parent_directories :: proc(t: ^testing.T) {
	// Given a screenshot path with missing parent directories
	directory := "bin/screenshot_test_nested"
	_ = os.remove_all(directory)
	defer _ = os.remove_all(directory)
	path := "bin/screenshot_test_nested/shots/screenshot.png"

	// When the screenshot path is prepared
	ok := _screenshot_prepare_path(path)

	// Then the path exists
	testing.expect(t, ok)
	testing.expect(t, os.exists("bin/screenshot_test_nested/shots"))
}

@(test)
screenshot_capture_pixels_writes_a_png_file :: proc(t: ^testing.T) {
	// Given a 4x4 red pixel buffer and an output path under bin/
	directory := "bin/screenshot_test_write"
	_ = os.remove_all(directory)
	defer _ = os.remove_all(directory)
	path := "bin/screenshot_test_write/frame.png"
	pixels: [16]Color
	for &pixel in pixels {
		pixel = COLOR_RED
	}

	// When screenshot_capture_pixels writes the buffer
	ok := screenshot_capture_pixels(path, pixels[:], 4, 4)

	// Then the file exists and has a valid PNG header
	testing.expect_value(t, ok, true)
	bytes, read_err := os.read_entire_file(path, context.temp_allocator)
	testing.expect(t, read_err == nil)
	testing.expect(t, len(bytes) > 8)
	if len(bytes) >= 4 {
		testing.expect_value(t, bytes[0], u8(0x89))
		testing.expect_value(t, bytes[1], u8('P'))
		testing.expect_value(t, bytes[2], u8('N'))
		testing.expect_value(t, bytes[3], u8('G'))
	}

	// And the encoded PNG loads back with the original size and color
	loaded, load_err := image_load_from_file(path)
	defer image_destroy(loaded)
	testing.expect_value(t, load_err.kind, Asset_Error_Kind.None)
	testing.expect_value(t, loaded.width, 4)
	testing.expect_value(t, loaded.height, 4)
	testing.expect_value(t, image_get_pixel(loaded, 0, 0), COLOR_RED)
}

@(test)
screenshot_parse_args_without_shot_is_disabled :: proc(t: ^testing.T) {
	// Given no shot argument
	args := []string{"game", "--other"}

	// When
	result := screenshot_parse_args(args)

	// Then
	testing.expect(t, !result.enabled, "expected the request to be disabled")
}

@(test)
screenshot_parse_args_reads_frame_sequence_count :: proc(t: ^testing.T) {
	// Given a command line with a frame sequence count
	args := []string {
		"game",
		"--shot",
		"shots/clip.png",
		"--shot-frame",
		"10",
		"--shot-frames",
		"12",
	}

	// When parsed
	result := screenshot_parse_args(args)

	// Then the start frame and sequence count are stored
	testing.expect(t, result.enabled)
	testing.expect_value(t, result.path, "shots/clip.png")
	testing.expect_value(t, result.frame, 10)
	testing.expect_value(t, result.frames, 12)
}

@(test)
screenshot_sequence_path_formats_single_and_multi_frame_paths :: proc(t: ^testing.T) {
	// Given a single-frame capture and a 4-frame sequence
	single := screenshot_sequence_path("shots/out.png", 0, 1, context.temp_allocator)
	first := screenshot_sequence_path("shots/out.png", 0, 4, context.temp_allocator)
	fourth := screenshot_sequence_path("shots/out.png", 3, 4, context.temp_allocator)
	directory := screenshot_sequence_path("shots/seq/", 1, 4, context.temp_allocator)

	// Then single-frame keeps the base path and multi-frame numbers each PNG
	testing.expect_value(t, single, "shots/out.png")
	testing.expect_value(t, first, "shots/out_0001.png")
	testing.expect_value(t, fourth, "shots/out_0004.png")
	testing.expect_value(t, directory, "shots/seq/frame_0002.png")
}

@(test)
gif_recorder_encodes_multi_frame_gif89a_and_writes_file :: proc(t: ^testing.T) {
	// Given a 4x4 GIF recorder and two distinct frames
	recorder: Gif_Recorder
	started := gif_recorder_begin(&recorder, 4, 4, fps = 25)
	defer gif_recorder_destroy(&recorder)
	testing.expect_value(t, started, true)

	frame_a: [16]Color
	frame_b: [16]Color
	for index in 0 ..< 16 {
		frame_a[index] = index < 8 ? COLOR_RED : COLOR_DARK_GRAY
		frame_b[index] = index % 2 == 0 ? COLOR_BLUE : COLOR_WHITE
	}

	// When two frames are encoded and written to a .gif file
	testing.expect_value(t, gif_recorder_add_frame(&recorder, frame_a[:]), true)
	testing.expect_value(t, gif_recorder_add_frame(&recorder, frame_b[:]), true)
	testing.expect_value(t, recorder.frame_count, 2)

	directory := "bin/gif_test_write"
	_ = os.remove_all(directory)
	defer _ = os.remove_all(directory)
	path := "bin/gif_test_write/capture.gif"
	testing.expect_value(t, gif_path_is_gif(path), true)
	testing.expect_value(t, gif_path_is_gif("shots/frame.png"), false)
	testing.expect_value(t, gif_recorder_write_file(&recorder, path), true)

	// Then the file starts with GIF89a, stores the 4x4 canvas size, and ends with 0x3B
	bytes, read_err := os.read_entire_file(path, context.temp_allocator)
	testing.expect(t, read_err == nil)
	testing.expect(t, len(bytes) > 800)
	if len(bytes) >= 13 {
		testing.expect_value(t, string(bytes[:6]), "GIF89a")
		testing.expect_value(t, bytes[6], u8(4))
		testing.expect_value(t, bytes[7], u8(0))
		testing.expect_value(t, bytes[8], u8(4))
		testing.expect_value(t, bytes[9], u8(0))
		testing.expect_value(t, bytes[len(bytes) - 1], u8(0x3B))
	}
}

@(test)
gif_recorder_rejects_invalid_dimensions_and_short_buffers :: proc(t: ^testing.T) {
	// Given invalid dimensions or a short frame slice
	recorder: Gif_Recorder
	defer gif_recorder_destroy(&recorder)
	testing.expect_value(t, gif_recorder_begin(&recorder, 0, 4), false)
	testing.expect_value(t, gif_recorder_begin(&recorder, 4, 4), true)

	short_frame: [8]Color
	testing.expect_value(t, gif_recorder_add_frame(&recorder, short_frame[:]), false)
	testing.expect(t, gif_recorder_bytes(&recorder) == nil)
}

@(test)
gif_recorder_write_file_async_encodes_on_background_thread :: proc(t: ^testing.T) {
	// Given a recorder with staged frames
	recorder: Gif_Recorder
	testing.expect_value(t, gif_recorder_begin(&recorder, 4, 4, fps = 30), true)
	defer gif_recorder_destroy(&recorder)

	frame: [16]Color
	for &pixel in frame {
		pixel = COLOR_GREEN
	}
	testing.expect_value(t, gif_recorder_add_frame(&recorder, frame[:]), true)
	testing.expect_value(t, gif_recorder_add_frame(&recorder, frame[:]), true)

	directory := "bin/gif_test_async"
	_ = os.remove_all(directory)
	defer _ = os.remove_all(directory)
	path := "bin/gif_test_async/async.gif"

	// When gif_recorder_write_file_async starts and finishes
	started := gif_recorder_write_file_async(&recorder, path)
	testing.expect_value(t, started, true)
	_gif_recorder_wait_async(&recorder)
	status := gif_recorder_poll_async(&recorder)

	// Then the status reports .Succeeded and the GIF89a file exists on disk
	testing.expect_value(t, status, Gif_Async_Status.Succeeded)
	testing.expect_value(t, gif_recorder_poll_async(&recorder), Gif_Async_Status.Idle)
	bytes, read_err := os.read_entire_file(path, context.temp_allocator)
	testing.expect(t, read_err == nil)
	testing.expect(t, len(bytes) > 800)
	if len(bytes) >= 6 {
		testing.expect_value(t, string(bytes[:6]), "GIF89a")
		testing.expect_value(t, bytes[len(bytes) - 1], u8(0x3B))
	}
}
