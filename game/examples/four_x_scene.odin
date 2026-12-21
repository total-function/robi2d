package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// FOUR_X_HUD_WIDTH is the left-hand panel width. The camera shifts right by half
// of it so the map stays clear of the panel.
FOUR_X_HUD_WIDTH :: 400
FOUR_X_GRASS_COLOR :: engine.Color{78, 124, 78, 255}
FOUR_X_FOREST_COLOR :: engine.Color{44, 92, 58, 255}
FOUR_X_HILL_COLOR :: engine.Color{128, 108, 76, 255}
FOUR_X_WATER_COLOR :: engine.Color{58, 104, 162, 255}
FOUR_X_PLAYER_COLOR :: engine.Color{78, 150, 232, 255}
FOUR_X_AI_COLOR :: engine.Color{224, 92, 82, 255}
FOUR_X_FOG_COLOR :: engine.Color{0, 0, 0, 160}
FOUR_X_GRID_COLOR :: engine.Color{0, 0, 0, 36}
FOUR_X_ATTACK_COLOR :: engine.Color{252, 214, 88, 255}
FOUR_X_CURSOR_COLOR :: engine.Color{120, 230, 255, 255}

// Four_X_Scene_Data owns the world, the selected unit, the tile cursor, and the
// HUD message.
Four_X_Scene_Data :: struct {
	world:       Four_X_World,
	selected:    int,
	cursor:      engine.Tile_Position,
	nav:         Example_Gamepad_Nav,
	message:     string,
	message_buf: [128]u8,
}

four_x_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Four_X_Scene_Data)
	four_x_world_init(&scene.world)
	scene.selected = -1
	scene.cursor = _four_x_scene_player_start_cursor(&scene.world)
	scene.nav = {}
	scene.message = "Click a blue unit, then a red unit to attack or a tile to move."
}

four_x_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Four_X_Scene_Data)
	world := &scene.world
	camera := &engine_state.camera
	screen := engine.screen_get_size()
	camera.mode = .Static
	camera.zoom = clamp(
		min(
			(screen.x - FOUR_X_HUD_WIDTH) / f32(FOUR_X_MAP_WIDTH * FOUR_X_TILE_SIZE + 80),
			(screen.y - 80) / f32(FOUR_X_MAP_HEIGHT * FOUR_X_TILE_SIZE + 40),
		),
		0.3,
		2,
	)
	camera.target = {
		f32(FOUR_X_MAP_WIDTH * FOUR_X_TILE_SIZE) / 2 - (FOUR_X_HUD_WIDTH / 2) / camera.zoom,
		f32(FOUR_X_MAP_HEIGHT * FOUR_X_TILE_SIZE) / 2,
	}

	input := &engine_state.input_manager
	if engine.keyboard_key_went_down(input, .Gameplay, .R) {
		_four_x_scene_reset(scene)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .Space) {
		_four_x_scene_end_turn(scene)
	}

	dx, dy := example_gamepad_nav_update(&scene.nav, input, engine_state.time.delta)
	_four_x_scene_move_cursor(scene, int(dx), int(dy))

	if example_gamepad_button_went_down(input, .Right_Face_Right) {
		_four_x_scene_clear_selection(scene)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Down) {
		four_x_scene_click(scene, scene.cursor)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Left) {
		_four_x_scene_end_turn(scene)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Up) {
		_four_x_scene_reset(scene)
	}
	if example_gamepad_button_went_down(input, .Left_Shoulder) {
		_four_x_scene_cycle_player(scene, -1)
	}
	if example_gamepad_button_went_down(input, .Right_Shoulder) {
		_four_x_scene_cycle_player(scene, 1)
	}

	mouse := engine.mouse_get_position()
	over_panel := four_x_scene_point_in_hud(mouse)
	world_position := engine.mouse_get_world_position(camera)
	tile := four_x_scene_tile_at(world_position)

	if !over_panel && engine.mouse_button_went_down(input, .Gameplay, .Right) {
		_four_x_scene_clear_selection(scene)
	}

	if !over_panel && engine.mouse_button_went_down(input, .Gameplay, .Left) {
		four_x_scene_click(scene, tile)
	}

	_four_x_scene_validate_selection(scene)

	game_data.debug_stats.entities =
		four_x_alive_unit_count(world, .Player) + four_x_alive_unit_count(world, .AI)
	game_data.debug_stats.projectiles = four_x_city_count(world, .Player)
	game_data.debug_stats.particles = four_x_visible_count(world)
}

