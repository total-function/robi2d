package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// Placeholder_Scene_Data names the example that a later wave will replace.
Placeholder_Scene_Data :: struct {
	id: Example_Id,
}

placeholder_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {}

placeholder_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {}

placeholder_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	placeholder := &scene_data.(Placeholder_Scene_Data)
	ctx := &engine_state.ui.ctx

	wave := example_wave(placeholder.id)
	wave_number := 2
	switch wave {
	case .One:
		wave_number = 1
	case .Two:
		wave_number = 2
	case .Three:
		wave_number = 3
	case .Four_A, .Four_B:
		wave_number = 4
	case .Five:
		wave_number = 5
	}

	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{420, 220},
		.Middle_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	title := fmt.tprintf("%v", _launcher_label(placeholder.id))
	if engine.ui_hud_window(ctx, title, rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Planned for wave %d.", wave_number))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "The scene is registered so the shell gate can reach it.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in
		   engine.ui_button(ctx, "Back to launcher", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
			example_shell_transition_start(game_data, .Launcher)
		}
	}
}

placeholder_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {}

placeholder_scene_create :: proc(
	id: Example_Id,
) -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Placeholder_Scene_Data{id = id},
		scene_init = placeholder_scene_init,
		scene_update = placeholder_scene_update,
		scene_draw = placeholder_scene_draw,
		scene_destroy = placeholder_scene_destroy,
	}
}
