package engine

// Back_Button_Mode selects what the Android back button does.
Back_Button_Mode :: enum {
	// Quit lets Android finish the activity. The engine receives a close event.
	Quit,
	// Escape sends Escape key events, so a game can pause, cancel, or close.
	Escape,
}

// back_button_set_mode sets the Android back button mode. Call it once at
// startup. It does nothing on platforms without an Android back button.
back_button_set_mode :: proc(mode: Back_Button_Mode) {
	when ODIN_PLATFORM_SUBTARGET == .Android {
		_back_button_set_mode_android(mode)
	} else {
		_ = mode
	}
}
