#+build !js
package engine

import "core:os"

@(private)
_screenshot_process_args :: proc() -> []string {
	return os.args
}
