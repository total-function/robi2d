package game_test

import "../../engine"
import "base:runtime"
import "core:math"

World_Tile :: enum {
	None,
	Path,
	Tree,
	Rock,
	Water,
}

World_Layer :: enum {
	Terrain,
	Decoration,
	Overlay,
}

World_Action :: enum {
	Move_X,
	Move_Y,
	Fire,
	Toggle_Editor,
}

WORLD_TILE_SIZE :: 16
WORLD_MINIMAP_SIZE :: 64
WORLD_MINIMAP_FOG :: engine.Color{12, 12, 12, 255}
WORLD_CHUNK_WIDTH :: 16
WORLD_CHUNK_HEIGHT :: 16
WORLD_LAYER_COUNT :: 3
WORLD_PLAYER_SPEED :: 90
WORLD_PLAYER_RADIUS :: 6

World_Player_State :: enum {
	Idle,
	Walk,
	Attack,
}

World_Player :: struct {
	position:      engine.Vec2,
	state_machine: engine.Sprite_Animation_State_Machine(World_Player_State),
}

World_Scene_Data :: struct {
	world_map:           engine.World_Map(World_Tile),
	path_texture:        engine.Texture,
	plain_tiles:         []engine.Texture_Atlas_Tile,
	tile_animations:     []engine.Texture_Atlas_Animation,
	bullet_tile:         engine.Texture_Atlas_Tile,
	player:              World_Player,
	bullet_pool:         Bullet_Pool,
	paint_layer:         World_Layer,
	editor_enabled:      bool,
	show_chunk_borders:  bool,
	camera_initialized:  bool,
	path:                []engine.Tile_Position,
	path_start:          engine.Tile_Position,
	path_goal:           engine.Tile_Position,
	path_valid:          bool,
	path_found:          bool,
	path_ray_hit:        bool,
	path_ray_tile:       engine.Tile_Position,
	minimap:             engine.Minimap,
	minimap_player_tile: engine.Tile_Position,
	minimap_has_origin:  bool,
	minimap_timer:       f32,
}

world_minimap_terrain_color :: proc(tile: World_Tile) -> engine.Color {
	switch tile {
	case .None:
		return {20, 20, 20, 255}
	case .Path:
		return {180, 170, 140, 255}
	case .Tree:
		return {40, 120, 60, 255}
	case .Rock:
		return {100, 100, 110, 255}
	case .Water:
		return {40, 80, 160, 255}
	}
	return {20, 20, 20, 255}
}

world_minimap_decoration_color :: proc(tile: World_Tile) -> engine.Color {
	switch tile {
	case .Tree:
		return {40, 120, 60, 255}
	case .Rock:
		return {100, 100, 110, 255}
	case .None, .Path, .Water:
		return engine.COLOR_TRANSPARENT
	}
	return engine.COLOR_TRANSPARENT
}

world_minimap_overlay_color :: proc(tile: World_Tile) -> engine.Color {
	return tile == .None ? engine.COLOR_TRANSPARENT : engine.Color{230, 200, 80, 255}
}

world_tile_count :: proc() -> int {
	return int(max(World_Tile)) + 1
}

world_input_bind_defaults :: proc(world_action_map: ^engine.Input_Action_Map(World_Action)) {
	engine.input_bind(world_action_map, World_Action.Move_X, engine.input_keyboard_binding(.D))
	engine.input_bind(world_action_map, World_Action.Move_X, engine.input_keyboard_binding(.Right))
	engine.input_bind(
		world_action_map,
		World_Action.Move_X,
		engine.input_keyboard_binding(.A, direction = -1),
	)
	engine.input_bind(
		world_action_map,
		World_Action.Move_X,
		engine.input_keyboard_binding(.Left, direction = -1),
	)
	engine.input_bind(
		world_action_map,
		World_Action.Move_X,
		engine.input_gamepad_axis_binding(0, .Left_Stick_X),
	)

	engine.input_bind(world_action_map, World_Action.Move_Y, engine.input_keyboard_binding(.S))
	engine.input_bind(world_action_map, World_Action.Move_Y, engine.input_keyboard_binding(.Down))
	engine.input_bind(
		world_action_map,
		World_Action.Move_Y,
		engine.input_keyboard_binding(.W, direction = -1),
	)
	engine.input_bind(
		world_action_map,
		World_Action.Move_Y,
		engine.input_keyboard_binding(.Up, direction = -1),
	)
	engine.input_bind(
		world_action_map,
		World_Action.Move_Y,
		engine.input_gamepad_axis_binding(0, .Left_Stick_Y),
	)

	engine.input_bind(world_action_map, World_Action.Fire, engine.input_mouse_binding(.Left))
	engine.input_bind(world_action_map, World_Action.Fire, engine.input_keyboard_binding(.Space))
	engine.input_bind(
		world_action_map,
		World_Action.Fire,
		engine.input_gamepad_button_binding(0, .Right_Face_Down),
	)

	engine.input_bind(
		world_action_map,
		World_Action.Toggle_Editor,
		engine.input_keyboard_binding(.E),
	)
	engine.input_bind(
		world_action_map,
		World_Action.Toggle_Editor,
		engine.input_gamepad_button_binding(0, .Middle_Face_Left),
	)
}

