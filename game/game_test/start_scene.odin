package game_test

import "../../engine"
import "base:runtime"

Start_Scene_Data :: struct {}

start_scene_init :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {
}

start_scene_update :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
}

start_scene_draw :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	data := game_data
	menu_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{400, 320},
		.Middle_Center,
		DEMO_PANEL_MARGIN,
	)
	if engine.ui_hud_window(&engine_state.ui.ctx, "Main Menu", menu_rect, {.RESPONSIVE}) {
		ctx := &engine_state.ui.ctx

		engine.ui_layout_row(ctx, {-1}, 40)
		engine.ui_label(ctx, "Welcome to Robi2D!")

		engine.ui_layout_row(ctx, {-1}, 60)
		if .SUBMIT in
		   engine.ui_button(ctx, "Start Game", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
			// The Test scene is the shooting demo. Start it with a clean
			// interactive camera, even after a Follow camera in World Demo.
			engine.camera_reset(&engine_state.camera)
			engine_state.camera.mode = .Interactive
			engine.scene_manager_switch_scene_delayed(&data.scene_manager, Game_Scene_Id.Test)
		}

		engine.ui_layout_row(ctx, {-1}, 20)
		if .SUBMIT in engine.ui_button(ctx, "World Demo") {
			engine.scene_manager_switch_scene_delayed(&data.scene_manager, Game_Scene_Id.World)
		}

		engine.ui_layout_row(ctx, {-1}, 20)
		if .SUBMIT in engine.ui_button(ctx, "Physics Demo") {
			engine.scene_manager_switch_scene_delayed(&data.scene_manager, Game_Scene_Id.Physics)
		}
	}
}

start_scene_destroy :: proc(scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {
}

start_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = Start_Scene_Data{},
		scene_init = start_scene_init,
		scene_update = start_scene_update,
		scene_draw = start_scene_draw,
		scene_destroy = start_scene_destroy,
	}
}
