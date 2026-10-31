package engine_sdl3

import "core:testing"

@(test)
sdl3_prefer_x11_when_display_is_set_and_driver_is_free :: proc(t: ^testing.T) {
	// Given an X11 display and no explicit driver
	// When
	prefer := _sdl3_prefer_x11(":0", "")

	// Then
	testing.expect_value(t, prefer, true)
}

@(test)
sdl3_prefer_x11_when_driver_is_set_explicitly :: proc(t: ^testing.T) {
	// Given the user picked a driver
	// When
	prefer := _sdl3_prefer_x11(":0", "wayland")

	// Then the explicit choice wins
	testing.expect_value(t, prefer, false)
}

@(test)
sdl3_prefer_x11_when_display_is_missing :: proc(t: ^testing.T) {
	// Given no X11 display
	// When
	prefer := _sdl3_prefer_x11("", "")

	// Then
	testing.expect_value(t, prefer, false)
}

@(test)
sdl3_prefer_x11_when_display_and_driver_are_missing :: proc(t: ^testing.T) {
	// Given neither an X11 display nor a driver choice
	// When
	prefer := _sdl3_prefer_x11("", "x11")

	// Then the explicit choice still wins
	testing.expect_value(t, prefer, false)
}
