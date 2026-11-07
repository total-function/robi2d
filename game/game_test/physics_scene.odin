package game_test

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:math"

PHYSICS_PIXELS_PER_METER :: 32
PHYSICS_GRAVITY :: engine.Vec2{0, 9.81 * PHYSICS_PIXELS_PER_METER}
PHYSICS_TILE_SIZE :: 32
PHYSICS_FLOOR_ROW :: 6
PHYSICS_FLOOR_TILE_MIN :: -30
PHYSICS_FLOOR_TILE_MAX :: 30
PHYSICS_MAX_BULLETS :: 32
PHYSICS_BULLET_SPEED :: 800
PHYSICS_BULLET_INVERSE_MASS :: 0.25
PHYSICS_BULLET_GRAVITY_SCALE :: 0
PHYSICS_GRAB_RADIUS :: 24
PHYSICS_BLOB_GRAB_RADIUS :: 32
PHYSICS_DRAG_SPEED :: 1000
PHYSICS_MAX_PARTICLE_RADIUS :: 6
PHYSICS_BULLET_RADIUS :: 6
PHYSICS_RESTITUTION :: 0.3
PHYSICS_FRICTION :: 1.0
PHYSICS_CANNON_POSITION :: engine.Vec2{-450, 150}
PHYSICS_CLOTH_COLUMNS :: 8
PHYSICS_CLOTH_ROWS :: 8
PHYSICS_ROPE_SEGMENTS :: 12
PHYSICS_BLOB_SEGMENTS :: 12
PHYSICS_BLOB_OTHER_SEGMENTS :: 12
PHYSICS_BLOB_DROP_SEGMENTS :: 10

Physics_Tile :: enum {
	None,
	Solid,
}

Physics_Body_Kind :: enum {
	Cloth,
	Rope,
	Blob,
	Bullet,
}

Physics_Body_Object :: struct {
	handle: engine.Object_Handle,
	body:   engine.Soft_Body_Handle,
	kind:   Physics_Body_Kind,
}

Physics_Body_Pool :: engine.Object_Pool(Physics_Body_Object, engine.Object_Handle)

Physics_Scene_Data :: struct {
	world_map:          engine.World_Map(Physics_Tile),
	physics_arena:      engine.Arena,
	body_pool:          Physics_Body_Pool,
	solver:             engine.Physics_World,
	spatial_hash:       engine.Spatial_Hash(int),
	cloth:              engine.Object_Handle,
	rope:               engine.Object_Handle,
	blob:               engine.Object_Handle,
	blob_other:         engine.Object_Handle,
	blob_drop:          engine.Object_Handle,
	bullets:            [PHYSICS_MAX_BULLETS]engine.Object_Handle,
	bullet_spawn_order: [PHYSICS_MAX_BULLETS]u64,
	bullet_spawn_count: u64,
	bullet_count:       int,
	drag_body:          engine.Soft_Body_Handle,
	drag_particle:      int,
	drag_whole_body:    bool,
	dragging:           bool,
	show_solver:        bool,
	self_collision:     bool,
	rigid_world:        engine.Rigid_World,
	rigid_enabled:      bool,
	camera_initialized: bool,
}

physics_tile_is_solid :: proc(tile: Physics_Tile) -> bool {
	return tile == .Solid
}

physics_scene_init :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {
	data := &game_scene_data.(Physics_Scene_Data)
	engine.arena_init(&data.physics_arena)
	engine.world_map_init(
		&data.world_map,
		engine.World_Map_Config(Physics_Tile) {
			tile_size = PHYSICS_TILE_SIZE,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
			allocator = allocator,
		},
	)
	for tile_x in PHYSICS_FLOOR_TILE_MIN ..= PHYSICS_FLOOR_TILE_MAX {
		engine.world_map_set(&data.world_map, {tile_x, PHYSICS_FLOOR_ROW}, .Solid)
	}
	physics_scene_reset_physics(data)
	data.show_solver = false
	data.camera_initialized = false
}

