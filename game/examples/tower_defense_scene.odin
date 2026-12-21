package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:time"

// Tower defense presentation constants.
TD_HUD_WIDTH :: 340
TD_HUD_HEIGHT :: 640
TD_CAMERA_PAN_SPEED :: 540
TD_ZOOM_SPEED :: 1.2
TD_ZOOM_MIN :: 0.35
TD_ZOOM_MAX :: 1.8
TD_MINIMAP_SCALE :: 5
TD_MINIMAP_REFRESH_SECONDS :: 0.1
// TD_MINIMAP_RESERVED is the bottom-right screen area that belongs to the
// minimap. A grid click there must not build.
TD_MINIMAP_RESERVED :: 150
TD_MAX_SPEED :: 4

// Board colors.
TD_GROUND_COLOR :: engine.Color{38, 70, 48, 255}
TD_GROUND_ALT_COLOR :: engine.Color{42, 76, 52, 255}
TD_GRID_COLOR :: engine.Color{32, 58, 40, 255}
TD_WALL_COLOR :: engine.Color{110, 90, 70, 255}
TD_WALL_EDGE_COLOR :: engine.Color{136, 112, 88, 255}
TD_ENTRANCE_DRAW_COLOR :: engine.Color{70, 200, 110, 255}
TD_EXIT_DRAW_COLOR :: engine.Color{240, 210, 80, 255}
TD_RAPID_DRAW_COLOR :: engine.Color{90, 170, 255, 255}
TD_SLOW_DRAW_COLOR :: engine.Color{190, 120, 250, 255}
TD_SPLASH_DRAW_COLOR :: engine.Color{250, 160, 70, 255}
TD_RUNNER_DRAW_COLOR :: engine.Color{220, 80, 70, 255}
TD_BRUTE_DRAW_COLOR :: engine.Color{150, 45, 50, 255}

// Tower_Defense_Scene_Data owns the world, the minimap, and the presentation
// state. The fixed update runs the world at the selected speed.
Tower_Defense_Scene_Data :: struct {
	world:                 Td_World,
	minimap:               engine.Minimap,
	has_minimap:           bool,
	minimap_timer:         f32,
	camera_initialized:    bool,
	camera_zoom:           f32,
	cursor:                engine.Tile_Position,
	gamepad_cursor_active: bool,
	gamepad_nav:           Example_Gamepad_Nav,
	speed:                 int,
	message:               string,
	message_buf:           [128]u8,
	log_timer:             f32,
	step_ms:               f64,
	step_count:            int,
}

// tower_defense_scene_init builds the grid, the minimap, and the starting
// message.
tower_defense_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Tower_Defense_Scene_Data)
	scene^ = {}
	td_world_init(&scene.world, allocator)
	scene.cursor = {TD_GRID_SIZE / 2, TD_GRID_SIZE / 2}
	scene.speed = 1
	scene.message = "Build walls and towers. Press Space to start wave 1."

	minimap, minimap_error := engine.minimap_init(TD_GRID_SIZE, TD_GRID_SIZE, allocator)
	if engine.asset_error_ok(minimap_error) {
		scene.minimap = minimap
		scene.has_minimap = true
		td_world_fill_minimap(&scene.world, &scene.minimap)
		engine.minimap_upload(&scene.minimap)
	} else {
		message_buf: [256]u8
		engine.logger_warnf(
			"tower defense: minimap %s",
			engine.asset_error_format(minimap_error, message_buf[:]),
		)
	}
}

