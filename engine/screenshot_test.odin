#+build !js
package engine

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
screenshot_parse_args_without_shot_is_disabled :: proc(t: ^testing.T) {
	// Given no shot argument
	args := []string{"game", "--other"}

	// When
	result := screenshot_parse_args(args)

	// Then
	testing.expect(t, !result.enabled, "expected the request to be disabled")
}
