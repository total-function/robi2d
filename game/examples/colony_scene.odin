package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:strings"
import "core:time"

// COLONY_HUD_WIDTH is the right-hand panel width. The camera shifts left by
// half of it so the map stays clear of the panel.
COLONY_HUD_WIDTH :: 380
COLONY_GRASS_A :: engine.Color{62, 112, 66, 255}
COLONY_GRASS_B :: engine.Color{54, 102, 60, 255}
COLONY_FIELD_COLOR :: engine.Color{176, 148, 72, 255}
COLONY_STOCKPILE_COLOR :: engine.Color{126, 126, 134, 255}
COLONY_BUILD_COLOR :: engine.Color{148, 104, 64, 255}
COLONY_BED_COLOR :: engine.Color{82, 118, 170, 255}
COLONY_HUT_COLOR :: engine.Color{184, 118, 62, 255}
COLONY_RAID_COLOR :: engine.Color{224, 78, 72, 255}

// Colony_Gamepad_Action is the colony command bound to one gamepad press.
Colony_Gamepad_Action :: enum {
	None,
	Reset,
	Save,
	Load,
}

// Colony_Scene_Data owns the colony world and the HUD message. last_jobs holds
// the previous job of each colonist, so the log can name every job change.
Colony_Scene_Data :: struct {
	world:      Colony_World,
	message:    string,
	step_ms:    f64,
	step_count: int,
	log_timer:  f32,
	last_jobs:  [COLONY_COLONIST_COUNT]Colony_Job,
}

colony_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Colony_Scene_Data)
	colony_world_init(&scene.world)
	scene.message = "Colonists pick jobs on their own. A raid comes near night."
}

colony_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Colony_Scene_Data)
	camera := &engine_state.camera
	screen := engine.screen_get_size()
	camera.mode = .Static
	camera.zoom = clamp(
		min(
			(screen.x - COLONY_HUD_WIDTH) / f32(COLONY_WORLD_WIDTH + 80),
			(screen.y - 80) / f32(COLONY_WORLD_HEIGHT + 40),
		),
		0.3,
		2,
	)
	camera.target = {
		f32(COLONY_WORLD_WIDTH) / 2 + (COLONY_HUD_WIDTH / 2) / camera.zoom,
		f32(COLONY_WORLD_HEIGHT) / 2,
	}

	_colony_scene_handle_input(scene, game_data, &engine_state.input_manager)

	for index in 0 ..< COLONY_COLONIST_COUNT {
		colonist := &scene.world.colonists[index]
		if colonist.job == scene.last_jobs[index] {
			continue
		}
		engine.logger_infof(
			"colony: %s %v -> %v",
			colony_colonist_name(colonist.name),
			scene.last_jobs[index],
			colonist.job,
		)
		scene.last_jobs[index] = colonist.job
	}

	game_data.debug_stats.entities = colony_alive_count(&scene.world)
	game_data.debug_stats.particles = scene.world.loose_wood
	game_data.debug_stats.sprites = scene.world.food

	scene.log_timer += engine_state.time.delta
	if scene.log_timer >= 1 {
		scene.log_timer -= 1
		average_ms: f64
		if scene.step_count > 0 {
			average_ms = scene.step_ms / f64(scene.step_count)
		}
		builder := strings.builder_make(context.temp_allocator)
		defer strings.builder_destroy(&builder)
		for index in 0 ..< COLONY_COLONIST_COUNT {
			colonist := scene.world.colonists[index]
			if index > 0 {
				strings.write_byte(&builder, ' ')
			}
			fmt.sbprintf(&builder, "%s:%v", colony_colonist_name(colonist.name), colonist.job)
		}
		engine.logger_infof(
			"colony: day=%d food=%d wood=%d step=%.3f ms | %s",
			scene.world.day,
			scene.world.food,
			scene.world.wood,
			average_ms,
			strings.to_string(builder),
		)
		scene.step_ms = 0
		scene.step_count = 0
	}
}

colony_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Colony_Scene_Data)
	start := time.tick_now()
	colony_world_step(&scene.world, fixed_delta_time)
	elapsed := time.tick_diff(start, time.tick_now())
	scene.step_ms += time.duration_seconds(elapsed) * 1000
	scene.step_count += 1
}

colony_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Colony_Scene_Data)
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	colony_scene_draw_map(&scene.world)
	colony_scene_draw_colonists(&scene.world)
	colony_scene_draw_raid(&scene.world)
	engine.camera_end()

	colony_scene_hud_draw(ctx, scene, game_data)
}

colony_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {}

colony_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Colony_Scene_Data{},
		scene_init = colony_scene_init,
		scene_fixed_update = colony_scene_fixed_update,
		scene_update = colony_scene_update,
		scene_draw = colony_scene_draw,
		scene_destroy = colony_scene_destroy,
	}
}

@(private)
_colony_scene_reset :: proc(scene: ^Colony_Scene_Data) {
	colony_reset(&scene.world)
	scene.last_jobs = {}
	scene.message = "Colony reset."
}

