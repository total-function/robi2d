package engine

import k2 "../vendor/karl2d"

// Cursor_Visibility selects whether the OS cursor is shown over the window.
Cursor_Visibility :: enum {
	Visible,
	Hidden,
}

// cursor_set_visibility shows or hides the cursor. It does not lock the cursor
// in the window. The window may show the cursor again when it loses focus.
cursor_set_visibility :: proc(visibility: Cursor_Visibility) {
	k2.set_cursor_hidden(visibility == .Hidden)
}
