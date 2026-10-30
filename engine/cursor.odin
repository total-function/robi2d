package engine

import k2 "../vendor/karl2d"

cursor_set_hidden :: proc(hidden: bool) {
	k2.set_cursor_hidden(hidden)
}
