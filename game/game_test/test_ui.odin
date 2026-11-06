package game_test

import "../../engine"
import "core:fmt"
import "core:math"

// Width of the demo tools panel in UI pixels.
DEMO_PANEL_WIDTH :: 380
// Gap between the demo panels and the screen edge.
DEMO_PANEL_MARGIN :: 10

@(private)
textbox_buf: [256]u8
@(private)
textbox_len: int

@(private)
toggle_fullscreen: bool
@(private)
toggle_mute: bool
@(private)
volume: engine.UI_Real = 0.5
@(private)
toggle_hitboxes: bool = true
@(private)
toggle_shadows: bool

@(private)
Difficulty :: enum {
	Easy,
	Normal,
	Hard,
}
@(private)
difficulty: Difficulty = .Normal

draw_label_size_to_text :: proc(ctx: ^engine.UI_Context, text: string) {
	content_width := ctx.text_width(ctx.font, text, ctx.font_size)
	engine.ui_layout_row(ctx, {content_width + ctx.style.padding * 2})
	engine.ui_label(ctx, text)
}

@(private)
test_ui_stats :: proc(
	ctx: ^engine.UI_Context,
	engine_state: ^engine.Engine_State,
	bullet_pool: ^Bullet_Pool,
	particle_pool: ^engine.Particle_Pool,
) {
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"fps: %.0f (%.3f ms)",
			1 / engine_state.time.delta,
			engine_state.time.delta * 1000,
		),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("ui drops: %d", engine_state.ui.ctx.last_dropped_commands),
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

	particle_len := f32(engine.particle_pool_len(particle_pool))
	particle_cap := f32(engine.particle_pool_capacity(particle_pool))
	engine.ui_layout_row(ctx, {-1}, 20)
	engine.ui_progressbar(
		ctx,
		particle_len,
		particle_cap,
		fmt.tprintf("Particles: %.0f / %.0f", particle_len, particle_cap),
	)

	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"camera: %.0f zoom x%.1f rot %.2f",
			engine_state.camera.target,
			engine_state.camera.zoom,
			engine_state.camera.rotation,
		),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("mouse world: %.0f", engine.mouse_get_world_position(&engine_state.camera)),
	)
}

@(private)
test_ui_camera :: proc(
	ctx: ^engine.UI_Context,
	engine_state: ^engine.Engine_State,
	shared: ^Game_Data,
	bullet_pool: ^Bullet_Pool,
) {

	draw_label_size_to_text(ctx, "arrows / LMB-drag pan, wheel zoom, R reset")

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Camera: Interactive") {
		engine_state.camera.mode = .Interactive
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Camera: Follow") {
		engine.camera_follow(&engine_state.camera, camera_demo_target)
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Camera: GoTo Target") {
		engine.camera_go_to(&engine_state.camera, camera_demo_target, 1)
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Shake Camera") {
		engine.camera_shake(&engine_state.camera, 12, 0.4)
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Shoot Bullet") {
		direction := math.atan2_f32(
			engine.mouse_get_world_position(&engine_state.camera).y - engine_state.camera.target.y,
			engine.mouse_get_world_position(&engine_state.camera).x - engine_state.camera.target.x,
		)
		bullet_pool_spawn_to_direction(
			bullet_pool,
			engine_state.camera.target,
			200,
			direction,
			engine.Texture_Atlas_Tile{source = {0, 0, 32, 32}},
		)
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "End Scene") {
		game_scene_transition_start(shared, Game_Scene_Id.End)
	}
}

