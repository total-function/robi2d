package engine

import k2 "../vendor/karl2d"

Screen :: struct {
	width:  int,
	height: int,
	size:   Vec2,
}

Blend_Mode :: k2.Blend_Mode

screen_init :: proc(screen: ^Screen, width: int, height: int) {
	screen.width = width
	screen.height = height
	screen.size = {f32(width), f32(height)}
}

screen_set_size :: proc(screen: ^Screen, game_state: ^Game_State, width: int, height: int) {
	k2.set_screen_size(width, height)
	screen.width = width
	screen.height = height
	screen.size = {f32(width), f32(height)}
	game_state.camera.offset = screen.size / 2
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