@(private)
physics_scene_add_body :: proc(
	data: ^Physics_Scene_Data,
	body: engine.Soft_Body_Handle,
	kind: Physics_Body_Kind,
) -> engine.Object_Handle {
	object, err := engine.object_pool_add(
		&data.body_pool,
		Physics_Body_Object{body = body, kind = kind},
	)
	if err != .None {
		engine.logger_errorf("physics scene: failed to add body object: %v", err)
	}
	return object
}

@(private)
physics_scene_body :: proc(
	data: ^Physics_Scene_Data,
	object: engine.Object_Handle,
) -> (
	body: engine.Soft_Body_Handle,
	found: bool,
) {
	body_object, object_found := engine.object_pool_get(&data.body_pool, object)
	if !object_found {
		return engine.SOFT_BODY_HANDLE_NONE, false
	}
	return body_object.body, true
}

@(private)
physics_scene_reset_physics :: proc(data: ^Physics_Scene_Data) {
	if data.rigid_world.allocator.procedure != nil {
		engine.rigid_world_destroy(&data.rigid_world)
	}
	engine.arena_reset(&data.physics_arena)
	physics_allocator := engine.arena_allocator(&data.physics_arena)
	engine.object_pool_init(&data.body_pool, physics_allocator)
	engine.physics_world_init(&data.solver, physics_allocator)
	data.solver.gravity = PHYSICS_GRAVITY
	data.solver.damping = 0.998
	data.solver.iterations = 3

	cloth_body := engine.physics_soft_add_cloth(
		&data.solver,
		{-80, -180},
		PHYSICS_CLOTH_COLUMNS,
		PHYSICS_CLOTH_ROWS,
		14,
		true,
		compliance = 0.002,
		bending_compliance = 0.02,
	)
	data.cloth = physics_scene_add_body(data, cloth_body, .Cloth)

	rope_body := engine.physics_soft_add_rope(
		&data.solver,
		{-300, -180},
		{-300, -20},
		PHYSICS_ROPE_SEGMENTS,
		true,
	)
	data.rope = physics_scene_add_body(data, rope_body, .Rope)

	blob_body := engine.physics_soft_add_blob(&data.solver, {100, -140}, 26, PHYSICS_BLOB_SEGMENTS)
	data.blob = physics_scene_add_body(data, blob_body, .Blob)

	blob_other_body := engine.physics_soft_add_blob(
		&data.solver,
		{180, -140},
		26,
		PHYSICS_BLOB_OTHER_SEGMENTS,
	)
	data.blob_other = physics_scene_add_body(data, blob_other_body, .Blob)

	blob_drop_body := engine.physics_soft_add_blob(
		&data.solver,
		{-40, -330},
		22,
		PHYSICS_BLOB_DROP_SEGMENTS,
	)
	data.blob_drop = physics_scene_add_body(data, blob_drop_body, .Blob)

	engine.spatial_hash_init(
		&data.spatial_hash,
		32,
		len(data.solver.particles) + PHYSICS_MAX_BULLETS,
		physics_allocator,
	)

	engine.rigid_world_init(&data.rigid_world, physics_allocator)
	data.rigid_world.gravity = PHYSICS_GRAVITY
	_ = engine.rigid_body_add_chain(&data.rigid_world, []engine.Vec2{{-960, 192}, {960, 192}})
	box_points := []engine.Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	_ = engine.rigid_body_add_polygon(&data.rigid_world, {300, 60}, box_points, 1, .Dynamic, 0.7)
	_ = engine.rigid_body_add_polygon(&data.rigid_world, {300, 20}, box_points, 1, .Dynamic, 0.7)
	_ = engine.rigid_body_add_polygon(&data.rigid_world, {300, -20}, box_points, 1, .Dynamic, 0.7)
	_ = engine.rigid_body_add_polygon(
		&data.rigid_world,
		{-80, -50},
		[]engine.Vec2{{-60, -30}, {60, -30}, {60, 30}, {-60, 30}},
		1,
		.Static,
		0.5,
	)
	_ = engine.rigid_body_add_circle(&data.rigid_world, {460, 70}, 18, 0.5, .Dynamic, 0.9)
	data.rigid_enabled = true
	data.bullet_count = 0
	data.bullet_spawn_order = {}
	data.bullet_spawn_count = 0
	data.drag_body = engine.SOFT_BODY_HANDLE_NONE
	data.drag_particle = -1
	data.drag_whole_body = false
	data.dragging = false
}

