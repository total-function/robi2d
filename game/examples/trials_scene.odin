package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// Trials_Scene_Data owns the physics world.
Trials_Scene_Data :: struct {
	world: Trials_World,
}

trials_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Trials_Scene_Data)
	trials_world_init(&scene.world, allocator)
}

trials_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Trials_Scene_Data)
	screen := engine.screen_get_size()
	engine_state.camera.target = {640, 360}
	engine_state.camera.zoom = clamp(min(screen.x / 1280, screen.y / 720), 0.25, 4)
	if engine.keyboard_key_went_down(&engine_state.input_manager, .Gameplay, .R) {
		trials_world_reset(&scene.world)
	}
	game_data.debug_stats.entities = 1
}

trials_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Trials_Scene_Data)
	input := &engine_state.input_manager
	move: f32
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		move -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		move += 1
	}
	trials_world_step(&scene.world, fixed_delta_time, move)
}

trials_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Trials_Scene_Data)
	world := &scene.world
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	for x in 0 ..< TRIALS_MAP_WIDTH {
		for y in 0 ..< TRIALS_MAP_HEIGHT {
			tile, found := engine.world_map_get(&world.level.tiles, {x, y})
			if !found || !trials_level_is_solid(tile) {
				continue
			}
			color := engine.COLOR_GRAY
			engine.shapes_draw_rectangle(
				{
					f32(x) * TRIALS_TILE_SIZE,
					f32(y) * TRIALS_TILE_SIZE,
					TRIALS_TILE_SIZE,
					TRIALS_TILE_SIZE,
				},
				color,
			)
		}
	}

	finish_top := f32(TRIALS_GROUND_ROW) * TRIALS_TILE_SIZE - 220
	engine.shapes_draw_line(
		{f32(TRIALS_FINISH_X), finish_top},
		{f32(TRIALS_FINISH_X), f32(TRIALS_GROUND_ROW) * TRIALS_TILE_SIZE},
		4,
		engine.COLOR_GREEN,
	)
	engine.shapes_draw_rectangle({f32(TRIALS_FINISH_X), finish_top, 40, 26}, engine.COLOR_GREEN)

	body, body_found := engine.xpbd_solver_get_body(&world.solver, world.blob)
	if body_found {
		points := make([]engine.Vec2, body.particle_count, context.temp_allocator)
		for index in 0 ..< body.particle_count {
			points[index] = world.solver.particles[body.particle_start + index].position
		}
		engine.shapes_draw_polygon(points, {90, 150, 210, 200})
		engine.shapes_draw_polygon_outline(points, 2, engine.COLOR_LIGHT_BLUE)
	}
	engine.camera_end()

	center := trials_world_center(world)
	hud_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{400, 160},
		.Top_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Trials physics", hud_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Time: %.2f s", world.timer))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			world.finished ? "Finished. Press R to run again." : "Reach the green flag.",
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"X %.0f / %d   Contacts %d",
				center.x,
				TRIALS_FINISH_X,
				trials_world_contacts(world),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "A/D or arrows push the blob. R resets.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset") {
			trials_world_reset(world)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}

trials_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Trials_Scene_Data)
	trials_world_destroy(&scene.world)
}

trials_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Trials_Scene_Data{},
		scene_init = trials_scene_init,
		scene_update = trials_scene_update,
		scene_fixed_update = trials_scene_fixed_update,
		scene_draw = trials_scene_draw,
		scene_destroy = trials_scene_destroy,
	}
}