four_x_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Four_X_Scene_Data)
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	engine.shapes_draw_rectangle(
		{
			-16,
			-16,
			f32(FOUR_X_MAP_WIDTH * FOUR_X_TILE_SIZE) + 32,
			f32(FOUR_X_MAP_HEIGHT * FOUR_X_TILE_SIZE) + 32,
		},
		engine.COLOR_DARK_GRAY,
	)
	four_x_scene_draw_map(&scene.world)
	four_x_scene_draw_cities(&scene.world, scene.selected)
	four_x_scene_draw_units(&scene.world, scene.selected)
	engine.shapes_draw_rectangle_outline(
		engine.rect_expand(four_x_scene_cell_rect(scene.cursor), 2, 2),
		2,
		FOUR_X_CURSOR_COLOR,
	)
	engine.camera_end()

	four_x_scene_hud_draw(ctx, scene, game_data)
}

four_x_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {}

four_x_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Four_X_Scene_Data{},
		scene_init = four_x_scene_init,
		scene_update = four_x_scene_update,
		scene_draw = four_x_scene_draw,
		scene_destroy = four_x_scene_destroy,
	}
}

// _four_x_scene_player_start_cursor returns the first living player unit tile,
// or the default center tile when the player has no units.
@(private)
_four_x_scene_player_start_cursor :: proc(world: ^Four_X_World) -> engine.Tile_Position {
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.team == .Player && unit.hp > 0 {
			return unit.position
		}
	}
	return {4, 4}
}

// _four_x_scene_move_cursor moves the tile cursor by one step and clamps it to
// the map.
@(private)
_four_x_scene_move_cursor :: proc(scene: ^Four_X_Scene_Data, dx, dy: int) {
	if dx == 0 && dy == 0 {
		return
	}
	scene.cursor.x = clamp(scene.cursor.x + dx, 0, FOUR_X_MAP_WIDTH - 1)
	scene.cursor.y = clamp(scene.cursor.y + dy, 0, FOUR_X_MAP_HEIGHT - 1)
}

// _four_x_scene_validate_selection clears a stale or dead selection.
@(private)
_four_x_scene_validate_selection :: proc(scene: ^Four_X_Scene_Data) {
	if scene.selected < 0 {
		return
	}
	world := &scene.world
	if scene.selected >= world.unit_count {
		scene.selected = -1
		return
	}
	unit := world.units[scene.selected]
	if unit.hp <= 0 || unit.team != .Player {
		scene.selected = -1
	}
}

// _four_x_scene_clear_selection clears the selected unit.
@(private)
_four_x_scene_clear_selection :: proc(scene: ^Four_X_Scene_Data) {
	scene.selected = -1
	scene.message = "Selection cleared."
}

// _four_x_scene_end_turn advances the turn for Space, the HUD button, and
// gamepad X.
@(private)
_four_x_scene_end_turn :: proc(scene: ^Four_X_Scene_Data) {
	four_x_end_turn(&scene.world)
	scene.message = fmt.bprintf(scene.message_buf[:], "Turn %d begins.", scene.world.turn)
	_four_x_scene_validate_selection(scene)
}

// _four_x_scene_reset rebuilds the world for R, the HUD button, and gamepad Y.
@(private)
_four_x_scene_reset :: proc(scene: ^Four_X_Scene_Data) {
	four_x_world_reset(&scene.world)
	scene.selected = -1
	scene.cursor = _four_x_scene_player_start_cursor(&scene.world)
	scene.message = "World reset."
}

