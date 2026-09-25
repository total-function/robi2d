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
WORLD_CHUNK_WIDTH :: 16
WORLD_CHUNK_HEIGHT :: 16
WORLD_LAYER_COUNT :: 3
WORLD_PLAYER_SPEED :: 90
WORLD_PLAYER_RADIUS :: 6

World_Player :: struct {
	position:  engine.Vec2,
	animation: engine.Texture_Atlas_Animation,
}

World_Scene_Data :: struct {
	world_map:          engine.World_Map(World_Tile),
	path_texture:       engine.Texture,
	plain_tiles:        []engine.Texture_Atlas_Tile,
	tile_animations:    []engine.Texture_Atlas_Animation,
	bullet_tile:        engine.Texture_Atlas_Tile,
	player:             World_Player,
	bullet_pool:        Bullet_Pool,
	paint_layer:        World_Layer,
	editor_enabled:     bool,
	show_chunk_borders: bool,
	camera_initialized: bool,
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
		if found && world_tile_is_solid(tile) do return true
	}
	return false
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
		tile_position := engine.world_map_pixel_to_tile(
			world_map^,
			{int(math.floor_f32(corner.x)), int(math.floor_f32(corner.y))},
		)
		if world_tile_position_is_solid(world_map, tile_position) do return true
	}
	return false
}

world_scene_init :: proc(game_scene_data: ^Game_Scene_Data, allocator: runtime.Allocator) {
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

	world_scene_data.path_texture = engine.texture_load_from_bytes(
		#load("assets/tileset_path.png"),
	)

	world_scene_data.plain_tiles = make([]engine.Texture_Atlas_Tile, world_tile_count(), allocator)
	if tile, found := engine.texture_atlas_get_tile(game_texture_atlas, "tree_oak"); found {
		world_scene_data.plain_tiles[int(World_Tile.Tree)] = tile
	}
	if tile, found := engine.texture_atlas_get_tile(game_texture_atlas, "rocks"); found {
		world_scene_data.plain_tiles[int(World_Tile.Rock)] = tile
	}

	world_scene_data.tile_animations = make(
		[]engine.Texture_Atlas_Animation,
		world_tile_count(),
		allocator,
	)
	if animation, found := engine.texture_atlas_get_animation(game_texture_atlas, "water_drop");
	   found {
		world_scene_data.tile_animations[int(World_Tile.Water)] = animation
	}

	bullet_tile, bullet_found := engine.texture_atlas_get_tile(game_texture_atlas, "dagger")
	if !bullet_found do bullet_tile = placeholder_tile
	world_scene_data.bullet_tile = bullet_tile

	player_animation, player_found := engine.texture_atlas_get_animation(
		game_texture_atlas,
		"imp_blue_walk",
	)
	if !player_found do player_animation = placeholder_animation
	world_scene_data.player = World_Player {
		position  = {WORLD_TILE_SIZE / 2, WORLD_TILE_SIZE / 2},
		animation = player_animation,
	}

	engine.object_pool_init(&world_scene_data.bullet_pool, allocator)

	world_scene_data.paint_layer = .Terrain
	world_scene_data.editor_enabled = false
	world_scene_data.show_chunk_borders = true
	world_scene_data.camera_initialized = false

	world_scene_paint_initial(&world_scene_data.world_map)
}

