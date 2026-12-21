package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:time"

// Factory scene geometry and pacing.
FACTORY_CELL_SIZE :: 32
FACTORY_ORIGIN :: engine.Vec2{-256, -256}
// FACTORY_TICK_SECONDS runs one grid tick every six fixed steps.
FACTORY_TICK_SECONDS :: 6.0 / 60.0
// FACTORY_HUD_WIDTH is the right-hand panel width and the camera shift that
// keeps the grid clear of it.
FACTORY_HUD_WIDTH :: 360

// Factory_Scene_Data owns the grid, the placement cursor, and the last message.
Factory_Scene_Data :: struct {
	grid:       Factory_Grid,
	selected:   Factory_Building,
	direction:  Factory_Direction,
	message:    string,
	step_accum: f32,
	tick_ms:    f64,
	tick_count: int,
	log_timer:  f32,
	// cursor_row and cursor_col mark the cell under the gamepad cursor.
	cursor_row: int,
	cursor_col: int,
	nav:        Example_Gamepad_Nav,
}

factory_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Factory_Scene_Data)
	factory_grid_init_demo(&scene.grid)
	scene.selected = .Belt
	scene.direction = .East
	scene.message = "The demo line runs on its own. Place or rotate machines to build more."
	scene.cursor_row = 7
	scene.cursor_col = 7
}

factory_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Factory_Scene_Data)
	_factory_scene_update_camera(&engine_state.camera)

	input := &engine_state.input_manager
	if engine.keyboard_key_went_down(input, .Gameplay, .R) {
		_factory_scene_rotate_direction(scene)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N1) {
		scene.selected = .Miner
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N2) {
		scene.selected = .Belt
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N3) {
		scene.selected = .Assembler
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N4) {
		scene.selected = .Chest
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N5) {
		scene.selected = .None
	}

	_factory_scene_handle_gamepad(scene, input, engine_state.time.delta)

	mouse := engine.mouse_get_position()
	if !factory_scene_point_in_hud(mouse) {
		world := engine.mouse_get_world_position(&engine_state.camera)
		row, col, found := factory_scene_world_to_cell(world)
		if found {
			if engine.mouse_button_went_down(input, .Gameplay, .Left) {
				_factory_scene_place_at(scene, row, col)
			}
			if engine.mouse_button_went_down(input, .Gameplay, .Right) {
				_factory_scene_rotate_at(scene, row, col)
			}
		}
	}

	game_data.debug_stats.entities =
		factory_grid_building_count(&scene.grid, .Miner) +
		factory_grid_building_count(&scene.grid, .Assembler) +
		factory_grid_building_count(&scene.grid, .Chest)
	game_data.debug_stats.particles = factory_grid_item_count(&scene.grid)
	game_data.debug_stats.sprites = factory_grid_chest_total(&scene.grid)

	scene.log_timer += engine_state.time.delta
	if scene.log_timer >= 1 {
		scene.log_timer -= 1
		average_ms: f64
		if scene.tick_count > 0 {
			average_ms = scene.tick_ms / f64(scene.tick_count)
		}
		engine.logger_infof(
			"factory: ticks=%d items=%d chest=%d tick=%.3f ms",
			scene.grid.tick,
			factory_grid_item_count(&scene.grid),
			factory_grid_chest_total(&scene.grid),
			average_ms,
		)
		scene.tick_ms = 0
		scene.tick_count = 0
	}
}

factory_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Factory_Scene_Data)
	scene.step_accum += fixed_delta_time
	for scene.step_accum >= FACTORY_TICK_SECONDS {
		scene.step_accum -= FACTORY_TICK_SECONDS
		start := time.tick_now()
		factory_grid_tick(&scene.grid)
		elapsed := time.tick_diff(start, time.tick_now())
		scene.tick_ms += time.duration_seconds(elapsed) * 1000
		scene.tick_count += 1
	}
}

