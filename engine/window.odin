package engine

import "base:runtime"
import "core:strings"

import k2 "../vendor/karl2d"

// Window_Mode selects windowed, resizable windowed, or borderless fullscreen.
Window_Mode :: k2.Window_Mode

// Window_Position is a window position in OS screen coordinates.
Window_Position :: struct {
	// x is the horizontal offset in OS screen coordinates.
	x: int,
	// y is the vertical offset in OS screen coordinates.
	y: int,
}

// Window_Callbacks receives window events. Every proc is optional; leave it
// nil to ignore that event. `user_data` is passed back unchanged.
Window_Callbacks :: struct {
	user_data: rawptr,
	// resize runs when the drawable area changes size. width and height are
	// logical pixels.
	resize:    proc(user_data: rawptr, width: int, height: int),
	// focus runs when the window gains or loses focus.
	focus:     proc(user_data: rawptr, focused: bool),
	// close runs when the user asks to close the window.
	close:     proc(user_data: rawptr),
}

// Window records the window title, mode, position, and callbacks.
// The engine does not read these fields back from the OS window.
Window :: struct {
	// title is a copy that window_init allocates. window_destroy frees it.
	// No procedure applies it to the OS window.
	title:     string,
	// mode is the last mode passed to window_init or window_set_mode.
	mode:      Window_Mode,
	// position is the last position passed to window_set_position.
	position:  Window_Position,
	// callbacks receives resize, focus, and close events from window_update.
	callbacks: Window_Callbacks,
	// allocator frees title. window_init stores it, and window_destroy uses it.
	allocator: runtime.Allocator,
}

// window_init copies title and stores the mode in window. It does not change the OS window.
// allocator serves the title copy and defaults to context.allocator.
// Call window_destroy when done to free the copy.
// Use window_set_mode or window_set_position to apply changes.
window_init :: proc(
	window: ^Window,
	title: string,
	window_mode: Window_Mode,
	allocator := context.allocator,
) {
	if window.title != "" {
		delete(window.title, window.allocator)
	}
	window.title = strings.clone(title, allocator)
	window.mode = window_mode
	window.callbacks = {}
	window.allocator = allocator
}

// window_destroy frees the title copy and zeroes window.
// A zero-value window and a second destroy are safe.
window_destroy :: proc(window: ^Window) {
	if window.title != "" {
		delete(window.title, window.allocator)
	}
	window^ = {}
}

// window_set_callbacks replaces the callbacks that window_update invokes.
window_set_callbacks :: proc(window: ^Window, callbacks: Window_Callbacks) {
	window.callbacks = callbacks
}

// window_update sends the window events in `events` to the callbacks. Call it
// once per frame after engine_update. engine_state_update does this for you.
window_update :: proc(window: ^Window, events: []Event) {
	for event in events {
		#partial switch event_variant in event {
		case Event_Screen_Resize:
			if window.callbacks.resize != nil {
				window.callbacks.resize(
					window.callbacks.user_data,
					event_variant.width,
					event_variant.height,
				)
			}
		case Event_Window_Focused:
			if window.callbacks.focus != nil {
				window.callbacks.focus(window.callbacks.user_data, true)
			}
		case Event_Window_Unfocused:
			if window.callbacks.focus != nil {
				window.callbacks.focus(window.callbacks.user_data, false)
			}
		case Event_Close_Window_Requested:
			if window.callbacks.close != nil {
				window.callbacks.close(window.callbacks.user_data)
			}
		}
	}
}

// window_get_scale returns the OS scale of the window.
// 1 means 100%, 1.5 means 150%. Before engine_init it returns 1.
window_get_scale :: proc() -> f32 {
	if !_engine_initialized {
		return 1
	}
	return k2.get_window_scale()
}

// window_set_position moves the OS window to window_position and stores it in window.
// It does nothing on web builds or before engine_init.
window_set_position :: proc(window: ^Window, window_position: Window_Position) {
	if _engine_initialized {
		k2.set_window_position(window_position.x, window_position.y)
	}
	window.position = window_position
}

// window_set_mode changes the OS window mode and stores it in window.
// The width and height from engine_init do not apply to borderless fullscreen.
window_set_mode :: proc(window: ^Window, window_mode: Window_Mode) {
	if _engine_initialized {
		k2.set_window_mode(window_mode)
	}
	window.mode = window_mode
}
