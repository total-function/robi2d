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
	return screenshot_capture_pixels(path, pixels, width, height)
}

// screenshot_capture_pixels writes a caller-supplied `width * height` RGBA
// buffer to `path` as a PNG. It creates parent directories when needed and
// returns false on invalid dimensions or a failed write.
@(require_results)
screenshot_capture_pixels :: proc(path: string, pixels: []Color, width, height: int) -> bool {
	if path == "" {
		logger_error("screenshot: empty path")
		return false
	}
	if width <= 0 || height <= 0 || len(pixels) < width * height {
		logger_errorf("screenshot %q: invalid buffer size for %dx%d", path, width, height)
		return false
	}
	if !_screenshot_prepare_path(path) {
		logger_errorf("screenshot %q: cannot create the parent directory", path)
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

// gif_recorder_capture_frame reads the current backbuffer and appends one frame
// to recorder. When recorder has not been started yet, it initializes recorder
// to the physical screen size at `fps` frames per second. Call it after all
// drawing and before `screen_present`.
@(require_results)
gif_recorder_capture_frame :: proc(
	recorder: ^Gif_Recorder,
	fps: int = GIF_DEFAULT_FPS,
	allocator := context.allocator,
) -> bool {
	width := screen_get_width()
	height := screen_get_height()
	if width <= 0 || height <= 0 {
		logger_errorf("gif capture: screen size is %dx%d", width, height)
		return false
	}
	if len(recorder.bytes) == 0 {
		if !gif_recorder_begin(recorder, width, height, fps, allocator) {
			return false
		}
	} else if width != recorder.width || height != recorder.height {
		logger_errorf(
			"gif capture: screen resized from %dx%d to %dx%d during capture",
			recorder.width,
			recorder.height,
			width,
			height,
		)
		return false
	}
	pixels := make([]Color, width * height, context.temp_allocator)
	if !screen_read_backbuffer(pixels) {
		logger_error("gif capture: backbuffer read failed")
		return false
	}
	return gif_recorder_add_frame(recorder, pixels)
}

// gif_recorder_write_file finalizes the GIF89a byte stream and writes it to
// `path`. It creates parent directories when needed and returns false when no
// frame was recorded or the file write fails.
@(require_results)
gif_recorder_write_file :: proc(recorder: ^Gif_Recorder, path: string) -> bool {
	if path == "" {
		logger_error("gif capture: empty path")
		return false
	}
	bytes := gif_recorder_bytes(recorder)
	if len(bytes) == 0 {
		logger_errorf("gif capture %q: no frames recorded", path)
		return false
	}
	if !_screenshot_prepare_path(path) {
		logger_errorf("gif capture %q: cannot create the parent directory", path)
		return false
	}
	if err := os.write_entire_file(path, bytes); err != nil {
		logger_errorf("gif capture %q: write failed (%v)", path, err)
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
