package game_bullet_hell

import "../engine"
import "core:fmt"
import "core:math"

@(private)
textbox_buf: [256]u8
@(private)
textbox_len: int

@(private)
toggle_fullscreen: bool
@(private)
toggle_mute: bool
@(private)
toggle_hitboxes: bool = true

@(private)
Difficulty :: enum {
	Easy,
	Normal,
	Hard,
}
@(private)
difficulty: Difficulty = .Normal

@(private)
draw_label_size_to_text :: proc(ctx: ^engine.UI_Context, text: string) {
	tw := ctx.text_width(ctx.style.font, text)
	engine.ui_layout_row(ctx, {tw + ctx.style.padding * 2})
	engine.ui_label(ctx, text)
}

test_ui_draw_stats :: proc(game_state: ^engine.Game_State, bullet_pool: ^Bullet_Pool) {
	if engine.ui_window(
		&game_state.ui.ctx,
		"Stats",
		{10, 10, 380, 240},
		{.NO_TITLE, .NO_RESIZE, .NO_SCROLL, .AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx

		draw_label_size_to_text(
			ctx,
			fmt.tprintf("frame time: %.3f ms", game_state.delta_time * 1000),
		)

		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"bullet_pool: %v/%v, fps: %.0f",
				bullet_pool_cap(bullet_pool^),
				bullet_pool_len(bullet_pool^),
				1 / game_state.delta_time,
			),
		)

		draw_label_size_to_text(ctx, fmt.tprintf("screen size: %v", game_state.screen.size))
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("mouse pos: %v", game_state.mouse_screen_position),
		)
		draw_label_size_to_text(ctx, fmt.tprintf("camera zoom: x%.1f", game_state.camera.zoom))
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("camera rotation: %.2f rad", game_state.camera.rotation),
		)
		draw_label_size_to_text(ctx, fmt.tprintf("camera target: %.3f", game_state.camera.target))
		draw_label_size_to_text(ctx, fmt.tprintf("camera offset: %.3f", game_state.camera.offset))
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("mouse world pos: %.3f", game_state.mouse_world_position),
		)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_textbox(ctx, textbox_buf[:], &textbox_len)

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Shoot Bullet") {
			direction := math.atan2_f32(
				game_state.mouse_world_position.y - game_state.camera.target.y,
				game_state.mouse_world_position.x - game_state.camera.target.x,
			)
			bullet_pool_spawn_to_direction(
				bullet_pool,
				game_state.camera.target,
				200,
				direction,
				engine.Texture_Atlas_Section_Static{source = {0, 0, 32, 32}},
			)
		}
	}
}

test_ui_draw_hints :: proc(game_state: ^engine.Game_State) {
	if engine.ui_window(
		&game_state.ui.ctx,
		"Controls",
		{10, 260, 380, 130},
		{.NO_TITLE, .NO_RESIZE, .NO_SCROLL, .AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx

		draw_label_size_to_text(ctx, "use R to reset")
		draw_label_size_to_text(ctx, "use Z/X keys to rotate")
		draw_label_size_to_text(ctx, "use Plus/Minus keys or the mouse wheel to zoom")
		draw_label_size_to_text(ctx, "use arrow keys or the left mouse button to pan")
	}
}

@(private)
test_ui_draw_toggles :: proc(game_state: ^engine.Game_State) {
	if engine.ui_window(
		&game_state.ui.ctx,
		"Settings",
		{410, 10, 200, 160},
		{.NO_TITLE, .NO_RESIZE, .NO_SCROLL, .AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx

		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Fullscreen", &toggle_fullscreen)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Mute", &toggle_mute)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Show Hitboxes", &toggle_hitboxes)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_radio(ctx, "Easy", &difficulty, Difficulty.Easy)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_radio(ctx, "Normal", &difficulty, Difficulty.Normal)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_radio(ctx, "Hard", &difficulty, Difficulty.Hard)

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Send Toast") {
			engine.ui_toast(ctx, "Achievement Unlocked!", .CHECK, 240)
		}

		engine.ui_layout_row(ctx, {-1})
		draw_label_size_to_text(ctx, fmt.tprintf("Fullscreen: %v", toggle_fullscreen))
		draw_label_size_to_text(ctx, fmt.tprintf("Mute: %v", toggle_mute))
		draw_label_size_to_text(ctx, fmt.tprintf("Hitboxes: %v", toggle_hitboxes))
	}
}

@(private)
test_ui_draw_progress :: proc(game_state: ^engine.Game_State, bullet_pool: ^Bullet_Pool) {
	if engine.ui_window(
		&game_state.ui.ctx,
		"Progress",
		{10, 400, 380, 100},
		{.NO_TITLE, .NO_RESIZE, .NO_SCROLL, .AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx

		pool_cap := f32(bullet_pool_cap(bullet_pool^))
		pool_len := f32(bullet_pool_len(bullet_pool^))
		engine.ui_layout_row(ctx, {-1}, 20)
		engine.ui_progressbar(
			ctx,
			pool_len,
			pool_cap,
			fmt.tprintf("Bullets: %.0f / %.0f", pool_len, pool_cap),
		)

		engine.ui_layout_row(ctx, {-1}, 20)
		health := f32(math.sin_f32(f32(game_state.elapsed_time) * 1.5)) * 0.5 + 0.5
		engine.ui_progressbar(ctx, health, 1, fmt.tprintf("HP: %.0f%%", health * 100))

		engine.ui_layout_row(ctx, {-1}, 20)
		power := f32(math.sin_f32(f32(game_state.elapsed_time) * 0.75)) * 0.5 + 0.5
		engine.ui_progressbar(ctx, power, 1, fmt.tprintf("Power: %.0f%%", power * 100))
	}
}

test_ui_draw :: proc(game_state: ^engine.Game_State, bullet_pool: ^Bullet_Pool) {
	test_ui_draw_stats(game_state, bullet_pool)
	test_ui_draw_hints(game_state)
	test_ui_draw_toggles(game_state)
	test_ui_draw_progress(game_state, bullet_pool)
}
