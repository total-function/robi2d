package game

import "base:runtime"
import "robi2d:engine"

// Menu_Scene_Data is the menu scene state.
Menu_Scene_Data :: struct {
	show_settings: bool,
}

menu_scene_init :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {}

menu_scene_update :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	menu := &scene_data.(Menu_Scene_Data)
	ctx := &engine_state.ui.ctx
	back := engine.ui_nav_back_pressed(ctx)
	if menu.show_settings {
		if back {
			menu.show_settings = false
		}
		return
	}
	if back ||
	   engine.input_action_went_down(
		   game_data.action_map,
		   &engine_state.input_manager,
		   .Global,
		   .Quit,
	   ) {
		game_data.quit_requested = true
	}
}

menu_scene_draw :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	menu := &scene_data.(Menu_Scene_Data)
	ctx := &engine_state.ui.ctx

	menu_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{360, 300},
		.Middle_Center,
		TEMPLATE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "My Game", menu_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1}, 60)
		engine.ui_label(ctx, "Robi2D starter template")

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Play", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Play)
		}

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Settings") {
			menu.show_settings = !menu.show_settings
		}

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Quit") {
			game_data.quit_requested = true
		}
	}

	if menu.show_settings {
		settings_rect := engine.ui_anchor_rect(
			engine.ui_screen_size(),
			{440, 560},
			.Top_Right,
			TEMPLATE_PANEL_MARGIN,
		)
		if engine.ui_hud_window(ctx, "Settings", settings_rect, {.RESPONSIVE}) {
			settings_ui_draw(ctx, game_data, engine_state)
		}
	}
}

menu_scene_destroy :: proc(scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {}

menu_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = Menu_Scene_Data{},
		scene_init = menu_scene_init,
		scene_update = menu_scene_update,
		scene_draw = menu_scene_draw,
		scene_destroy = menu_scene_destroy,
	}
}