@(private)
_colony_scene_save :: proc(scene: ^Colony_Scene_Data, game_data: ^Example_Data) {
	example_play_sfx(game_data, game_data.assets.click, 0.5)
	if engine.save_error_ok(colony_world_save(&scene.world)) {
		scene.message = "Colony saved."
	} else {
		scene.message = "Could not save the colony."
	}
}

@(private)
_colony_scene_load :: proc(scene: ^Colony_Scene_Data, game_data: ^Example_Data) {
	example_play_sfx(game_data, game_data.assets.click, 0.5)
	_, load_error := colony_world_load(&scene.world)
	if engine.save_error_ok(load_error) {
		scene.message = "Colony loaded."
	} else if load_error.kind == .Not_Found {
		scene.message = "No saved colony yet."
	} else {
		scene.message = "Could not load the colony."
	}
}

@(private)
_colony_scene_gamepad_action :: proc(input: ^engine.Input_Manager) -> Colony_Gamepad_Action {
	if example_gamepad_button_went_down(input, .Left_Shoulder) {
		return .Reset
	}
	if example_gamepad_button_went_down(input, .Right_Face_Left) {
		return .Save
	}
	if example_gamepad_button_went_down(input, .Right_Face_Right) {
		return .Load
	}
	return .None
}

@(private)
_colony_scene_handle_input :: proc(
	scene: ^Colony_Scene_Data,
	game_data: ^Example_Data,
	input: ^engine.Input_Manager,
) {
	if engine.keyboard_key_went_down(input, .Gameplay, .R) {
		_colony_scene_reset(scene)
	}
	switch _colony_scene_gamepad_action(input) {
	case .None:
	case .Reset:
		_colony_scene_reset(scene)
	case .Save:
		_colony_scene_save(scene, game_data)
	case .Load:
		_colony_scene_load(scene, game_data)
	}
}

// colony_scene_cell_rect returns the world rect for one map tile.
@(private)
colony_scene_cell_rect :: proc(col, row: int) -> engine.Rect {
	return {
		f32(col) * COLONY_TILE_SIZE,
		f32(row) * COLONY_TILE_SIZE,
		COLONY_TILE_SIZE,
		COLONY_TILE_SIZE,
	}
}

// colony_tile_color returns the fill color for one map tile.
@(private)
colony_tile_color :: proc(tile: Colony_Tile, col, row: int) -> engine.Color {
	switch tile {
	case .Grass:
		return (col + row) % 2 == 0 ? COLONY_GRASS_A : COLONY_GRASS_B
	case .Field:
		return COLONY_FIELD_COLOR
	case .Stockpile:
		return COLONY_STOCKPILE_COLOR
	case .Build_Site:
		return COLONY_BUILD_COLOR
	case .Bed:
		return COLONY_BED_COLOR
	case .Hut:
		return COLONY_HUT_COLOR
	}
	return COLONY_GRASS_A
}

// colony_scene_draw_map draws every tile, the wood pile, and the build bar.
@(private)
colony_scene_draw_map :: proc(world: ^Colony_World) {
	engine.shapes_draw_rectangle(
		{-16, -16, f32(COLONY_WORLD_WIDTH) + 32, f32(COLONY_WORLD_HEIGHT) + 32},
		engine.COLOR_DARK_GRAY,
	)
	for row in 0 ..< COLONY_MAP_HEIGHT {
		for col in 0 ..< COLONY_MAP_WIDTH {
			rect := colony_scene_cell_rect(col, row)
			engine.shapes_draw_rectangle(rect, colony_tile_color(world.tiles[row][col], col, row))
			engine.shapes_draw_rectangle_outline(rect, 1, engine.Color{0, 0, 0, 30})
		}
	}

	if world.loose_wood > 0 {
		wood_rect := colony_scene_cell_rect(20, 7)
		for index in 0 ..< min(world.loose_wood, 4) {
			engine.shapes_draw_rectangle(
				{wood_rect.x + 4, wood_rect.y + 8 + f32(index) * 4, 20, 3},
				engine.COLOR_BROWN,
			)
		}
	}

	build_rect := colony_scene_cell_rect(14, 7)
	if !world.build_complete {
		engine.shapes_draw_rectangle_outline(build_rect, 2, engine.COLOR_YELLOW)
		fraction := f32(world.build_progress) / f32(COLONY_BUILD_REQUIRED)
		engine.shapes_draw_rectangle(
			{build_rect.x + 3, build_rect.y + build_rect.h - 7, (build_rect.w - 6) * fraction, 4},
			engine.COLOR_ORANGE,
		)
	}
	engine.shapes_draw_rectangle_outline(
		{0, 0, f32(COLONY_WORLD_WIDTH), f32(COLONY_WORLD_HEIGHT)},
		2,
		engine.COLOR_BLACK,
	)
}

// colony_job_color returns the marker color for one job.
@(private)
colony_job_color :: proc(job: Colony_Job) -> engine.Color {
	switch job {
	case .Idle:
		return engine.COLOR_LIGHT_GRAY
	case .Haul:
		return engine.COLOR_YELLOW
	case .Build:
		return engine.COLOR_ORANGE
	case .Farm:
		return engine.COLOR_LIGHT_GREEN
	case .Rest:
		return engine.COLOR_LIGHT_BLUE
	}
	return engine.COLOR_LIGHT_GRAY
}