// _four_x_scene_cycle_player selects the previous or next living player unit in
// a cyclic order and moves the cursor to its tile.
@(private)
_four_x_scene_cycle_player :: proc(scene: ^Four_X_Scene_Data, direction: int) {
	world := &scene.world
	if world.unit_count <= 0 {
		return
	}
	start := scene.selected
	if start < 0 || start >= world.unit_count {
		start = direction < 0 ? 0 : world.unit_count - 1
	}
	for step in 1 ..= world.unit_count {
		index := (start + direction * step) % world.unit_count
		if index < 0 {
			index += world.unit_count
		}
		unit := world.units[index]
		if unit.team != .Player || unit.hp <= 0 {
			continue
		}
		scene.cursor = unit.position
		four_x_scene_click(scene, unit.position)
		return
	}
}

// four_x_scene_click selects a player unit or sends the selected unit to a
// tile.
@(private)
four_x_scene_click :: proc(scene: ^Four_X_Scene_Data, tile: engine.Tile_Position) {
	world := &scene.world
	if !four_x_tile_in_bounds(tile) {
		return
	}
	unit_index := four_x_unit_at(world, tile)
	if unit_index >= 0 && world.units[unit_index].team == .Player {
		scene.selected = unit_index
		scene.message = fmt.bprintf(
			scene.message_buf[:],
			"Selected %v. Moves left %d.",
			world.units[unit_index].kind,
			world.units[unit_index].moves,
		)
		return
	}
	if scene.selected < 0 {
		return
	}
	selected := &world.units[scene.selected]
	if selected.hp <= 0 || selected.team != .Player {
		scene.selected = -1
		return
	}

	if unit_index >= 0 && world.units[unit_index].team == .AI {
		if selected.attacked {
			scene.message = "This unit already attacked this turn."
			return
		}
		if four_x_player_attack_unit(world, scene.selected, unit_index) {
			scene.message = "Enemy unit attacked."
		} else {
			scene.message = "Out of reach. Move closer, then attack again."
		}
		return
	}

	city_index := four_x_city_at(world, tile)
	if city_index >= 0 && world.cities[city_index].team == .AI {
		if selected.attacked {
			scene.message = "This unit already attacked this turn."
			return
		}
		if four_x_player_attack_city(world, scene.selected, city_index) {
			scene.message = "Enemy city attacked."
		} else {
			scene.message = "Out of reach. Move closer, then attack again."
		}
		return
	}

	if four_x_player_move(world, scene.selected, tile) {
		scene.message = fmt.bprintf(
			scene.message_buf[:],
			"Unit moved. Moves left %d.",
			selected.moves,
		)
	} else {
		scene.message = "That tile is out of reach."
	}
}

@(private)
four_x_scene_cell_rect :: proc(tile: engine.Tile_Position) -> engine.Rect {
	return {
		f32(tile.x * FOUR_X_TILE_SIZE),
		f32(tile.y * FOUR_X_TILE_SIZE),
		FOUR_X_TILE_SIZE,
		FOUR_X_TILE_SIZE,
	}
}

@(private)
four_x_scene_tile_at :: proc(position: engine.Vec2) -> engine.Tile_Position {
	return {int(position.x / FOUR_X_TILE_SIZE), int(position.y / FOUR_X_TILE_SIZE)}
}

@(private)
four_x_terrain_color :: proc(tile: Four_X_Terrain) -> engine.Color {
	switch tile {
	case .Grass:
		return FOUR_X_GRASS_COLOR
	case .Forest:
		return FOUR_X_FOREST_COLOR
	case .Hill:
		return FOUR_X_HILL_COLOR
	case .Water:
		return FOUR_X_WATER_COLOR
	}
	return FOUR_X_GRASS_COLOR
}

