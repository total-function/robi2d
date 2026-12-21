package game_test

import "../../engine"
import "base:runtime"

End_Scene_Data :: struct {}

end_scene_init :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {
}

end_scene_update :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
}

end_scene_draw :: proc(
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
	if engine.ui_hud_window(&engine_state.ui.ctx, "Game Over", menu_rect, {.RESPONSIVE}) {
		ctx := &engine_state.ui.ctx

		engine.ui_layout_row(ctx, {-1}, 60)
		engine.ui_label(ctx, "Thanks for playing!")

		engine.ui_layout_row(ctx, {-1}, 60)
		if .SUBMIT in
		   engine.ui_button(ctx, "Back to Main Menu", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
			engine.scene_manager_switch_scene_delayed(&data.scene_manager, Game_Scene_Id.Start)
		} else {
			engine.ui_layout_row(ctx, {-1}, 60)
			if .SUBMIT in engine.ui_button(ctx, "Exit Game") {
				data.quit_requested = true
			}
		}
	}
}

end_scene_destroy :: proc(game_scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {
}

end_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = End_Scene_Data{},
		scene_init = end_scene_init,
		scene_update = end_scene_update,
		scene_draw = end_scene_draw,
		scene_destroy = end_scene_destroy,
	}
}