// colony_scene_draw_colonists draws one body, three need bars, and a job
// marker for each colonist.
@(private)
colony_scene_draw_colonists :: proc(world: ^Colony_World) {
	for index in 0 ..< COLONY_COLONIST_COUNT {
		colonist := world.colonists[index]
		if !colonist.alive {
			continue
		}
		color := colony_job_color(colonist.job)
		engine.shapes_draw_circle(colonist.position, 9, color, 12)
		engine.shapes_draw_circle_outline(colonist.position, 9, 2, engine.COLOR_BLACK, 12)

		bar_x := colonist.position.x - 12
		bar_y := colonist.position.y - 20
		colony_scene_draw_need_bar(bar_x, bar_y, colonist.food, engine.COLOR_GREEN)
		colony_scene_draw_need_bar(bar_x + 9, bar_y, colonist.rest, engine.COLOR_LIGHT_BLUE)
		colony_scene_draw_need_bar(bar_x + 18, bar_y, colonist.mood, engine.COLOR_YELLOW)

		engine.shapes_draw_rectangle(
			{colonist.position.x + 9, colonist.position.y - 4, 5, 8},
			colony_job_color(colonist.job),
		)
	}
}

// colony_scene_draw_need_bar draws one short need bar from 0 to 1.
@(private)
colony_scene_draw_need_bar :: proc(x, y: f32, value: f32, color: engine.Color) {
	engine.shapes_draw_rectangle({x, y, 7, 3}, engine.COLOR_BLACK)
	engine.shapes_draw_rectangle({x, y, 7 * clamp(value, 0, 1), 3}, color)
}

// colony_scene_draw_raid draws the raider while it moves to the stockpile.
@(private)
colony_scene_draw_raid :: proc(world: ^Colony_World) {
	if !world.raid_active {
		return
	}
	engine.shapes_draw_circle(world.raid_position, 10, COLONY_RAID_COLOR, 12)
	engine.shapes_draw_circle_outline(world.raid_position, 10, 2, engine.COLOR_BLACK, 12)
	engine.shapes_draw_rectangle(
		{world.raid_position.x - 8, world.raid_position.y - 18, 16, 3},
		engine.COLOR_DARK_RED,
	)
}

@(private)
colony_scene_hud_rect :: proc() -> engine.UI_Rect {
	return engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{COLONY_HUD_WIDTH, 600},
		.Top_Right,
		EXAMPLE_PANEL_MARGIN,
	)
}

// colony_scene_hud_draw draws the clock, stores, job counts, needs, and save
// controls.
@(private)
colony_scene_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Colony_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	rect := colony_scene_hud_rect()
	if engine.ui_hud_window(ctx, "Colony sim", rect, {.RESPONSIVE}) {
		phase := colony_is_night(world) ? "Night" : "Day"
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Day %d   %s   %s",
				world.day,
				phase,
				world.raid_done ? "raid over" : world.raid_active ? "raid!" : "calm",
			),
		)
		engine.ui_layout_row(ctx, {-1}, 10)
		engine.ui_progressbar(ctx, world.day_time, 1, fmt.tprintf("%.0f%%", world.day_time * 100))

		engine.ui_begin_groupbox(ctx, "Stores")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Food %d   Wood %d   Loose wood %d",
				world.food,
				world.wood,
				world.loose_wood,
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Build %d / %d   %s",
				world.build_progress,
				COLONY_BUILD_REQUIRED,
				world.build_complete ? "done" : "in progress",
			),
		)
		engine.ui_end_groupbox(ctx)

		engine.ui_begin_groupbox(ctx, "Jobs")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Haul %d   Build %d   Farm %d   Rest %d",
				colony_job_count(world, .Haul),
				colony_job_count(world, .Build),
				colony_job_count(world, .Farm),
				colony_job_count(world, .Rest),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Finished: haul %d, build %d, farm %d, rest %d",
				world.completed_haul,
				world.completed_build,
				world.completed_farm,
				world.completed_rest,
			),
		)
		engine.ui_end_groupbox(ctx)

		engine.ui_begin_groupbox(ctx, "Colonists")
		for index in 0 ..< COLONY_COLONIST_COUNT {
			colonist := world.colonists[index]
			if !colonist.alive {
				continue
			}
			engine.ui_layout_row(ctx, {-1})
			engine.ui_label(
				ctx,
				fmt.tprintf(
					"%s %v food %.0f%% rest %.0f%% mood %.0f%%",
					colony_colonist_name(colonist.name),
					colonist.job,
					colonist.food * 100,
					colonist.rest * 100,
					colonist.mood * 100,
				),
			)
		}
		engine.ui_end_groupbox(ctx)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Pad: LB reset, X save, B load.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Save colony") {
			_colony_scene_save(scene, game_data)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Load colony") {
			_colony_scene_load(scene, game_data)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset (R)") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			_colony_scene_reset(scene)
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, scene.message)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}
