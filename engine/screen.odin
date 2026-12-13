package engine

import k2 "../vendor/karl2d"

// Blend_Mode selects how drawn colors mix with pixels already on the target.
Blend_Mode :: k2.Blend_Mode

// _screen_content_scale stores the content scale of the active render target.
// Zero means the window scale. render_texture_set keeps it in sync.
@(private)
_screen_content_scale: f32

// _screen_target_scale returns the content scale of the active target. The
// window uses the OS scale; a render texture defaults to 1.
@(private)
_screen_target_scale :: proc() -> f32 {
	if _screen_content_scale > 0 {
		return _screen_content_scale
	}
	return window_get_scale()
}

// screen_set_size passes width and height to karl2d unchanged. The platform
// interprets them: X11 and Windows use physical pixels, Wayland and macOS
// multiply by the OS scale, and Android ignores the request. Before engine_init,
// it is a no-op so headless tests can apply settings safely.
screen_set_size :: proc(width: int, height: int) {
	if !_engine_initialized {
		return
	}
	k2.set_screen_size(width, height)
}

// screen_get_width returns the drawing area width in physical pixels, or 0
// before engine_init.
screen_get_width :: proc() -> int {
	if !_engine_initialized {
		return 0
	}
	return k2.get_screen_width()
}

// screen_get_height returns the drawing area height in physical pixels, or 0
// before engine_init.
screen_get_height :: proc() -> int {
	if !_engine_initialized {
		return 0
	}
	return k2.get_screen_height()
}

// screen_get_physical_size returns the drawing area size in physical pixels.
// It ignores the OS scale.
screen_get_physical_size :: proc() -> Vec2 {
	if !_engine_initialized {
		return {}
	}
	return k2.get_screen_size()
}

// screen_get_size returns the window drawing area in logical pixels. It
// divides the physical size by window_get_scale. Game drawing uses this space.
screen_get_size :: proc() -> Vec2 {
	return screen_get_physical_size() / window_get_scale()
}

// screen_clear fills the current target with clear_color.
// The target is the window or the active render texture.
screen_clear :: proc(clear_color: Color) {
	k2.clear(clear_color)
}

// screen_read_backbuffer copies the current backbuffer into `pixels`. The
// buffer must hold `screen_get_width() * screen_get_height()` colors. Call it
// after drawing and before `screen_present`. It returns false when the backend
// cannot read pixels, for example the nil backend. Rows are top-down, matching
// the image writers.
screen_read_backbuffer :: proc(pixels: []Color) -> bool {
	img, img_err := image_load_from_screen(context.temp_allocator)
	if !asset_error_ok(img_err) {
		return false
	}
	defer image_destroy(img, context.temp_allocator)
	if len(pixels) < len(img.pixels) {
		return false
	}
	copy(pixels, img.pixels)
	return true
}

// screen_present shows the finished frame and applies the FPS limit.
// Call it once at the end of each frame.
screen_present :: proc() {
	k2.present()
}

// screen_set_scissor_rect stops later draws outside scissor_rect. Pass nil to
// turn clipping off. scissor_rect is in the active target's content space, so
// window coordinates are logical pixels. The GPU scissor is physical, so this
// scales the rect before the call.
screen_set_scissor_rect :: proc(scissor_rect: Maybe(Rect)) {
	if rect, ok := scissor_rect.?; ok {
		scale := _screen_target_scale()
		k2.set_scissor_rect(Rect{rect.x * scale, rect.y * scale, rect.w * scale, rect.h * scale})
		return
	}
	k2.set_scissor_rect(nil)
}

// screen_set_blend_mode sets how later draws blend with the target.
// The default mode is .Alpha.
screen_set_blend_mode :: proc(mode: Blend_Mode) {
	k2.set_blend_mode(mode)
}
