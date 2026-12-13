package engine

import k2 "../vendor/karl2d"

// Touch is one touch point reported by karl2d. The position and delta are in
// logical pixels, measured from the top-left corner of the window like the
// mouse position.
Touch :: k2.Touch

// Touch_Id identifies one touch while it stays on the screen. A touch keeps its
// id from the down event to the up event, and the id can be reused after that.
Touch_Id :: k2.Touch_Id

// Mouse_Touch_Emulation controls the conversion between touches and mouse
// events. karl2d starts at `.Touch_To_Mouse`.
Mouse_Touch_Emulation :: k2.Mouse_Touch_Emulation

// touch_get_all returns every touch active this frame, including touches that
// ended this frame. Positions and deltas are logical pixels. Follow one touch by
// its id, because the order can change between frames. The slice is valid only
// during the current frame, and the next call overwrites it.
touch_get_all :: proc() -> []Touch {
	touches := k2.get_touches()
	scale := window_get_scale()
	if scale <= 0 || scale == 1 {
		return touches
	}
	count := min(len(touches), k2.MAX_TOUCHES)
	for index in 0 ..< count {
		touch := touches[index]
		touch.position /= scale
		touch.delta /= scale
		_touch_logical[index] = touch
	}
	return _touch_logical[:count]
}

// _touch_logical backs touch_get_all for the current frame. karl2d stores the
// physical positions, and the engine converts them without allocating.
@(private)
_touch_logical: [k2.MAX_TOUCHES]Touch

// touch_set_mouse_emulation changes how karl2d converts touches and mouse
// events. Pass `.None` when the game reads touch and mouse separately, or
// `.Mouse_To_Touch` to test touch controls with a mouse. This changes a karl2d
// global, so set it once at startup.
touch_set_mouse_emulation :: proc(emulation: Mouse_Touch_Emulation) {
	k2.set_mouse_touch_emulation(emulation)
}
