package engine

import "core:c"
import "core:os"
import "core:strconv"
import "core:strings"
import stbi "vendor:stb/image"

// SCREENSHOT_DEFAULT_FRAME is the frame captured when `--shot` is given without
// `--shot-frame`. It gives the scene a moment to settle.
SCREENSHOT_DEFAULT_FRAME :: 30

// Screenshot_Args holds the command line screenshot request.
Screenshot_Args :: struct {
	path:    string,
	frame:   int,
	enabled: bool,
}

// screenshot_parse_args reads `--shot <path>` and `--shot-frame <n>` from the
// process arguments. Unknown arguments are ignored. A missing `--shot-frame`
// uses SCREENSHOT_DEFAULT_FRAME.
screenshot_parse_args :: proc(args: []string = os.args) -> Screenshot_Args {
	result := Screenshot_Args {
		frame = SCREENSHOT_DEFAULT_FRAME,
	}
	index := 1
	for index < len(args) {
		switch args[index] {
		case "--shot":
			if index + 1 < len(args) {
				result.path = args[index + 1]
				index += 1
			}
		case "--shot-frame":
			if index + 1 < len(args) {
				if frame, ok := strconv.parse_int(args[index + 1]); ok {
					result.frame = max(frame, 1)
				}
				index += 1
			}
		}
		index += 1
	}
	result.enabled = result.path != ""
	return result
}

// screenshot_capture reads the current backbuffer and writes a PNG. Call it
// after all drawing and before `screen_present`. It uses the window size in
// physical pixels, so set the window to the size you want. It returns false
// when the backend cannot read pixels or the file cannot be written.
@(require_results)
screenshot_capture :: proc(path: string) -> bool {
	if path == "" {
		return false
	}
	width := screen_get_width()
	height := screen_get_height()
	if width <= 0 || height <= 0 {
		return false
	}
	pixels := make([]Color, width * height, context.temp_allocator)
	if !screen_read_backbuffer(pixels) {
		return false
	}
	c_path := strings.clone_to_cstring(path, context.temp_allocator)
	written := stbi.write_png(c_path, c.int(width), c.int(height), 4, raw_data(pixels), 0)
	return written != 0
}
