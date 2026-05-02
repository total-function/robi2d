package engine

import k2 "../../karl2d"

SCREEN_DEFAULT_WIDTH :: 1280
SCREEN_DEFAULT_HEIGHT :: 720
SCREEN_DEFAULT_TITLE :: "Kill the Sun!"
SCREEN_DEFAULT_WINDOW_MODE :: k2.Init_Options {
	window_mode = .Windowed_Resizable,
}
SCREEN_DEFAULT_CLEAR_COLOR :: k2.DARK_GRAY

//TODO: implement this and it's update and query options
Screen :: struct {}

screen_init :: proc() {
	k2.init(
		SCREEN_DEFAULT_WIDTH,
		SCREEN_DEFAULT_HEIGHT,
		SCREEN_DEFAULT_TITLE,
		SCREEN_DEFAULT_WINDOW_MODE,
	)
}

screen_clear :: proc() {
	k2.clear(SCREEN_DEFAULT_CLEAR_COLOR)
}

screen_present :: proc() {
	k2.present()
}
