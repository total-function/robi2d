package engine

import k2 "../vendor/karl2d"

Blend_Mode :: k2.Blend_Mode

screen_set_size :: proc(width: int, height: int) {
	k2.set_screen_size(width, height)
}

screen_get_width :: proc() -> int {
	return k2.get_screen_width()
}

screen_get_height :: proc() -> int {
	return k2.get_screen_height()
}

screen_get_physical_size :: proc() -> Vec2 {
	return k2.get_screen_size()
}

screen_get_size :: proc() -> Vec2 {
	return screen_get_physical_size() / window_get_scale()
}

screen_clear :: proc(clear_color: Color) {
	k2.clear(clear_color)
}

screen_present :: proc() {
	k2.present()
}

screen_set_scissor_rect :: proc(scissor_rect: Maybe(Rect)) {
	k2.set_scissor_rect(scissor_rect)
}

screen_set_blend_mode :: proc(mode: Blend_Mode) {
	k2.set_blend_mode(mode)
}
