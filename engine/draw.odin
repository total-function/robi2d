package engine

import k2 "../vendor/karl2d"

// Outline_Placement selects where a shape outline sits relative to its edge.
Outline_Placement :: k2.Outline_Placement

// Draw_Options holds the optional values for one shape, texture, or sprite draw.
// The zero value means no origin shift, no rotation, the proc's default curve
// detail, and COLOR_WHITE tint.
Draw_Options :: struct {
	// origin shifts the draw position and is the rotation pivot.
	origin:    Vec2,
	// rotation is in radians.
	rotation:  f32,
	// tint multiplies texture colors. nil means COLOR_WHITE.
	tint:      Maybe(Color),
	// segments is the curve detail for shapes. 0 means the proc default.
	segments:  int,
	// placement sets where an outline sits. nil keeps the proc default: .Inside
	// for rectangles and .Center for circles.
	placement: Maybe(Outline_Placement),
}

// _draw_options_placement returns the outline placement, or `default` when unset.
@(private)
_draw_options_placement :: proc(
	options: Draw_Options,
	default: Outline_Placement,
) -> Outline_Placement {
	if placement, ok := options.placement.?; ok {
		return placement
	}
	return default
}

// _draw_options_tint returns the texture tint, or COLOR_WHITE when unset.
@(private)
_draw_options_tint :: proc(options: Draw_Options) -> Color {
	if tint, ok := options.tint.?; ok {
		return tint
	}
	return COLOR_WHITE
}

// Draw_State holds a draw call and vertex count. `draw_get_state` reports the
// queued batch, and `draw_get_frame_state` reports the whole frame.
Draw_State :: struct {
	// draw_count is the number of draw calls.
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

// draw_get_frame_state returns every draw call and vertex drawn since the last
// `screen_clear`, including the batch that has not flushed yet. Use it for a
// per-frame total. `screen_clear` starts a new frame and resets the values.
draw_get_frame_state :: proc() -> Draw_State {
	state := k2.get_frame_batch_state()
	return Draw_State{draw_count = state.draw_count, vertex_count = state.vertex_count}
}

// draw_frame_reset starts a new draw total without clearing the screen. The
// queued batch is left alone, so a later `draw_get_frame_state` counts it.
draw_frame_reset :: proc() {
	k2.reset_frame_batch_state()
}

// draw_flush forces the current karl2d draw batch out to the render backend.
// Normal drawing flushes at screen_clear and screen_present, or when the vertex
// buffer fills. Call this to split a batch or to send queued draws now.
// The integration fake counts the backend draw call. A real GPU check needs a
// device, so the test suite only proves the call reaches the backend.
draw_flush :: proc() {
	k2.draw_current_batch()
}
