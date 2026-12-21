package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// AC_CELL_SIZE is one board cell in world pixels.
AC_CELL_SIZE :: 48
// AC_BOARD_ORIGIN is the world position of the top-left board cell.
AC_BOARD_ORIGIN :: engine.Vec2{-420, -240}

// Auto_Chess_Scene_Data owns the rules, the board cursor, and the last UI
// message.
Auto_Chess_Scene_Data :: struct {
	rules:      Auto_Chess_Rules,
	cursor_row: int,
	cursor_col: int,
	nav:        Example_Gamepad_Nav,
	message:    string,
}

auto_chess_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Auto_Chess_Scene_Data)
	ac_rules_init(&scene.rules, example_play_seed(1234))
	scene.cursor_row = 5
	scene.cursor_col = 3
	scene.nav = {}
	scene.message = "Buy units, place them on your half, then start the battle."
}

auto_chess_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Auto_Chess_Scene_Data)
	rules := &scene.rules
	camera := &engine_state.camera
	input := &engine_state.input_manager

	camera.mode = .Static
	camera.target = {0, 0}
	camera.zoom = 1

	if rules.phase == .Buy {
		dx, dy := example_gamepad_nav_update(&scene.nav, input, engine_state.time.delta)
		_auto_chess_scene_move_cursor(scene, int(dx), int(dy))
	} else {
		scene.nav = {}
	}

	if example_gamepad_button_went_down(input, .Right_Face_Down) {
		switch rules.phase {
		case .Buy:
			_auto_chess_scene_place_cursor(scene)
		case .Result:
			_auto_chess_scene_new_round(scene)
		case .Battle:
		}
	}
	if rules.phase == .Buy {
		if example_gamepad_button_went_down(input, .Right_Face_Right) {
			_auto_chess_scene_clear_bench(scene)
		}
		if example_gamepad_button_went_down(input, .Right_Face_Left) {
			_auto_chess_scene_buy_offer(scene)
		}
		if example_gamepad_button_went_down(input, .Right_Face_Up) {
			_auto_chess_scene_reroll(scene)
		}
		if example_gamepad_button_went_down(input, .Left_Shoulder) ||
		   example_gamepad_button_went_down(input, .Left_Trigger) {
			_auto_chess_scene_cycle_bench(scene, -1)
		}
		if example_gamepad_button_went_down(input, .Right_Trigger) {
			_auto_chess_scene_cycle_bench(scene, 1)
		}
	}
	if example_gamepad_button_went_down(input, .Right_Shoulder) {
		switch rules.phase {
		case .Buy:
			_auto_chess_scene_start_battle(scene)
		case .Result:
			_auto_chess_scene_new_round(scene)
		case .Battle:
		}
	}

	if rules.phase == .Buy &&
	   rules.selected_bench >= 0 &&
	   engine.mouse_button_went_down(&engine_state.input_manager, .Gameplay, .Left) {
		world_position := engine.mouse_get_world_position(&engine_state.camera)
		row, col, found := ac_world_to_cell(world_position)
		if found {
			_auto_chess_scene_place_at(scene, row, col)
		}
	}

	ac_rules_step(rules, engine_state.time.delta)

	game_data.debug_stats.entities =
		ac_rules_alive_count(rules, .Player) + ac_rules_alive_count(rules, .Enemy)
}

auto_chess_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Auto_Chess_Scene_Data)
	rules := &scene.rules
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	for row in 0 ..< AC_BOARD_SIZE {
		for col in 0 ..< AC_BOARD_SIZE {
			rect := ac_cell_rect(row, col)
			color := (row + col) % 2 == 0 ? engine.COLOR_DARK_GRAY : engine.COLOR_GRAY
			engine.shapes_draw_rectangle(rect, color)
			if row >= AC_BOARD_SIZE / 2 {
				engine.shapes_draw_rectangle(rect, {70, 130, 200, 24})
			}
			engine.shapes_draw_rectangle_outline(rect, 1, engine.COLOR_BLACK)
		}
	}

	for unit in rules.units[:rules.unit_count] {
		if !unit.alive {
			continue
		}
		center := ac_cell_center(unit.row, unit.col)
		radius: f32 = AC_CELL_SIZE * 0.32
		color := unit.side == .Player ? engine.COLOR_LIGHT_BLUE : engine.COLOR_RED
		engine.shapes_draw_circle(center, radius, color, 10)
		width: f32 = AC_CELL_SIZE * 0.7
		hp_fraction := f32(unit.hp) / f32(unit.max_hp)
		bar_rect := engine.Rect {
			center.x - width / 2,
			center.y - radius - 8,
			width * hp_fraction,
			4,
		}
		engine.shapes_draw_rectangle(bar_rect, engine.COLOR_GREEN)
	}
	if rules.phase == .Buy {
		engine.shapes_draw_rectangle_outline(
			ac_cell_rect(scene.cursor_row, scene.cursor_col),
			3,
			engine.COLOR_YELLOW,
		)
	}
	engine.camera_end()

	auto_chess_hud_draw(ctx, rules, scene, game_data)
}