physics_scene_fixed_update :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	data := &game_scene_data.(Physics_Scene_Data)
	if data.dragging {
		physics_scene_drag(
			data,
			engine.mouse_get_world_position(&engine_state.camera),
			fixed_delta_time,
		)
	}
	engine.physics_world_step(&data.solver, fixed_delta_time)
	engine.physics_collide_particles(
		&data.solver,
		&data.spatial_hash,
		PHYSICS_MAX_PARTICLE_RADIUS,
		self_collision = data.self_collision,
		restitution = PHYSICS_RESTITUTION,
		correction_factor = 0.2,
	)
	engine.physics_collide_blobs(
		&data.solver,
		restitution = PHYSICS_RESTITUTION,
		correction_factor = 0.2,
	)
	engine.physics_collide_edges(
		&data.solver,
		self_collision = data.self_collision,
		restitution = PHYSICS_RESTITUTION,
		correction_factor = 0.2,
	)
	engine.physics_collide_tiles(
		&data.solver,
		&data.world_map,
		physics_tile_is_solid,
		0,
		PHYSICS_FRICTION,
	)
	if data.rigid_enabled {
		engine.rigid_world_step(&data.rigid_world, fixed_delta_time)
		engine.rigid_world_collide_particles(&data.rigid_world, &data.solver, 0.2)
	}
}

physics_scene_update :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	data := &game_scene_data.(Physics_Scene_Data)
	if !data.camera_initialized {
		engine_state.camera.target = {}
		engine_state.camera.zoom = 1
		engine_state.camera.mode = .Static
		data.camera_initialized = true
	}

	// Remove offscreen bullets before input, so a drag cannot hold a freed body.
	physics_scene_despawn_offscreen_bullets(data, engine_state)

	if data.dragging &&
	   !engine.mouse_button_is_held(&engine_state.input_manager, .Gameplay, .Left) {
		data.dragging = false
		data.drag_body = engine.SOFT_BODY_HANDLE_NONE
		data.drag_particle = -1
		data.drag_whole_body = false
	}
	if engine.mouse_button_went_down(&engine_state.input_manager, .Gameplay, .Left) {
		body, particle, found := physics_scene_find_particle(
			data,
			engine.mouse_get_world_position(&engine_state.camera),
		)
		data.drag_body = body
		data.drag_particle = particle
		data.drag_whole_body = false
		if found {
			if drag_body_value, body_found := engine.physics_soft_get(&data.solver, body);
			   body_found {
				data.drag_whole_body = drag_body_value.collision_radius > 0
			}
		}
		data.dragging = found
	}
	if engine.mouse_button_went_up(&engine_state.input_manager, .Gameplay, .Left) {
		data.dragging = false
		data.drag_body = engine.SOFT_BODY_HANDLE_NONE
		data.drag_particle = -1
		data.drag_whole_body = false
	}
	if engine.mouse_button_went_down(&engine_state.input_manager, .Gameplay, .Right) ||
	   engine.keyboard_key_went_down(&engine_state.input_manager, .Gameplay, .Space) {
		physics_scene_shoot(data, engine.mouse_get_world_position(&engine_state.camera))
	}
}