// tower_defense_scene_update reads the build controls, the speed control, and
// the wave control.
tower_defense_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Tower_Defense_Scene_Data)
	world := &scene.world
	camera := &engine_state.camera
	input := &engine_state.input_manager
	camera.mode = .Static
	if !scene.camera_initialized {
		screen := engine.screen_get_size()
		fit := min(screen.x, screen.y) / f32(TD_WORLD_SIZE)
		camera.target = {f32(TD_WORLD_SIZE) / 2, f32(TD_WORLD_SIZE) / 2}
		scene.camera_zoom = clamp(fit * 0.95, 0.45, 1.0)
		scene.camera_initialized = true
	}
	td_scene_pan_camera(engine_state)
	scene.camera_zoom = td_scene_apply_gamepad_zoom(scene, input, engine_state.time.delta)
	camera.zoom = scene.camera_zoom

	if engine.keyboard_key_went_down(input, .Gameplay, .N1) {
		td_scene_select_build_mode(scene, .Wall)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N2) {
		td_scene_select_build_mode(scene, .Rapid)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N3) {
		td_scene_select_build_mode(scene, .Slow)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N4) {
		td_scene_select_build_mode(scene, .Splash)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .N5) {
		td_scene_select_build_mode(scene, .Erase)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .Minus) {
		td_scene_adjust_speed(scene, -1)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .Equal) {
		td_scene_adjust_speed(scene, 1)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .B) {
		td_world_build_demo(world)
		scene.message = "Demo maze built. Press Space to start a wave."
		example_play_sfx(game_data, game_data.assets.click, 0.5)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .R) {
		td_world_reset(world)
		scene.message = "Grid reset."
		example_play_sfx(game_data, game_data.assets.click, 0.5)
	}
	if engine.keyboard_key_went_down(input, .Gameplay, .Space) {
		td_scene_start_next_wave(scene, game_data)
	}

	td_scene_update_gamepad_cursor(scene, input, engine_state.time.delta)

	mouse := engine.mouse_get_position()
	over_ui := td_scene_point_in_hud(mouse) || td_scene_point_in_minimap(mouse)
	if !over_ui {
		world_position := engine.mouse_get_world_position(camera)
		tile := td_world_tile_at(world, world_position)
		if engine.mouse_button_went_down(input, .Gameplay, .Left) {
			_ = td_scene_build_tile(scene, game_data, tile, world.selected)
		}
		if engine.mouse_button_went_down(input, .Gameplay, .Right) {
			_ = td_scene_build_tile(scene, game_data, tile, .Erase)
		}
	}

	td_scene_handle_gamepad_actions(scene, input, game_data)

	scene.minimap_timer += engine_state.time.delta
	if scene.minimap_timer >= TD_MINIMAP_REFRESH_SECONDS {
		scene.minimap_timer = 0
		if scene.has_minimap && scene.minimap.texture != engine.TEXTURE_NONE {
			td_world_fill_minimap(world, &scene.minimap)
			engine.minimap_upload(&scene.minimap)
		}
	}

	game_data.debug_stats.entities =
		int(engine.object_pool_len(world.enemies)) + int(engine.object_pool_len(world.projectiles))
	game_data.debug_stats.projectiles = int(engine.object_pool_len(world.projectiles))
	game_data.debug_stats.sprites = td_world_tower_count(world)

	scene.log_timer += engine_state.time.delta
	if scene.log_timer >= 1 {
		scene.log_timer -= 1
		average_ms: f64
		if scene.step_count > 0 {
			average_ms = scene.step_ms / f64(scene.step_count)
		}
		draw_state := engine.draw_get_frame_state()
		engine.logger_infof(
			"tower defense: wave=%d cleared=%d enemies=%d lives=%d gold=%d towers=%d field_builds=%d step=%.4f ms draws=%d vertices=%d",
			world.wave,
			world.waves_cleared,
			engine.object_pool_len(world.enemies),
			world.lives,
			world.gold,
			td_world_tower_count(world),
			world.field_builds,
			average_ms,
			draw_state.draw_count,
			draw_state.vertex_count,
		)
		scene.step_ms = 0
		scene.step_count = 0
	}
}

