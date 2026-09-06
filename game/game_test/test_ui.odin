package game_test

import "../../engine"
import "core:fmt"
import "core:math"

// Layout: 4 fixed panels, 2 per side, no overlap at 1280x720.
//   Left column  (x=10,  w=300): Stats, World
//   Right column (x=960, w=310): Settings, Widgets
LEFT_PANEL_X :: 10
LEFT_PANEL_W :: 300
RIGHT_PANEL_X :: 960
RIGHT_PANEL_W :: 310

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
	content_width := ctx.text_width(ctx.font, text)
	engine.ui_layout_row(ctx, {content_width + ctx.style.padding * 2})
	engine.ui_label(ctx, text)
}

// Top-left: frame perf, bullets, camera, mouse, chunk streaming.
@(private)
test_ui_draw_stats :: proc(game_state: ^engine.Game_State, bullet_pool: ^Bullet_Pool) {
	if engine.ui_hud_window(
		&game_state.ui.ctx,
		"Stats",
		{LEFT_PANEL_X, 10, LEFT_PANEL_W, 200},
		{.AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx

		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"fps: %.0f (%.3f ms)",
				1 / game_state.delta_time,
				game_state.delta_time * 1000,
			),
		)

		pool_cap := f32(engine.object_pool_cap(bullet_pool^))
		pool_len := f32(engine.object_pool_len(bullet_pool^))
		engine.ui_layout_row(ctx, {-1}, 20)
		engine.ui_progressbar(
			ctx,
			pool_len,
			pool_cap,
			fmt.tprintf("Bullets: %.0f / %.0f", pool_len, pool_cap),
		)

		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"chunks: %d loaded / %d free",
				len(game_world_map.chunks),
				len(game_world_map.free_chunks),
			),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"camera: %.0f zoom x%.1f rot %.2f",
				game_state.camera.target,
				game_state.camera.zoom,
				game_state.camera.rotation,
			),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("mouse world: %.0f", game_state.mouse_world_position),
		)
	}
}

// Bottom-left: map hover/paint, chunk overlay toggle, camera controls.
@(private)
test_ui_draw_world :: proc(game_state: ^engine.Game_State, bullet_pool: ^Bullet_Pool) {
	if engine.ui_hud_window(
		&game_state.ui.ctx,
		"World",
		{LEFT_PANEL_X, 250, LEFT_PANEL_W, 250},
		{.AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx
		screen_size := engine.screen_get_size()
		tile_min, tile_max := engine.camera_visible_tile_range(
			game_state.camera,
			screen_size,
			game_world_map.tile_size,
		)
		hover_tile := engine.world_map_pixel_position_to_tile_position(
			game_world_map,
			{int(game_state.mouse_world_position.x), int(game_state.mouse_world_position.y)},
		)
		hover_chunk := engine.world_map_tile_position_to_chunk_position(game_world_map, hover_tile)

		draw_label_size_to_text(ctx, fmt.tprintf("tiles: %v .. %v", tile_min, tile_max))
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("hover: tile %v chunk %v", hover_tile, hover_chunk),
		)
		draw_label_size_to_text(ctx, "LMB paint path / RMB erase")
		draw_label_size_to_text(ctx, "arrows / LMB-drag pan, wheel zoom, R reset")

		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Chunk borders", &test_scene_map_show_chunk_borders)

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Camera: Interactive") {
			game_state.camera.mode = .Interactive
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Camera: Follow") {
			engine.camera_follow(&game_state.camera, camera_demo_target)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Camera: GoTo Target") {
			engine.camera_go_to(&game_state.camera, camera_demo_target, 1)
		}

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
				engine.Texture_Atlas_Tile{source = {0, 0, 32, 32}},
			)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "End Scene") {
			engine.scene_manager_switch_scene_delayed(&game_scene_manager, Game_Scene_Id.End)
		}
	}
}