physics_scene_draw :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	data := &game_scene_data.(Physics_Scene_Data)
	engine.camera_begin(engine_state.camera)
	alpha := engine_state.time.fixed_alpha

	for tile_x in PHYSICS_FLOOR_TILE_MIN ..= PHYSICS_FLOOR_TILE_MAX {
		tile, found := engine.world_map_get(&data.world_map, {tile_x, PHYSICS_FLOOR_ROW})
		if !found || tile != .Solid {
			continue
		}
		engine.shapes_draw_rounded_rect(
			engine.rect_create(
				{f32(tile_x * PHYSICS_TILE_SIZE), f32(PHYSICS_FLOOR_ROW * PHYSICS_TILE_SIZE)},
				{PHYSICS_TILE_SIZE, PHYSICS_TILE_SIZE},
			),
			2,
			engine.COLOR_DARK_BROWN,
			2,
		)
	}

	engine.shapes_draw_line(
		PHYSICS_CANNON_POSITION,
		engine.mouse_get_world_position(&engine_state.camera),
		1,
		engine.COLOR_GRAY,
	)

	physics_scene_draw_cloth(data, data.cloth, engine.COLOR_LIGHT_BLUE, alpha)
	physics_scene_draw_rope(data, data.rope, engine.COLOR_ORANGE, alpha)
	physics_scene_draw_blob(
		data,
		data.blob,
		PHYSICS_BLOB_SEGMENTS,
		engine.COLOR_LIGHT_GREEN,
		engine.COLOR_GREEN,
		alpha,
	)
	physics_scene_draw_blob(
		data,
		data.blob_other,
		PHYSICS_BLOB_OTHER_SEGMENTS,
		engine.COLOR_LIGHT_PURPLE,
		engine.COLOR_PURPLE,
		alpha,
	)
	physics_scene_draw_blob(
		data,
		data.blob_drop,
		PHYSICS_BLOB_DROP_SEGMENTS,
		engine.COLOR_LIGHT_YELLOW,
		engine.COLOR_ORANGE,
		alpha,
	)

	engine.shapes_draw_circle(PHYSICS_CANNON_POSITION, 8, engine.COLOR_DARK_GRAY)
	engine.shapes_draw_circle_outline(PHYSICS_CANNON_POSITION, 8, 2, engine.COLOR_LIGHT_GRAY)

	for index in 0 ..< data.bullet_count {
		handle, object_found := physics_scene_body(data, data.bullets[index])
		if !object_found {
			continue
		}
		body, found := engine.physics_soft_get(&data.solver, handle)
		if !found {
			continue
		}
		position := engine.physics_particle_interpolated_position(
			data.solver.particles[body.particle_start],
			alpha,
		)
		engine.shapes_draw_circle(position, 4, engine.COLOR_YELLOW)
	}

	if data.show_solver {
		engine.physics_debug_draw(&data.solver, 2, engine.COLOR_RED, engine.COLOR_LIGHT_YELLOW)
	}
	if data.rigid_enabled {
		physics_scene_draw_rigid(data)
	}
	if data.dragging {
		position, found := engine.physics_soft_particle_position(
			&data.solver,
			data.drag_body,
			data.drag_particle,
		)
		if found {
			body, body_found := engine.physics_soft_get(&data.solver, data.drag_body)
			if body_found && data.drag_particle < body.particle_count {
				position = engine.physics_particle_interpolated_position(
					data.solver.particles[body.particle_start + data.drag_particle],
					alpha,
				)
			}
			engine.shapes_draw_circle(position, 6, engine.COLOR_LIGHT_BLUE)
		}
	}

	engine.camera_end()
	physics_scene_draw_ui(engine_state, game_data, data)
}

@(private)
physics_scene_draw_rigid :: proc(data: ^Physics_Scene_Data) {
	for body in data.rigid_world.bodies {
		switch body.shape.kind {
		case .Chain:
			continue
		case .Circle:
			color := body.kind == .Static ? engine.COLOR_DARK_GRAY : engine.COLOR_LIGHT_BLUE
			engine.shapes_draw_circle(body.position, body.shape.radius, color, 16)
			engine.shapes_draw_circle_outline(
				body.position,
				body.shape.radius,
				1,
				engine.COLOR_GRAY,
				16,
			)
		case .Polygon:
			points: [engine.RIGID_MAX_POLYGON_POINTS]engine.Vec2
			for point, index in body.shape.points {
				points[index] = engine.rigid_body_world_point(body, point)
			}
			color := body.kind == .Static ? engine.COLOR_DARK_GREEN : engine.COLOR_LIGHT_GREEN
			engine.shapes_draw_polygon(points[:len(body.shape.points)], color)
			engine.shapes_draw_polygon_outline(
				points[:len(body.shape.points)],
				1,
				engine.COLOR_GRAY,
			)
		}
	}
}

