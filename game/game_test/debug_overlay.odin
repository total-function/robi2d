package game_test

import "../../engine"
import "core:fmt"

DEBUG_OVERLAY_EVENT_LOG_SIZE :: 8
DEBUG_OVERLAY_EVENT_MIN_SECONDS :: 2.0
DEBUG_OVERLAY_EVENT_TEXT_SIZE :: 96
DEBUG_OVERLAY_INPUT_MAX_KEYS :: 8
DEBUG_OVERLAY_INPUT_MAX_BUTTONS :: 8

// Groups events for the log. Consecutive events of one kind collapse into a
// single row, so a held key or a wheel spin does not flood the list.
@(private)
Debug_Overlay_Event_Kind :: enum u8 {
	Key_Down,
	Key_Up,
	Key_Repeat,
	Text_Input,
	Mouse_Down,
	Mouse_Up,
	Mouse_Wheel,
	Mouse_Wheel_Horizontal,
	Gamepad_Down,
	Gamepad_Up,
	Touch_Down,
	Touch_Up,
	Touch_Cancel,
	Window_Close,
	Window_Focused,
	Window_Unfocused,
	Window_Scale,
	Screen_Resize,
}

@(private)
Debug_Overlay_Event_Row :: struct {
	kind:      Debug_Overlay_Event_Kind,
	text_len:  int,
	text:      [DEBUG_OVERLAY_EVENT_TEXT_SIZE]u8,
	count:     int,
	last_seen: f64,
}

@(private)
debug_overlay_visible: bool
@(private)
debug_overlay_event_rows: [DEBUG_OVERLAY_EVENT_LOG_SIZE]Debug_Overlay_Event_Row
@(private)
debug_overlay_event_row_count: int
@(private)
debug_overlay_inspected_id: engine.UI_Id
@(private)
debug_overlay_inspected_kind: engine.UI_Widget_Kind
@(private)
debug_overlay_inspected_rect: engine.UI_Rect
@(private)
debug_overlay_inspected_role: engine.UI_Color_Role = .SURFACE
@(private)
debug_overlay_tab: int
@(private)
debug_overlay_tab_items := []string{"Stats", "Scenes", "Perf", "Events", "Input", "Inspector"}

// F12 toggles the overlay. It runs in the game loop, so it works in every
// scene, even when a scene has no UI of its own.
debug_overlay_toggle_on_key :: proc(engine_state: ^engine.Engine_State) {
	for event in engine_state.input_manager.events {
		#partial switch event_variant in event {
		case engine.Event_Key_Went_Down:
			if event_variant.key == engine.Keyboard_Key.F12 {
				debug_overlay_visible = !debug_overlay_visible
			}
		}
	}
}

// Draws the world-space hitbox visualizer when Settings -> Show Hitboxes is on,
// and draws the Debug overlay window when F12 toggled it visible.
debug_overlay_draw :: proc(engine_state: ^engine.Engine_State) {
	if toggle_hitboxes {
		debug_overlay_draw_hitboxes(engine_state)
	}
	if !debug_overlay_visible {return}

	debug_overlay_log_events(engine_state)

	// The record still describes the scene widget under the mouse, because the
	// overlay has not drawn a widget of its own yet this frame.
	ctx := &engine_state.ui.ctx
	if ctx.inspect_id != 0 {
		debug_overlay_inspected_id = ctx.inspect_id
		debug_overlay_inspected_kind = ctx.inspect_kind
		debug_overlay_inspected_rect = ctx.inspect_rect
		debug_overlay_inspected_role = ctx.inspect_role
	}

	// Outline the inspected widget before the overlay draws its own widgets,
	// which would replace the inspector record.
	if debug_overlay_inspected_id != 0 {
		scale := engine.window_get_scale()
		rect := debug_overlay_inspected_rect
		engine.shapes_draw_rectangle_outline(
			engine.Rect {
				f32(rect.x) * scale,
				f32(rect.y) * scale,
				f32(rect.w) * scale,
				f32(rect.h) * scale,
			},
			2 * scale,
			engine.Color{255, 220, 0, 255},
		)
	}

	// A title bar makes the panel draggable, so it can move off the window that
	// holds the widget being inspected.
	if engine.ui_window(
		ctx,
		"Debug",
		engine.ui_anchor_rect(engine.ui_screen_size(), {380, 440}, .Top_Right, DEMO_PANEL_MARGIN),
		{.NO_CLOSE, .NO_RESIZE, .RESPONSIVE},
	) {
		engine.ui_tab_bar(ctx, debug_overlay_tab_items, &debug_overlay_tab)

		switch debug_overlay_tab {
		case 0:
			debug_overlay_draw_stats(engine_state)
		case 1:
			debug_overlay_draw_scenes(engine_state)
		case 2:
			debug_overlay_draw_perf(engine_state)
		case 3:
			debug_overlay_draw_events(engine_state)
		case 4:
			debug_overlay_draw_input(engine_state)
		case 5:
			debug_overlay_draw_inspector(ctx)
		}
	}
}