factory_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Factory_Scene_Data)
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	engine.shapes_draw_rectangle(
		{FACTORY_ORIGIN.x - 24, FACTORY_ORIGIN.y - 24, 560, 560},
		engine.COLOR_DARK_GRAY,
	)
	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			rect := factory_scene_cell_rect(row, col)
			color := (row + col) % 2 == 0 ? engine.COLOR_GRAY : engine.COLOR_DARK_GRAY
			engine.shapes_draw_rectangle(rect, color)
			factory_scene_draw_building(scene, row, col, rect)
		}
	}
	engine.shapes_draw_rectangle_outline(
		{
			FACTORY_ORIGIN.x,
			FACTORY_ORIGIN.y,
			FACTORY_SIZE * FACTORY_CELL_SIZE,
			FACTORY_SIZE * FACTORY_CELL_SIZE,
		},
		2,
		engine.COLOR_BLACK,
	)
	engine.shapes_draw_rectangle_outline(
		factory_scene_cell_rect(scene.cursor_row, scene.cursor_col),
		2,
		engine.COLOR_WHITE,
	)
	engine.camera_end()

	factory_scene_hud_draw(ctx, scene, game_data)
}

factory_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {}

factory_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Factory_Scene_Data{},
		scene_init = factory_scene_init,
		scene_fixed_update = factory_scene_fixed_update,
		scene_update = factory_scene_update,
		scene_draw = factory_scene_draw,
		scene_destroy = factory_scene_destroy,
	}
}

@(private)
_factory_scene_update_camera :: proc(camera: ^engine.Camera) {
	camera.mode = .Static
	camera.target = {f32(FACTORY_HUD_WIDTH) / 2, 0}
	camera.zoom = 1
}

@(private)
_factory_scene_place_at :: proc(scene: ^Factory_Scene_Data, row, col: int) {
	if !factory_grid_in_bounds(row, col) {
		return
	}
	if scene.selected == .None {
		_factory_scene_erase_at(scene, row, col)
		return
	}
	factory_grid_set(&scene.grid, row, col, scene.selected, scene.direction)
	scene.message = "Machine placed."
}

@(private)
_factory_scene_erase_at :: proc(scene: ^Factory_Scene_Data, row, col: int) {
	if !factory_grid_in_bounds(row, col) {
		return
	}
	factory_grid_clear_cell(&scene.grid, row, col)
	scene.message = "Cell cleared."
}

@(private)
_factory_scene_rotate_at :: proc(scene: ^Factory_Scene_Data, row, col: int) {
	if factory_grid_rotate(&scene.grid, row, col) {
		scene.message = "Machine rotated."
	} else {
		scene.message = "That cell does not turn."
	}
}

@(private)
_factory_scene_rotate_direction :: proc(scene: ^Factory_Scene_Data) {
	scene.direction = Factory_Direction((int(scene.direction) + 1) % 4)
}

@(private)
_factory_scene_cycle_selected :: proc(scene: ^Factory_Scene_Data, step: int) {
	count := int(Factory_Building.Chest) + 1
	value := (int(scene.selected) + step + count) % count
	scene.selected = Factory_Building(value)
}

@(private)
_factory_scene_handle_gamepad :: proc(
	scene: ^Factory_Scene_Data,
	input: ^engine.Input_Manager,
	delta_time: f32,
) {
	dx, dy := example_gamepad_nav_update(&scene.nav, input, delta_time)
	if dx != 0 || dy != 0 {
		scene.cursor_col = clamp(scene.cursor_col + int(dx), 0, FACTORY_SIZE - 1)
		scene.cursor_row = clamp(scene.cursor_row + int(dy), 0, FACTORY_SIZE - 1)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Down) {
		_factory_scene_place_at(scene, scene.cursor_row, scene.cursor_col)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Right) {
		_factory_scene_erase_at(scene, scene.cursor_row, scene.cursor_col)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Left) {
		_factory_scene_rotate_direction(scene)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Up) {
		_factory_scene_rotate_at(scene, scene.cursor_row, scene.cursor_col)
	}
	if example_gamepad_button_went_down(input, .Left_Shoulder) {
		_factory_scene_cycle_selected(scene, -1)
	}
	if example_gamepad_button_went_down(input, .Right_Shoulder) {
		_factory_scene_cycle_selected(scene, 1)
	}
}