world_tile_is_solid :: proc(tile: World_Tile) -> bool {
	#partial switch tile {
	case .Tree, .Rock, .Water:
		return true
	}
	return false
}

world_paint_tile :: proc(layer: World_Layer) -> World_Tile {
	switch layer {
	case .Terrain:
		return .Path
	case .Decoration:
		return .Tree
	case .Overlay:
		return .Water
	}
	return .None
}

world_tile_position_is_solid :: proc(
	world_map: ^engine.World_Map(World_Tile),
	tile_position: engine.Tile_Position,
) -> bool {
	solid_layers := [?]int{int(World_Layer.Decoration), int(World_Layer.Overlay)}
	for layer in solid_layers {
		tile, found := engine.world_map_get(world_map, tile_position, layer)
		if found && world_tile_is_solid(tile) {return true}
	}
	return false
}

world_tile_position_is_walkable :: proc(
	world_map: ^engine.World_Map(World_Tile),
	position: engine.Tile_Position,
) -> bool {
	_, terrain_found := engine.world_map_get(world_map, position, int(World_Layer.Terrain))
	if !terrain_found {
		return false
	}
	return !world_tile_position_is_solid(world_map, position)
}

world_position_is_solid :: proc(
	world_map: ^engine.World_Map(World_Tile),
	position: engine.Vec2,
	radius: f32,
) -> bool {
	corners := [4]engine.Vec2 {
		{position.x - radius, position.y - radius},
		{position.x + radius, position.y - radius},
		{position.x + radius, position.y + radius},
		{position.x - radius, position.y + radius},
	}
	for corner in corners {
		tile_position := engine.world_map_pixel_vec_to_tile(world_map^, corner)
		if world_tile_position_is_solid(world_map, tile_position) {return true}
	}
	return false
}