@(private)
debug_overlay_event_kind :: proc(
	event: engine.Event,
) -> (
	kind: Debug_Overlay_Event_Kind,
	ok: bool,
) {
	#partial switch event_variant in event {
	case engine.Event_Key_Went_Down:
		return .Key_Down, true
	case engine.Event_Key_Went_Up:
		return .Key_Up, true
	case engine.Event_Key_Repeat:
		return .Key_Repeat, true
	case engine.Event_Text_Input:
		return .Text_Input, true
	case engine.Event_Mouse_Button_Went_Down:
		return .Mouse_Down, true
	case engine.Event_Mouse_Button_Went_Up:
		return .Mouse_Up, true
	case engine.Event_Mouse_Wheel:
		return .Mouse_Wheel, true
	case engine.Event_Mouse_Wheel_Horizontal:
		return .Mouse_Wheel_Horizontal, true
	case engine.Event_Gamepad_Button_Went_Down:
		return .Gamepad_Down, true
	case engine.Event_Gamepad_Button_Went_Up:
		return .Gamepad_Up, true
	case engine.Event_Touch_Went_Down:
		return .Touch_Down, true
	case engine.Event_Touch_Went_Up:
		return .Touch_Up, true
	case engine.Event_Touch_Cancelled:
		return .Touch_Cancel, true
	case engine.Event_Close_Window_Requested:
		return .Window_Close, true
	case engine.Event_Window_Focused:
		return .Window_Focused, true
	case engine.Event_Window_Unfocused:
		return .Window_Unfocused, true
	case engine.Event_Window_Scale_Changed:
		return .Window_Scale, true
	case engine.Event_Screen_Resize:
		return .Screen_Resize, true
	}
	// Mouse moves and touch moves stream every frame. The live mouse position in
	// the stats block covers them without flooding the log.
	return .Key_Down, false
}

@(private)
debug_overlay_log_events :: proc(engine_state: ^engine.Engine_State) {
	now := engine_state.time.elapsed
	for event in engine_state.input_manager.events {
		kind, log_event := debug_overlay_event_kind(event)
		if !log_event {
			continue
		}

		if debug_overlay_event_row_count > 0 {
			newest := &debug_overlay_event_rows[debug_overlay_event_row_count - 1]
			if newest.kind == kind {
				newest.count += 1
				newest.last_seen = now
				newest.text_len = len(fmt.bprintf(newest.text[:], "%v", event))
				continue
			}
		}

		if debug_overlay_event_row_count == DEBUG_OVERLAY_EVENT_LOG_SIZE {
			debug_overlay_shift_event_rows()
			debug_overlay_event_row_count -= 1
		}
		row := &debug_overlay_event_rows[debug_overlay_event_row_count]
		row^ = Debug_Overlay_Event_Row {
			kind      = kind,
			count     = 1,
			last_seen = now,
		}
		row.text_len = len(fmt.bprintf(row.text[:], "%v", event))
		debug_overlay_event_row_count += 1
	}

	// Only the newest row is ever refreshed, so the oldest rows expire from the
	// front once they pass the minimum visible time.
	for debug_overlay_event_row_count > 0 {
		if now - debug_overlay_event_rows[0].last_seen <= DEBUG_OVERLAY_EVENT_MIN_SECONDS {
			break
		}
		debug_overlay_shift_event_rows()
		debug_overlay_event_row_count -= 1
	}
}

@(private)
debug_overlay_shift_event_rows :: proc() {
	for index in 0 ..< debug_overlay_event_row_count - 1 {
		debug_overlay_event_rows[index] = debug_overlay_event_rows[index + 1]
	}
}