// tower_defense_scene_fixed_update runs the world speed_multiple times at the
// fixed step. The shell pause skips this callback.
tower_defense_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Tower_Defense_Scene_Data)
	steps := clamp(scene.speed, 1, TD_MAX_SPEED)
	start := time.tick_now()
	for _ in 0 ..< steps {
		td_world_step(&scene.world, fixed_delta_time)
	}
	elapsed := time.tick_diff(start, time.tick_now())
	scene.step_ms += time.duration_seconds(elapsed) * 1000
	scene.step_count += steps
}

// tower_defense_scene_draw draws the maze, the towers, the enemies, the
// minimap, and the HUD.
tower_defense_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Tower_Defense_Scene_Data)
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	td_scene_draw_board(scene)
	td_scene_draw_hover(scene, engine_state)
	td_scene_draw_actors(scene)
	engine.camera_end()

	td_scene_draw_minimap(scene, engine_state)
	td_scene_draw_hud(ctx, scene, game_data, engine_state)
	td_scene_draw_result(ctx, scene, game_data)
}

// tower_defense_scene_destroy frees the world and the minimap.
tower_defense_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Tower_Defense_Scene_Data)
	if scene.has_minimap {
		engine.minimap_destroy(&scene.minimap)
	}
	td_world_destroy(&scene.world)
}

// tower_defense_scene_create returns the tower defense scene.
tower_defense_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Tower_Defense_Scene_Data{},
		scene_init = tower_defense_scene_init,
		scene_update = tower_defense_scene_update,
		scene_fixed_update = tower_defense_scene_fixed_update,
		scene_draw = tower_defense_scene_draw,
		scene_destroy = tower_defense_scene_destroy,
	}
}

// td_scene_messagef copies a formatted message into the scene buffer.
@(private)
td_scene_messagef :: proc(scene: ^Tower_Defense_Scene_Data, format: string, args: ..any) {
	message := fmt.bprintf(scene.message_buf[:], format, ..args)
	scene.message = message
}

// td_scene_pan_camera moves the camera with WASD, the arrow keys, or the left
// stick.
@(private)
td_scene_pan_camera :: proc(engine_state: ^engine.Engine_State) {
	input := &engine_state.input_manager
	pan := engine.Vec2 {
		example_gamepad_axis(input, .Left_Stick_X),
		example_gamepad_axis(input, .Left_Stick_Y),
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .W) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Up) {
		pan.y -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .S) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Down) {
		pan.y += 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		pan.x -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		pan.x += 1
	}
	if engine.vec_length_squared(pan) > 1 {
		pan = engine.vec_normalize(pan)
	}
	camera := &engine_state.camera
	camera.target += pan * TD_CAMERA_PAN_SPEED * engine_state.time.delta
	camera.target.x = clamp(camera.target.x, 0, f32(TD_WORLD_SIZE))
	camera.target.y = clamp(camera.target.y, 0, f32(TD_WORLD_SIZE))
}

// td_scene_apply_gamepad_zoom adjusts and returns the scene zoom from the
// trigger difference.
@(private)
td_scene_apply_gamepad_zoom :: proc(
	scene: ^Tower_Defense_Scene_Data,
	input: ^engine.Input_Manager,
	delta_time: f32,
) -> f32 {
	trigger_delta :=
		example_gamepad_axis(input, .Right_Trigger) - example_gamepad_axis(input, .Left_Trigger)
	if trigger_delta != 0 {
		scene.camera_zoom = clamp(
			scene.camera_zoom + trigger_delta * TD_ZOOM_SPEED * delta_time,
			TD_ZOOM_MIN,
			TD_ZOOM_MAX,
		)
	}
	return scene.camera_zoom
}

