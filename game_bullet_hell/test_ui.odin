package game_bullet_hell

import "../engine"
import "core:fmt"

test_ui_draw_stats :: proc(game_state: ^engine.Game_State, bullet_pool: Bullet_Pool) {
	if engine.ui_window(&game_state.ui.ctx, "Stats", {10, 10, 420, 300}, {.NO_TITLE, .NO_RESIZE}) {
		engine.ui_layout_row(&game_state.ui.ctx, {-1})

		frame_time_text := fmt.tprintf("frame time: %.3f ms", game_state.delta_time * 1000)
		engine.ui_label(&game_state.ui.ctx, frame_time_text)

		fps_text := fmt.tprintf(
			"bullet_pool: %v/%v, fps: %.0f",
			bullet_pool_cap(bullet_pool),
			bullet_pool_len(bullet_pool),
			1 / game_state.delta_time,
		)
		engine.ui_label(&game_state.ui.ctx, fps_text)

		screen_size_text := fmt.tprintf("screen size: %v", game_state.screen.size)
		engine.ui_label(&game_state.ui.ctx, screen_size_text)

		mouse_screen_pos_text := fmt.tprintf("mouse pos: %v", game_state.mouse_screen_position)
		engine.ui_label(&game_state.ui.ctx, mouse_screen_pos_text)

		camera_zoom_text := fmt.tprintf("camera zoom: x%.1f", game_state.camera.zoom)
		engine.ui_label(&game_state.ui.ctx, camera_zoom_text)

		camera_rotation_text := fmt.tprintf("camera rotation: %.2f rad", game_state.camera.rotation)
		engine.ui_label(&game_state.ui.ctx, camera_rotation_text)

		camera_target_text := fmt.tprintf("camera target: %.3f", game_state.camera.target)
		engine.ui_label(&game_state.ui.ctx, camera_target_text)

		camera_offset_text := fmt.tprintf("camera offset: %.3f", game_state.camera.offset)
		engine.ui_label(&game_state.ui.ctx, camera_offset_text)

		mouse_world_pos_text := fmt.tprintf("mouse world pos: %.3f", game_state.mouse_world_position)
		engine.ui_label(&game_state.ui.ctx, mouse_world_pos_text)
	}
}

test_ui_draw_hints :: proc(game_state: ^engine.Game_State) {
	if engine.ui_window(&game_state.ui.ctx, "Controls", {10, 320, 400, 160}, {.NO_TITLE, .NO_RESIZE}) {
		engine.ui_layout_row(&game_state.ui.ctx, {-1})
		engine.ui_label(&game_state.ui.ctx, "use R to reset")
		engine.ui_label(&game_state.ui.ctx, "use Z/X keys to rotate")
		engine.ui_label(&game_state.ui.ctx, "use Plus/Minus keys or the mouse wheel to zoom")
		engine.ui_label(&game_state.ui.ctx, "use arrow keys or the left mouse button to pan")
	}
}

test_ui_draw :: proc(game_state: ^engine.Game_State, bullet_pool: Bullet_Pool) {
	test_ui_draw_stats(game_state, bullet_pool)
	test_ui_draw_hints(game_state)
}
