package engine

import k2 "../vendor/karl2d"

cursor_set_visible :: proc(visible: bool) {
	k2.set_cursor_visible(visible)
}