@(private)
debug_overlay_draw_stats :: proc(engine_state: ^engine.Engine_State) {
	ctx := &engine_state.ui.ctx
	shared := &game_data
	fps: f32 = 0
	if engine_state.time.delta > 0 {
		fps = 1 / engine_state.time.delta
	}
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("fps: %.0f (%.2f ms)", fps, engine_state.time.delta * 1000),
	)
	debug_overlay_draw_scene_stats(ctx)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"camera: %.0f zoom x%.2f rot %.2f",
			engine_state.camera.target,
			engine_state.camera.zoom,
			engine_state.camera.rotation,
		),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("mouse screen: %.0f", engine.mouse_get_physical_position()),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf("mouse world: %.0f", engine.mouse_get_world_position(&engine_state.camera)),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"screen: %.0f logical / %.0f physical",
			engine.screen_get_size(),
			engine.screen_get_physical_size(),
		),
	)
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"ui drops: %d, containers: %d",
			ctx.last_dropped_commands,
			ctx.last_dropped_containers,
		),
	)
	frame_draw := engine.draw_get_frame_state()
	queued_draw := engine.draw_get_state()
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"draws: %d (%d verts) | batch: %d (%d verts)",
			frame_draw.draw_count,
			frame_draw.vertex_count,
			queued_draw.draw_count,
			queued_draw.vertex_count,
		),
	)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Show Hitboxes", &toggle_hitboxes)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Post FX", &shared.post_process_enabled)
}

@(private)
debug_overlay_draw_scene_stats :: proc(ctx: ^engine.UI_Context) {
	manager := &game_data.scene_manager
	if scene_id, found := manager.current_scene_id.?; found {
		draw_label_size_to_text(ctx, fmt.tprintf("scene: %v (id %d)", scene_id, int(scene_id)))
	} else {
		draw_label_size_to_text(ctx, "scene: none")
	}

	scene := manager.current_scene
	if scene == nil {
		return
	}

	// Pools are per scene, so read the active scene data. A scene without a
	// pool says so instead of showing a stale counter.
	switch &data in scene.scene_data {
	case Start_Scene_Data, End_Scene_Data:
		draw_label_size_to_text(ctx, "pools: none in this scene")
	case Test_Scene_Data:
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"bullets: %d / %d",
				engine.object_pool_len(data.bullet_pool),
				engine.object_pool_cap(data.bullet_pool),
			),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"particles: %d / %d",
				engine.particle_pool_len(&data.particle_pool),
				engine.particle_pool_capacity(&data.particle_pool),
			),
		)
	case World_Scene_Data:
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"bullets: %d / %d",
				engine.object_pool_len(data.bullet_pool),
				engine.object_pool_cap(data.bullet_pool),
			),
		)
	case Physics_Scene_Data:
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"bodies: %d / %d",
				engine.object_pool_len(data.body_pool),
				engine.object_pool_cap(data.body_pool),
			),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("particles: %d (solver)", len(data.solver.particles)),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("bullets: %d / %d", data.bullet_count, PHYSICS_MAX_BULLETS),
		)
	}
}