// factory_scene_cell_rect returns the world rect for one grid cell.
factory_scene_cell_rect :: proc(row, col: int) -> engine.Rect {
	return {
		FACTORY_ORIGIN.x + f32(col) * FACTORY_CELL_SIZE,
		FACTORY_ORIGIN.y + f32(row) * FACTORY_CELL_SIZE,
		FACTORY_CELL_SIZE,
		FACTORY_CELL_SIZE,
	}
}

// factory_scene_world_to_cell converts a world point to a grid cell.
factory_scene_world_to_cell :: proc(position: engine.Vec2) -> (row: int, col: int, found: bool) {
	col = int((position.x - FACTORY_ORIGIN.x) / FACTORY_CELL_SIZE)
	row = int((position.y - FACTORY_ORIGIN.y) / FACTORY_CELL_SIZE)
	found = factory_grid_in_bounds(row, col)
	return row, col, found
}

// factory_scene_point_in_hud reports whether a logical mouse point is over the
// right-hand panel. A click there must not place a building.
@(private)
factory_scene_point_in_hud :: proc(point: engine.Vec2) -> bool {
	rect := factory_scene_hud_rect()
	return(
		point.x >= f32(rect.x) &&
		point.x < f32(rect.x + rect.w) &&
		point.y >= f32(rect.y) &&
		point.y < f32(rect.y + rect.h) \
	)
}

@(private)
factory_scene_hud_rect :: proc() -> engine.UI_Rect {
	return engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{FACTORY_HUD_WIDTH, 540},
		.Top_Right,
		EXAMPLE_PANEL_MARGIN,
	)
}

// factory_scene_draw_building draws one cell's machine, direction, and item.
@(private)
factory_scene_draw_building :: proc(scene: ^Factory_Scene_Data, row, col: int, rect: engine.Rect) {
	cell := scene.grid.cells[row][col]
	inset := engine.Rect{rect.x + 3, rect.y + 3, rect.w - 6, rect.h - 6}
	switch cell.building {
	case .None:
	case .Miner:
		engine.shapes_draw_rectangle(inset, engine.COLOR_YELLOW)
		factory_scene_draw_direction(rect, cell.direction, engine.COLOR_DARK_BROWN)
	case .Belt:
		engine.shapes_draw_rectangle(inset, engine.COLOR_LIGHT_GRAY)
		factory_scene_draw_direction(rect, cell.direction, engine.COLOR_BLACK)
	case .Assembler:
		engine.shapes_draw_rectangle(inset, engine.COLOR_LIGHT_BLUE)
		engine.shapes_draw_rectangle_outline(inset, 2, engine.COLOR_BLUE)
		factory_scene_draw_direction(rect, cell.direction, engine.COLOR_DARK_BLUE)
		for index in 0 ..< cell.input_count {
			engine.shapes_draw_rectangle(
				{rect.x + 5 + f32(index) * 6, rect.y + 4, 4, 4},
				engine.COLOR_ORANGE,
			)
		}
		for index in 0 ..< min(cell.output_count, 4) {
			engine.shapes_draw_rectangle(
				{rect.x + 5 + f32(index) * 6, rect.y + rect.h - 8, 4, 4},
				engine.COLOR_CYAN,
			)
		}
	case .Chest:
		engine.shapes_draw_rectangle(inset, engine.COLOR_GREEN)
		engine.shapes_draw_line(
			{rect.x + 4, rect.y + 11},
			{rect.x + rect.w - 4, rect.y + 11},
			2,
			engine.COLOR_DARK_GREEN,
		)
		factory_scene_draw_chest_pips(rect, cell)

	}
	if cell.item == .Ore {
		engine.shapes_draw_circle(engine.rect_middle_point(rect), 5, engine.COLOR_ORANGE, 10)
	} else if cell.item == .Plate {
		engine.shapes_draw_circle(engine.rect_middle_point(rect), 5, engine.COLOR_CYAN, 10)
	}
}

