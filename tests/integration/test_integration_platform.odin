package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

// The null platform supplies real window and screen procedures with no display
// server. setup_fake_k2 points karl2d at fake_platform_state, so these tests run
// without a window.

@(test)
window_get_scale_returns_one_on_the_null_platform :: proc(t: ^testing.T) {
	// Given the null platform
	setup_fake_k2(1, {0, 0})

	// When the engine reads the window scale
	scale := under_test.window_get_scale()

	// Then the null platform reports 100% scale
	testing.expect_value(t, scale, f32(1))
}

@(test)
screen_size_reads_the_null_platform_state :: proc(t: ^testing.T) {
	// Given a 1600 by 900 platform state, which differs from the setup default
	setup_fake_k2(1, {0, 0})
	fake_platform_state.width = 1600
	fake_platform_state.height = 900

	// When the engine reads the screen size
	width := under_test.screen_get_width()
	height := under_test.screen_get_height()
	size := under_test.screen_get_size()

	// Then the engine reports the platform size
	testing.expect_value(t, width, 1600)
	testing.expect_value(t, height, 900)
	testing.expect_value(t, size, under_test.Vec2{1600, 900})
}

@(test)
window_set_mode_writes_the_mode_to_the_platform_state :: proc(t: ^testing.T) {
	// Given a windowed null platform and a window record
	setup_fake_k2(1, {0, 0})
	window: under_test.Window
	testing.expect_value(t, k2.get_window_mode(), k2.Window_Mode.Windowed)

	// When the engine changes the window mode
	under_test.window_set_mode(&window, .Windowed_Resizable)

	// Then the window record and the platform state hold the new mode
	testing.expect_value(t, window.mode, under_test.Window_Mode.Windowed_Resizable)
	testing.expect_value(t, k2.get_window_mode(), k2.Window_Mode.Windowed_Resizable)
	testing.expect_value(t, fake_platform_state.window_mode, k2.Window_Mode.Windowed_Resizable)
}

@(test)
cursor_set_visibility_updates_the_null_platform_state :: proc(t: ^testing.T) {
	// Given a visible cursor on the null platform
	setup_fake_k2(1, {0, 0})
	testing.expect_value(t, fake_platform_state.cursor_hidden, false)

	// When the cursor is hidden and then shown again
	under_test.cursor_set_visibility(.Hidden)
	hidden := fake_platform_state.cursor_hidden
	under_test.cursor_set_visibility(.Visible)
	visible := !fake_platform_state.cursor_hidden

	// Then the platform state tracks both transitions
	testing.expect_value(t, hidden, true)
	testing.expect_value(t, visible, true)
}