// td_scene_update_gamepad_cursor moves the tile cursor with the D-pad and
// repeats a held direction.
@(private)
td_scene_update_gamepad_cursor :: proc(
	scene: ^Tower_Defense_Scene_Data,
	input: ^engine.Input_Manager,
	delta_time: f32,
) {
	held_dx, held_dy := example_gamepad_dpad_held_direction(input)
	dx, dy := example_gamepad_nav_update_direction(
		&scene.gamepad_nav,
		held_dx,
		held_dy,
		delta_time,
	)
	if dx == 0 && dy == 0 {
		return
	}
	scene.cursor.x = clamp(scene.cursor.x + int(dx), 0, TD_GRID_SIZE - 1)
	scene.cursor.y = clamp(scene.cursor.y + int(dy), 0, TD_GRID_SIZE - 1)
	scene.gamepad_cursor_active = true
}

// td_scene_select_build_mode selects one build mode and sets the status
// message.
@(private)
td_scene_select_build_mode :: proc(scene: ^Tower_Defense_Scene_Data, mode: Td_Build_Mode) {
	scene.world.selected = mode
	switch mode {
	case .Wall:
		scene.message = "Build wall selected."
	case .Rapid:
		scene.message = "Rapid tower selected."
	case .Slow:
		scene.message = "Slow tower selected."
	case .Splash:
		scene.message = "Splash tower selected."
	case .Erase:
		scene.message = "Erase selected."
	}
}

// td_scene_cycle_build_mode advances the build mode through the five options.
@(private)
td_scene_cycle_build_mode :: proc(scene: ^Tower_Defense_Scene_Data) {
	next := Td_Build_Mode.Wall
	switch scene.world.selected {
	case .Wall:
		next = .Rapid
	case .Rapid:
		next = .Slow
	case .Slow:
		next = .Splash
	case .Splash:
		next = .Erase
	case .Erase:
		next = .Wall
	}
	td_scene_select_build_mode(scene, next)
}

// td_scene_adjust_speed changes the game speed within the 1x to 4x range.
@(private)
td_scene_adjust_speed :: proc(scene: ^Tower_Defense_Scene_Data, amount: int) {
	scene.speed = clamp(scene.speed + amount, 1, TD_MAX_SPEED)
}

// td_scene_build_tile builds or erases at a tile and reports the result.
@(private)
td_scene_build_tile :: proc(
	scene: ^Tower_Defense_Scene_Data,
	game_data: ^Example_Data,
	tile: engine.Tile_Position,
	mode: Td_Build_Mode,
) -> Td_Build_Result {
	result := td_world_build(&scene.world, tile, mode)
	td_scene_messagef(scene, "%s", td_build_result_text(result))
	if mode == .Erase {
		if result == .Ok {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
		}
		return result
	}
	switch result {
	case .Ok:
		example_play_sfx(game_data, game_data.assets.click, 0.5)
	case .No_Gold, .Blocks_Path:
		example_play_sfx(game_data, game_data.assets.hit, 0.5)
	case .Out_Of_Bounds, .Locked_Tile, .Occupied, .Empty:
	}
	return result
}

// td_scene_start_next_wave starts the next wave and reports the new wave.
@(private)
td_scene_start_next_wave :: proc(scene: ^Tower_Defense_Scene_Data, game_data: ^Example_Data) {
	if td_world_next_wave(&scene.world) {
		td_scene_messagef(scene, "Wave %d started.", scene.world.wave)
		example_play_sfx(game_data, game_data.assets.click, 0.5)
	}
}

// td_scene_handle_gamepad_actions runs the face button and shoulder controls.
@(private)
td_scene_handle_gamepad_actions :: proc(
	scene: ^Tower_Defense_Scene_Data,
	input: ^engine.Input_Manager,
	game_data: ^Example_Data,
) {
	if example_gamepad_button_went_down(input, .Right_Face_Down) {
		scene.gamepad_cursor_active = true
		_ = td_scene_build_tile(scene, game_data, scene.cursor, scene.world.selected)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Right) {
		scene.gamepad_cursor_active = true
		_ = td_scene_build_tile(scene, game_data, scene.cursor, .Erase)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Left) {
		scene.gamepad_cursor_active = true
		td_scene_cycle_build_mode(scene)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Up) {
		scene.gamepad_cursor_active = true
		td_scene_start_next_wave(scene, game_data)
	}
	if example_gamepad_button_went_down(input, .Left_Shoulder) {
		td_scene_adjust_speed(scene, -1)
	}
	if example_gamepad_button_went_down(input, .Right_Shoulder) {
		td_scene_adjust_speed(scene, 1)
	}
}

