package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// Roguelike HUD and draw constants. The colors come from the shared example
// palette.
ROGUELIKE_HUD_WIDTH :: 360
ROGUELIKE_MOVE_REPEAT :: 0.11
ROGUELIKE_INK_COLOR :: engine.Color{16, 16, 28, 255}
ROGUELIKE_DEEP_COLOR :: engine.Color{30, 30, 48, 255}
ROGUELIKE_SLATE_COLOR :: engine.Color{51, 51, 77, 255}
ROGUELIKE_STONE_COLOR :: engine.Color{85, 85, 117, 255}
ROGUELIKE_ASH_COLOR :: engine.Color{138, 138, 160, 255}
ROGUELIKE_RED_COLOR :: engine.Color{199, 68, 74, 255}
ROGUELIKE_ORANGE_COLOR :: engine.Color{217, 130, 59, 255}
ROGUELIKE_YELLOW_COLOR :: engine.Color{236, 201, 75, 255}
ROGUELIKE_GREEN_COLOR :: engine.Color{90, 166, 75, 255}
ROGUELIKE_CYAN_COLOR :: engine.Color{98, 185, 196, 255}
ROGUELIKE_PURPLE_COLOR :: engine.Color{125, 90, 166, 255}
ROGUELIKE_DIM_COLOR :: engine.Color{16, 16, 28, 170}
ROGUELIKE_GRID_COLOR :: engine.Color{16, 16, 28, 80}

// Roguelike_Scene_Data owns the floor, the HUD message, the keyboard move
// repeat timer, and the gamepad direction nav state.
Roguelike_Scene_Data :: struct {
	world:              Roguelike_World,
	message:            string,
	message_buf:        [160]u8,
	inventory_selected: int,
	move_repeat_timer:  f32,
	gamepad_nav:        Example_Gamepad_Nav,
}

// roguelike_scene_init generates the floor from the scripted seed, or the
// default seed.
roguelike_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Roguelike_Scene_Data)
	scene^ = {}
	seed := example_play_seed(ROGUELIKE_DEFAULT_SEED)
	roguelike_world_init(&scene.world, seed, allocator)
	scene.message = "Find the stairs. Three monster kinds hunt you."
}

// roguelike_scene_update reads the turn controls and reports debug counts.
roguelike_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Roguelike_Scene_Data)
	world := &scene.world
	input := &engine_state.input_manager

	if world.state != .Playing {
		if engine.keyboard_key_went_down(input, .Gameplay, .R) ||
		   example_gamepad_button_went_down(input, .Left_Shoulder) {
			roguelike_scene_restart(scene)
		}
		roguelike_scene_update_debug(scene, game_data)
		return
	}

	if engine.keyboard_key_went_down(input, .Gameplay, .R) ||
	   example_gamepad_button_went_down(input, .Left_Shoulder) {
		roguelike_scene_restart(scene)
		roguelike_scene_update_debug(scene, game_data)
		return
	}

	gamepad_dx, gamepad_dy := example_gamepad_nav_update(
		&scene.gamepad_nav,
		input,
		engine_state.time.delta,
	)
	direction, has_direction := roguelike_scene_pressed_direction(input)
	if !has_direction && (gamepad_dx != 0 || gamepad_dy != 0) {
		direction = {int(gamepad_dx), int(gamepad_dy)}
		has_direction = true
	}

	if has_direction {
		roguelike_scene_act(scene, roguelike_world_player_move(world, direction))
		scene.move_repeat_timer = ROGUELIKE_MOVE_REPEAT
	} else if engine.keyboard_key_went_down(input, .Gameplay, .Space) ||
	   example_gamepad_button_went_down(input, .Right_Face_Down) {
		roguelike_scene_act(scene, roguelike_world_player_wait(world))
		scene.move_repeat_timer = ROGUELIKE_MOVE_REPEAT
	} else if engine.keyboard_key_went_down(input, .Gameplay, .I) ||
	   example_gamepad_button_went_down(input, .Right_Face_Left) {
		roguelike_scene_act(scene, roguelike_world_use_item(world, 0))
		scene.move_repeat_timer = ROGUELIKE_MOVE_REPEAT
	} else if engine.keyboard_key_went_down(input, .Gameplay, .T) ||
	   example_gamepad_button_went_down(input, .Right_Face_Up) {
		roguelike_scene_act(scene, roguelike_world_travel_step(world))
		scene.move_repeat_timer = ROGUELIKE_MOVE_REPEAT
	} else {
		scene.move_repeat_timer -= engine_state.time.delta
		if scene.move_repeat_timer <= 0 {
			held_direction, has_held_direction := roguelike_scene_held_direction(input)
			if has_held_direction {
				roguelike_scene_act(scene, roguelike_world_player_move(world, held_direction))
			} else if engine.keyboard_key_is_held(input, .Gameplay, .T) ||
			   example_gamepad_button_held(input, .Right_Face_Up) {
				roguelike_scene_act(scene, roguelike_world_travel_step(world))
			}
			scene.move_repeat_timer = ROGUELIKE_MOVE_REPEAT
		}
	}

	if scene.inventory_selected >= world.inventory_count {
		scene.inventory_selected = max(world.inventory_count - 1, 0)
	}
	roguelike_scene_update_debug(scene, game_data)
}

