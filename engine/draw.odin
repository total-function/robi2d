package engine

import k2 "../vendor/karl2d"

// Draw_Options holds the optional values for one shape, texture, or sprite draw.
// The zero value means no origin shift, no rotation, the proc's default curve
// detail, and COLOR_WHITE tint.
Draw_Options :: struct {
	// origin shifts the draw position and is the rotation pivot.
	origin:   Vec2,
	// rotation is in radians.
	rotation: f32,
	// tint multiplies texture colors. nil means COLOR_WHITE.
	tint:     Maybe(Color),
	// segments is the curve detail for shapes. 0 means the proc default.
	segments: int,
}

// _draw_options_tint returns the texture tint, or COLOR_WHITE when unset.
@(private)
_draw_options_tint :: proc(options: Draw_Options) -> Color {
	if tint, ok := options.tint.?; ok {
		return tint
	}
	return COLOR_WHITE
}

// Draw_State describes the draw calls and vertices waiting in the current batch.
Draw_State :: struct {
	// draw_count is the number of queued draw calls.
	draw_count:   int,
	// vertex_count is the number of vertices in those draw calls.
	vertex_count: int,
}

// draw_get_state returns the draw calls and vertices waiting for the next flush.
// draw_flush, screen_present, and screen_clear reset both values to zero.
draw_get_state :: proc() -> Draw_State {
	state := k2.get_batch_state()
	return Draw_State{draw_count = state.draw_count, vertex_count = state.vertex_count}
}

// draw_flush forces the current karl2d draw batch out to the render backend.
// Normal drawing flushes at screen_clear and screen_present, or when the vertex
// buffer fills. Call this to split a batch or to send queued draws now.
// The integration fake counts the backend draw call. A real GPU check needs a
// device, so the test suite only proves the call reaches the backend.
draw_flush :: proc() {
	k2.draw_current_batch()
}
