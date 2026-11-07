package game

import "../../engine"
import "core:fmt"
import "core:reflect"

// example_shell_debug_draw draws the shared debug overlay. It reads the draw
// batch before adding its own widgets, so the draw call count reflects the
// scene.
example_shell_debug_draw :: proc(ctx: ^engine.UI_Context, data: ^Example_Data) {
	draw_state := engine.draw_get_state()
	frame_time := engine.engine_get_frame_time()
	fps := engine.engine_get_fps()
	current, has_scene := data.scene_manager.current_scene_id.?

	debug_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{360, 235},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Debug", debug_rect, {.RESPONSIVE}) {
		example_label := "none"
		if has_scene {
			if name, ok := reflect.enum_name_from_value(current); ok {
				example_label = name
			}
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Example: %s", example_label))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Frame: %.2f ms (%.0f fps)", frame_time * 1000, fps))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Batch draw calls: %d", draw_state.draw_count))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Batch vertices: %d", draw_state.vertex_count))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Entities: %d", data.debug_stats.entities))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Projectiles: %d", data.debug_stats.projectiles))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Particles: %d", data.debug_stats.particles))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Sprites: %d", data.debug_stats.sprites))
	}
}