// four_x_scene_draw_map draws every tile and the fog layers.
@(private)
four_x_scene_draw_map :: proc(world: ^Four_X_World) {
	for row in 0 ..< FOUR_X_MAP_HEIGHT {
		for col in 0 ..< FOUR_X_MAP_WIDTH {
			tile := engine.Tile_Position{col, row}
			rect := four_x_scene_cell_rect(tile)
			if !world.explored[row][col] {
				engine.shapes_draw_rectangle(rect, engine.COLOR_BLACK)
				continue
			}
			engine.shapes_draw_rectangle(rect, four_x_terrain_color(world.terrain[row][col]))
			engine.shapes_draw_rectangle_outline(rect, 1, FOUR_X_GRID_COLOR)
			if !world.visible[row][col] {
				engine.shapes_draw_rectangle(rect, FOUR_X_FOG_COLOR)
			}
		}
	}
	engine.shapes_draw_rectangle_outline(
		{
			0,
			0,
			f32(FOUR_X_MAP_WIDTH * FOUR_X_TILE_SIZE),
			f32(FOUR_X_MAP_HEIGHT * FOUR_X_TILE_SIZE),
		},
		2,
		engine.COLOR_GRAY,
	)
}

// four_x_scene_draw_cities draws cities the player owns or can see.
@(private)
four_x_scene_draw_cities :: proc(world: ^Four_X_World, selected: int) {
	selected_unit: Four_X_Unit
	has_selected := selected >= 0 && selected < world.unit_count && world.units[selected].hp > 0
	if has_selected {
		selected_unit = world.units[selected]
	}

	for index in 0 ..< world.city_count {
		city := world.cities[index]
		tile := city.position
		if city.team != .Player && !world.visible[tile.y][tile.x] {
			continue
		}
		rect := four_x_scene_cell_rect(tile)
		inset := engine.Rect{rect.x + 3, rect.y + 3, rect.w - 6, rect.h - 6}
		color := city.team == .Player ? FOUR_X_PLAYER_COLOR : FOUR_X_AI_COLOR
		engine.shapes_draw_rectangle(inset, color)
		engine.shapes_draw_rectangle_outline(inset, 2, engine.COLOR_WHITE)
		if has_selected &&
		   city.team != selected_unit.team &&
		   four_x_tile_distance(city.position, selected_unit.position) <= selected_unit.moves + 1 {
			engine.shapes_draw_rectangle_outline(
				engine.rect_expand(rect, 2, 2),
				2,
				FOUR_X_ATTACK_COLOR,
			)
		}

		pips := min(city.population, 5)
		for pip in 0 ..< pips {
			engine.shapes_draw_rectangle(
				{rect.x + 5 + f32(pip) * 5, rect.y + rect.h - 8, 3, 4},
				engine.COLOR_YELLOW,
			)
		}
		hp_fraction := f32(city.hp) / f32(max(city.max_hp, 1))
		engine.shapes_draw_rectangle(
			{rect.x + 3, rect.y + 1, (rect.w - 6) * clamp(hp_fraction, 0, 1), 3},
			engine.COLOR_GREEN,
		)
	}
}

// four_x_scene_draw_units draws player units, visible enemy units, and the
// selection ring.
@(private)
four_x_scene_draw_units :: proc(world: ^Four_X_World, selected: int) {
	selected_unit: Four_X_Unit
	has_selected := selected >= 0 && selected < world.unit_count && world.units[selected].hp > 0
	if has_selected {
		selected_unit = world.units[selected]
	}

	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.hp <= 0 {
			continue
		}
		tile := unit.position
		if unit.team != .Player && !world.visible[tile.y][tile.x] {
			continue
		}
		rect := four_x_scene_cell_rect(tile)
		center := engine.rect_middle_point(rect)
		color := unit.team == .Player ? FOUR_X_PLAYER_COLOR : FOUR_X_AI_COLOR
		switch unit.kind {
		case .Warrior:
			engine.shapes_draw_circle(center, 9, color, 12)
			engine.shapes_draw_circle_outline(center, 9, 2, engine.COLOR_BLACK, 12)
		case .Scout:
			engine.shapes_draw_triangle(center, {10, 10, 10}, 0, engine.COLOR_BLACK)
			engine.shapes_draw_triangle(center, {7, 7, 7}, 0, color)
		}
		if index == selected {
			engine.shapes_draw_circle_outline(center, 13, 2, engine.COLOR_YELLOW, 16)
		} else if has_selected &&
		   unit.team != selected_unit.team &&
		   four_x_tile_distance(unit.position, selected_unit.position) <= selected_unit.moves + 1 {
			engine.shapes_draw_circle_outline(center, 13, 2, FOUR_X_ATTACK_COLOR, 16)
		}
		hp_fraction := f32(unit.hp) / f32(max(unit.max_hp, 1))
		engine.shapes_draw_rectangle(
			{rect.x + 5, rect.y + 2, (rect.w - 10) * clamp(hp_fraction, 0, 1), 3},
			engine.COLOR_GREEN,
		)
	}
}