world_scene_paint_initial :: proc(world_map: ^engine.World_Map(World_Tile)) {
	path_tiles := [?]engine.Tile_Position {
		{0, 0},
		{1, 0},
		{2, 0},
		{3, 0},
		{4, 0},
		{5, 0},
		{6, 0},
		{6, 1},
		{6, 2},
		{6, 3},
		{6, 4},
		{6, 5},
		{6, 6},
		{7, 6},
		{8, 6},
		{9, 6},
		{10, 6},
		{11, 6},
		{12, 6},
		{12, 7},
		{12, 8},
		{12, 9},
		{12, 10},
		{12, 11},
		{12, 12},
		{13, 12},
		{14, 12},
		{15, 12},
		{16, 12},
		{17, 12},
		{18, 12},
		{19, 12},
		{20, 12},
		{20, 13},
		{20, 14},
		{20, 15},
		{20, 16},
		{20, 17},
		{-1, 0},
		{-2, 0},
		{-3, 0},
		{-4, 0},
		{-5, -1},
		{-6, -2},
		{-7, -2},
		{-8, -2},
	}
	for tile_position in path_tiles {
		engine.world_map_set(world_map, tile_position, World_Tile.Path, int(World_Layer.Terrain))
	}

	tree_tiles := [?]engine.Tile_Position{{3, -3}, {4, -3}, {-2, 3}, {9, 1}}
	for tile_position in tree_tiles {
		engine.world_map_set(
			world_map,
			tile_position,
			World_Tile.Tree,
			int(World_Layer.Decoration),
		)
	}

	rock_tiles := [?]engine.Tile_Position{{5, -4}, {-3, 5}, {10, -2}}
	for tile_position in rock_tiles {
		engine.world_map_set(
			world_map,
			tile_position,
			World_Tile.Rock,
			int(World_Layer.Decoration),
		)
	}

	water_tiles := [?]engine.Tile_Position{{-4, -4}, {-4, -3}, {-3, -4}, {14, 4}, {15, 4}, {14, 5}}
	for tile_position in water_tiles {
		engine.world_map_set(world_map, tile_position, World_Tile.Water, int(World_Layer.Overlay))
	}
}

world_scene_update :: proc(game_scene_data: ^Game_Scene_Data, game_state: ^engine.Game_State) {
	world_scene_data := &game_scene_data.(World_Scene_Data)
	screen_size := engine.screen_get_size()

	if !world_scene_data.camera_initialized {
		engine.camera_follow(&game_state.camera, world_scene_data.player.position, zoom = 2)
		world_scene_data.camera_initialized = true
	}

	if engine.input_action_went_down(
		world_action_map,
		&game_state.input_manager,
		.Gameplay,
		World_Action.Toggle_Editor,
	) {
		world_scene_data.editor_enabled = !world_scene_data.editor_enabled
	}

	world_scene_player_move(world_scene_data, game_state)

	stream_camera := game_state.camera
	stream_camera.target = world_scene_data.player.position
	engine.world_map_update(&world_scene_data.world_map, stream_camera, screen_size)

	world_scene_bullets_update(world_scene_data, game_state)

	if world_scene_data.editor_enabled {
		world_scene_editor_paint(world_scene_data, game_state)
	} else {
		world_scene_player_fire(world_scene_data, game_state)
	}

	if game_state.camera.mode == .Follow {
		game_state.camera.animation_target.end = world_scene_data.player.position
	}
}

world_scene_player_move :: proc(data: ^World_Scene_Data, game_state: ^engine.Game_State) {
	move := engine.Vec2 {
		engine.input_action_axis(
			world_action_map,
			&game_state.input_manager,
			.Gameplay,
			World_Action.Move_X,
		),
		engine.input_action_axis(
			world_action_map,
			&game_state.input_manager,
			.Gameplay,
			World_Action.Move_Y,
		),
	}
	move_length := math.sqrt_f32(move.x * move.x + move.y * move.y)
	if move_length <= 0 do return
	if move_length > 1 do move /= move_length

	delta := move * WORLD_PLAYER_SPEED * game_state.delta_time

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
}

world_scene_player_fire :: proc(data: ^World_Scene_Data, game_state: ^engine.Game_State) {
	if !engine.input_action_went_down(
		world_action_map,
		&game_state.input_manager,
		.Gameplay,
		World_Action.Fire,
	) {
		return
	}
	direction := math.atan2_f32(
		game_state.mouse_world_position.y - data.player.position.y,
		game_state.mouse_world_position.x - data.player.position.x,
	)
	bullet_pool_spawn_to_direction(
		&data.bullet_pool,
		data.player.position,
		250,
		direction,
		data.bullet_tile,
	)
}