// td_scene_camera_view returns the world rectangle the camera sees.
@(private)
td_scene_camera_view :: proc(engine_state: ^engine.Engine_State) -> engine.Rect {
	screen := engine.screen_get_size()
	top_left := engine.camera_screen_to_world(engine_state.camera, {0, 0})
	bottom_right := engine.camera_screen_to_world(engine_state.camera, screen)
	minimum := engine.Vec2{min(top_left.x, bottom_right.x), min(top_left.y, bottom_right.y)}
	maximum := engine.Vec2{max(top_left.x, bottom_right.x), max(top_left.y, bottom_right.y)}
	return {minimum.x, minimum.y, maximum.x - minimum.x, maximum.y - minimum.y}
}

// td_scene_tile_rect returns the world rect of one tile.
@(private)
td_scene_tile_rect :: proc(tile: engine.Tile_Position) -> engine.Rect {
	return {f32(tile.x * TD_TILE_SIZE), f32(tile.y * TD_TILE_SIZE), TD_TILE_SIZE, TD_TILE_SIZE}
}

// td_scene_tower_color returns the draw color of one tower type.
@(private)
td_scene_tower_color :: proc(kind: Td_Tower_Kind) -> engine.Color {
	switch kind {
	case .Rapid:
		return TD_RAPID_DRAW_COLOR
	case .Slow:
		return TD_SLOW_DRAW_COLOR
	case .Splash:
		return TD_SPLASH_DRAW_COLOR
	case .None:
		return engine.COLOR_WHITE
	}
	return engine.COLOR_WHITE
}

// td_scene_draw_board draws the ground, the grid, the walls, the towers, and the
// entrance and exit markers.
@(private)
td_scene_draw_board :: proc(scene: ^Tower_Defense_Scene_Data) {
	world := &scene.world
	engine.shapes_draw_rectangle({0, 0, f32(TD_WORLD_SIZE), f32(TD_WORLD_SIZE)}, TD_GROUND_COLOR)
	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			if (x + y) % 2 == 0 {
				continue
			}
			engine.shapes_draw_rectangle(td_scene_tile_rect({x, y}), TD_GROUND_ALT_COLOR)
		}
	}

	for index in 0 ..= TD_GRID_SIZE {
		position := f32(index * TD_TILE_SIZE)
		engine.shapes_draw_line({position, 0}, {position, f32(TD_WORLD_SIZE)}, 1, TD_GRID_COLOR)
		engine.shapes_draw_line({0, position}, {f32(TD_WORLD_SIZE), position}, 1, TD_GRID_COLOR)
	}

	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			tile, found := engine.world_map_get(&world.tile_map, {x, y})
			if !found || tile == .Ground {
				continue
			}
			rect := td_scene_tile_rect({x, y})
			engine.shapes_draw_rectangle(rect, TD_WALL_COLOR)
			engine.shapes_draw_rectangle_outline(rect, 1, TD_WALL_EDGE_COLOR)
			tower := world.towers[y][x]
			if tower.kind != .None {
				td_scene_draw_tower(rect, tower)
			}
		}
	}

	entrance := td_scene_tile_rect(TD_ENTRANCE)
	exit := td_scene_tile_rect(TD_EXIT)
	engine.shapes_draw_rectangle(entrance, TD_ENTRANCE_DRAW_COLOR)
	engine.shapes_draw_rectangle_outline(entrance, 2, engine.COLOR_LIGHT_GREEN)
	engine.shapes_draw_rectangle(exit, TD_EXIT_DRAW_COLOR)
	engine.shapes_draw_rectangle_outline(exit, 2, engine.COLOR_LIGHT_YELLOW)
}

