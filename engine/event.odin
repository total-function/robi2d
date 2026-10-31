package engine

import k2 "../vendor/karl2d"

Event :: k2.Event

Event_Close_Window_Requested :: k2.Event_Close_Window_Requested
Event_Key_Went_Down :: k2.Event_Key_Went_Down
Event_Key_Went_Up :: k2.Event_Key_Went_Up
Event_Key_Repeat :: k2.Event_Key_Repeat

// A Unicode code point typed with the current keyboard layout. The field is
// named `typed`, because this is an alias of the karl2d event.
Event_Text_Input :: k2.Event_Typed_Rune
Event_Mouse_Button_Went_Down :: k2.Event_Mouse_Button_Went_Down
Event_Mouse_Button_Went_Up :: k2.Event_Mouse_Button_Went_Up
Event_Mouse_Move :: k2.Event_Mouse_Move
Event_Mouse_Teleported :: k2.Event_Mouse_Teleported
Event_Mouse_Wheel :: k2.Event_Mouse_Wheel
Event_Mouse_Wheel_Horizontal :: k2.Event_Mouse_Wheel_Horizontal
Event_Touch_Went_Down :: k2.Event_Touch_Went_Down
Event_Touch_Moved :: k2.Event_Touch_Moved
Event_Touch_Went_Up :: k2.Event_Touch_Went_Up
Event_Touch_Cancelled :: k2.Event_Touch_Cancelled
Event_Gamepad_Button_Went_Down :: k2.Event_Gamepad_Button_Went_Down
Event_Gamepad_Button_Went_Up :: k2.Event_Gamepad_Button_Went_Up
Event_Screen_Resize :: k2.Event_Screen_Resize
Event_Window_Focused :: k2.Event_Window_Focused
Event_Window_Unfocused :: k2.Event_Window_Unfocused
Event_Window_Scale_Changed :: k2.Event_Window_Scale_Changed

event_get_events :: proc() -> []Event {
	return k2.get_events()
}
