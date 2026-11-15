#+build !js
package game

import "core:os"

// example_exit stops the process after a bad argument. A scripted run still
// exits on desktop. The web stub does nothing, because the browser has no
// process exit.
example_exit :: proc(code: int) {
	os.exit(code)
}