world_scene_init :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {
	world_scene_data := &game_scene_data.(World_Scene_Data)
	engine.world_map_init(
		&world_scene_data.world_map,
		engine.World_Map_Config(World_Tile) {
			tile_size = WORLD_TILE_SIZE,
			layer_count = WORLD_LAYER_COUNT,
			chunk_width = WORLD_CHUNK_WIDTH,
			chunk_height = WORLD_CHUNK_HEIGHT,
			allocator = allocator,
		},
	)

	minimap, minimap_err := engine.minimap_init(WORLD_MINIMAP_SIZE, WORLD_MINIMAP_SIZE, allocator)
	if engine.asset_error_ok(minimap_err) {
		world_scene_data.minimap = minimap
	} else {
		message_buf: [256]u8
		engine.logger_warnf(
			"world scene: minimap %s",
			engine.asset_error_format(minimap_err, message_buf[:]),
		)
	}

	path_texture, path_texture_err := engine.texture_load_from_bytes(
		#load("../../assets/game_test/pack/sprites/tileset_path.png"),
	)
	if !engine.asset_error_ok(path_texture_err) {
		message_buf: [256]u8
		engine.logger_errorf(
			"world scene: %s",
			engine.asset_error_format(path_texture_err, message_buf[:]),
		)
	}
	world_scene_data.path_texture = path_texture

	world_scene_data.plain_tiles = make([]engine.Texture_Atlas_Tile, world_tile_count(), allocator)
	if tile, found := engine.texture_atlas_get_tile(game_data.texture_atlas, "tree_oak"); found {
		world_scene_data.plain_tiles[int(World_Tile.Tree)] = tile
	}
	if tile, found := engine.texture_atlas_get_tile(game_data.texture_atlas, "rocks"); found {
		world_scene_data.plain_tiles[int(World_Tile.Rock)] = tile
	}

	world_scene_data.tile_animations = make(
		[]engine.Texture_Atlas_Animation,
		world_tile_count(),
		allocator,
	)
	if animation, found := game_test_animation(game_data.texture_atlas, "water_drop", allocator);
	   found {
		world_scene_data.tile_animations[int(World_Tile.Water)] = animation
	}

	bullet_tile, bullet_found := engine.texture_atlas_get_tile(game_data.texture_atlas, "dagger")
	if !bullet_found {bullet_tile = placeholder_tile}
	world_scene_data.bullet_tile = bullet_tile

	idle_animation, idle_found := game_test_animation(
		game_data.texture_atlas,
		"imp_blue_idle",
		allocator,
	)
	if !idle_found {idle_animation = placeholder_animation}
	walk_animation, walk_found := game_test_animation(
		game_data.texture_atlas,
		"imp_blue_walk",
		allocator,
	)
	if !walk_found {walk_animation = placeholder_animation}
	attack_animation, attack_found := game_test_animation(
		game_data.texture_atlas,
		"imp_blue_attack",
		allocator,
	)
	if !attack_found {attack_animation = placeholder_animation}

	states := make([]engine.Sprite_Animation_State(World_Player_State), 3, allocator)
	states[0] = {
		id        = .Idle,
		animation = idle_animation,
		looping   = true,
		speed     = 1,
	}
	states[1] = {
		id        = .Walk,
		animation = walk_animation,
		looping   = true,
		speed     = 1,
	}
	states[2] = {
		id        = .Attack,
		animation = attack_animation,
		looping   = false,
		speed     = 1,
	}
	transitions := make([]engine.Sprite_Animation_Transition(World_Player_State), 6, allocator)
	transitions[0] = {
		from = .Idle,
		to   = .Walk,
	}
	transitions[1] = {
		from = .Walk,
		to   = .Idle,
	}
	transitions[2] = {
		from = .Idle,
		to   = .Attack,
	}
	transitions[3] = {
		from = .Walk,
		to   = .Attack,
	}
	transitions[4] = {
		from = .Attack,
		to   = .Idle,
	}
	transitions[5] = {
		from = .Attack,
		to   = .Walk,
	}
	world_scene_data.player = World_Player {
		position = {WORLD_TILE_SIZE / 2, WORLD_TILE_SIZE / 2},
	}
	engine.sprite_animation_state_machine_init(
		&world_scene_data.player.state_machine,
		states,
		transitions,
		.Idle,
	)

	engine.object_pool_init(&world_scene_data.bullet_pool, allocator)

	world_scene_data.paint_layer = .Terrain
	world_scene_data.editor_enabled = false
	world_scene_data.show_chunk_borders = true
	world_scene_data.camera_initialized = false

	world_scene_paint_initial(&world_scene_data.world_map, allocator)
	// From now on, a dropped chunk is refilled from the map asset when it
	// streams back in. The parse uses the frame allocator, which is valid
	// because `world_map_update` runs from the scene update.
	world_scene_data.world_map.on_chunk_load = world_scene_chunk_load
	world_scene_data.world_map.chunk_load_data = world_scene_data
}

world_scene_chunk_load :: proc(user_data: rawptr, chunk_position: engine.Tile_Position) {
	world_scene_data := (^World_Scene_Data)(user_data)
	if !world_initial_map_load_chunk(
		&world_scene_data.world_map,
		chunk_position,
		context.temp_allocator,
	) {
		engine.logger_error("world scene: chunk load failed")
	}
}

world_scene_paint_initial :: proc(
	world_map: ^engine.World_Map(World_Tile),
	allocator: runtime.Allocator,
) {
	if !world_initial_map_load(world_map, allocator) {
		engine.logger_error("world scene: initial map failed to load")
	}
}

