package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// AC_CELL_SIZE is one board cell in world pixels.
AC_CELL_SIZE :: 48
// AC_BOARD_ORIGIN is the world position of the top-left board cell.
AC_BOARD_ORIGIN :: engine.Vec2{-420, -240}

// Auto_Chess_Scene_Data owns the rules and the last UI message.
Auto_Chess_Scene_Data :: struct {
	rules:   Auto_Chess_Rules,
	message: string,
}

auto_chess_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Auto_Chess_Scene_Data)
	ac_rules_init(&scene.rules, example_play_seed(1234))
	scene.message = "Buy units, place them on your half, then start the battle."
}

auto_chess_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Auto_Chess_Scene_Data)
	rules := &scene.rules

	engine_state.camera.target = {0, 0}
	if rules.phase == .Buy &&
	   rules.selected_bench >= 0 &&
	   engine.mouse_button_went_down(&engine_state.input_manager, .Gameplay, .Left) {
		world_position := engine.mouse_get_world_position(&engine_state.camera)
		row, col, found := ac_world_to_cell(world_position)
		if found {
			switch ac_rules_place(rules, row, col) {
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
			if !ac_rules_reroll(rules) {
				scene.message = "Not enough gold to reroll."
			}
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
				if ac_rules_alive_count(rules, .Player) == 0 {
					scene.message = "Place at least one unit first."
				} else {
					ac_rules_start_battle(rules)
					scene.message = "Battle running."
				}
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
				ac_rules_init(rules, rules.seed + 1)
				scene.message = "New round. Buy and place units."
			}
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, scene.message)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}