// roguelike_scene_fixed_update does nothing. The turn loop runs on input in
// scene_update, not on the fixed clock.
roguelike_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {}

// roguelike_scene_draw draws the floor, the visible creatures, and the HUD.
roguelike_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Roguelike_Scene_Data)
	world := &scene.world
	ctx := &engine_state.ui.ctx

	roguelike_scene_update_camera(&engine_state.camera)
	engine.camera_begin(engine_state.camera)
	roguelike_scene_draw_floor(world)
	roguelike_scene_draw_item(world)
	roguelike_scene_draw_monsters(world)
	roguelike_scene_draw_player(world)
	engine.camera_end()

	roguelike_scene_draw_panel(ctx, scene, game_data)
	roguelike_scene_draw_modal(ctx, scene, game_data)
}

// roguelike_scene_destroy frees the chunked map.
roguelike_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Roguelike_Scene_Data)
	roguelike_world_destroy(&scene.world)
}

// roguelike_scene_create returns the roguelike slice scene.
roguelike_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Roguelike_Scene_Data{},
		scene_init = roguelike_scene_init,
		scene_update = roguelike_scene_update,
		scene_fixed_update = roguelike_scene_fixed_update,
		scene_draw = roguelike_scene_draw,
		scene_destroy = roguelike_scene_destroy,
	}
}

@(private)
roguelike_scene_restart :: proc(scene: ^Roguelike_Scene_Data) {
	roguelike_world_reset(&scene.world, scene.world.floor_seed)
	scene.inventory_selected = 0
	scene.move_repeat_timer = 0
	scene.message = "A new floor. Find the stairs."
}

@(private)
roguelike_scene_act :: proc(scene: ^Roguelike_Scene_Data, result: Roguelike_ActionResult) {
	switch result {
	case .None:
		scene.message = "Nothing happens."
	case .Moved:
		scene.message = "You move."
	case .Blocked:
		scene.message = "The wall blocks the way."
	case .Attacked:
		scene.message = "You hit a monster."
	case .Monster_Slain:
		scene.message = "The monster falls."
	case .Picked_Up:
		scene.message = "You pick up a potion."
	case .Drank:
		scene.message = "You drink the potion."
	case .Waited:
		scene.message = "You wait one turn."
	case .Won:
		scene.message = "You reach the stairs. Floor cleared."
	case .Lost:
		scene.message = "You fall. Press R to restart."
	}
}

@(private)
roguelike_scene_update_debug :: proc(scene: ^Roguelike_Scene_Data, game_data: ^Example_Data) {
	world := &scene.world
	game_data.debug_stats.entities = roguelike_world_alive_monsters(world) + 1
	game_data.debug_stats.particles = world.fov_rays
}

@(private)
roguelike_scene_pressed_direction :: proc(
	input: ^engine.Input_Manager,
) -> (
	direction: engine.Tile_Position,
	found: bool,
) {
	if engine.keyboard_key_went_down(input, .Gameplay, .W) ||
	   engine.keyboard_key_went_down(input, .Gameplay, .Up) {
		return {0, -1}, true
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .S) ||
	   engine.keyboard_key_went_down(input, .Gameplay, .Down) {
		return {0, 1}, true
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .A) ||
	   engine.keyboard_key_went_down(input, .Gameplay, .Left) {
		return {-1, 0}, true
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .D) ||
	   engine.keyboard_key_went_down(input, .Gameplay, .Right) {
		return {1, 0}, true
	}
	return {}, false
}

@(private)
roguelike_scene_held_direction :: proc(
	input: ^engine.Input_Manager,
) -> (
	direction: engine.Tile_Position,
	found: bool,
) {
	if engine.keyboard_key_is_held(input, .Gameplay, .W) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Up) {
		return {0, -1}, true
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .S) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Down) {
		return {0, 1}, true
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		return {-1, 0}, true
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		return {1, 0}, true
	}
	return {}, false
}

@(private)
roguelike_scene_panel_rect :: proc() -> engine.UI_Rect {
	return engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{ROGUELIKE_HUD_WIDTH, 660},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
}

