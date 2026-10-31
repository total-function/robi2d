package engine

import k2 "../vendor/karl2d"

// Shows or hides the cursor. It does not lock the cursor in the window.
// The window may show the cursor again when it loses focus.
cursor_set_hidden :: proc(hidden: bool) {
	k2.set_cursor_hidden(hidden)
}
