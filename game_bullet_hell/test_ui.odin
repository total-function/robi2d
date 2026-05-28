package game_bullet_hell

import "../engine"
import "core:fmt"

test_ui_draw_stats :: proc(game_state: engine.Game_State, bullet_pool: Bullet_Pool) {
	font_size := f32(32)
	text_color := engine.COLOR_WHITE
	text_position := engine.Vec2{20, 20}

	frame_time_text := fmt.tprintf("frame time: %.3f ms", game_state.delta_time * 1000)
	engine.text_draw(frame_time_text, text_position, font_size, text_color)
	text_position.y += font_size

	fps_text := fmt.tprintf(
		"bullet_pool: %v/%v, fps: %v",
		bullet_pool_cap(bullet_pool),
		bullet_pool_len(bullet_pool),
		1 / game_state.delta_time,
	)
	engine.text_draw(fps_text, text_position, font_size, text_color)
	text_position.y += font_size

	screen_size_text := fmt.tprintf("screen size: %v", game_state.screen.size)
	engine.text_draw(screen_size_text, text_position, font_size, text_color)
	text_position.y += font_size

	mouse_screen_pos_text := fmt.tprintf("mouse pos: %v", game_state.mouse_screen_position)
	engine.text_draw(mouse_screen_pos_text, text_position, font_size, text_color)
	text_position.y += font_size

	camera_zoom_text := fmt.tprintf("camera zoom: x%.1f", game_state.camera.zoom)
	engine.text_draw(camera_zoom_text, text_position, font_size, text_color)
	text_position.y += font_size

	camera_rotation_text := fmt.tprintf("camera rotation: %.2f rad", game_state.camera.rotation)
	engine.text_draw(camera_rotation_text, text_position, font_size, text_color)
	text_position.y += font_size

	camera_target_text := fmt.tprintf("camera target: %.3f", game_state.camera.target)
	engine.text_draw(camera_target_text, text_position, font_size, text_color)
	text_position.y += font_size

	camera_offset_text := fmt.tprintf("camera offset: %.3f", game_state.camera.offset)
	engine.text_draw(camera_offset_text, text_position, font_size, text_color)
	text_position.y += font_size

	mouse_world_pos_text := fmt.tprintf("mouse world pos: %.3f", game_state.mouse_world_position)
	engine.text_draw(mouse_world_pos_text, text_position, font_size, text_color)
	text_position.y += font_size
}

test_ui_draw_hints :: proc(game_state: engine.Game_State) {
	font_size := f32(24)
	text_color := engine.COLOR_YELLOW
	text_position := engine.Vec2{20, game_state.screen.size.y - 20 - font_size}

	engine.text_draw("use R to reset", text_position, font_size, text_color)
	text_position.y -= font_size

	engine.text_draw("use Z/X keys to rotate", text_position, font_size, text_color)
	text_position.y -= font_size

	engine.text_draw(
		"use Plus/Minus keys or the mouse wheel to zoom",
		text_position,
		font_size,
		text_color,
	)
	text_position.y -= font_size

	engine.text_draw(
		"use arrow keys or the left mouse button to pan",
		text_position,
		font_size,
		text_color,
	)
	text_position.y -= font_size

	source_code_rect := engine.Rect {
		game_state.screen.size.x - 210,
		game_state.screen.size.y - 40,
		200,
		30,
	}
}

test_ui_draw :: proc(game_state: engine.Game_State, bullet_pool: Bullet_Pool) {
	test_ui_draw_stats(game_state, bullet_pool)
	test_ui_draw_hints(game_state)
}

test_ui_layout :: proc() -> engine.UI_Array(engine.UI_Render_Command) {
	engine.ui_layout_begin()

	if engine.ui()(
	{
		id = engine.ui_id("layout"),
		layout = {
			layoutDirection = .TopToBottom,
			sizing = {engine.ui_sizing_grow({}), engine.ui_sizing_grow({})},
		},
	},
	) {
		engine.ui_text(
			"TEST UI 1",
			&engine.UI_Text_Element_Config {
				fontId = 0,
				fontSize = 24,
				textColor = {61, 26, 5, 255},
			},
		)

		engine.ui_text(
			"TEST UI 2",
			&engine.UI_Text_Element_Config {
				fontId = 0,
				fontSize = 24,
				textColor = {61, 26, 5, 255},
			},
		)
	}

	return engine.ui_layout_end()
}
