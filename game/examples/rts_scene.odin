package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// Rts scene presentation constants.
RTS_CAMERA_PAN_SPEED :: 420
RTS_ZOOM_SPEED :: 1.2
RTS_ZOOM_MIN :: 0.4
RTS_ZOOM_MAX :: 2.0
RTS_CURSOR_SELECT_RADIUS :: RTS_TILE_SIZE * 2
RTS_MINIMAP_SCALE :: 4
RTS_MINIMAP_REFRESH_SECONDS :: 0.1
RTS_MINIMAP_MARGIN :: 16
RTS_GROUND_COLOR :: engine.Color{40, 72, 50, 255}
RTS_WALL_DRAW_COLOR :: engine.Color{104, 86, 68, 255}
RTS_GRID_LINE_COLOR :: engine.Color{32, 56, 40, 255}

// Rts_Scene_Data owns the world, the minimap, and the drag box state.
Rts_Scene_Data :: struct {
	world:                 Rts_World,
	minimap:               engine.Minimap,
	has_minimap:           bool,
	minimap_timer:         f32,
	drag_start:            engine.Vec2,
	dragging:              bool,
	camera_initialized:    bool,
	camera_zoom:           f32,
	gamepad_cursor:        engine.Vec2,
	gamepad_cursor_active: bool,
	gamepad_dragging:      bool,
	gamepad_drag_start:    engine.Vec2,
	gamepad_nav:           Example_Gamepad_Nav,
	message:               string,
	message_buf:           [128]u8,
}

rts_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Rts_Scene_Data)
	rts_world_init(&scene.world, allocator)
	scene.message = "Drag a box around blue units. Right click to move or attack."

	minimap, minimap_error := engine.minimap_init(RTS_MAP_WIDTH, RTS_MAP_HEIGHT, allocator)
	if engine.asset_error_ok(minimap_error) {
		scene.minimap = minimap
		scene.has_minimap = true
	} else {
		message_buf: [256]u8
		engine.logger_warnf(
			"rts: minimap %s",
			engine.asset_error_format(minimap_error, message_buf[:]),
		)
	}
}

rts_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Rts_Scene_Data)
	input := &engine_state.input_manager
	engine_state.camera.mode = .Static
	if !scene.camera_initialized {
		engine_state.camera.target = {f32(RTS_WORLD_WIDTH) / 2, f32(RTS_WORLD_HEIGHT) / 2}
		screen := engine.screen_get_size()
		scene.camera_zoom = clamp(screen.x / f32(RTS_WORLD_WIDTH), 0.5, 1)
		scene.gamepad_cursor = engine_state.camera.target
		scene.camera_initialized = true
	}
	engine_state.camera.zoom = rts_scene_apply_gamepad_zoom(scene, input, engine_state.time.delta)

	rts_scene_pan_camera(engine_state)
	rts_scene_update_gamepad_cursor(scene, input, engine_state.time.delta)

	if !scene.world.wave_sent && scene.world.wave_timer >= RTS_WAVE_DELAY {
		rts_world_send_wave(&scene.world)
		scene.message = "The enemy wave is moving."
	}

	mouse := engine.mouse_get_position()
	over_panel :=
		rts_scene_point_in_hud(mouse) ||
		rts_scene_point_in_minimap(mouse, engine_state.ui.ctx.style.padding)
	world_position := engine.mouse_get_world_position(&engine_state.camera)

	if !over_panel && engine.mouse_button_went_down(input, .Gameplay, .Left) {
		scene.dragging = true
		scene.drag_start = world_position
	}

	if scene.dragging && engine.mouse_button_went_up(input, .Gameplay, .Left) {
		scene.dragging = false
		selected := rts_world_select_box(&scene.world, scene.drag_start, world_position)
		scene.message = fmt.bprintf(scene.message_buf[:], "%d unit(s) selected.", selected)
	}

	if !over_panel && engine.mouse_button_went_down(input, .Gameplay, .Right) {
		rts_scene_order_message(scene, world_position)
	}

	rts_scene_handle_gamepad_actions(scene, input, game_data)

	scene.minimap_timer += engine_state.time.delta
	if scene.minimap_timer >= RTS_MINIMAP_REFRESH_SECONDS {
		scene.minimap_timer = 0
		if scene.has_minimap && scene.minimap.texture != engine.TEXTURE_NONE {
			rts_world_fill_minimap(&scene.world, &scene.minimap, {})
			engine.minimap_upload(&scene.minimap)
		}
	}

	game_data.debug_stats.entities =
		rts_world_alive_count(&scene.world, .Player) + rts_world_alive_count(&scene.world, .Enemy)
	game_data.debug_stats.sprites = rts_world_selected_count(&scene.world)
}

