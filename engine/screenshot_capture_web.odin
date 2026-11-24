#+build js
package engine

// screenshot_capture returns false on web. The web build has no backbuffer
// readback and stb_image_write has no stdio path there.
@(require_results)
screenshot_capture :: proc(path: string) -> bool {
	logger_errorf("screenshot %q: the web build has no backbuffer readback", path)
	return false
}

// screenshot_capture_pixels returns false on web because stb_image_write has no
// filesystem output path there.
@(require_results)
screenshot_capture_pixels :: proc(path: string, pixels: []Color, width, height: int) -> bool {
	_ = pixels
	_ = width
	_ = height
	logger_errorf("screenshot %q: the web build cannot write PNG files to disk", path)
	return false
}

// gif_recorder_capture_frame returns false on web because the web build has no
// synchronous backbuffer readback.
@(require_results)
gif_recorder_capture_frame :: proc(
	recorder: ^Gif_Recorder,
	fps: int = GIF_DEFAULT_FPS,
	downscale: int = GIF_CAPTURE_DEFAULT_DOWNSCALE,
	allocator := context.allocator,
) -> bool {
	_ = recorder
	_ = fps
	_ = downscale
	_ = allocator
	logger_error("gif capture: the web build has no backbuffer readback")
	return false
}

// gif_recorder_write_file returns false on web because the web build cannot
// write GIF files directly to a local path.
@(require_results)
gif_recorder_write_file :: proc(recorder: ^Gif_Recorder, path: string) -> bool {
	_ = recorder
	logger_errorf("gif capture %q: the web build cannot write GIF files to disk", path)
	return false
}

// gif_recorder_write_file_async returns false on web because the web build
// cannot write GIF files directly to a local path.
@(require_results)
gif_recorder_write_file_async :: proc(recorder: ^Gif_Recorder, path: string) -> bool {
	_ = recorder
	logger_errorf("gif capture %q: the web build cannot write GIF files to disk", path)
	return false
}

// gif_recorder_poll_async returns .Idle on web.
gif_recorder_poll_async :: proc(recorder: ^Gif_Recorder) -> Gif_Async_Status {
	_ = recorder
	return .Idle
}

@(private)
_gif_recorder_wait_async :: proc(recorder: ^Gif_Recorder) {
	_ = recorder
}
