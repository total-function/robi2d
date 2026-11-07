package game

import "../../engine"
import "base:runtime"

// Launcher_Scene_Data is the launcher scene state. The launcher keeps its state
// in the shell, so this is empty.
Launcher_Scene_Data :: struct {}

launcher_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {}

launcher_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {}

launcher_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	ctx := &engine_state.ui.ctx

	example_draw_shared_background(game_data)

	launcher_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{560, 400},
		.Middle_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Robi2D Examples", launcher_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {32, -1}, 32)
		if game_data.assets.has_atlas {
			if logo, found := engine.texture_atlas_get_tile(game_data.assets.atlas, "logo");
			   found {
				engine.ui_image(ctx, game_data.assets.atlas.texture, logo.source)
			} else {
				engine.ui_dummy(ctx, 32, 32)
			}
		} else {
			engine.ui_dummy(ctx, 32, 32)
		}
		engine.ui_label(ctx, "Robi2D Examples")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "One small, playable slice per engine feature.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_separator(ctx)

		engine.ui_layout_grid(ctx, 4, 116, 6)
		for id in Example_Id {
			if id == .Launcher {
				continue
			}
			if .SUBMIT in engine.ui_button(ctx, _launcher_label(id)) {
				example_play_sfx(game_data, game_data.assets.click, 0.5)
				engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, id)
			}
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_separator(ctx)
		engine.ui_layout_row(ctx, {230, 230}, 32)
		if .SUBMIT in engine.ui_button(ctx, "Settings") {
			game_data.show_settings = true
		}
		if .SUBMIT in engine.ui_button(ctx, "Quit") {
			game_data.quit_requested = true
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "P or Escape pauses. F3 toggles the debug overlay.")
	}
}

launcher_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {}

launcher_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Launcher_Scene_Data{},
		scene_init = launcher_scene_init,
		scene_update = launcher_scene_update,
		scene_draw = launcher_scene_draw,
		scene_destroy = launcher_scene_destroy,
	}
}

@(private)
_launcher_label :: proc(id: Example_Id) -> string {
	switch id {
	case .Launcher:
		return "Launcher"
	case .Bullet_Heaven:
		return "Bullet heaven"
	case .Auto_Chess:
		return "Auto chess"
	case .Trials:
		return "Trials physics"
	case .Factory:
		return "Factory"
	case .Rts:
		return "RTS"
	case .Colony:
		return "Colony sim"
	case .Four_X:
		return "4X"
	case .Bunnymark:
		return "Bunnymark"
	}
	return "Example"
}