// td_scene_draw_tower draws one tower on its cell.
@(private)
td_scene_draw_tower :: proc(rect: engine.Rect, tower: Td_Tower) {
	center := engine.rect_middle_point(rect)
	color := td_scene_tower_color(tower.kind)
	switch tower.kind {
	case .Rapid:
		engine.shapes_draw_circle(center, 14, color, 12)
		engine.shapes_draw_circle(center, 5, engine.COLOR_WHITE, 8)
	case .Slow:
		engine.shapes_draw_rectangle({rect.x + 14, rect.y + 18, rect.w - 28, rect.h - 36}, color)
		engine.shapes_draw_rectangle_outline(
			{rect.x + 14, rect.y + 18, rect.w - 28, rect.h - 36},
			2,
			engine.COLOR_WHITE,
		)
	case .Splash:
		engine.shapes_draw_circle(center, 16, color, 10)
		engine.shapes_draw_circle_outline(center, 10, 2, engine.COLOR_WHITE, 10)
	case .None:
	}
	tip := center + engine.vec_from_angle(tower.angle) * 24
	engine.shapes_draw_line(center, tip, 3, engine.COLOR_WHITE)
}

// td_scene_draw_hover draws the mouse hover cursor, the gamepad cursor, and the
// tower range preview.
@(private)
td_scene_draw_hover :: proc(scene: ^Tower_Defense_Scene_Data, engine_state: ^engine.Engine_State) {
	world := &scene.world
	mouse := engine.mouse_get_position()
	if !td_scene_point_in_hud(mouse) && !td_scene_point_in_minimap(mouse) {
		position := engine.mouse_get_world_position(&engine_state.camera)
		tile := td_world_tile_at(world, position)
		td_scene_draw_tile_hover(scene, tile, 2)
	}
	if scene.gamepad_cursor_active {
		td_scene_draw_tile_hover(scene, scene.cursor, 3)
	}
}

// td_scene_draw_tile_hover draws an outline and range preview for one tile.
@(private)
td_scene_draw_tile_hover :: proc(
	scene: ^Tower_Defense_Scene_Data,
	tile: engine.Tile_Position,
	thickness: f32,
) {
	world := &scene.world
	if !td_world_tile_in_bounds(tile) {
		return
	}
	rect := td_scene_tile_rect(tile)
	color := engine.COLOR_LIGHT_GREEN
	if tile == TD_ENTRANCE || tile == TD_EXIT {
		color = engine.COLOR_RED
	} else if world.selected == .Erase {
		color = engine.COLOR_ORANGE
	} else if world.gold < td_build_cost(world.selected) {
		color = engine.COLOR_RED
	}
	engine.shapes_draw_rectangle_outline(rect, thickness, color)

	if world.selected != .Wall && world.selected != .Erase {
		stats := td_tower_stats(_td_mode_tower_kind(world.selected))
		engine.shapes_draw_circle_outline(
			engine.rect_middle_point(rect),
			stats.range,
			1,
			engine.Color{color.r, color.g, color.b, 90},
			48,
		)
	}
}