@(private)
factory_scene_draw_direction :: proc(
	rect: engine.Rect,
	direction: Factory_Direction,
	color: engine.Color,
) {
	center := engine.rect_middle_point(rect)
	tip: engine.Vec2
	switch direction {
	case .North:
		tip = {center.x, rect.y + 3}
	case .East:
		tip = {rect.x + rect.w - 3, center.y}
	case .South:
		tip = {center.x, rect.y + rect.h - 3}
	case .West:
		tip = {rect.x + 3, center.y}
	}
	engine.shapes_draw_line(center, tip, 2, color)
	engine.shapes_draw_circle(tip, 2, color, 6)
}

@(private)
factory_scene_draw_chest_pips :: proc(rect: engine.Rect, cell: Factory_Cell) {
	total := min(cell.ore_count + cell.plate_count, 8)
	for index in 0 ..< total {
		color := engine.COLOR_ORANGE
		if index >= cell.ore_count {
			color = engine.COLOR_CYAN
		}
		engine.shapes_draw_rectangle(
			{rect.x + 4 + f32(index) * 3, rect.y + rect.h - 7, 2, 4},
			color,
		)
	}
}

// factory_scene_hud_draw draws the build palette, controls, and save buttons.
@(private)
factory_scene_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Factory_Scene_Data,
	game_data: ^Example_Data,
) {
	rect := factory_scene_hud_rect()
	if engine.ui_hud_window(ctx, "Factory", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Tick %d   Items %d   Chest %d",
				scene.grid.tick,
				factory_grid_item_count(&scene.grid),
				factory_grid_chest_total(&scene.grid),
			),
		)

		engine.ui_begin_groupbox(ctx, "Build")
		factory_scene_build_button(ctx, scene, .Miner, "1  Miner")
		factory_scene_build_button(ctx, scene, .Belt, "2  Belt")
		factory_scene_build_button(ctx, scene, .Assembler, "3  Assembler")
		factory_scene_build_button(ctx, scene, .Chest, "4  Chest")
		factory_scene_build_button(ctx, scene, .None, "5  Erase")
		engine.ui_end_groupbox(ctx)

		engine.ui_begin_groupbox(ctx, "Placement")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Direction: %v", scene.direction))
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Rotate (R)") {
			_factory_scene_rotate_direction(scene)
		}
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Left click places. Right click turns a cell.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Pad: D-pad moves cursor. A place, B erase, X direction, Y turn.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "LB/RB pick the building.")
		engine.ui_end_groupbox(ctx)

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Save grid") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			if engine.save_error_ok(factory_grid_save(&scene.grid)) {
				scene.message = "Grid saved."
			} else {
				scene.message = "Could not save the grid."
			}
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Load grid") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			_, load_error := factory_grid_load(&scene.grid)
			if engine.save_error_ok(load_error) {
				scene.message = "Grid loaded."
			} else if load_error.kind == .Not_Found {
				scene.message = "No saved grid yet."
			} else {
				scene.message = "Could not load the grid."
			}
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset to demo") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			factory_grid_init_demo(&scene.grid)
			scene.message = "Demo line restored."
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Clear grid") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			factory_grid_init(&scene.grid)
			scene.message = "Grid cleared."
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

@(private)
factory_scene_build_button :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Factory_Scene_Data,
	building: Factory_Building,
	label: string,
) {
	engine.ui_layout_row(ctx, {-1})
	selected := scene.selected == building
	text := selected ? fmt.tprintf("> %s", label) : label
	if .SUBMIT in engine.ui_button(ctx, text) {
		scene.selected = building
	}
}
