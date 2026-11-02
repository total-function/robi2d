package engine

import k2 "../vendor/karl2d"

// draw_flush forces the current karl2d draw batch out to the render backend.
// Normal drawing flushes at screen_clear and screen_present, or when the vertex
// buffer fills. Call this to split a batch or to send queued draws now.
// The integration fake counts the backend draw call. A real GPU check needs a
// device, so the test suite only proves the call reaches the backend.
draw_flush :: proc() {
	k2.draw_current_batch()
}
