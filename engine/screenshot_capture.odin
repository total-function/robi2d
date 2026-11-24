#+build !js
package engine

import "core:c"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:sync"
import "core:thread"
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

// gif_recorder_capture_frame reads the current backbuffer, optionally
// downsamples it by `downscale` (default 1, full resolution), and stages one
// frame in recorder without running LZW on the main thread. When recorder has
// not been started yet, it initializes recorder to the target screen size at
// `fps` frames per second. Call it after all drawing and before
// `screen_present`.
@(require_results)
gif_recorder_capture_frame :: proc(
	recorder: ^Gif_Recorder,
	fps: int = GIF_DEFAULT_FPS,
	downscale: int = GIF_CAPTURE_DEFAULT_DOWNSCALE,
	allocator := context.allocator,
) -> bool {
	screen_width := screen_get_width()
	screen_height := screen_get_height()
	if screen_width <= 0 || screen_height <= 0 {
		logger_errorf("gif capture: screen size is %dx%d", screen_width, screen_height)
		return false
	}
	step := max(downscale, 1)
	target_width := max(screen_width / step, 1)
	target_height := max(screen_height / step, 1)

	if len(recorder.bytes) == 0 {
		if !gif_recorder_begin(recorder, target_width, target_height, fps, allocator) {
			return false
		}
	} else if target_width != recorder.width || target_height != recorder.height {
		logger_errorf(
			"gif capture: screen resized from %dx%d to %dx%d during capture",
			recorder.width,
			recorder.height,
			target_width,
			target_height,
		)
		return false
	}

	pixels := make([]Color, screen_width * screen_height, context.temp_allocator)
	if !screen_read_backbuffer(pixels) {
		logger_error("gif capture: backbuffer read failed")
		return false
	}
	if step == 1 {
		return gif_recorder_add_frame(recorder, pixels)
	}

	downsampled := make([]Color, target_width * target_height, context.temp_allocator)
	for y in 0 ..< target_height {
		src_row := (y * step) * screen_width
		dst_row := y * target_width
		for x in 0 ..< target_width {
			downsampled[dst_row + x] = pixels[src_row + x * step]
		}
	}
	return gif_recorder_add_frame(recorder, downsampled)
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

// gif_recorder_write_file_async spawns a background worker thread that LZW
// encodes all staged frames in recorder and writes the finished GIF89a file to
// `path`. Poll gif_recorder_poll_async on the main thread to learn when it
// completes. It returns false when no frame was recorded or a background write
// is already running.
@(require_results)
gif_recorder_write_file_async :: proc(recorder: ^Gif_Recorder, path: string) -> bool {
	if path == "" || recorder.frame_count <= 0 || len(recorder.bytes) == 0 {
		return false
	}
	if sync.atomic_load(&recorder.async_status) == .Running {
		return false
	}
	_gif_recorder_wait_async(recorder)
	recorder.async_path_len = copy(recorder.async_path[:], path)
	sync.atomic_store(&recorder.async_status, .Running)

	worker := thread.create_and_start_with_poly_data(recorder, _gif_recorder_async_worker)
	if worker == nil {
		// Fallback to synchronous encode and write if thread creation fails.
		ok := gif_recorder_write_file(recorder, path)
		sync.atomic_store(&recorder.async_status, ok ? .Succeeded : .Failed)
		return ok
	}
	recorder.async_thread = worker
	return true
}

// gif_recorder_poll_async checks the status of a background GIF write started
// by gif_recorder_write_file_async. When the worker finishes (.Succeeded or
// .Failed), it joins and destroys the worker thread, resets the status to
// .Idle, and returns the terminal status once.
gif_recorder_poll_async :: proc(recorder: ^Gif_Recorder) -> Gif_Async_Status {
	status := sync.atomic_load(&recorder.async_status)
	if status == .Succeeded || status == .Failed {
		_gif_recorder_wait_async(recorder)
		sync.atomic_store(&recorder.async_status, .Idle)
		return status
	}
	return status
}

@(private)
_gif_recorder_async_worker :: proc(recorder: ^Gif_Recorder) {
	path := string(recorder.async_path[:recorder.async_path_len])
	ok := gif_recorder_write_file(recorder, path)
	sync.atomic_store(&recorder.async_status, ok ? .Succeeded : .Failed)
}

@(private)
_gif_recorder_wait_async :: proc(recorder: ^Gif_Recorder) {
	if recorder.async_thread != nil {
		worker := (^thread.Thread)(recorder.async_thread)
		thread.join(worker)
		thread.destroy(worker)
		recorder.async_thread = nil
	}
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