@(private)
debug_overlay_draw_input :: proc(engine_state: ^engine.Engine_State) {
	ctx := &engine_state.ui.ctx
	input_manager := &engine_state.input_manager

	engine.ui_separator_text(ctx, "Keyboard")
	held_key_count := 0
	for key in engine.Keyboard_Key {
		if key == .None || !engine.keyboard_key_is_held(input_manager, .Global, key) {
			continue
		}
		if held_key_count < DEBUG_OVERLAY_INPUT_MAX_KEYS {
			draw_label_size_to_text(ctx, fmt.tprintf("held: %v", key))
		}
		held_key_count += 1
	}
	if held_key_count == 0 {
		draw_label_size_to_text(ctx, "held: none")
	} else if held_key_count > DEBUG_OVERLAY_INPUT_MAX_KEYS {
		draw_label_size_to_text(
			ctx,
			fmt.tprintf("... %d more", held_key_count - DEBUG_OVERLAY_INPUT_MAX_KEYS),
		)
	}

	engine.ui_separator_text(ctx, "Mouse")
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"pos: %.0f logical / %.0f physical",
			engine.mouse_get_position(),
			engine.mouse_get_physical_position(),
		),
	)
	draw_label_size_to_text(ctx, fmt.tprintf("delta: %.1f", engine.mouse_get_delta()))
	held_button_count := 0
	for button in engine.Mouse_Button {
		if button == .Max || !engine.mouse_button_is_held(input_manager, .Global, button) {
			continue
		}
		draw_label_size_to_text(ctx, fmt.tprintf("held: %v", button))
		held_button_count += 1
	}
	if held_button_count == 0 {
		draw_label_size_to_text(ctx, "held: none")
	}

	engine.ui_separator_text(ctx, "Gamepad")
	draw_label_size_to_text(ctx, fmt.tprintf("connected: %d", engine.input_gamepad_count()))
	for gamepad in 0 ..< engine.GAMEPAD_MAX_COUNT {
		if !engine.gamepad_is_active(gamepad) {
			continue
		}
		draw_label_size_to_text(ctx, fmt.tprintf("pad %d", gamepad))
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"sticks: %.2f,%.2f / %.2f,%.2f",
				engine.gamepad_get_axis(
					input_manager,
					.Global,
					gamepad,
					.Left_Stick_X,
					deadzone = 0,
				),
				engine.gamepad_get_axis(
					input_manager,
					.Global,
					gamepad,
					.Left_Stick_Y,
					deadzone = 0,
				),
				engine.gamepad_get_axis(
					input_manager,
					.Global,
					gamepad,
					.Right_Stick_X,
					deadzone = 0,
				),
				engine.gamepad_get_axis(
					input_manager,
					.Global,
					gamepad,
					.Right_Stick_Y,
					deadzone = 0,
				),
			),
		)
		draw_label_size_to_text(
			ctx,
			fmt.tprintf(
				"triggers: %.2f / %.2f",
				engine.gamepad_get_axis(
					input_manager,
					.Global,
					gamepad,
					.Left_Trigger,
					deadzone = 0,
				),
				engine.gamepad_get_axis(
					input_manager,
					.Global,
					gamepad,
					.Right_Trigger,
					deadzone = 0,
				),
			),
		)
		held_gamepad_button_count := 0
		for button in engine.Gamepad_Button {
			if button == .None ||
			   !engine.gamepad_button_is_held(input_manager, .Global, gamepad, button) {
				continue
			}
			if held_gamepad_button_count < DEBUG_OVERLAY_INPUT_MAX_BUTTONS {
				draw_label_size_to_text(ctx, fmt.tprintf("button: %v", button))
			}
			held_gamepad_button_count += 1
		}
		if held_gamepad_button_count == 0 {
			draw_label_size_to_text(ctx, "buttons: none")
		} else if held_gamepad_button_count > DEBUG_OVERLAY_INPUT_MAX_BUTTONS {
			draw_label_size_to_text(
				ctx,
				fmt.tprintf(
					"... %d more",
					held_gamepad_button_count - DEBUG_OVERLAY_INPUT_MAX_BUTTONS,
				),
			)
		}
	}
}

@(private)
debug_overlay_draw_events :: proc(engine_state: ^engine.Engine_State) {
	ctx := &engine_state.ui.ctx
	engine.ui_separator_text(ctx, "Events")

	if debug_overlay_event_row_count == 0 {
		draw_label_size_to_text(ctx, "none")
	}
	now := engine_state.time.elapsed
	for index := debug_overlay_event_row_count - 1; index >= 0; index -= 1 {
		row := debug_overlay_event_rows[index]
		text := string(row.text[:row.text_len])
		age := max(now - row.last_seen, 0)
		if row.count > 1 {
			draw_label_size_to_text(ctx, fmt.tprintf("%s x%d (%.1fs)", text, row.count, age))
		} else {
			draw_label_size_to_text(ctx, fmt.tprintf("%s (%.1fs)", text, age))
		}
	}

	engine.ui_separator_text(ctx, "Input layers")
	for layer in engine.Input_Layer {
		blocked := !engine.input_is_layer_active(engine_state.input_manager, layer)
		draw_label_size_to_text(ctx, fmt.tprintf("%v: %s", layer, blocked ? "blocked" : "active"))
	}
}