world_scene_bullets_update :: proc(data: ^World_Scene_Data, game_state: ^engine.Game_State) {
	bullet_pool_update(&data.bullet_pool, game_state)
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

world_scene_editor_paint :: proc(data: ^World_Scene_Data, game_state: ^engine.Game_State) {
	hover_tile := engine.world_map_pixel_to_tile(
		data.world_map,
		{int(game_state.mouse_world_position.x), int(game_state.mouse_world_position.y)},
	)
	layer := int(data.paint_layer)
	if engine.mouse_button_is_held(&game_state.input_manager, .Gameplay, .Left) {
		engine.world_map_set(
			&data.world_map,
			hover_tile,
			world_paint_tile(data.paint_layer),
			layer,
		)
	}
	if engine.mouse_button_is_held(&game_state.input_manager, .Gameplay, .Right) {
		engine.world_map_set(&data.world_map, hover_tile, World_Tile.None, layer)
	}
}

world_scene_draw :: proc(game_scene_data: ^Game_Scene_Data, game_state: ^engine.Game_State) {
	world_scene_data := &game_scene_data.(World_Scene_Data)
	screen_size := engine.screen_get_size()

	engine.camera_begin(game_state.camera)

	engine.world_map_draw_dual_grid(
		&world_scene_data.world_map,
		engine.Dual_Grid_Draw_Options(World_Tile) {
			layer = int(World_Layer.Terrain),
			texture = world_scene_data.path_texture,
			active_type = World_Tile.Path,
		},
		game_state.camera,
		screen_size,
	)
	engine.world_map_draw_plain(
		&world_scene_data.world_map,
		engine.Plain_Draw_Options(World_Tile) {
			layer = int(World_Layer.Decoration),
			atlas = game_texture_atlas,
			tiles = world_scene_data.plain_tiles,
		},
		game_state.camera,
		screen_size,
	)
	engine.world_map_draw_animated(
		&world_scene_data.world_map,
		engine.Animated_Draw_Options(World_Tile) {
			layer = int(World_Layer.Overlay),
			atlas = game_texture_atlas,
			animations = world_scene_data.tile_animations,
		},
		game_state.camera,
		screen_size,
		game_state.elapsed_time,
	)

	bullet_pool_draw(&world_scene_data.bullet_pool, game_texture_atlas)
	engine.texture_atlas_draw_animation(
		game_texture_atlas,
		world_scene_data.player.animation,
		world_scene_data.player.position,
		game_state.elapsed_time,
	)

	if world_scene_data.editor_enabled {
		world_scene_draw_hover_tile(game_state, world_scene_data)
	}
	if world_scene_data.show_chunk_borders {
		world_scene_draw_chunk_debug(world_scene_data)
	}

	engine.camera_end()

	world_ui_draw(game_state, world_scene_data)
}

world_scene_draw_chunk_debug :: proc(data: ^World_Scene_Data) {
	chunk_pixel_width := f32(data.world_map.chunk_width * data.world_map.tile_size)
	chunk_pixel_height := f32(data.world_map.chunk_height * data.world_map.tile_size)

	for entry in data.world_map.chunks {
		origin := engine.Vec2 {
			f32(entry.position.x) * chunk_pixel_width,
			f32(entry.position.y) * chunk_pixel_height,
		}
		engine.shapes_draw_rectangle_outline(
			engine.rect_create(origin, {chunk_pixel_width, chunk_pixel_height}),
			1,
			engine.COLOR_YELLOW,
		)
	}
}

world_scene_draw_hover_tile :: proc(game_state: ^engine.Game_State, data: ^World_Scene_Data) {
	hover_tile := engine.world_map_pixel_to_tile(
		data.world_map,
		{int(game_state.mouse_world_position.x), int(game_state.mouse_world_position.y)},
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

world_scene_destroy :: proc(game_scene_data: ^Game_Scene_Data) {
	world_scene_data := &game_scene_data.(World_Scene_Data)
	engine.texture_destroy(world_scene_data.path_texture)
}

world_scene_create :: proc() -> engine.Scene(Game_Scene_Data) {
	return {
		scene_data = World_Scene_Data{},
		scene_init = world_scene_init,
		scene_update = world_scene_update,
		scene_draw = world_scene_draw,
		scene_destroy = world_scene_destroy,
	}
}