@(private)
roguelike_scene_update_camera :: proc(camera: ^engine.Camera) {
	screen := engine.screen_get_size()
	map_width := f32(ROGUELIKE_MAP_WIDTH * ROGUELIKE_TILE_SIZE)
	map_height := f32(ROGUELIKE_MAP_HEIGHT * ROGUELIKE_TILE_SIZE)
	available_width := max(
		screen.x - ROGUELIKE_HUD_WIDTH - EXAMPLE_PANEL_MARGIN * 3,
		f32(ROGUELIKE_HUD_WIDTH),
	)
	available_height := max(screen.y - EXAMPLE_PANEL_MARGIN * 2, f32(ROGUELIKE_HUD_WIDTH))
	camera.mode = .Static
	camera.zoom = clamp(min(available_width / map_width, available_height / map_height), 0.35, 3)
	camera.target = {map_width / 2 - (ROGUELIKE_HUD_WIDTH / 2) / camera.zoom, map_height / 2}
}

@(private)
roguelike_scene_tile_rect :: proc(position: engine.Tile_Position) -> engine.Rect {
	return {
		f32(position.x * ROGUELIKE_TILE_SIZE),
		f32(position.y * ROGUELIKE_TILE_SIZE),
		ROGUELIKE_TILE_SIZE,
		ROGUELIKE_TILE_SIZE,
	}
}

@(private)
roguelike_scene_tile_color :: proc(
	world: ^Roguelike_World,
	position: engine.Tile_Position,
) -> engine.Color {
	tile := world.terrain[position.y][position.x]
	if tile == .Wall {
		return world.visible[position.y][position.x] ? ROGUELIKE_ASH_COLOR : ROGUELIKE_SLATE_COLOR
	}
	return world.visible[position.y][position.x] ? ROGUELIKE_STONE_COLOR : ROGUELIKE_DEEP_COLOR
}

@(private)
roguelike_scene_draw_floor :: proc(world: ^Roguelike_World) {
	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			position := engine.Tile_Position{col, row}
			rect := roguelike_scene_tile_rect(position)
			if !world.explored[row][col] {
				engine.shapes_draw_rectangle(rect, ROGUELIKE_INK_COLOR)
				continue
			}

			engine.shapes_draw_rectangle(rect, roguelike_scene_tile_color(world, position))
			if world.terrain[row][col] == .Stairs {
				inset := engine.Rect{rect.x + 7, rect.y + 7, rect.w - 14, rect.h - 14}
				engine.shapes_draw_rectangle(inset, ROGUELIKE_CYAN_COLOR)
				engine.shapes_draw_rectangle_outline(inset, 2, ROGUELIKE_INK_COLOR)
			}
			engine.shapes_draw_rectangle_outline(rect, 1, ROGUELIKE_GRID_COLOR)
			if !world.visible[row][col] {
				engine.shapes_draw_rectangle(rect, ROGUELIKE_DIM_COLOR)
			}
		}
	}

	engine.shapes_draw_rectangle_outline(
		{
			0,
			0,
			f32(ROGUELIKE_MAP_WIDTH * ROGUELIKE_TILE_SIZE),
			f32(ROGUELIKE_MAP_HEIGHT * ROGUELIKE_TILE_SIZE),
		},
		2,
		ROGUELIKE_SLATE_COLOR,
	)
}

@(private)
roguelike_scene_draw_item :: proc(world: ^Roguelike_World) {
	if world.item.taken || !world.explored[world.item.position.y][world.item.position.x] {
		return
	}
	rect := roguelike_scene_tile_rect(world.item.position)
	center := engine.rect_middle_point(rect)
	color := ROGUELIKE_YELLOW_COLOR
	if !world.visible[world.item.position.y][world.item.position.x] {
		color = engine.Color{236, 201, 75, 90}
	}
	engine.shapes_draw_circle(center, 7, color, 10)
	engine.shapes_draw_circle_outline(center, 7, 2, ROGUELIKE_INK_COLOR, 10)
}

@(private)
roguelike_scene_draw_monsters :: proc(world: ^Roguelike_World) {
	for index in 0 ..< world.monster_count {
		monster := world.monsters[index]
		if !monster.alive || !roguelike_world_tile_visible(world, monster.position) {
			continue
		}
		rect := roguelike_scene_tile_rect(monster.position)
		center := engine.rect_middle_point(rect)
		color := ROGUELIKE_RED_COLOR
		switch monster.kind {
		case .Rat:
			color = ROGUELIKE_RED_COLOR
			engine.shapes_draw_circle(center, 7, color, 12)
		case .Slime:
			color = ROGUELIKE_PURPLE_COLOR
			engine.shapes_draw_circle(center, 8, color, 12)
		case .Brute:
			color = ROGUELIKE_ORANGE_COLOR
			engine.shapes_draw_rectangle({rect.x + 7, rect.y + 7, 18, 18}, color)
		}
		engine.shapes_draw_circle_outline(center, 10, 1, ROGUELIKE_INK_COLOR, 12)
		hp_fraction := f32(monster.hp) / f32(max(monster.max_hp, 1))
		engine.shapes_draw_rectangle(
			{rect.x + 6, rect.y + 2, (rect.w - 12) * clamp(hp_fraction, 0, 1), 3},
			ROGUELIKE_RED_COLOR,
		)
	}
}

