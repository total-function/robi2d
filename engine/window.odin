package engine

import k2 "../vendor/karl2d"

// Window_Mode selects windowed, resizable windowed, or borderless fullscreen.
Window_Mode :: k2.Window_Mode

// Window_Position is a window position in OS screen coordinates.
Window_Position :: struct {
	// x is the horizontal offset in OS screen coordinates.
	x: int,
	// y is the vertical offset in OS screen coordinates.
	y: int,
}

// Window records the window title, mode, and position.
// The engine does not read these fields back from the OS window.
Window :: struct {
	// title is stored by window_init. No procedure applies it to the OS window.
	title:    string,
	// mode is the last mode passed to window_init or window_set_mode.
	mode:     Window_Mode,
	// position is the last position passed to window_set_position.
	position: Window_Position,
}

// window_init stores the title and mode in window. It does not change the OS window.
// Use window_set_mode or window_set_position to apply changes.
window_init :: proc(window: ^Window, title: string, window_mode: Window_Mode) {
	window.title = title
	window.mode = window_mode
}

// window_get_scale returns the OS scale of the window.
// 1 means 100%, 1.5 means 150%.
window_get_scale :: proc() -> f32 {
	return k2.get_window_scale()
}

// window_set_position moves the OS window to window_position and stores it in window.
// It does nothing on web builds.
window_set_position :: proc(window: ^Window, window_position: Window_Position) {
	k2.set_window_position(window_position.x, window_position.y)
	window.position = window_position
}

// window_set_mode changes the OS window mode and stores it in window.
// The width and height from engine_init do not apply to borderless fullscreen.
window_set_mode :: proc(window: ^Window, window_mode: Window_Mode) {
	k2.set_window_mode(window_mode)
	window.mode = window_mode
}
