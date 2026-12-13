package engine

import k2 "../vendor/karl2d"

// An input or window event from karl2d. Use a type switch to read it.
// Positions and sizes are logical pixels. event_get_events converts the
// physical values from karl2d before it returns them.
Event :: k2.Event

// The user asked to close the window.
Event_Close_Window_Requested :: k2.Event_Close_Window_Requested
// A key went down.
Event_Key_Went_Down :: k2.Event_Key_Went_Down
// A key went up.
Event_Key_Went_Up :: k2.Event_Key_Went_Up
// A held key auto-repeated. It also follows the first `Event_Key_Went_Down`.
Event_Key_Repeat :: k2.Event_Key_Repeat

// A Unicode code point typed with the current keyboard layout. The field is
// named `typed`, because this is an alias of the karl2d event.
Event_Text_Input :: k2.Event_Typed_Rune
// A mouse button went down.
Event_Mouse_Button_Went_Down :: k2.Event_Mouse_Button_Went_Down
// A mouse button went up.
Event_Mouse_Button_Went_Up :: k2.Event_Mouse_Button_Went_Up
// The mouse moved. The event holds the new position in logical pixels.
Event_Mouse_Move :: k2.Event_Mouse_Move
// The cursor was teleported, usually by mouse capture. The event holds the new
// position in logical pixels. It does not change the mouse delta.
Event_Mouse_Teleported :: k2.Event_Mouse_Teleported
// The vertical mouse wheel scrolled. Positive means up.
Event_Mouse_Wheel :: k2.Event_Mouse_Wheel
// The horizontal mouse wheel scrolled. Positive means right.
Event_Mouse_Wheel_Horizontal :: k2.Event_Mouse_Wheel_Horizontal
// A touch started. The event holds the touch id and logical position.
Event_Touch_Went_Down :: k2.Event_Touch_Went_Down
// A touch moved. The event holds the touch id and new logical position.
Event_Touch_Moved :: k2.Event_Touch_Moved
// A touch ended. The event holds the touch id and last logical position.
Event_Touch_Went_Up :: k2.Event_Touch_Went_Up
// A touch was cancelled. The event holds only the touch id.
Event_Touch_Cancelled :: k2.Event_Touch_Cancelled
// A gamepad button went down. The event holds the gamepad index and button.
Event_Gamepad_Button_Went_Down :: k2.Event_Gamepad_Button_Went_Down
// A gamepad button went up. The event holds the gamepad index and button.
Event_Gamepad_Button_Went_Up :: k2.Event_Gamepad_Button_Went_Up
// The drawable area changed size. The event holds the new width and height in
// logical pixels.
Event_Screen_Resize :: k2.Event_Screen_Resize
// The window gained focus.
Event_Window_Focused :: k2.Event_Window_Focused
// The window lost focus. karl2d reports held keys and buttons as released.
Event_Window_Unfocused :: k2.Event_Window_Unfocused
// The window scale changed. The event holds the new scale and screen size in
// logical pixels.
Event_Window_Scale_Changed :: k2.Event_Window_Scale_Changed

// Returns the events karl2d collected for this frame in logical pixels. Mouse
// and touch positions, screen resize sizes, and the screen size on a scale
// change are converted from physical pixels. The slice is valid only during
// the current frame, and karl2d's own event list is left unchanged.
event_get_events :: proc() -> []Event {
	events := k2.get_events()
	scale := window_get_scale()
	if scale <= 0 || scale == 1 || len(events) == 0 {
		return events
	}

	logical := make([]Event, len(events), context.temp_allocator)
	for event, index in events {
		logical[index] = _event_to_logical(event, scale)
	}
	return logical
}

// _event_to_logical converts the physical positions and sizes in one event.
// Events without a position or size pass through unchanged.
@(private)
_event_to_logical :: proc(event: Event, scale: f32) -> Event {
	#partial switch variant in event {
	case Event_Mouse_Move:
		return Event_Mouse_Move{position = variant.position / scale}
	case Event_Mouse_Teleported:
		return Event_Mouse_Teleported{position = variant.position / scale}
	case Event_Touch_Went_Down:
		return Event_Touch_Went_Down{id = variant.id, position = variant.position / scale}
	case Event_Touch_Moved:
		return Event_Touch_Moved{id = variant.id, position = variant.position / scale}
	case Event_Touch_Went_Up:
		return Event_Touch_Went_Up{id = variant.id, position = variant.position / scale}
	case Event_Screen_Resize:
		return Event_Screen_Resize {
			width = int(f32(variant.width) / scale),
			height = int(f32(variant.height) / scale),
		}
	case Event_Window_Scale_Changed:
		return Event_Window_Scale_Changed {
			scale = variant.scale,
			screen_width = int(f32(variant.screen_width) / scale),
			screen_height = int(f32(variant.screen_height) / scale),
		}
	}
	return event
}