world_scene_update :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	world_scene_data := &game_scene_data.(World_Scene_Data)
	shared := game_data
	screen_size := engine.screen_get_size()

	if !world_scene_data.camera_initialized {
		engine.camera_follow(&engine_state.camera, world_scene_data.player.position, zoom = 2)
		world_scene_data.camera_initialized = true
	}

	if engine.input_action_went_down(
		shared.world_action_map,
		&engine_state.input_manager,
		.Gameplay,
		World_Action.Toggle_Editor,
	) {
		world_scene_data.editor_enabled = !world_scene_data.editor_enabled
	}

	moved := world_scene_player_move(world_scene_data, shared, engine_state)

	engine.world_map_update(&world_scene_data.world_map, engine_state.camera, screen_size)
	world_scene_path_update(world_scene_data, engine_state)

	world_scene_bullets_update(world_scene_data, engine_state)
	world_scene_minimap_update(world_scene_data, engine_state.time.delta)

	fired := false
	if world_scene_data.editor_enabled {
		world_scene_editor_paint(world_scene_data, engine_state)
	} else {
		fired = world_scene_player_fire(world_scene_data, shared, engine_state)
	}
	world_scene_player_animate(world_scene_data, engine_state, moved, fired)

	if engine_state.camera.mode == .Follow {
		engine_state.camera.animation_target.end = world_scene_data.player.position
	}

	engine.debug_watch_set_vec2(
		&shared.debug_watches,
		"world.player",
		world_scene_data.player.position,
	)
	engine.debug_watch_set_int(
		&shared.debug_watches,
		"world.chunks",
		len(world_scene_data.world_map.chunks),
	)
}

world_scene_player_move :: proc(
	data: ^World_Scene_Data,
	shared: ^Game_Data,
	engine_state: ^engine.Engine_State,
) -> (
	moved: bool,
) {
	move := engine.Vec2 {
		engine.input_action_axis(
			shared.world_action_map,
			&engine_state.input_manager,
			.Gameplay,
			World_Action.Move_X,
		),
		engine.input_action_axis(
			shared.world_action_map,
			&engine_state.input_manager,
			.Gameplay,
			World_Action.Move_Y,
		),
	}
	move_length := math.sqrt_f32(move.x * move.x + move.y * move.y)
	if move_length <= 0 {return false}
	if move_length > 1 {move /= move_length}

	delta := move * WORLD_PLAYER_SPEED * engine_state.time.delta

	candidate := data.player.position
	candidate.x += delta.x
	if !world_position_is_solid(&data.world_map, candidate, WORLD_PLAYER_RADIUS) {
		data.player.position.x = candidate.x
	}

	candidate = data.player.position
	candidate.y += delta.y
	if !world_position_is_solid(&data.world_map, candidate, WORLD_PLAYER_RADIUS) {
		data.player.position.y = candidate.y
	}
	return true
}

world_scene_player_fire :: proc(
	data: ^World_Scene_Data,
	shared: ^Game_Data,
	engine_state: ^engine.Engine_State,
) -> (
	fired: bool,
) {
	if !engine.input_action_went_down(
		shared.world_action_map,
		&engine_state.input_manager,
		.Gameplay,
		World_Action.Fire,
	) {
		return false
	}
	direction := math.atan2_f32(
		engine.mouse_get_world_position(&engine_state.camera).y - data.player.position.y,
		engine.mouse_get_world_position(&engine_state.camera).x - data.player.position.x,
	)
	bullet_pool_spawn_to_direction(
		&data.bullet_pool,
		data.player.position,
		250,
		direction,
		data.bullet_tile,
	)
	return true
}

world_scene_player_animate :: proc(
	data: ^World_Scene_Data,
	engine_state: ^engine.Engine_State,
	moved: bool,
	fired: bool,
) {
	machine := &data.player.state_machine
	engine.sprite_animation_state_machine_clear_events(machine)
	engine.sprite_animation_state_machine_update(machine, engine_state.time.delta)

	current := engine.sprite_animation_state_machine_current(machine)
	finished := false
	for event in engine.sprite_animation_state_machine_events(machine) {
		if event.kind == .Finished {
			finished = true
		}
	}

	if current == .Attack && !finished {
		return
	}
	if fired && current == .Attack {
		engine.sprite_animation_player_restart(&machine.player)
		return
	}

	target := World_Player_State.Idle
	if fired {
		target = .Attack
	} else if moved {
		target = .Walk
	}
	if target != current {
		engine.sprite_animation_state_machine_transition(machine, target)
	}
}

world_scene_bullets_update :: proc(data: ^World_Scene_Data, engine_state: ^engine.Engine_State) {
	bullet_pool_update(&data.bullet_pool, engine_state)
	bullet_pool_cull_solid_tiles(
		&data.bullet_pool,
		&data.world_map,
		int(World_Layer.Decoration),
		world_tile_is_solid,
	)
	bullet_pool_cull_solid_tiles(
		&data.bullet_pool,
		&data.world_map,
		int(World_Layer.Overlay),
		world_tile_is_solid,
	)
}

@(private)
world_scene_path_clear :: proc(data: ^World_Scene_Data) {
	if data.path != nil {
		delete(data.path)
		data.path = nil
	}
	data.path_valid = false
	data.path_found = false
	data.path_ray_hit = false
}