// Top-right: display, audio, difficulty, resolution.
@(private)
test_ui_draw_settings :: proc(game_state: ^engine.Game_State) {
	if engine.ui_hud_window(
		&game_state.ui.ctx,
		"Settings",
		{RIGHT_PANEL_X, 10, RIGHT_PANEL_W, 250},
		{.AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx

		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Fullscreen", &toggle_fullscreen)
		if toggle_fullscreen != prev_toggle_fullscreen {
			prev_toggle_fullscreen = toggle_fullscreen
			if toggle_fullscreen {
				engine.window_set_mode(&game_state.window, .Borderless_Fullscreen)
			} else {
				engine.window_set_mode(&game_state.window, GAME_DEFAULT_WINDOW_MODE)
			}
		}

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

		if dropdown_selected_resolution_index < 0 {
			dropdown_selected_resolution_index = _dropdown_default_resolution_index()
			dropdown_previous_selected_resolution_index = dropdown_selected_resolution_index
		}
		engine.ui_dropdown(
			ctx,
			dropdown_resolution_items,
			&dropdown_selected_resolution_index,
			"Resolution",
		)
		if dropdown_selected_resolution_index != dropdown_previous_selected_resolution_index {
			dropdown_previous_selected_resolution_index = dropdown_selected_resolution_index
			resolution := dropdown_resolutions[dropdown_selected_resolution_index]
			engine.screen_set_size(resolution.w, resolution.h)
			game_state.camera.offset = engine.screen_get_physical_size() / 2
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_textbox(ctx, textbox_buf[:], &textbox_len)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Send Toast") {
			engine.ui_toast(ctx, "Achievement Unlocked!", .CHECK, 240)
		}
	}
}

@(private)
listbox_items := []string {
	"Save Slot 1",
	"Save Slot 2",
	"Save Slot 3",
	"Save Slot 4",
	"Save Slot 5",
}
@(private)
listbox_selected: int
@(private)
dropdown_resolutions := [4]struct {
	w: int,
	h: int,
}{{800, 600}, {1024, 768}, {1280, 720}, {1920, 1080}}
@(private)
dropdown_resolution_items := []string{"800x600", "1024x768", "1280x720", "1920x1080"}
@(private)
_dropdown_default_resolution_index :: proc() -> int {
	for resolution, i in dropdown_resolutions {
		if resolution.w == GAME_DEFAULT_SCREEN_WIDTH && resolution.h == GAME_DEFAULT_SCREEN_HEIGHT do return i
	}
	return 0
}
@(private)
dropdown_selected_resolution_index: int = -1
@(private)
dropdown_previous_selected_resolution_index: int = -1
@(private)
widget_tab_active: int
@(private)
widget_tab_items := []string{"Save", "Buttons", "Info"}
@(private)
prev_toggle_fullscreen: bool
@(private)
modal_result: int = -1
@(private)
show_modal: bool

// Bottom-right: all widget showcases in one tabbed panel.
@(private)
test_ui_draw_widgets :: proc(game_state: ^engine.Game_State) {
	ctx := &game_state.ui.ctx

	if engine.ui_hud_window(
		ctx,
		"Widgets",
		{RIGHT_PANEL_X, 300, RIGHT_PANEL_W, 300},
		{.AUTO_SIZE},
	) {
		engine.ui_tab_bar(ctx, widget_tab_items, &widget_tab_active)

		switch widget_tab_active {
		case 0:
			engine.ui_layout_row(ctx, {-1}, 100)
			engine.ui_listbox(ctx, listbox_items, &listbox_selected, 20)
			engine.ui_layout_row(ctx, {-1})
			draw_label_size_to_text(ctx, fmt.tprintf("Selected slot: %v", listbox_selected))
		case 1:
			engine.ui_layout_grid(ctx, 3, 48, 6)
			for i in 0 ..< 9 {
				if .SUBMIT in engine.ui_button(ctx, fmt.tprintf("%d", i + 1)) {
					ctx.last_id = ctx.last_id
				}
			}
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Hover me") {
				ctx.last_id = ctx.last_id
			}
			engine.ui_tooltip(ctx, "This is a tooltip!", ctx.last_id)
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Show Modal") {
				show_modal = true
			}
		case 2:
			engine.ui_layout_row(ctx, {-1}, 64)
			engine.ui_image(ctx, game_texture_atlas.texture, engine.Rect{0, 0, 32, 32})
			engine.ui_layout_row(ctx, {-1})
			engine.ui_label(ctx, "Atlas section (0,0,32,32)")
			engine.ui_layout_row(ctx, {-1}, 20)
			health := f32(math.sin_f32(f32(game_state.elapsed_time) * 1.5)) * 0.5 + 0.5
			engine.ui_progressbar(ctx, health, 1, fmt.tprintf("HP: %.0f%%", health * 100))
			engine.ui_layout_row(ctx, {-1}, 20)
			power := f32(math.sin_f32(f32(game_state.elapsed_time) * 0.75)) * 0.5 + 0.5
			engine.ui_progressbar(ctx, power, 1, fmt.tprintf("Power: %.0f%%", power * 100))
		}
	}

	if show_modal {
		modal_result = engine.ui_modal(
			ctx,
			"Confirm",
			"Are you sure you want to quit?",
			{"Cancel", "Quit"},
			{440, 260, 400, 200},
			{.AUTO_SIZE},
		)
		if modal_result >= 0 {
			show_modal = false
		}
	}
}

test_ui_draw :: proc(game_state: ^engine.Game_State, scene_data: ^Test_Scene_Data) {
	test_ui_draw_stats(game_state, &scene_data.bullet_pool)
	test_ui_draw_world(game_state, &scene_data.bullet_pool)
	test_ui_draw_settings(game_state)
	test_ui_draw_widgets(game_state)
}