@(private)
debug_overlay_draw_inspector :: proc(ctx: ^engine.UI_Context) {
	engine.ui_separator_text(ctx, "Inspector (UI only)")

	if debug_overlay_inspected_id == 0 {
		draw_label_size_to_text(ctx, "hover a UI widget to inspect it")
		return
	}

	focused := ctx.focus_id == debug_overlay_inspected_id
	draw_label_size_to_text(ctx, fmt.tprintf("id: %v", debug_overlay_inspected_id))
	draw_label_size_to_text(ctx, fmt.tprintf("kind: %v", debug_overlay_inspected_kind))
	draw_label_size_to_text(ctx, fmt.tprintf("role: %v", debug_overlay_inspected_role))
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"rect: %d,%d %dx%d",
			debug_overlay_inspected_rect.x,
			debug_overlay_inspected_rect.y,
			debug_overlay_inspected_rect.w,
			debug_overlay_inspected_rect.h,
		),
	)
	draw_label_size_to_text(ctx, fmt.tprintf("focused: %s", focused ? "yes" : "no"))
}

// debug_overlay_draw_hitboxes draws the camera world bounds, grid cells, pool
// AABBs, and collision pairs in world space when Show Hitboxes is enabled.
@(private)
debug_overlay_draw_hitboxes :: proc(engine_state: ^engine.Engine_State) {
	manager := &game_data.scene_manager
	scene := manager.current_scene
	if scene == nil {
		return
	}

	half_extents := engine.camera_visible_half_extents(
		engine_state.camera,
		engine.screen_get_size(),
	)
	camera_rect := engine.rect_from_center_size(engine_state.camera.target, half_extents * 2)

	engine.camera_begin(engine_state.camera)
	defer engine.camera_end()

	// Camera world rectangle.
	engine.shapes_draw_rectangle_outline(camera_rect, 1, engine.COLOR_CYAN)

	switch &data in scene.scene_data {
	case Start_Scene_Data, End_Scene_Data:
	case Test_Scene_Data:
		debug_overlay_draw_bullet_hitboxes(&data.bullet_pool)
		target_rect := engine.rect_from_center_size(camera_demo_target, {32, 32})
		engine.shapes_draw_rectangle_outline(target_rect, 1, engine.COLOR_YELLOW)
	case World_Scene_Data:
		debug_overlay_draw_world_grid_hitboxes(&data.world_map, engine_state.camera)
		player_rect := engine.rect_from_center_size(
			data.player.position,
			{WORLD_PLAYER_RADIUS * 2, WORLD_PLAYER_RADIUS * 2},
		)
		engine.shapes_draw_rectangle_outline(player_rect, 1, engine.COLOR_LIGHT_GREEN)
		debug_overlay_draw_bullet_hitboxes(&data.bullet_pool)
		debug_overlay_draw_world_collision_pairs(&data)
	case Physics_Scene_Data:
		debug_overlay_draw_physics_grid_hitboxes(&data.world_map, engine_state.camera)
		debug_overlay_draw_physics_body_hitboxes(&data)
	}
}

@(private)
debug_overlay_draw_bullet_hitboxes :: proc(pool: ^Bullet_Pool) {
	it := engine.object_pool_iterator_make(pool)
	for bullet in engine.object_pool_iterate(&it) {
		size := engine.Vec2 {
			max(bullet.texture_atlas_section.source.w, 8),
			max(bullet.texture_atlas_section.source.h, 8),
		}
		rect := engine.rect_from_center_size(bullet.position, size)
		engine.shapes_draw_rectangle_outline(rect, 1, engine.COLOR_LIGHT_RED)
	}
}

@(private)
debug_overlay_draw_world_grid_hitboxes :: proc(
	world_map: ^engine.World_Map(World_Tile),
	camera: engine.Camera,
) {
	tile_min, tile_max := engine.camera_visible_tile_range(
		camera,
		engine.screen_get_size(),
		world_map.tile_size,
	)
	for tile_y in tile_min.y ..= tile_max.y {
		for tile_x in tile_min.x ..= tile_max.x {
			pos := engine.Tile_Position{tile_x, tile_y}
			if !world_tile_position_is_solid(world_map, pos) {
				continue
			}
			rect := engine.world_map_tile_rect(world_map^, pos)
			engine.shapes_draw_rectangle_outline(rect, 1, engine.COLOR_ORANGE)
		}
	}
}