@(private)
world_scene_path_update :: proc(data: ^World_Scene_Data, engine_state: ^engine.Engine_State) {
	if data.editor_enabled ||
	   !engine.mouse_button_is_held(&engine_state.input_manager, .Gameplay, .Right) {
		world_scene_path_clear(data)
		return
	}

	start := engine.world_map_pixel_vec_to_tile(data.world_map, data.player.position)
	goal := engine.world_map_pixel_vec_to_tile(
		data.world_map,
		engine.mouse_get_world_position(&engine_state.camera),
	)
	if !data.path_valid || data.path_start != start || data.path_goal != goal {
		world_scene_path_clear(data)
		path_bounds := engine.Path_Bounds {
			min = {min(start.x, goal.x) - 8, min(start.y, goal.y) - 8},
			max = {max(start.x, goal.x) + 8, max(start.y, goal.y) + 8},
		}
		path, found := engine.pathfinding_find_path(
			&data.world_map,
			start,
			goal,
			path_bounds,
			world_tile_position_is_walkable,
			engine.Path_Options {
				allow_diagonal = true,
				max_nodes = 8192,
				allocator = context.allocator,
			},
		)
		data.path = path
		data.path_found = found
		data.path_start = start
		data.path_goal = goal
		data.path_valid = true
	}

	delta := engine.mouse_get_world_position(&engine_state.camera) - data.player.position
	distance := math.sqrt_f32(delta.x * delta.x + delta.y * delta.y)
	ray := engine.Ray {
		origin       = data.player.position,
		direction    = delta,
		max_distance = distance,
	}
	_, tile, found := engine.ray_world_map(&data.world_map, ray, world_tile_position_is_solid)
	data.path_ray_hit = found
	data.path_ray_tile = tile
}

world_scene_editor_paint :: proc(data: ^World_Scene_Data, engine_state: ^engine.Engine_State) {
	hover_tile := engine.world_map_pixel_vec_to_tile(
		data.world_map,
		engine.mouse_get_world_position(&engine_state.camera),
	)
	layer := int(data.paint_layer)
	if engine.mouse_button_is_held(&engine_state.input_manager, .Gameplay, .Left) {
		engine.world_map_set(
			&data.world_map,
			hover_tile,
			world_paint_tile(data.paint_layer),
			layer,
		)
	}
	if engine.mouse_button_is_held(&engine_state.input_manager, .Gameplay, .Right) {
		engine.world_map_set(&data.world_map, hover_tile, World_Tile.None, layer)
	}
}

world_scene_minimap_update :: proc(data: ^World_Scene_Data, delta_time: f32) {
	if data.minimap.texture == engine.TEXTURE_NONE {
		return
	}
	tile := engine.world_map_pixel_vec_to_tile(data.world_map, data.player.position)
	data.minimap_timer += delta_time
	if data.minimap_has_origin && tile == data.minimap_player_tile && data.minimap_timer < 0.2 {
		return
	}
	data.minimap_timer = 0
	data.minimap_player_tile = tile
	data.minimap_has_origin = true
	origin := engine.Tile_Position {
		tile.x - WORLD_MINIMAP_SIZE / 2,
		tile.y - WORLD_MINIMAP_SIZE / 2,
	}
	engine.minimap_build(
		&data.minimap,
		&data.world_map,
		engine.Minimap_Options(World_Tile) {
			origin = origin,
			fog = WORLD_MINIMAP_FOG,
			layers = []engine.Minimap_Layer(World_Tile) {
				{layer = int(World_Layer.Terrain), color_for = world_minimap_terrain_color},
				{layer = int(World_Layer.Decoration), color_for = world_minimap_decoration_color},
				{layer = int(World_Layer.Overlay), color_for = world_minimap_overlay_color},
			},
		},
	)
	engine.minimap_set_marker(&data.minimap, tile, engine.COLOR_WHITE, 1)
	bullet_it := engine.object_pool_iterator_make(&data.bullet_pool)
	for bullet in engine.object_pool_iterate(&bullet_it) {
		bullet_tile := engine.world_map_pixel_vec_to_tile(data.world_map, bullet.position)
		engine.minimap_set_marker(&data.minimap, bullet_tile, engine.COLOR_RED)
	}
	engine.minimap_upload(&data.minimap)
}

