#+build linux, darwin
package engine

import "core:sys/posix"

// _debug_posix_sigint_handler runs on the signal thread. It only sets the
// request flag: no allocation, no lock, no formatting, and no karl2d call.
@(private)
_debug_posix_sigint_handler :: proc "c" (_: posix.Signal) {
	_debug_sigint_request()
}

// _debug_posix_install_sigint_handler installs the SIGINT handler for Linux and
// macOS. SA_RESTART keeps an interrupted system call running.
@(private)
_debug_posix_install_sigint_handler :: proc() {
	action: posix.sigaction_t
	action.sa_handler = _debug_posix_sigint_handler
	posix.sigemptyset(&action.sa_mask)
	action.sa_flags = {.RESTART}
	posix.sigaction(posix.Signal.SIGINT, &action, nil)
}
