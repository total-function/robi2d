package sources

import k2 "../karl2d"
import "core:fmt"

UI_DEFAULT_SCREEN_WIDTH :: 1280
UI_DEFAULT_SCREEN_HEIGHT :: 720
UI_DEFAULT_TITLE :: "Kill the Sun!"
UI_DEFAULT_WINDOW_MODE :: k2.Init_Options{.Windowed_Resizable}

ui_init :: proc() {
	k2.init(
		UI_DEFAULT_SCREEN_WIDTH,
		UI_DEFAULT_SCREEN_HEIGHT,
		UI_DEFAULT_TITLE,
		UI_DEFAULT_WINDOW_MODE,
	)
}

ui_draw_stats :: proc(game_state: Game_State) {
	font_size := f32(32)
	text_color := k2.WHITE
	text_position := Vec2{20, 20}

	frame_time_text := fmt.tprintf("frame time: %.3f ms", game_state.delta_time * 1000)
	k2.draw_text(frame_time_text, text_position, font_size, text_color)
	text_position.y += font_size

	fps_text := fmt.tprintf(
		"bullet_pool: %v/%v, fps: %v",
		bullet_pool_cap(bullet_pool),
		bullet_pool_len(bullet_pool),
		1 / game_state.delta_time,
	)
	k2.draw_text(fps_text, text_position, font_size, text_color)
	text_position.y += font_size

	screen_size_text := fmt.tprintf("screen size: %v", game_state.screen_size)
	k2.draw_text(screen_size_text, text_position, font_size, text_color)
	text_position.y += font_size

	mouse_screen_pos_text := fmt.tprintf("mouse pos: %v", game_state.mouse_screen_position)
	k2.draw_text(mouse_screen_pos_text, text_position, font_size, text_color)
	text_position.y += font_size

	camera_zoom_text := fmt.tprintf("camera zoom: x%.1f", game_state.camera.zoom)
	k2.draw_text(camera_zoom_text, text_position, font_size, text_color)
	text_position.y += font_size

	camera_rotation_text := fmt.tprintf("camera rotation: %.2f rad", game_state.camera.rotation)
	k2.draw_text(camera_rotation_text, text_position, font_size, text_color)
	text_position.y += font_size

	camera_target_text := fmt.tprintf("camera target: %.3f", game_state.camera.target)
	k2.draw_text(camera_target_text, text_position, font_size, text_color)
	text_position.y += font_size

	mouse_world_pos_text := fmt.tprintf("mouse world pos: %.3f", game_state.mouse_world_position)
	k2.draw_text(mouse_world_pos_text, text_position, font_size, text_color)
	text_position.y += font_size
}

ui_draw_hints :: proc(game_state: Game_State) {
	font_size := f32(24)
	text_color := k2.YELLOW
	text_position := Vec2{20, game_state.screen_size.y - 20 - font_size}

	k2.draw_text("use R to reset", text_position, font_size, text_color)
	text_position.y -= font_size

	k2.draw_text("use Z/X keys to rotate", text_position, font_size, text_color)
	text_position.y -= font_size

	k2.draw_text(
		"use Plus/Minus keys or the mouse wheel to zoom",
		text_position,
		font_size,
		text_color,
	)
	text_position.y -= font_size

	k2.draw_text(
		"use arrow keys or the left mouse button to pan",
		text_position,
		font_size,
		text_color,
	)
	text_position.y -= font_size

	source_code_rect := k2.Rect {
		game_state.screen_size.x - 210,
		game_state.screen_size.y - 40,
		200,
		30,
	}

	if k2.ui_button(source_code_rect, "Source Code") {
		k2.open_url(
			"https://github.com/karl-zylinski/karl2d/blob/master/examples/camera/camera.odin",
		)
	}
}

ui_draw :: proc(game_state: Game_State) {
	ui_draw_stats(game_state)
	ui_draw_hints(game_state)
}