rts_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Rts_Scene_Data)
	rts_world_step(&scene.world, fixed_delta_time)
}

rts_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Rts_Scene_Data)
	world := &scene.world
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	engine.shapes_draw_rectangle(
		{0, 0, f32(RTS_WORLD_WIDTH), f32(RTS_WORLD_HEIGHT)},
		RTS_GROUND_COLOR,
	)
	for y in 0 ..< RTS_MAP_HEIGHT {
		for x in 0 ..< RTS_MAP_WIDTH {
			tile, found := engine.world_map_get(&world.tile_map, {x, y})
			if !found {
				continue
			}
			color := RTS_GROUND_COLOR
			if tile == .Wall {
				color = RTS_WALL_DRAW_COLOR
			}
			rect := engine.Rect {
				f32(x * RTS_TILE_SIZE),
				f32(y * RTS_TILE_SIZE),
				RTS_TILE_SIZE,
				RTS_TILE_SIZE,
			}
			engine.shapes_draw_rectangle(rect, color)
			engine.shapes_draw_rectangle_outline(rect, 1, RTS_GRID_LINE_COLOR)
		}
	}

	rts_scene_draw_paths(world)
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.hp <= 0 {
			continue
		}
		color := unit.team == .Player ? RTS_MINIMAP_PLAYER_COLOR : RTS_MINIMAP_ENEMY_COLOR
		engine.shapes_draw_circle(unit.position, RTS_UNIT_RADIUS, color, 12)
		engine.shapes_draw_circle_outline(
			unit.position,
			RTS_UNIT_RADIUS,
			2,
			engine.COLOR_BLACK,
			12,
		)
		if unit.selected {
			engine.shapes_draw_circle_outline(
				unit.position,
				RTS_UNIT_RADIUS + 5,
				2,
				engine.COLOR_YELLOW,
				12,
			)
		}
		hp_width: f32 = RTS_UNIT_RADIUS * 2
		hp_fraction := f32(unit.hp) / f32(unit.max_hp)
		engine.shapes_draw_rectangle(
			{
				unit.position.x - hp_width / 2,
				unit.position.y - RTS_UNIT_RADIUS - 7,
				hp_width * hp_fraction,
				3,
			},
			engine.COLOR_GREEN,
		)
	}
	if scene.dragging {
		mouse := engine.mouse_get_world_position(&engine_state.camera)
		rect := rts_scene_rect(scene.drag_start, mouse)
		engine.shapes_draw_rectangle(rect, engine.Color{80, 150, 240, 40})
		engine.shapes_draw_rectangle_outline(rect, 1, engine.COLOR_LIGHT_BLUE)
	}
	if scene.gamepad_dragging {
		rect := rts_scene_rect(scene.gamepad_drag_start, scene.gamepad_cursor)
		engine.shapes_draw_rectangle(rect, engine.Color{80, 150, 240, 40})
		engine.shapes_draw_rectangle_outline(rect, 1, engine.COLOR_LIGHT_BLUE)
	}
	if scene.gamepad_cursor_active {
		engine.shapes_draw_circle_outline(scene.gamepad_cursor, 10, 2, engine.COLOR_YELLOW, 16)
		engine.shapes_draw_circle(scene.gamepad_cursor, 3, engine.COLOR_WHITE, 8)
	}
	engine.camera_end()

	rts_scene_draw_minimap(scene, engine_state)
	rts_scene_hud_draw(ctx, scene, game_data, engine_state)
}

rts_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Rts_Scene_Data)
	if scene.has_minimap {
		engine.minimap_destroy(&scene.minimap)
	}
	rts_world_destroy(&scene.world)
}

rts_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Rts_Scene_Data{},
		scene_init = rts_scene_init,
		scene_fixed_update = rts_scene_fixed_update,
		scene_update = rts_scene_update,
		scene_draw = rts_scene_draw,
		scene_destroy = rts_scene_destroy,
	}
}