physics_scene_draw_ui :: proc(
	engine_state: ^engine.Engine_State,
	shared: ^Game_Data,
	data: ^Physics_Scene_Data,
) {
	panel_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{340, 300},
		.Top_Left,
		DEMO_PANEL_MARGIN,
	)
	if engine.ui_hud_window(&engine_state.ui.ctx, "Physics", panel_rect, {.RESPONSIVE}) {
		ctx := &engine_state.ui.ctx
		engine.ui_label(ctx, fmt.tprintf("particles: %d", len(data.solver.particles)))
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"bodies: %d / pool %d",
				len(data.solver.bodies),
				engine.object_pool_len(data.body_pool),
			),
		)
		engine.ui_label(
			ctx,
			fmt.tprintf("bullets: %d / %d", data.bullet_count, PHYSICS_MAX_BULLETS),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Show solver", &data.show_solver)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Self collision", &data.self_collision)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_toggle(ctx, "Rigid bodies", &data.rigid_enabled)
		engine.ui_label(ctx, "Left drag: pull a body or point.")
		engine.ui_label(ctx, "Right click or Space: fire from the cannon.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset") {
			physics_scene_reset_physics(data)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "End Scene") {
			game_scene_transition_start(shared, Game_Scene_Id.End)
		}
	}
}

@(private)
physics_scene_find_particle :: proc(
	data: ^Physics_Scene_Data,
	position: engine.Vec2,
) -> (
	body: engine.Soft_Body_Handle,
	particle: int,
	found: bool,
) {
	body = engine.SOFT_BODY_HANDLE_NONE
	best_distance_squared: f32 = 1e30
	for body_value, body_index in data.solver.bodies {
		handle := engine.physics_soft_handle(&data.solver, body_index)
		if body_value.collision_radius > 0 {
			center := data.solver.particles[body_value.particle_start].position
			delta := center - position
			distance_squared := delta.x * delta.x + delta.y * delta.y
			if distance_squared <= f32(PHYSICS_BLOB_GRAB_RADIUS * PHYSICS_BLOB_GRAB_RADIUS) &&
			   distance_squared < best_distance_squared {
				best_distance_squared = distance_squared
				body = handle
				particle = 0
				found = true
			}
			continue
		}

		for index in 0 ..< body_value.particle_count {
			particle_state := &data.solver.particles[body_value.particle_start + index]
			// Pinned particles are anchors, so they cannot be grabbed.
			if particle_state.inverse_mass <= 0 {
				continue
			}
			particle_position := particle_state.position
			delta := particle_position - position
			distance_squared := delta.x * delta.x + delta.y * delta.y
			if distance_squared > f32(PHYSICS_GRAB_RADIUS * PHYSICS_GRAB_RADIUS) {
				continue
			}
			if distance_squared >= best_distance_squared {
				continue
			}
			best_distance_squared = distance_squared
			body = handle
			particle = index
			found = true
		}
	}
	return body, particle, found
}

@(private)
physics_scene_drag :: proc(data: ^Physics_Scene_Data, target: engine.Vec2, fixed_delta_time: f32) {
	position, found := engine.physics_soft_particle_position(
		&data.solver,
		data.drag_body,
		data.drag_particle,
	)
	if !found {
		data.dragging = false
		data.drag_body = engine.SOFT_BODY_HANDLE_NONE
		data.drag_particle = -1
		data.drag_whole_body = false
		return
	}
	delta := target - position
	distance := math.sqrt_f32(delta.x * delta.x + delta.y * delta.y)
	if distance <= 0 {
		return
	}
	max_step := PHYSICS_DRAG_SPEED * fixed_delta_time
	if distance > max_step {
		delta = delta / distance * max_step
	}
	if data.drag_whole_body {
		engine.physics_soft_translate(&data.solver, data.drag_body, delta)
		return
	}
	if !engine.physics_soft_set_particle_position(
		&data.solver,
		data.drag_body,
		data.drag_particle,
		position + delta,
	) {
		data.dragging = false
		data.drag_body = engine.SOFT_BODY_HANDLE_NONE
		data.drag_particle = -1
		data.drag_whole_body = false
	}
}