// td_scene_draw_actors draws the enemies and the projectiles.
@(private)
td_scene_draw_actors :: proc(scene: ^Tower_Defense_Scene_Data) {
	world := &scene.world

	iterator := engine.object_pool_iterator_make(&world.enemies)
	for {
		enemy, _, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		radius: f32 = enemy.kind == .Brute ? 13 : 9
		color := enemy.kind == .Brute ? TD_BRUTE_DRAW_COLOR : TD_RUNNER_DRAW_COLOR
		engine.shapes_draw_circle(enemy.position, radius, color, 12)
		engine.shapes_draw_circle_outline(enemy.position, radius, 2, engine.COLOR_BLACK, 12)
		hp_width := radius * 2
		hp_fraction := clamp(enemy.hp / enemy.max_hp, 0, 1)
		engine.shapes_draw_rectangle(
			{
				enemy.position.x - hp_width / 2,
				enemy.position.y - radius - 8,
				hp_width * hp_fraction,
				3,
			},
			engine.COLOR_GREEN,
		)
	}

	projectile_iterator := engine.object_pool_iterator_make(&world.projectiles)
	for {
		projectile, _, ok := engine.object_pool_iterate(&projectile_iterator)
		if !ok {
			break
		}
		radius: f32 = projectile.splash > 0 ? 6 : 4
		engine.shapes_draw_circle(
			projectile.position,
			radius,
			td_scene_tower_color(projectile.kind),
			8,
		)
	}
}

// td_scene_draw_minimap draws the shared minimap widget and pans to a click.
@(private)
td_scene_draw_minimap :: proc(
	scene: ^Tower_Defense_Scene_Data,
	engine_state: ^engine.Engine_State,
) {
	if !scene.has_minimap || scene.minimap.texture == engine.TEXTURE_NONE {
		return
	}
	view := td_scene_camera_view(engine_state)
	world_position, clicked := engine.ui_minimap(
		&engine_state.ui.ctx,
		&scene.minimap,
		view,
		{
			id = "tower_defense_minimap",
			pixel_scale = TD_MINIMAP_SCALE,
			tile_size = TD_TILE_SIZE,
			anchor = .Bottom_Right,
			margin = EXAMPLE_PANEL_MARGIN,
		},
	)
	if clicked {
		engine_state.camera.target = {
			clamp(world_position.x, 0, f32(TD_WORLD_SIZE)),
			clamp(world_position.y, 0, f32(TD_WORLD_SIZE)),
		}
	}
}

// td_scene_hud_rect returns the HUD panel rect.
@(private)
td_scene_hud_rect :: proc() -> engine.UI_Rect {
	return engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{TD_HUD_WIDTH, TD_HUD_HEIGHT},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
}

// td_scene_point_in_hud reports whether a logical point is over the HUD.
@(private)
td_scene_point_in_hud :: proc(point: engine.Vec2) -> bool {
	rect := td_scene_hud_rect()
	return(
		point.x >= f32(rect.x) &&
		point.x < f32(rect.x + rect.w) &&
		point.y >= f32(rect.y) &&
		point.y < f32(rect.y + rect.h) \
	)
}

// td_scene_point_in_minimap reserves the bottom-right corner for the minimap.
@(private)
td_scene_point_in_minimap :: proc(point: engine.Vec2) -> bool {
	screen := engine.screen_get_size()
	return point.x >= screen.x - TD_MINIMAP_RESERVED && point.y >= screen.y - TD_MINIMAP_RESERVED
}