// rts_scene_pan_camera moves the camera with WASD, the arrow keys, or the left
// stick.
@(private)
rts_scene_pan_camera :: proc(engine_state: ^engine.Engine_State) {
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
	camera.target += pan * RTS_CAMERA_PAN_SPEED * engine_state.time.delta
	camera.target.x = clamp(camera.target.x, 0, f32(RTS_WORLD_WIDTH))
	camera.target.y = clamp(camera.target.y, 0, f32(RTS_WORLD_HEIGHT))
}

// rts_scene_apply_gamepad_zoom adjusts and returns the scene zoom from the
// trigger difference.
@(private)
rts_scene_apply_gamepad_zoom :: proc(
	scene: ^Rts_Scene_Data,
	input: ^engine.Input_Manager,
	delta_time: f32,
) -> f32 {
	trigger_delta :=
		example_gamepad_axis(input, .Right_Trigger) - example_gamepad_axis(input, .Left_Trigger)
	if trigger_delta != 0 {
		scene.camera_zoom = clamp(
			scene.camera_zoom + trigger_delta * RTS_ZOOM_SPEED * delta_time,
			RTS_ZOOM_MIN,
			RTS_ZOOM_MAX,
		)
	}
	return scene.camera_zoom
}

// rts_scene_update_gamepad_cursor moves the world cursor in tile steps with the
// D-pad and repeats a held direction.
@(private)
rts_scene_update_gamepad_cursor :: proc(
	scene: ^Rts_Scene_Data,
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
	scene.gamepad_cursor.x = clamp(
		scene.gamepad_cursor.x + f32(dx * RTS_TILE_SIZE),
		0,
		f32(RTS_WORLD_WIDTH),
	)
	scene.gamepad_cursor.y = clamp(
		scene.gamepad_cursor.y + f32(dy * RTS_TILE_SIZE),
		0,
		f32(RTS_WORLD_HEIGHT),
	)
	scene.gamepad_cursor_active = true
}

// rts_scene_select_cursor_box selects units in a cursor drag box. A tiny box
// falls back to the nearest living player unit within the select radius.
@(private)
rts_scene_select_cursor_box :: proc(
	scene: ^Rts_Scene_Data,
	corner_a, corner_b: engine.Vec2,
) -> int {
	selected := rts_world_select_box(&scene.world, corner_a, corner_b)
	rect := rts_scene_rect(corner_a, corner_b)
	if selected > 0 || rect.w >= 8 || rect.h >= 8 {
		return selected
	}
	center := (corner_a + corner_b) / 2
	return rts_scene_select_nearest_player(scene, center, f32(RTS_CURSOR_SELECT_RADIUS))
}

// rts_scene_select_nearest_player selects the nearest living player unit within
// radius and returns the selected count.
@(private)
rts_scene_select_nearest_player :: proc(
	scene: ^Rts_Scene_Data,
	position: engine.Vec2,
	radius: f32,
) -> int {
	best_index := -1
	best_distance := radius * radius
	for index in 0 ..< scene.world.unit_count {
		unit := scene.world.units[index]
		if unit.team != .Player || unit.hp <= 0 {
			continue
		}
		distance := engine.vec_length_squared(unit.position - position)
		if distance <= best_distance {
			best_distance = distance
			best_index = index
		}
	}
	if best_index < 0 {
		return 0
	}
	scene.world.units[best_index].selected = true
	return 1
}

// rts_scene_order_at issues an attack on a nearby enemy or a move to a point.
@(private)
rts_scene_order_at :: proc(
	scene: ^Rts_Scene_Data,
	position: engine.Vec2,
) -> (
	ordered: int,
	attacked: bool,
) {
	target := rts_scene_enemy_at(scene, position)
	if target >= 0 {
		ordered = rts_world_command_attack(&scene.world, target)
		attacked = true
		return ordered, attacked
	}
	ordered = rts_world_command_move(&scene.world, position)
	return ordered, attacked
}

// rts_scene_order_message orders selected units at a point and sets the status
// message.
@(private)
rts_scene_order_message :: proc(scene: ^Rts_Scene_Data, position: engine.Vec2) {
	ordered, attacked := rts_scene_order_at(scene, position)
	if ordered > 0 {
		if attacked {
			scene.message = fmt.bprintf(scene.message_buf[:], "%d unit(s) attacking.", ordered)
		} else {
			scene.message = fmt.bprintf(scene.message_buf[:], "%d unit(s) moving.", ordered)
		}
	} else {
		scene.message = "Select blue units first."
	}
}