@(private)
debug_overlay_draw_world_collision_pairs :: proc(data: ^World_Scene_Data) {
	player_tile := engine.world_map_pixel_vec_to_tile(data.world_map, data.player.position)
	for offset_y in -1 ..= 1 {
		for offset_x in -1 ..= 1 {
			neighbor := engine.Tile_Position{player_tile.x + offset_x, player_tile.y + offset_y}
			if !world_tile_position_is_solid(&data.world_map, neighbor) {
				continue
			}
			center := world_scene_tile_center(data, neighbor)
			engine.shapes_draw_line(data.player.position, center, 1, engine.COLOR_MAGENTA)
		}
	}
}

@(private)
debug_overlay_draw_physics_grid_hitboxes :: proc(
	world_map: ^engine.World_Map(Physics_Tile),
	camera: engine.Camera,
) {
	tile_min, tile_max := engine.camera_visible_tile_range(
		camera,
		engine.screen_get_size(),
		world_map.tile_size,
	)
	for tile_y in tile_min.y ..= tile_max.y {
		for tile_x in tile_min.x ..= tile_max.x {
			pos := engine.Tile_Position{tile_x, tile_y}
			tile, found := engine.world_map_get(world_map, pos)
			if !found || tile != .Solid {
				continue
			}
			rect := engine.world_map_tile_rect(world_map^, pos)
			engine.shapes_draw_rectangle_outline(rect, 1, engine.COLOR_ORANGE)
		}
	}
}

@(private)
debug_overlay_draw_physics_body_hitboxes :: proc(data: ^Physics_Scene_Data) {
	it := engine.object_pool_iterator_make(&data.body_pool)
	for object in engine.object_pool_iterate(&it) {
		body, found := engine.physics_soft_get(&data.solver, object.body)
		if !found || body.particle_count <= 0 {
			continue
		}
		first := data.solver.particles[body.particle_start]
		bounds := engine.rect_from_center_size(
			first.position,
			{first.radius * 2, first.radius * 2},
		)
		for index in 1 ..< body.particle_count {
			particle := data.solver.particles[body.particle_start + index]
			bounds = engine.rect_expanded_to_contain_point(
				bounds,
				particle.position - {particle.radius, particle.radius},
			)
			bounds = engine.rect_expanded_to_contain_point(
				bounds,
				particle.position + {particle.radius, particle.radius},
			)
		}
		engine.shapes_draw_rectangle_outline(bounds, 1, engine.COLOR_LIGHT_GREEN)
	}

	// Soft island contact pairs.
	for pair in data.solver.soft_island_pairs {
		if pair[0] < 0 ||
		   pair[0] >= len(data.solver.soft_bodies) ||
		   pair[1] < 0 ||
		   pair[1] >= len(data.solver.soft_bodies) {
			continue
		}
		body_a := data.solver.soft_bodies[pair[0]]
		body_b := data.solver.soft_bodies[pair[1]]
		if body_a.particle_count <= 0 || body_b.particle_count <= 0 {
			continue
		}
		pos_a := data.solver.particles[body_a.particle_start].position
		pos_b := data.solver.particles[body_b.particle_start].position
		engine.shapes_draw_line(pos_a, pos_b, 1, engine.COLOR_MAGENTA)
	}

	// Rigid contact points and pairs.
	for contact in data.solver.rigid_contacts {
		engine.shapes_draw_circle(contact.point, 3, engine.COLOR_MAGENTA)
		if body_a, found_a := engine.physics_rigid_get(&data.solver, contact.body_a); found_a {
			engine.shapes_draw_line(body_a.position, contact.point, 1, engine.COLOR_MAGENTA)
		}
	}
}

