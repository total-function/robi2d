#+build windows
package engine

import win "core:sys/windows"

// _debug_windows_console_handler runs on a console control thread. It only sets
// the request flag: no allocation, no lock, no formatting, and no karl2d call.
// It returns true for Ctrl+C and Ctrl+Break so Windows does not stop the
// process before the game loop can shut down.
@(private)
_debug_windows_console_handler :: proc "system" (ctrl_type: win.DWORD) -> win.BOOL {
	switch ctrl_type {
	case win.CTRL_C_EVENT, win.CTRL_BREAK_EVENT:
		_debug_sigint_request()
		return win.TRUE
	}
	return win.FALSE
}

// _debug_windows_install_sigint_handler registers the console control handler.
@(private)
_debug_windows_install_sigint_handler :: proc() {
	win.SetConsoleCtrlHandler(_debug_windows_console_handler, win.TRUE)
}
