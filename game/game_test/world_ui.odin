package game_test

import "../../engine"
import "core:fmt"

@(private)
world_ui_draw_world :: proc(game_state: ^engine.Game_State, data: ^World_Scene_Data) {
	if engine.ui_hud_window(
		&game_state.ui.ctx,
		"World",
		{LEFT_PANEL_X, 10, LEFT_PANEL_W, 250},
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
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("ui drops: %d", game_state.ui.ctx.last_dropped_commands),
		)

		player_tile := engine.world_map_pixel_to_tile(
			data.world_map,
			{int(data.player.position.x), int(data.player.position.y)},
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("player: %.0f tile %v", data.player.position, player_tile),
		)

		hover_tile := engine.world_map_pixel_to_tile(
			data.world_map,
			{int(game_state.mouse_world_position.x), int(game_state.mouse_world_position.y)},
		)
		hover_chunk := engine.world_map_tile_to_chunk(data.world_map, hover_tile)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("hover: tile %v chunk %v", hover_tile, hover_chunk),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"chunks: %d loaded / %d free",
				len(data.world_map.chunks),
				len(data.world_map.free_chunks),
			),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"camera: zoom x%.1f rot %.2f",
				game_state.camera.zoom,
				game_state.camera.rotation,
			),
		)
		draw_label_size_to_text(ctx, "WASD / arrows move, LMB / Space fire")
		draw_label_size_to_text(ctx, "E toggles editor")
		draw_label_size_to_text(ctx, "RMB held: path preview and ray")
		if data.path_valid {
			draw_label_size_to_text(
				ctx,
				fmt.tprintf(
					"path: %s, %d tiles",
					data.path_found ? "found" : "none",
					len(data.path),
				),
			)
			draw_label_size_to_text(
				ctx,
				fmt.tprintf("ray: %s", data.path_ray_hit ? "blocked" : "clear"),
			)
		}

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Camera: Interactive") {
			game_state.camera.mode = .Interactive
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Camera: Follow") {
			engine.camera_follow(&game_state.camera, data.player.position, zoom = 2)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "End Scene") {
			engine.scene_manager_switch_scene_delayed(&game_scene_manager, Game_Scene_Id.End)
		}
	}
}

@(private)
world_ui_draw_editor :: proc(game_state: ^engine.Game_State, data: ^World_Scene_Data) {
	if engine.ui_hud_window(
		&game_state.ui.ctx,
		"Editor",
		{LEFT_PANEL_X, 300, LEFT_PANEL_W, 250},
		{.AUTO_SIZE},
	) {
		ctx := &game_state.ui.ctx

		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Editor mode", &data.editor_enabled)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Chunk borders", &data.show_chunk_borders)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_radio(ctx, "Paint: Terrain", &data.paint_layer, World_Layer.Terrain)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_radio(ctx, "Paint: Decoration", &data.paint_layer, World_Layer.Decoration)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_radio(ctx, "Paint: Overlay", &data.paint_layer, World_Layer.Overlay)

		engine.ui_layout_row(ctx, {-1})
		draw_label_size_to_text(ctx, "LMB paint / RMB erase in editor mode")
	}
}

world_ui_draw :: proc(game_state: ^engine.Game_State, data: ^World_Scene_Data) {
	world_ui_draw_world(game_state, data)
	world_ui_draw_editor(game_state, data)
	debug_overlay_draw(game_state)
}