@(private)
test_ui_settings :: proc(
	ctx: ^engine.UI_Context,
	engine_state: ^engine.Engine_State,
	shared: ^Game_Data,
) {

	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Fullscreen", &toggle_fullscreen)
	if toggle_fullscreen != prev_toggle_fullscreen {
		prev_toggle_fullscreen = toggle_fullscreen
		if toggle_fullscreen {
			engine.window_set_mode(&engine_state.window, .Borderless_Fullscreen)
		} else {
			engine.window_set_mode(&engine_state.window, GAME_DEFAULT_WINDOW_MODE)
		}
	}

	engine.ui_separator_text(ctx, "Audio")
	engine.ui_begin_groupbox(ctx, "Sound")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Mute", &toggle_mute)
	engine.ui_begin_disabled(ctx)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_slider(ctx, &volume, 0, 1)
	engine.ui_end_disabled(ctx)

	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, "Music bus")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_slider(ctx, &shared.music_bus.volume, 0, 1)
	engine.audio_bus_set_volume(&shared.music_bus, shared.music_bus.volume)

	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, "SFX bus")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_slider(ctx, &shared.sfx_bus.volume, 0, 1)
	engine.audio_bus_set_volume(&shared.sfx_bus, shared.sfx_bus.volume)
	engine.ui_end_groupbox(ctx)

	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Show Hitboxes", &toggle_hitboxes)

	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Shadows", &toggle_shadows)
	ctx.style.shadow_offset = toggle_shadows ? 3 : 0
	ctx.style.text_shadow_offset = toggle_shadows ? 1 : 0

	engine.ui_separator_text(ctx, "Difficulty")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_radio(ctx, "Easy", &difficulty, Difficulty.Easy)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_radio(ctx, "Normal", &difficulty, Difficulty.Normal)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_radio(ctx, "Hard", &difficulty, Difficulty.Hard)

	input_settings_draw(ctx, shared)
	game_settings_draw(ctx, shared)

	engine.ui_separator(ctx)
	engine.ui_begin_groupbox(ctx, "Window")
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
		engine_state.camera.offset = engine.screen_get_physical_size() / 2
	}
	engine.ui_layout_row(ctx, {-1})
	engine.ui_textbox(ctx, textbox_buf[:], &textbox_len)
	engine.ui_end_groupbox(ctx)

	engine.ui_dummy(ctx, 0, 4)
	engine.ui_layout_row(ctx, {120})
	engine.ui_label(ctx, "Notifications")
	engine.ui_same_line(ctx)
	if .SUBMIT in engine.ui_button(ctx, "Toast") {
		engine.ui_toast(ctx, "Achievement Unlocked!", .CHECK, 240)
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
long_dropdown_items := []string {
	"Item 01",
	"Item 02",
	"Item 03",
	"Item 04",
	"Item 05",
	"Item 06",
	"Item 07",
	"Item 08",
	"Item 09",
	"Item 10",
	"Item 11",
	"Item 12",
	"Item 13",
	"Item 14",
	"Item 15",
	"Item 16",
}
@(private)
long_dropdown_selected: int = 12
@(private)
_dropdown_default_resolution_index :: proc() -> int {
	for resolution, i in dropdown_resolutions {
		if resolution.w == GAME_DEFAULT_SCREEN_WIDTH &&
		   resolution.h == GAME_DEFAULT_SCREEN_HEIGHT {return i}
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
sized_tab_items := []string{"Short", "A longer tab"}
@(private)
sized_tab_active: int
@(private)
prev_toggle_fullscreen: bool
@(private)
modal_result: int = -1
@(private)
show_modal: bool
@(private)
context_menu_action := "none"

@(private)
test_panel_tab: int
@(private)
test_panel_tabs := []string{"Stats", "Camera", "Settings", "Widgets"}
@(private)
test_ui_widgets :: proc(
	ctx: ^engine.UI_Context,
	engine_state: ^engine.Engine_State,
	shared: ^Game_Data,
) {
	engine.ui_tab_bar(ctx, widget_tab_items, &widget_tab_active)

	switch widget_tab_active {
	case 0:
		engine.ui_layout_row(ctx, {-1}, 100)
		engine.ui_listbox(ctx, listbox_items, &listbox_selected, 20)
		engine.ui_layout_row(ctx, {-1})
		draw_label_size_to_text(ctx, fmt.tprintf("Selected slot: %v", listbox_selected))
	case 1:
		engine.ui_tab_bar(ctx, sized_tab_items, &sized_tab_active, {0, 0})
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
		engine.ui_button(ctx, "Right-click for menu")
		if .RIGHT in ctx.mouse_pressed_bits && ctx.hover_id == ctx.last_id {
			engine.ui_open_popup(ctx, "widget_context_menu")
		}
		if engine.ui_popup(ctx, "widget_context_menu") {
			if .SUBMIT in engine.ui_menuitem(ctx, "Copy") {
				context_menu_action = "Copy"
			}
			if .SUBMIT in engine.ui_menuitem(ctx, "Delete") {
				context_menu_action = "Delete"
			}
		}
		engine.ui_layout_row(ctx, {-1})
		draw_label_size_to_text(ctx, fmt.tprintf("Menu action: %s", context_menu_action))
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Show Modal") {
			show_modal = true
		}
	case 2:
		engine.ui_layout_row(ctx, {-1}, 64)
		engine.ui_image(ctx, shared.texture_atlas.texture, engine.Rect{0, 0, 32, 32})
		engine.ui_layout_row(ctx, {-1})
		engine.ui_dropdown(ctx, long_dropdown_items, &long_dropdown_selected, "Long list")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Atlas section (0,0,32,32)")
		engine.ui_layout_row(ctx, {-1}, 24)
		engine.ui_spinner(ctx, "Loading texture...", 8)
		engine.ui_push_font(ctx, ctx.font, 24)
		engine.ui_layout_row(ctx, {-1}, 32)
		engine.ui_label(ctx, "Large text")
		engine.ui_pop_font(ctx)
		engine.ui_layout_row(ctx, {-1}, 20)
		health := f32(math.sin_f32(f32(engine_state.time.elapsed) * 1.5)) * 0.5 + 0.5
		engine.ui_progressbar(ctx, health, 1, fmt.tprintf("HP: %.0f%%", health * 100))
		engine.ui_layout_row(ctx, {-1}, 20)
		power := f32(math.sin_f32(f32(engine_state.time.elapsed) * 0.75)) * 0.5 + 0.5
		engine.ui_progressbar(ctx, power, 1, fmt.tprintf("Power: %.0f%%", power * 100))
	}
}

test_ui_draw :: proc(
	engine_state: ^engine.Engine_State,
	shared: ^Game_Data,
	scene_data: ^Test_Scene_Data,
) {
	ctx := &engine_state.ui.ctx
	screen := engine.ui_screen_size()
	panel_rect := engine.ui_anchor_rect(
		screen,
		{DEMO_PANEL_WIDTH, screen.y - DEMO_PANEL_MARGIN * 2},
		.Top_Left,
		DEMO_PANEL_MARGIN,
	)
	if engine.ui_window(ctx, "Robi2D Test", panel_rect, {.NO_RESIZE, .NO_CLOSE, .RESPONSIVE}) {
		engine.ui_tab_bar(ctx, test_panel_tabs, &test_panel_tab)
		switch test_panel_tab {
		case 0:
			test_ui_stats(ctx, engine_state, &scene_data.bullet_pool, &scene_data.particle_pool)
		case 1:
			test_ui_camera(ctx, engine_state, shared, &scene_data.bullet_pool)
		case 2:
			test_ui_settings(ctx, engine_state, shared)
		case 3:
			test_ui_widgets(ctx, engine_state, shared)
		}
	}

	if show_modal {
		modal_rect := engine.ui_anchor_rect(
			engine.ui_screen_size(),
			{400, 200},
			.Middle_Center,
			DEMO_PANEL_MARGIN,
		)
		modal_result = engine.ui_modal(
			ctx,
			"Confirm",
			"Are you sure you want to quit?",
			{"Cancel", "Quit"},
			modal_rect,
			{.AUTO_SIZE},
		)
		if modal_result >= 0 {
			show_modal = false
		}
	}
}