// rts_scene_clear_selection deselects every unit.
@(private)
rts_scene_clear_selection :: proc(scene: ^Rts_Scene_Data) {
	for index in 0 ..< scene.world.unit_count {
		scene.world.units[index].selected = false
	}
	scene.message = "Selection cleared."
}

// rts_scene_select_all_players selects every living player unit.
@(private)
rts_scene_select_all_players :: proc(scene: ^Rts_Scene_Data) -> int {
	selected := rts_world_select_box(
		&scene.world,
		{0, 0},
		{f32(RTS_WORLD_WIDTH), f32(RTS_WORLD_HEIGHT)},
	)
	scene.message = fmt.bprintf(scene.message_buf[:], "%d unit(s) selected.", selected)
	return selected
}

// rts_scene_send_wave starts the enemy wave early and sets the status message.
@(private)
rts_scene_send_wave :: proc(scene: ^Rts_Scene_Data) -> bool {
	if rts_world_send_wave(&scene.world) > 0 {
		scene.message = "The enemy wave is moving."
		return true
	}
	return false
}

// rts_scene_handle_gamepad_actions runs the face button and shoulder controls.
@(private)
rts_scene_handle_gamepad_actions :: proc(
	scene: ^Rts_Scene_Data,
	input: ^engine.Input_Manager,
	game_data: ^Example_Data,
) {
	if example_gamepad_button_went_down(input, .Right_Face_Down) {
		scene.gamepad_dragging = true
		scene.gamepad_drag_start = scene.gamepad_cursor
		scene.gamepad_cursor_active = true
	}
	if scene.gamepad_dragging && example_gamepad_button_went_up(input, .Right_Face_Down) {
		scene.gamepad_dragging = false
		selected := rts_scene_select_cursor_box(
			scene,
			scene.gamepad_drag_start,
			scene.gamepad_cursor,
		)
		scene.message = fmt.bprintf(scene.message_buf[:], "%d unit(s) selected.", selected)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Left) {
		scene.gamepad_cursor_active = true
		rts_scene_order_message(scene, scene.gamepad_cursor)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Right) {
		scene.gamepad_cursor_active = true
		rts_scene_clear_selection(scene)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Up) {
		scene.gamepad_cursor_active = true
		if rts_scene_send_wave(scene) {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
		}
	}
	if example_gamepad_button_went_down(input, .Left_Shoulder) {
		scene.gamepad_cursor_active = true
		_ = rts_scene_select_all_players(scene)
	}
}

// rts_scene_enemy_at returns the living enemy under a world point, or -1.
@(private)
rts_scene_enemy_at :: proc(scene: ^Rts_Scene_Data, position: engine.Vec2) -> int {
	best := -1
	best_distance: f32 = (RTS_UNIT_RADIUS + 8) * (RTS_UNIT_RADIUS + 8)
	for index in 0 ..< scene.world.unit_count {
		unit := scene.world.units[index]
		if unit.team != .Enemy || unit.hp <= 0 {
			continue
		}
		distance := engine.vec_length_squared(unit.position - position)
		if distance <= best_distance {
			best_distance = distance
			best = index
		}
	}
	return best
}

// rts_scene_camera_view returns the world rectangle the camera sees.
@(private)
rts_scene_camera_view :: proc(engine_state: ^engine.Engine_State) -> engine.Rect {
	screen := engine.screen_get_size()
	top_left := engine.camera_screen_to_world(engine_state.camera, {0, 0})
	bottom_right := engine.camera_screen_to_world(engine_state.camera, screen)
	minimum := engine.Vec2{min(top_left.x, bottom_right.x), min(top_left.y, bottom_right.y)}
	maximum := engine.Vec2{max(top_left.x, bottom_right.x), max(top_left.y, bottom_right.y)}
	return {minimum.x, minimum.y, maximum.x - minimum.x, maximum.y - minimum.y}
}

// rts_scene_rect returns the normalized rectangle between two points.
@(private)
rts_scene_rect :: proc(a, b: engine.Vec2) -> engine.Rect {
	return {min(a.x, b.x), min(a.y, b.y), abs(b.x - a.x), abs(b.y - a.y)}
}

