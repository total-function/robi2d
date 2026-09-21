package game_test

import "../../engine"
import "base:runtime"

Test_Map_Tile :: enum {
	None,
	Path,
	Tree,
	Rock,
	Water,
}

Test_Map_Layer :: enum {
	Terrain,
	Decoration,
	Overlay,
}

TEST_MAP_TILE_SIZE :: 16
TEST_MAP_CHUNK_TILE_WIDTH :: 16
TEST_MAP_CHUNK_TILE_HEIGHT :: 16
TEST_MAP_LAYER_COUNT :: 3

test_map_tile_count :: proc() -> int {
	return int(max(Test_Map_Tile)) + 1
}

TEST_MAP_TILESET_FILE_PATH :: "assets/tileset_path.png"

game_world_map: engine.World_Map(Test_Map_Tile)
game_path_texture: engine.Texture

game_plain_tiles: []engine.Texture_Atlas_Tile
game_tile_animations: []engine.Texture_Atlas_Animation

test_scene_map_show_chunk_borders := true
test_scene_map_paint_layer: Test_Map_Layer = .Terrain

test_scene_map_paint_tile :: proc() -> Test_Map_Tile {
	switch test_scene_map_paint_layer {
	case .Terrain:
		return .Path
	case .Decoration:
		return .Tree
	case .Overlay:
		return .Water
	}
	return .None
}

test_scene_map_init :: proc(allocator: runtime.Allocator) {
	engine.world_map_init(
		&game_world_map,
		engine.World_Map_Config(Test_Map_Tile) {
			tile_size = TEST_MAP_TILE_SIZE,
			layer_count = TEST_MAP_LAYER_COUNT,
			chunk_width = TEST_MAP_CHUNK_TILE_WIDTH,
			chunk_height = TEST_MAP_CHUNK_TILE_HEIGHT,
			allocator = allocator,
		},
	)

	game_path_texture = engine.texture_load_from_bytes(#load(TEST_MAP_TILESET_FILE_PATH))

	game_plain_tiles = make([]engine.Texture_Atlas_Tile, test_map_tile_count(), allocator)
	if tile, found := engine.texture_atlas_get_tile(game_texture_atlas, "tree_oak"); found {
		game_plain_tiles[int(Test_Map_Tile.Tree)] = tile
	}
	if tile, found := engine.texture_atlas_get_tile(game_texture_atlas, "rocks"); found {
		game_plain_tiles[int(Test_Map_Tile.Rock)] = tile
	}

	game_tile_animations = make([]engine.Texture_Atlas_Animation, test_map_tile_count(), allocator)
	if animation, found := engine.texture_atlas_get_animation(game_texture_atlas, "water_drop");
	   found {
		game_tile_animations[int(Test_Map_Tile.Water)] = animation
	}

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
		engine.world_map_set(
			&game_world_map,
			tile_position,
			Test_Map_Tile.Path,
			int(Test_Map_Layer.Terrain),
		)
	}
}

test_scene_map_destroy :: proc() {
	engine.texture_destroy(game_path_texture)
}

test_scene_map_update :: proc(game_state: ^engine.Game_State) {
	screen_size := engine.screen_get_size()
	engine.world_map_update(&game_world_map, game_state.camera, screen_size)

	hover_tile := engine.world_map_pixel_to_tile(
		game_world_map,
		{int(game_state.mouse_world_position.x), int(game_state.mouse_world_position.y)},
	)
	layer := int(test_scene_map_paint_layer)
	if engine.mouse_button_is_held(&game_state.input_manager, .Gameplay, .Left) {
		engine.world_map_set(&game_world_map, hover_tile, test_scene_map_paint_tile(), layer)
	}
	if engine.mouse_button_is_held(&game_state.input_manager, .Gameplay, .Right) {
		engine.world_map_set(&game_world_map, hover_tile, Test_Map_Tile.None, layer)
	}
}

test_scene_map_draw :: proc(game_state: ^engine.Game_State) {
	screen_size := engine.screen_get_size()
	engine.world_map_draw_dual_grid(
		&game_world_map,
		engine.Dual_Grid_Draw_Options(Test_Map_Tile) {
			layer = int(Test_Map_Layer.Terrain),
			texture = game_path_texture,
			active_type = Test_Map_Tile.Path,
		},
		game_state.camera,
		screen_size,
	)
	engine.world_map_draw_plain(
		&game_world_map,
		engine.Plain_Draw_Options(Test_Map_Tile) {
			layer = int(Test_Map_Layer.Decoration),
			atlas = game_texture_atlas,
			tiles = game_plain_tiles,
		},
		game_state.camera,
		screen_size,
	)
	engine.world_map_draw_animated(
		&game_world_map,
		engine.Animated_Draw_Options(Test_Map_Tile) {
			layer = int(Test_Map_Layer.Overlay),
			atlas = game_texture_atlas,
			animations = game_tile_animations,
		},
		game_state.camera,
		screen_size,
		game_state.elapsed_time,
	)
	if test_scene_map_show_chunk_borders {
		test_scene_map_draw_chunk_debug(game_state)
	}
}

test_scene_map_draw_chunk_debug :: proc(game_state: ^engine.Game_State) {
	chunk_pixel_width := f32(game_world_map.chunk_width * game_world_map.tile_size)
	chunk_pixel_height := f32(game_world_map.chunk_height * game_world_map.tile_size)

	for entry in game_world_map.chunks {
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

	hover_tile := engine.world_map_pixel_to_tile(
		game_world_map,
		{int(game_state.mouse_world_position.x), int(game_state.mouse_world_position.y)},
	)
	hover_origin := engine.Vec2 {
		f32(hover_tile.x * game_world_map.tile_size),
		f32(hover_tile.y * game_world_map.tile_size),
	}
	engine.shapes_draw_rectangle_outline(
		engine.rect_create(
			hover_origin,
			{f32(game_world_map.tile_size), f32(game_world_map.tile_size)},
		),
		2,
		engine.COLOR_WHITE,
	)
}
