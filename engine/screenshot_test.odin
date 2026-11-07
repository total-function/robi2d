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

	// Then the parent directory exists
	testing.expect(t, ok)
	testing.expect(t, os.exists("bin/screenshot_test_nested/shots"))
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