auto_chess_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {}

auto_chess_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Auto_Chess_Scene_Data{},
		scene_init = auto_chess_scene_init,
		scene_update = auto_chess_scene_update,
		scene_draw = auto_chess_scene_draw,
		scene_destroy = auto_chess_scene_destroy,
	}
}

// ac_cell_rect returns the world rect for one board cell.
ac_cell_rect :: proc(row, col: int) -> engine.Rect {
	return {
		AC_BOARD_ORIGIN.x + f32(col) * AC_CELL_SIZE,
		AC_BOARD_ORIGIN.y + f32(row) * AC_CELL_SIZE,
		AC_CELL_SIZE,
		AC_CELL_SIZE,
	}
}

// ac_cell_center returns the world center of one board cell.
ac_cell_center :: proc(row, col: int) -> engine.Vec2 {
	return {
		AC_BOARD_ORIGIN.x + (f32(col) + 0.5) * AC_CELL_SIZE,
		AC_BOARD_ORIGIN.y + (f32(row) + 0.5) * AC_CELL_SIZE,
	}
}

// ac_world_to_cell converts a world point to a board cell.
ac_world_to_cell :: proc(position: engine.Vec2) -> (row, col: int, found: bool) {
	col = int((position.x - AC_BOARD_ORIGIN.x) / AC_CELL_SIZE)
	row = int((position.y - AC_BOARD_ORIGIN.y) / AC_CELL_SIZE)
	found = row >= 0 && row < AC_BOARD_SIZE && col >= 0 && col < AC_BOARD_SIZE
	return
}

// _auto_chess_scene_move_cursor moves the board cursor by one step and clamps
// it to the board.
@(private)
_auto_chess_scene_move_cursor :: proc(scene: ^Auto_Chess_Scene_Data, dx, dy: int) {
	if dx == 0 && dy == 0 {
		return
	}
	scene.cursor_col = clamp(scene.cursor_col + dx, 0, AC_BOARD_SIZE - 1)
	scene.cursor_row = clamp(scene.cursor_row + dy, 0, AC_BOARD_SIZE - 1)
}

// _auto_chess_scene_place_at places a bench unit on a cell and sets the result
// message used by mouse and gamepad placement.
@(private)
_auto_chess_scene_place_at :: proc(scene: ^Auto_Chess_Scene_Data, row, col: int) {
	switch ac_rules_place(&scene.rules, row, col) {
	case .Ok:
		scene.message = "Unit placed."
	case .No_Selection:
		scene.message = "Pick a bench unit first."
	case .Bench_Empty:
		scene.message = "The bench is empty."
	case .Bad_Cell:
		scene.message = "Place units on your bottom half."
	case .Occupied:
		scene.message = "That cell is taken."
	}
}

// _auto_chess_scene_place_cursor uses gamepad A. It selects the first bench
// unit when none is selected, otherwise it places the selected unit at the
// board cursor.
@(private)
_auto_chess_scene_place_cursor :: proc(scene: ^Auto_Chess_Scene_Data) {
	rules := &scene.rules
	if rules.selected_bench < 0 {
		if rules.bench_count > 0 {
			rules.selected_bench = 0
			scene.message = "Bench unit selected. Press A on your bottom half."
		} else {
			_auto_chess_scene_place_at(scene, scene.cursor_row, scene.cursor_col)
		}
		return
	}
	_auto_chess_scene_place_at(scene, scene.cursor_row, scene.cursor_col)
}

// _auto_chess_scene_clear_bench clears the bench selection for gamepad B.
@(private)
_auto_chess_scene_clear_bench :: proc(scene: ^Auto_Chess_Scene_Data) {
	scene.rules.selected_bench = -1
	scene.message = "Bench selection cleared."
}

// _auto_chess_scene_buy_offer buys the first unsold shop offer for gamepad X.
@(private)
_auto_chess_scene_buy_offer :: proc(scene: ^Auto_Chess_Scene_Data) {
	rules := &scene.rules
	for index in 0 ..< len(rules.shop) {
		if rules.shop_sold[index] {
			continue
		}
		if ac_rules_buy(rules, index) {
			scene.message = "Unit bought. Pick it on the bench, then a cell."
		} else {
			scene.message = "Not enough gold, or the bench is full."
		}
		return
	}
	scene.message = "The shop is sold out. Reroll to get more offers."
}