// A bullet despawns when it leaves the camera view. The camera is static, so
// this check is cheap, and a bullet cannot stay inside the view forever. Run
// this between fixed steps, never from inside the solver.
@(private)
physics_scene_despawn_offscreen_bullets :: proc(
	data: ^Physics_Scene_Data,
	engine_state: ^engine.Engine_State,
) {
	screen_size := engine.screen_get_size()
	for slot := data.bullet_count - 1; slot >= 0; slot -= 1 {
		body, found := physics_scene_body(data, data.bullets[slot])
		if found {
			position, position_found := engine.physics_soft_particle_position(
				&data.solver,
				body,
				0,
			)
			if position_found &&
			   engine.camera_is_target_visible(engine_state.camera, position, screen_size) {
				continue
			}
		}
		physics_scene_despawn_bullet(data, slot)
	}
}

// physics_scene_despawn_bullet frees one bullet body and its pool entry, then
// swap-removes the slot. It also clears a drag that points at the freed body.
@(private)
physics_scene_despawn_bullet :: proc(data: ^Physics_Scene_Data, slot: int) {
	if slot < 0 || slot >= data.bullet_count {
		return
	}
	object := data.bullets[slot]
	if body, found := physics_scene_body(data, object); found {
		engine.physics_soft_remove(&data.solver, body)
		if data.dragging && data.drag_body == body {
			data.dragging = false
			data.drag_body = engine.SOFT_BODY_HANDLE_NONE
			data.drag_particle = -1
			data.drag_whole_body = false
		}
	}
	_, remove_err := engine.object_pool_remove(&data.body_pool, object)
	if remove_err != .None {
		engine.logger_errorf("physics scene: failed to remove body object: %v", remove_err)
	}

	last := data.bullet_count - 1
	if slot != last {
		data.bullets[slot] = data.bullets[last]
		data.bullet_spawn_order[slot] = data.bullet_spawn_order[last]
	}
	data.bullets[last] = {}
	data.bullet_spawn_order[last] = 0
	data.bullet_count = last
}

@(private)
physics_scene_shoot :: proc(data: ^Physics_Scene_Data, target: engine.Vec2) {
	direction := target - PHYSICS_CANNON_POSITION
	distance := math.sqrt_f32(direction.x * direction.x + direction.y * direction.y)
	if distance <= 0 {
		return
	}
	velocity := direction / distance * PHYSICS_BULLET_SPEED

	// Keep the 32-bullet cap. When full, free the oldest bullet, then fire.
	if data.bullet_count >= PHYSICS_MAX_BULLETS {
		oldest_slot := 0
		for slot in 1 ..< data.bullet_count {
			if data.bullet_spawn_order[slot] < data.bullet_spawn_order[oldest_slot] {
				oldest_slot = slot
			}
		}
		physics_scene_despawn_bullet(data, oldest_slot)
	}

	slot := data.bullet_count
	data.bullet_count += 1
	data.bullet_spawn_count += 1
	data.bullet_spawn_order[slot] = data.bullet_spawn_count
	bullet_body := engine.physics_soft_add_point(
		&data.solver,
		PHYSICS_CANNON_POSITION,
		PHYSICS_BULLET_INVERSE_MASS,
		PHYSICS_BULLET_GRAVITY_SCALE,
		PHYSICS_BULLET_RADIUS,
	)
	engine.physics_soft_set_velocity(&data.solver, bullet_body, velocity)
	data.bullets[slot] = physics_scene_add_body(data, bullet_body, .Bullet)
}

