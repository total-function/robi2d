package game

import "base:runtime"
import "robi2d:engine"

// Play_Scene_Data is the play scene state.
Play_Scene_Data :: struct {
	paused:        bool,
	show_settings: bool,
}

play_scene_init :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {}

play_scene_update :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	play := &scene_data.(Play_Scene_Data)
	ctx := &engine_state.ui.ctx
	back := engine.ui_nav_back_pressed(ctx)
	if play.show_settings {
		if back {
			play.show_settings = false
		}
		return
	}
	if play.paused && back {
		play.paused = false
		return
	}
	// While the pause panel has navigation focus, the UI blocks Gameplay and
	// consumes only navigation input. The Pause action still fires, so P or Start
	// can resume it, and Confirm or Back also work.
	if engine.input_action_went_down(
		game_data.action_map,
		&engine_state.input_manager,
		.Global,
		.Pause,
	) {
		play.paused = !play.paused
		play.show_settings = false
	}
	if !play.paused &&
	   !play.show_settings &&
	   (back ||
			   engine.input_action_went_down(
				   game_data.action_map,
				   &engine_state.input_manager,
				   .Global,
				   .Quit,
			   )) {
		game_data.quit_requested = true
	}
}

play_scene_draw :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	play := &scene_data.(Play_Scene_Data)
	ctx := &engine_state.ui.ctx

	// World space.
	engine.camera_begin(engine_state.camera)
	engine.shapes_draw_rectangle({-32, -32, 64, 64}, engine.COLOR_WHITE)
	engine.shapes_draw_rectangle({48, -16, 32, 32}, engine.COLOR_ORANGE)
	engine.shapes_draw_rectangle({-80, -16, 32, 32}, engine.COLOR_LIGHT_BLUE)
	engine.camera_end()

	// Screen space.
	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, "Press P to pause.")

	if !play.paused {
		return
	}

	pause_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{360, 240},
		.Middle_Center,
		TEMPLATE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Paused", pause_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Resume", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
			play.paused = false
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Settings") {
			play.show_settings = !play.show_settings
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Main Menu") {
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Menu)
		}
	}

	if play.show_settings {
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

play_scene_destroy :: proc(scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {}

play_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = Play_Scene_Data{},
		scene_init = play_scene_init,
		scene_update = play_scene_update,
		scene_draw = play_scene_draw,
		scene_destroy = play_scene_destroy,
	}
}