world_scene_draw :: proc(
	game_scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	world_scene_data := &game_scene_data.(World_Scene_Data)
	shared := game_data
	screen_size := engine.screen_get_size()

	engine.camera_begin(engine_state.camera)

	engine.world_map_render_draw_dual_grid(
		&world_scene_data.world_map,
		engine.Dual_Grid_Draw_Options(World_Tile) {
			layer = int(World_Layer.Terrain),
			texture = world_scene_data.path_texture,
			active_type = World_Tile.Path,
		},
		engine_state.camera,
		screen_size,
	)
	engine.world_map_render_draw_plain(
		&world_scene_data.world_map,
		engine.Plain_Draw_Options(World_Tile) {
			layer = int(World_Layer.Decoration),
			atlas = shared.texture_atlas,
			tiles = world_scene_data.plain_tiles,
		},
		engine_state.camera,
		screen_size,
	)
	engine.world_map_render_draw_animated(
		&world_scene_data.world_map,
		engine.Animated_Draw_Options(World_Tile) {
			layer = int(World_Layer.Overlay),
			atlas = shared.texture_atlas,
			animations = world_scene_data.tile_animations,
		},
		engine_state.camera,
		screen_size,
		engine_state.time.elapsed,
	)

	if world_scene_data.path_valid {
		world_scene_draw_path(world_scene_data, engine_state)
	}

	bullet_pool_draw(&world_scene_data.bullet_pool, shared.texture_atlas)
	engine.sprite_animation_state_machine_draw(
		shared.texture_atlas,
		&world_scene_data.player.state_machine,
		world_scene_data.player.position,
	)

	if world_scene_data.editor_enabled {
		world_scene_draw_hover_tile(engine_state, world_scene_data)
	}
	if world_scene_data.show_chunk_borders {
		engine.world_map_render_draw_chunk_borders(world_scene_data.world_map, engine.COLOR_YELLOW)
	}

	engine.camera_end()

	world_ui_draw(engine_state, shared, world_scene_data)
}

@(private)
world_scene_tile_center :: proc(
	data: ^World_Scene_Data,
	position: engine.Tile_Position,
) -> engine.Vec2 {
	size := f32(data.world_map.tile_size)
	return {(f32(position.x) + 0.5) * size, (f32(position.y) + 0.5) * size}
}

@(private)
world_scene_draw_path :: proc(data: ^World_Scene_Data, engine_state: ^engine.Engine_State) {
	ray_color := engine.COLOR_LIGHT_GREEN
	if data.path_ray_hit {
		ray_color = engine.COLOR_RED
	}
	engine.shapes_draw_line(
		data.player.position,
		engine.mouse_get_world_position(&engine_state.camera),
		2,
		ray_color,
	)
	if data.path_ray_hit {
		engine.shapes_draw_circle(
			world_scene_tile_center(data, data.path_ray_tile),
			5,
			engine.COLOR_RED,
		)
	}

	if !data.path_found {
		engine.shapes_draw_circle(
			world_scene_tile_center(data, data.path_goal),
			6,
			engine.COLOR_RED,
		)
		return
	}

	previous: engine.Vec2
	for tile, index in data.path {
		center := world_scene_tile_center(data, tile)
		engine.shapes_draw_circle(center, 3, engine.COLOR_LIGHT_GREEN)
		if index > 0 {
			engine.shapes_draw_line(previous, center, 2, engine.COLOR_LIGHT_GREEN)
		}
		previous = center
	}
}

world_scene_draw_hover_tile :: proc(engine_state: ^engine.Engine_State, data: ^World_Scene_Data) {
	hover_tile := engine.world_map_pixel_vec_to_tile(
		data.world_map,
		engine.mouse_get_world_position(&engine_state.camera),
	)
	hover_origin := engine.Vec2 {
		f32(hover_tile.x * data.world_map.tile_size),
		f32(hover_tile.y * data.world_map.tile_size),
	}
	engine.shapes_draw_rectangle_outline(
		engine.rect_create(
			hover_origin,
			{f32(data.world_map.tile_size), f32(data.world_map.tile_size)},
		),
		2,
		engine.COLOR_WHITE,
	)
}

world_scene_destroy :: proc(game_scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {
	world_scene_data := &game_scene_data.(World_Scene_Data)
	world_scene_path_clear(world_scene_data)
	engine.minimap_destroy(&world_scene_data.minimap)
	engine.texture_destroy(world_scene_data.path_texture)
}

world_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = World_Scene_Data{},
		scene_init = world_scene_init,
		scene_update = world_scene_update,
		scene_draw = world_scene_draw,
		scene_destroy = world_scene_destroy,
	}
}
