#+build !js
package engine

import "core:c"
import "core:os"
import "core:path/filepath"
import "core:strings"
import stbi "vendor:stb/image"

// screenshot_capture reads the current backbuffer and writes a PNG. Call it
// after all drawing and before `screen_present`. It uses the window size in
// physical pixels, so set the window to the size you want. It returns false
// when the backend cannot read pixels or the file cannot be written.
@(require_results)
screenshot_capture :: proc(path: string) -> bool {
	if path == "" {
		logger_error("screenshot: empty path")
		return false
	}
	if !_screenshot_prepare_path(path) {
		logger_errorf("screenshot %q: cannot create the parent directory", path)
		return false
	}
	width := screen_get_width()
	height := screen_get_height()
	if width <= 0 || height <= 0 {
		logger_errorf("screenshot %q: screen size is %dx%d", path, width, height)
		return false
	}
	pixels := make([]Color, width * height, context.temp_allocator)
	if !screen_read_backbuffer(pixels) {
		logger_errorf("screenshot %q: backbuffer read failed", path)
		return false
	}
	c_path := strings.clone_to_cstring(path, context.temp_allocator)
	written := stbi.write_png(c_path, c.int(width), c.int(height), 4, raw_data(pixels), 0)
	if written == 0 {
		logger_errorf("screenshot %q: PNG write failed", path)
		return false
	}
	return true
}

@(private)
_screenshot_prepare_path :: proc(path: string) -> bool {
	directory := filepath.dir(path)
	if len(directory) == 0 || directory == "." {
		return true
	}
	if err := os.make_directory_all(directory); err != nil && err != .Exist {
		return false
	}
	return true
}
