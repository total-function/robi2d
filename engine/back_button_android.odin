#+build linux:android
package engine

import k2 "../vendor/karl2d"

@(private)
_back_button_set_mode_android :: proc(mode: Back_Button_Mode) {
	k2.set_android_back_button_emulates_escape(mode == .Escape)
}
