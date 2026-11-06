#+build js
package engine

// screenshot_capture returns false on web. The web build has no backbuffer
// readback and stb_image_write has no stdio path there.
@(require_results)
screenshot_capture :: proc(path: string) -> bool {
	_ = path
	return false
}