@(private)
physics_scene_draw_cloth :: proc(
	data: ^Physics_Scene_Data,
	object: engine.Object_Handle,
	color: engine.Color,
	alpha: f32,
) {
	handle, object_found := physics_scene_body(data, object)
	if !object_found {
		return
	}
	body, found := engine.physics_soft_get(&data.solver, handle)
	if !found {
		return
	}
	for row in 0 ..< PHYSICS_CLOTH_ROWS - 1 {
		for column in 0 ..< PHYSICS_CLOTH_COLUMNS - 1 {
			index := row * PHYSICS_CLOTH_COLUMNS + column
			top_left := engine.physics_particle_interpolated_position(
				data.solver.particles[body.particle_start + index],
				alpha,
			)
			top_right := engine.physics_particle_interpolated_position(
				data.solver.particles[body.particle_start + index + 1],
				alpha,
			)
			bottom_left := engine.physics_particle_interpolated_position(
				data.solver.particles[body.particle_start + index + PHYSICS_CLOTH_COLUMNS],
				alpha,
			)
			bottom_right := engine.physics_particle_interpolated_position(
				data.solver.particles[body.particle_start + index + PHYSICS_CLOTH_COLUMNS + 1],
				alpha,
			)
			engine.shapes_draw_triangle_vertices(top_left, top_right, bottom_left, color)
			engine.shapes_draw_triangle_vertices(top_right, bottom_right, bottom_left, color)
		}
	}
}

@(private)
physics_scene_draw_rope :: proc(
	data: ^Physics_Scene_Data,
	object: engine.Object_Handle,
	color: engine.Color,
	alpha: f32,
) {
	handle, object_found := physics_scene_body(data, object)
	if !object_found {
		return
	}
	body, found := engine.physics_soft_get(&data.solver, handle)
	if !found {
		return
	}
	for index in 0 ..< body.particle_count - 1 {
		start := engine.physics_particle_interpolated_position(
			data.solver.particles[body.particle_start + index],
			alpha,
		)
		end := engine.physics_particle_interpolated_position(
			data.solver.particles[body.particle_start + index + 1],
			alpha,
		)
		engine.shapes_draw_line(start, end, 5, color)
	}
}

@(private)
physics_scene_draw_blob :: proc(
	data: ^Physics_Scene_Data,
	object: engine.Object_Handle,
	segment_count: int,
	fill: engine.Color,
	outline: engine.Color,
	alpha: f32,
) {
	handle, object_found := physics_scene_body(data, object)
	if !object_found {
		return
	}
	body, found := engine.physics_soft_get(&data.solver, handle)
	if !found || body.particle_count < 4 {
		return
	}
	center := engine.physics_particle_interpolated_position(
		data.solver.particles[body.particle_start],
		alpha,
	)
	for index in 0 ..< segment_count {
		start := engine.physics_particle_interpolated_position(
			data.solver.particles[body.particle_start + 1 + index],
			alpha,
		)
		end := engine.physics_particle_interpolated_position(
			data.solver.particles[body.particle_start + 1 + (index + 1) % segment_count],
			alpha,
		)
		engine.shapes_draw_triangle_vertices(center, start, end, fill)
		engine.shapes_draw_line(start, end, 2, outline)
	}
}

physics_scene_destroy :: proc(game_scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {
	data := &game_scene_data.(Physics_Scene_Data)
	if data.rigid_world.allocator.procedure != nil {
		engine.rigid_world_destroy(&data.rigid_world)
	}
	engine.spatial_hash_destroy(&data.spatial_hash)
	engine.physics_world_destroy(&data.solver)
	engine.object_pool_destroy(&data.body_pool)
	engine.arena_destroy(&data.physics_arena)
	engine.world_map_destroy(&data.world_map)
}

physics_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = Physics_Scene_Data{},
		scene_init = physics_scene_init,
		scene_update = physics_scene_update,
		scene_fixed_update = physics_scene_fixed_update,
		scene_draw = physics_scene_draw,
		scene_destroy = physics_scene_destroy,
	}
}
