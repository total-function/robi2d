package game_test

import "../../engine"
import "core:fmt"

@(private)
world_ui_world :: proc(
	ctx: ^engine.UI_Context,
	engine_state: ^engine.Engine_State,
	shared: ^Game_Data,
	data: ^World_Scene_Data,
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

	player_tile := engine.world_map_pixel_vec_to_tile(data.world_map, data.player.position)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("player: %.0f tile %v", data.player.position, player_tile),
	)

	if data.minimap.texture.handle != engine.TEXTURE_NONE {
		engine.ui_separator_text(ctx, "Minimap")
		engine.ui_layout_row(ctx, {WORLD_MINIMAP_SIZE}, WORLD_MINIMAP_SIZE)
		engine.ui_image(ctx, data.minimap.texture, engine.texture_get_rect(data.minimap.texture))
	}

	hover_tile := engine.world_map_pixel_vec_to_tile(
		data.world_map,
		engine.mouse_get_world_position(&engine_state.camera),
	)
	hover_chunk := engine.world_map_tile_to_chunk(data.world_map, hover_tile)
	draw_label_size_to_text(ctx, fmt.tprintf("hover: tile %v chunk %v", hover_tile, hover_chunk))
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
			engine_state.camera.zoom,
			engine_state.camera.rotation,
		),
	)
	draw_label_size_to_text(ctx, "WASD / arrows move, LMB / Space fire")
	draw_label_size_to_text(ctx, "E toggles editor")
	draw_label_size_to_text(ctx, "RMB held: path preview and ray")
	if data.path_valid {
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("path: %s, %d tiles", data.path_found ? "found" : "none", len(data.path)),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("ray: %s", data.path_ray_hit ? "blocked" : "clear"),
		)
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Camera: Interactive") {
		engine_state.camera.mode = .Interactive
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Camera: Follow") {
		engine.camera_follow(&engine_state.camera, data.player.position, zoom = 2)
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "End Scene") {
		engine.scene_manager_switch_scene_delayed(&shared.scene_manager, Game_Scene_Id.End)
	}
}

@(private)
world_ui_editor :: proc(ctx: ^engine.UI_Context, data: ^World_Scene_Data) {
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

@(private)
world_panel_tab: int
@(private)
world_panel_tabs := []string{"World", "Editor"}

world_ui_draw :: proc(
	engine_state: ^engine.Engine_State,
	shared: ^Game_Data,
	data: ^World_Scene_Data,
) {
	ctx := &engine_state.ui.ctx
	screen := engine.ui_screen_size()
	panel_rect := engine.ui_anchor_rect(
		screen,
		{DEMO_PANEL_WIDTH, screen.y - DEMO_PANEL_MARGIN * 2},
		.Top_Left,
		DEMO_PANEL_MARGIN,
	)
	if engine.ui_window(ctx, "Robi2D World", panel_rect, {.NO_RESIZE, .NO_CLOSE, .RESPONSIVE}) {
		engine.ui_tab_bar(ctx, world_panel_tabs, &world_panel_tab)
		switch world_panel_tab {
		case 0:
			world_ui_world(ctx, engine_state, shared, data)
		case 1:
			world_ui_editor(ctx, data)
		}
	}
}