@(private)
roguelike_scene_draw_player :: proc(world: ^Roguelike_World) {
	rect := roguelike_scene_tile_rect(world.player.position)
	center := engine.rect_middle_point(rect)
	engine.shapes_draw_circle(center, 9, ROGUELIKE_GREEN_COLOR, 16)
	engine.shapes_draw_circle_outline(center, 9, 2, ROGUELIKE_INK_COLOR, 16)
}

@(private)
roguelike_scene_draw_panel :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Roguelike_Scene_Data,
	game_data: ^Example_Data,
) {
	rect := roguelike_scene_panel_rect()
	if engine.ui_hud_window(ctx, "Roguelike", rect, {.RESPONSIVE}) {
		roguelike_scene_draw_panel_body(ctx, scene, game_data)
	}
}

@(private)
roguelike_scene_draw_panel_body :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Roguelike_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(
		ctx,
		fmt.tprintf("Floor seed %d   Turn %d   %v", world.floor_seed, world.turn, world.state),
	)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_progressbar(
		ctx,
		f32(world.player.hp),
		f32(world.player.max_hp),
		fmt.tprintf("HP %d/%d", world.player.hp, world.player.max_hp),
	)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(
		ctx,
		fmt.tprintf(
			"Monsters %d   Seen %d tiles   Saves at v%d",
			roguelike_world_alive_monsters(world),
			roguelike_scene_explored_count(world),
			ROGUELIKE_SAVE_VERSION,
		),
	)

	engine.ui_begin_groupbox(ctx, "Inventory")
	if world.inventory_count == 0 {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Empty. The potion is on the floor.")
	} else {
		items: [ROGUELIKE_MAX_INVENTORY]string
		for index in 0 ..< world.inventory_count {
			items[index] = roguelike_world_item_name(world.inventory[index])
		}
		scene.inventory_selected = clamp(scene.inventory_selected, 0, world.inventory_count - 1)
		_ = engine.ui_listbox(ctx, items[:world.inventory_count], &scene.inventory_selected, 20)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Drink selected (I)") {
			roguelike_scene_act(scene, roguelike_world_use_item(world, scene.inventory_selected))
			if scene.inventory_selected >= world.inventory_count {
				scene.inventory_selected = max(world.inventory_count - 1, 0)
			}
		}
		engine.ui_tooltip(ctx, "A potion is one turn and restores 4 HP.", ctx.last_id)
	}
	engine.ui_end_groupbox(ctx)

	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, scene.message)
	engine.ui_layout_row(ctx, {160, 160}, 28)
	if .SUBMIT in engine.ui_button(ctx, "Save floor") {
		example_play_sfx(game_data, game_data.assets.click, 0.5)
		if engine.save_error_ok(roguelike_world_save(world)) {
			scene.message = "Floor saved."
		} else {
			scene.message = "Could not save the floor."
		}
	}
	if .SUBMIT in engine.ui_button(ctx, "Load floor") {
		example_play_sfx(game_data, game_data.assets.click, 0.5)
		_, load_error := roguelike_world_load(world)
		if engine.save_error_ok(load_error) {
			scene.inventory_selected = 0
			scene.message = "Floor loaded."
		} else if load_error.kind == .Not_Found {
			scene.message = "No saved floor yet."
		} else {
			scene.message = "Could not load the floor."
		}
	}
	engine.ui_layout_row(ctx, {160, 160}, 28)
	if .SUBMIT in engine.ui_button(ctx, "Restart (R)") {
		example_play_sfx(game_data, game_data.assets.click, 0.5)
		roguelike_scene_restart(scene)
	}
	if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
		example_play_sfx(game_data, game_data.assets.click, 0.5)
		engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
	}

	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, "WASD, arrows, or D-pad move. Space/A wait. I/X drinks.")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, "T/Y travels. R/LB restarts. P or Escape pauses. F3 shows debug.")
}

@(private)
roguelike_scene_explored_count :: proc(world: ^Roguelike_World) -> int {
	count := 0
	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			if world.explored[row][col] {
				count += 1
			}
		}
	}
	return count
}

@(private)
roguelike_scene_draw_modal :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Roguelike_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	if world.state == .Playing {
		return
	}
	title := world.state == .Won ? "Floor cleared" : "You died"
	message := world.state == .Won ? "You reached the stairs." : "Your hit points reached zero."
	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{420, 200},
		.Middle_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	result := engine.ui_modal(ctx, title, message, {"Restart", "Launcher"}, rect, {.AUTO_SIZE})
	switch result {
	case 0:
		roguelike_scene_restart(scene)
	case 1:
		engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
	}
}