@(private)
debug_overlay_draw_scenes :: proc(engine_state: ^engine.Engine_State) {
	ctx := &engine_state.ui.ctx
	manager := &game_data.scene_manager

	engine.ui_separator_text(ctx, "Arenas")
	scene_usage := engine.arena_usage(&engine_state.scene_arena)
	gameplay_usage := engine.arena_usage(&engine_state.gameplay_arena)
	scene_cap := max(f32(scene_usage.capacity_bytes), 1)
	engine.ui_layout_row(ctx, {-1}, 20)
	engine.ui_progressbar(
		ctx,
		f32(scene_usage.used_bytes),
		scene_cap,
		fmt.tprintf("Scene arena: %d / %d B", scene_usage.used_bytes, scene_usage.capacity_bytes),
	)
	gameplay_cap := max(f32(gameplay_usage.capacity_bytes), 1)
	engine.ui_layout_row(ctx, {-1}, 20)
	engine.ui_progressbar(
		ctx,
		f32(gameplay_usage.used_bytes),
		gameplay_cap,
		fmt.tprintf(
			"Gameplay arena: %d / %d B",
			gameplay_usage.used_bytes,
			gameplay_usage.capacity_bytes,
		),
	)

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Save Repro State") {
		err := game_repro_save(&game_data, engine_state)
		if engine.save_error_ok(err) {
			engine.ui_toast(ctx, "Saved repro state", .CHECK, 180)
		} else {
			engine.ui_toast(ctx, "Repro save failed", .CLOSE, 240)
		}
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Load Repro State") {
		if game_repro_load(&game_data, engine_state) {
			engine.ui_toast(ctx, "Loaded repro state", .CHECK, 180)
		} else {
			engine.ui_toast(ctx, "Repro load failed", .CLOSE, 240)
		}
	}

	engine.ui_separator_text(ctx, "Scenes (Force Switch)")
	current_id, has_current := manager.current_scene_id.?
	for scene_id in Game_Scene_Id {
		_, registered := manager.scene_map[scene_id]
		active_tag := has_current && current_id == scene_id ? " (active)" : ""
		reg_tag := registered ? "" : " [unregistered]"
		label := fmt.tprintf("Switch: %v%s%s", scene_id, active_tag, reg_tag)
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, label) && registered {
			if scene_id == .Test {
				engine.camera_reset(&engine_state.camera)
				engine_state.camera.mode = .Interactive
			}
			game_data.scene_transition_phase = .None
			engine.scene_manager_switch_scene_instant(manager, scene_id, engine_state)
		}
	}
}

@(private)
debug_overlay_draw_perf :: proc(engine_state: ^engine.Engine_State) {
	ctx := &engine_state.ui.ctx
	stats := engine.engine_get_frame_stats()
	avg_ms := engine.frame_stats_average(&stats) * 1000

	peak_ms: f32
	bucket_under_8 := 0
	bucket_8_to_16 := 0
	bucket_16_to_33 := 0
	bucket_over_33 := 0
	for index in 0 ..< stats.count {
		ms := stats.samples[index] * 1000
		peak_ms = max(peak_ms, ms)
		switch {
		case ms <= 8:
			bucket_under_8 += 1
		case ms <= 16.67:
			bucket_8_to_16 += 1
		case ms <= 33.33:
			bucket_16_to_33 += 1
		case:
			bucket_over_33 += 1
		}
	}

	engine.ui_separator_text(ctx, "Frame Time Histogram")
	draw_label_size_to_text(
		ctx,
		fmt.tprintf(
			"window: %d frames | avg %.2f ms | peak %.2f ms",
			stats.count,
			avg_ms,
			peak_ms,
		),
	)
	total := max(f32(stats.count), 1)
	engine.ui_layout_row(ctx, {-1}, 18)
	engine.ui_progressbar(
		ctx,
		f32(bucket_under_8),
		total,
		fmt.tprintf("<= 8 ms: %d", bucket_under_8),
	)
	engine.ui_layout_row(ctx, {-1}, 18)
	engine.ui_progressbar(
		ctx,
		f32(bucket_8_to_16),
		total,
		fmt.tprintf("8 - 16.7 ms: %d", bucket_8_to_16),
	)
	engine.ui_layout_row(ctx, {-1}, 18)
	engine.ui_progressbar(
		ctx,
		f32(bucket_16_to_33),
		total,
		fmt.tprintf("16.7 - 33.3 ms: %d", bucket_16_to_33),
	)
	engine.ui_layout_row(ctx, {-1}, 18)
	engine.ui_progressbar(
		ctx,
		f32(bucket_over_33),
		total,
		fmt.tprintf("> 33.3 ms: %d", bucket_over_33),
	)

	engine.ui_separator_text(ctx, "Watch List")
	watches := &game_data.debug_watches
	if watches.count == 0 {
		draw_label_size_to_text(ctx, "no watched values registered")
		return
	}
	for index in 0 ..< watches.count {
		name, value, found := engine.debug_watch_get(watches, index)
		if !found {
			continue
		}
		draw_label_size_to_text(ctx, fmt.tprintf("%s: %s", name, value))
	}
}