@(private)
four_x_scene_hud_rect :: proc() -> engine.UI_Rect {
	return engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{FOUR_X_HUD_WIDTH, 620},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
}

@(private)
four_x_scene_point_in_hud :: proc(point: engine.Vec2) -> bool {
	rect := four_x_scene_hud_rect()
	return(
		point.x >= f32(rect.x) &&
		point.x < f32(rect.x + rect.w) &&
		point.y >= f32(rect.y) &&
		point.y < f32(rect.y + rect.h) \
	)
}

// four_x_scene_hud_draw draws turn state, cities, the selected unit, and the
// save controls.
@(private)
four_x_scene_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Four_X_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	rect := four_x_scene_hud_rect()
	if engine.ui_hud_window(ctx, "4X", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Turn %d   Blue cities %d   Red cities %d",
				world.turn,
				four_x_city_count(world, .Player),
				four_x_city_count(world, .AI),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Blue units %d   Red units %d   Seen %d tiles",
				four_x_alive_unit_count(world, .Player),
				four_x_alive_unit_count(world, .AI),
				four_x_explored_count(world),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf("Last event %v   Save version %d", world.last_event, FOUR_X_SAVE_VERSION),
		)

		engine.ui_begin_groupbox(ctx, "Cities")
		for index in 0 ..< world.city_count {
			city := world.cities[index]
			engine.ui_layout_row(ctx, {-1})
			engine.ui_label(
				ctx,
				fmt.tprintf(
					"%v city at %d,%d   pop %d   hp %d/%d",
					city.team,
					city.position.x,
					city.position.y,
					city.population,
					city.hp,
					city.max_hp,
				),
			)
		}
		engine.ui_end_groupbox(ctx)

		engine.ui_begin_groupbox(ctx, "Selected")
		engine.ui_layout_row(ctx, {-1})
		if scene.selected >= 0 && scene.selected < world.unit_count {
			unit := world.units[scene.selected]
			engine.ui_label(
				ctx,
				fmt.tprintf(
					"%v   hp %d/%d   moves %d/%d   vision %d",
					unit.kind,
					unit.hp,
					unit.max_hp,
					unit.moves,
					unit.max_moves,
					unit.vision,
				),
			)
		} else {
			engine.ui_label(ctx, "No unit selected.")
		}
		engine.ui_end_groupbox(ctx)

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "End turn (Space)") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			_four_x_scene_end_turn(scene)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Save world") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			if engine.save_error_ok(four_x_world_save(world)) {
				scene.message = "World saved."
			} else {
				scene.message = "Could not save the world."
			}
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Load world") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			_, load_error := four_x_world_load(world)
			if engine.save_error_ok(load_error) {
				if scene.selected >= 0 && world.units[scene.selected].hp <= 0 {
					scene.selected = -1
				}
				scene.message = "World loaded."
			} else if load_error.kind == .Not_Found {
				scene.message = "No saved world yet."
			} else {
				scene.message = "Could not load the world."
			}
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset (R)") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			_four_x_scene_reset(scene)
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, scene.message)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Click: select, move, attack. Space ends the turn.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			"Gamepad: D-pad cursor, A use, B clear, X end turn, Y reset, LB/RB unit.",
		)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}
