package engine

import k2 "../vendor/karl2d"

// An input or window event from karl2d. Use a type switch to read it.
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
// The mouse moved. The event holds the new position.
Event_Mouse_Move :: k2.Event_Mouse_Move
// The cursor was teleported, usually by mouse capture. It does not change the
// mouse delta.
Event_Mouse_Teleported :: k2.Event_Mouse_Teleported
// The vertical mouse wheel scrolled. Positive means up.
Event_Mouse_Wheel :: k2.Event_Mouse_Wheel
// The horizontal mouse wheel scrolled. Positive means right.
Event_Mouse_Wheel_Horizontal :: k2.Event_Mouse_Wheel_Horizontal
// A touch started. The event holds the touch id and position.
Event_Touch_Went_Down :: k2.Event_Touch_Went_Down
// A touch moved. The event holds the touch id and new position.
Event_Touch_Moved :: k2.Event_Touch_Moved
// A touch ended. The event holds the touch id and last position.
Event_Touch_Went_Up :: k2.Event_Touch_Went_Up
// A touch was cancelled. The event holds only the touch id.
Event_Touch_Cancelled :: k2.Event_Touch_Cancelled
// A gamepad button went down. The event holds the gamepad index and button.
Event_Gamepad_Button_Went_Down :: k2.Event_Gamepad_Button_Went_Down
// A gamepad button went up. The event holds the gamepad index and button.
Event_Gamepad_Button_Went_Up :: k2.Event_Gamepad_Button_Went_Up
// The drawable area changed size. The event holds the new width and height.
Event_Screen_Resize :: k2.Event_Screen_Resize
// The window gained focus.
Event_Window_Focused :: k2.Event_Window_Focused
// The window lost focus. karl2d reports held keys and buttons as released.
Event_Window_Unfocused :: k2.Event_Window_Unfocused
// The window scale changed. The event holds the new scale and screen size.
Event_Window_Scale_Changed :: k2.Event_Window_Scale_Changed

// Returns the events karl2d collected for this frame. The slice is valid only
// during the current frame.
event_get_events :: proc() -> []Event {
	return k2.get_events()
}
