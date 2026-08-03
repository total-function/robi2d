package engine

import k2 "../vendor/karl2d"

Window_Mode :: k2.Window_Mode

Window_Position :: struct {
	x: int,
	y: int,
}

Window :: struct {
	title:    string,
	mode:     Window_Mode,
	position: Window_Position,
	scale:    f32,
}

window_init :: proc(window: ^Window, title: string, window_mode: Window_Mode) {
	window.title = title
	window.mode = window_mode
}

window_update :: proc(window: ^Window) {
	window.scale = k2.get_window_scale()
}

window_get_scale :: proc() -> f32 {
	return k2.get_window_scale()
}

window_set_position :: proc(window: ^Window, window_position: Window_Position) {
	k2.set_window_position(window_position.x, window_position.y)
	window.position = window_position
}

window_set_mode :: proc(window: ^Window, window_mode: Window_Mode) {
	k2.set_window_mode(window_mode)
	window.mode = window_mode
}