// td_scene_draw_hud draws the economy, the build controls, the speed control,
// the wave control, and the save buttons.
@(private)
td_scene_draw_hud :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Tower_Defense_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	world := &scene.world
	rect := td_scene_hud_rect()
	if engine.ui_hud_window(ctx, "Tower defense", rect, {.RESPONSIVE}) {
		buf: [128]u8
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.bprintf(
				buf[:],
				"Gold %d   Lives %d   Wave %d/%d",
				world.gold,
				world.lives,
				world.wave,
				TD_MAX_WAVES,
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.bprintf(
				buf[:],
				"Enemies %d   Cleared %d   Speed %dx",
				engine.object_pool_len(world.enemies),
				world.waves_cleared,
				scene.speed,
			),
		)

		engine.ui_begin_groupbox(ctx, "Build")
		td_scene_build_button(ctx, scene, .Wall, "1  Wall          6g")
		td_scene_build_button(ctx, scene, .Rapid, "2  Rapid        45g")
		td_scene_build_button(ctx, scene, .Slow, "3  Slow         75g")
		td_scene_build_button(ctx, scene, .Splash, "4  Splash       95g")
		td_scene_build_button(ctx, scene, .Erase, "5  Erase")
		engine.ui_end_groupbox(ctx)

		engine.ui_layout_row(ctx, {-1, -1, -1})
		if .SUBMIT in engine.ui_button(ctx, "1x") {
			scene.speed = 1
		}
		if .SUBMIT in engine.ui_button(ctx, "2x") {
			scene.speed = 2
		}
		if .SUBMIT in engine.ui_button(ctx, "4x") {
			scene.speed = 4
		}

		engine.ui_layout_row(ctx, {-1})
		wave_label := world.wave_active ? "Wave running" : "Start next wave (Space)"
		if .SUBMIT in engine.ui_button(ctx, wave_label) {
			td_scene_start_next_wave(scene, game_data)
		}

		engine.ui_layout_row(ctx, {-1, -1})
		if .SUBMIT in engine.ui_button(ctx, "Build demo") {
			td_world_build_demo(world)
			td_scene_messagef(scene, "Demo maze built.")
			example_play_sfx(game_data, game_data.assets.click, 0.5)
		}
		if .SUBMIT in engine.ui_button(ctx, "Reset") {
			td_world_reset(world)
			td_scene_messagef(scene, "Grid reset.")
			example_play_sfx(game_data, game_data.assets.click, 0.5)
		}

		engine.ui_layout_row(ctx, {-1, -1})
		if .SUBMIT in engine.ui_button(ctx, "Save") {
			if engine.save_error_ok(td_world_save(world)) {
				td_scene_messagef(scene, "Maze, towers, and wave saved.")
			} else {
				td_scene_messagef(scene, "Could not save.")
			}
		}
		if .SUBMIT in engine.ui_button(ctx, "Load") {
			_, load_error := td_world_load(world)
			if engine.save_error_ok(load_error) {
				td_scene_messagef(scene, "Maze, towers, and wave loaded.")
			} else if load_error.kind == .Not_Found {
				td_scene_messagef(scene, "No saved maze yet.")
			} else {
				td_scene_messagef(scene, "Could not load.")
			}
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, scene.message)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Left click builds. Right click erases.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "WASD pans. - and = change speed.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Gamepad: left stick pans, triggers zoom, D-pad aims cursor.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Gamepad: A build, B erase, X mode, Y wave, LB/RB speed.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "P or Escape pauses the shell.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.bprintf(
				buf[:],
				"Field builds %d   Camera %.0f,%.0f",
				world.field_builds,
				engine_state.camera.target.x,
				engine_state.camera.target.y,
			),
		)

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			example_shell_transition_start(game_data, .Launcher)
		}
	}
}

// td_scene_build_button selects one build mode. The selected mode gets a marker.
@(private)
td_scene_build_button :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Tower_Defense_Scene_Data,
	mode: Td_Build_Mode,
	label: string,
) {
	engine.ui_layout_row(ctx, {-1})
	text: [96]u8
	shown := label
	if scene.world.selected == mode {
		shown = fmt.bprintf(text[:], "> %s", label)
	}
	if .SUBMIT in engine.ui_button(ctx, shown) {
		scene.world.selected = mode
	}
}

// td_scene_draw_result draws the victory or game over panel.
@(private)
td_scene_draw_result :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Tower_Defense_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	if !world.game_over && !world.finished {
		return
	}
	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{360, 150},
		.Middle_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Tower defense result", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			world.game_over ? "Game over. The entrance fell." : "Victory. Every wave cleared.",
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.bprintf(
				scene.message_buf[:],
				"Waves cleared %d   Kills %d   Lives %d",
				world.waves_cleared,
				world.kills,
				world.lives,
			),
		)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in
		   engine.ui_button(ctx, "Play again", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
			td_world_reset(world)
			td_scene_messagef(scene, "Grid reset.")
			example_play_sfx(game_data, game_data.assets.click, 0.5)
		}
	}
}