// rts_scene_draw_paths draws the remaining path of selected units.
@(private)
rts_scene_draw_paths :: proc(world: ^Rts_World) {
	points: [RTS_MAX_PATH]engine.Vec2
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if !unit.selected || unit.hp <= 0 || unit.path_len <= 1 {
			continue
		}
		count := 0
		points[count] = unit.position
		count += 1
		for path_index in unit.path_index ..< unit.path_len {
			points[count] = rts_world_tile_center(world, unit.path[path_index])
			count += 1
		}
		engine.shapes_draw_polyline(points[:count], 1, engine.Color{250, 220, 90, 120})
	}
}

// rts_scene_draw_minimap draws the shared minimap widget and centers the camera
// on a click.
@(private)
rts_scene_draw_minimap :: proc(scene: ^Rts_Scene_Data, engine_state: ^engine.Engine_State) {
	if !scene.has_minimap || scene.minimap.texture == engine.TEXTURE_NONE {
		return
	}
	view := rts_scene_camera_view(engine_state)
	world_position, clicked := engine.ui_minimap(
		&engine_state.ui.ctx,
		&scene.minimap,
		view,
		{
			id = "rts_minimap",
			pixel_scale = RTS_MINIMAP_SCALE,
			tile_size = RTS_TILE_SIZE,
			anchor = .Bottom_Right,
			margin = EXAMPLE_PANEL_MARGIN,
		},
	)
	if clicked {
		engine_state.camera.target = {
			clamp(world_position.x, 0, f32(RTS_WORLD_WIDTH)),
			clamp(world_position.y, 0, f32(RTS_WORLD_HEIGHT)),
		}
	}
}

// rts_scene_minimap_rect returns the bottom-right area that holds the minimap
// frame. The update uses it to keep a click from starting a selection box.
@(private)
rts_scene_minimap_rect :: proc(padding: i32) -> engine.Rect {
	screen := engine.screen_get_size()
	width := f32(RTS_MAP_WIDTH * RTS_MINIMAP_SCALE)
	height := f32(RTS_MAP_HEIGHT * RTS_MINIMAP_SCALE)
	frame_padding := f32(padding)
	return {
		screen.x - width - f32(RTS_MINIMAP_MARGIN) - frame_padding,
		screen.y - height - f32(RTS_MINIMAP_MARGIN) - frame_padding,
		width + frame_padding * 2,
		height + frame_padding * 2,
	}
}

@(private)
rts_scene_hud_rect :: proc() -> engine.UI_Rect {
	return engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{380, 250},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
}

@(private)
rts_scene_point_in_hud :: proc(point: engine.Vec2) -> bool {
	rect := rts_scene_hud_rect()
	return(
		point.x >= f32(rect.x) &&
		point.x < f32(rect.x + rect.w) &&
		point.y >= f32(rect.y) &&
		point.y < f32(rect.y + rect.h) \
	)
}

@(private)
rts_scene_point_in_minimap :: proc(point: engine.Vec2, padding: i32) -> bool {
	rect := rts_scene_minimap_rect(padding)
	return engine.rect_is_point_in(point, rect)
}

// rts_scene_hud_draw draws counts, wave control, and the reset button.
@(private)
rts_scene_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Rts_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	rect := rts_scene_hud_rect()
	if engine.ui_hud_window(ctx, "RTS", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Blue %d   Red %d   Selected %d",
				rts_world_alive_count(&scene.world, .Player),
				rts_world_alive_count(&scene.world, .Enemy),
				rts_world_selected_count(&scene.world),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			scene.world.wave_sent ? "Enemy wave: moving" : fmt.tprintf("Enemy wave in %.0f s", max(RTS_WAVE_DELAY - scene.world.wave_timer, 0)),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Time %.1f s   Camera %.0f, %.0f",
				scene.world.elapsed,
				engine_state.camera.target.x,
				engine_state.camera.target.y,
			),
		)

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Send wave now") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			_ = rts_scene_send_wave(scene)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset battle") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			rts_world_reset(&scene.world)
			scene.minimap_timer = 0
			scene.message = "Battle reset."
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, scene.message)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Left drag selects. Right click moves or attacks. WASD pans.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Gamepad: left stick pans, triggers zoom, D-pad aims cursor.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Gamepad: A selects, X orders, B clears, Y wave, LB all.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}