// _auto_chess_scene_reroll rerolls the shop for gamepad Y and the HUD button.
@(private)
_auto_chess_scene_reroll :: proc(scene: ^Auto_Chess_Scene_Data) {
	if ac_rules_reroll(&scene.rules) {
		scene.message = "Shop rerolled."
	} else {
		scene.message = "Not enough gold to reroll."
	}
}

// _auto_chess_scene_cycle_bench selects the previous or next bench unit. The
// selection wraps around the bench.
@(private)
_auto_chess_scene_cycle_bench :: proc(scene: ^Auto_Chess_Scene_Data, step: int) {
	rules := &scene.rules
	if rules.bench_count <= 0 {
		return
	}
	if rules.selected_bench < 0 || rules.selected_bench >= rules.bench_count {
		rules.selected_bench = step < 0 ? rules.bench_count - 1 : 0
	} else {
		next := (rules.selected_bench + step) % rules.bench_count
		if next < 0 {
			next += rules.bench_count
		}
		rules.selected_bench = next
	}
	scene.message = "Bench unit selected. Press A on your bottom half."
}

// _auto_chess_scene_start_battle validates and starts the battle for the HUD
// button and gamepad shoulder.
@(private)
_auto_chess_scene_start_battle :: proc(scene: ^Auto_Chess_Scene_Data) {
	rules := &scene.rules
	if ac_rules_alive_count(rules, .Player) == 0 {
		scene.message = "Place at least one unit first."
		return
	}
	ac_rules_start_battle(rules)
	scene.message = "Battle running."
}

// _auto_chess_scene_new_round starts the next seeded buy phase.
@(private)
_auto_chess_scene_new_round :: proc(scene: ^Auto_Chess_Scene_Data) {
	ac_rules_init(&scene.rules, scene.rules.seed + 1)
	scene.nav = {}
	scene.message = "New round. Buy and place units."
}

// auto_chess_hud_draw draws the shop, bench, and battle controls.
@(private)
auto_chess_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	rules: ^Auto_Chess_Rules,
	scene: ^Auto_Chess_Scene_Data,
	game_data: ^Example_Data,
) {
	hud_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{450, 430},
		.Top_Right,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Auto chess", hud_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Gold: %d   Phase: %v", rules.gold, rules.phase))

		engine.ui_begin_groupbox(ctx, "Shop")
		for kind, index in rules.shop {
			engine.ui_layout_row(ctx, {-1})
			if rules.shop_sold[index] {
				engine.ui_label(ctx, fmt.tprintf("%v: sold", kind))
			} else if .SUBMIT in
			   engine.ui_button(ctx, fmt.tprintf("Buy %v (%dg)", kind, ac_unit_cost(kind))) {
				if ac_rules_buy(rules, index) {
					scene.message = "Unit bought. Pick it on the bench, then a cell."
				} else {
					scene.message = "Not enough gold, or the bench is full."
				}
			}
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, fmt.tprintf("Reroll (%dg)", AC_REROLL_COST)) {
			_auto_chess_scene_reroll(scene)
		}
		engine.ui_end_groupbox(ctx)

		engine.ui_begin_groupbox(ctx, "Bench")
		if rules.bench_count == 0 {
			engine.ui_label(ctx, "Empty. Buy a unit first.")
		} else {
			engine.ui_layout_grid(ctx, 4, 96, 6)
			for index in 0 ..< rules.bench_count {
				selected := index == rules.selected_bench
				label := fmt.tprintf(
					"%s%d %v",
					selected ? "> " : "",
					index + 1,
					rules.bench[index],
				)
				if .SUBMIT in engine.ui_button(ctx, label) {
					rules.selected_bench = index
					scene.message = "Now click a cell on your bottom half."
				}
			}
		}
		engine.ui_end_groupbox(ctx)

		engine.ui_layout_row(ctx, {-1})
		switch rules.phase {
		case .Buy:
			if .SUBMIT in engine.ui_button(ctx, "Start battle") {
				_auto_chess_scene_start_battle(scene)
			}
		case .Battle:
			engine.ui_label(ctx, fmt.tprintf("Battle tick %d", rules.ticks))
		case .Result:
			result := "Draw"
			if winner, ok := rules.winner.?; ok {
				result = winner == .Player ? "You win" : "You lose"
			}
			engine.ui_label(ctx, fmt.tprintf("%s after %d ticks", result, rules.ticks))
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "New round") {
				_auto_chess_scene_new_round(scene)
			}
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, scene.message)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			"Gamepad: D-pad cursor, A place, B clear, X buy, Y reroll, LB/LT prev, RT next, RB battle.",
		)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}
