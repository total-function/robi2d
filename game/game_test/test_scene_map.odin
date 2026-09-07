package game_test

import "../../engine"

// Demo world map shown by the Test scene. Tileset art is expected to be
// opaque; anything the tileset leaves unpainted shows the screen clear color
// (GAME_DEFAULT_SCREEN_CLEAR_COLOR), which serves as the background.

Test_Map_Tile :: enum {
	Grass,
	Path,
}

TEST_MAP_TILE_SIZE :: 16
TEST_MAP_CHUNK_TILE_WIDTH :: 16
TEST_MAP_CHUNK_TILE_HEIGHT :: 16

TEST_MAP_TILESET_FILE_PATH :: "assets/tileset_path.png"

game_world_map: engine.World_Map(Test_Map_Tile)
game_tileset: engine.Dual_Grid_Tileset

// Debug overlay toggle (also flipped from the World UI panel).
test_scene_map_show_chunk_borders := true

test_scene_map_init :: proc() {
	engine.world_map_init(
		&game_world_map,
		TEST_MAP_TILE_SIZE,
		TEST_MAP_CHUNK_TILE_WIDTH,
		TEST_MAP_CHUNK_TILE_HEIGHT,
		nil,
	)

	game_tileset = engine.dual_grid_tileset_make(
		engine.texture_load_from_bytes(#load(TEST_MAP_TILESET_FILE_PATH)),
		TEST_MAP_TILE_SIZE,
	)

	// Paint a demo world that spans several 16x16 chunks (including
	// negative tiles) so panning/zooming visibly loads and drops chunks.
	path_tiles := [?]engine.Grid_Map_Position {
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
		// Second arm stretching into the next chunks to the east.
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
		// Negative-space arm so floor-div on negatives is visible.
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
		engine.world_map_set_tile(&game_world_map, tile_position, Test_Map_Tile.Path)
	}
}

test_scene_map_destroy :: proc() {
	engine.texture_destroy(game_tileset.texture)
	engine.world_map_destroy(&game_world_map)
}

test_scene_map_update :: proc(game_state: ^engine.Game_State) {
	screen_size := engine.screen_get_size()
	// load_ring=1 keeps the extra 1-tile ring the dual-grid mask samples
	// (tile-1) so screen edges never read unloaded chunks as inactive.
	// unload_ring=2 must stay > load_ring so chunks don't thrash.
	engine.world_map_load_visible(&game_world_map, game_state.camera, screen_size, 1)
	engine.world_map_drop_far_chunks(&game_world_map, game_state.camera, screen_size, 2)

	// Paint / erase path tiles with the mouse like the vendor example.
	// Left paints Path, right erases back to Grass.
	hover_tile := engine.world_map_pixel_position_to_tile_position(
		game_world_map,
		{int(game_state.mouse_world_position.x), int(game_state.mouse_world_position.y)},
	)
	if engine.mouse_button_is_held(&game_state.input_manager, .Gameplay, .Left) {
		engine.world_map_set_tile(&game_world_map, hover_tile, Test_Map_Tile.Path)
	}
	if engine.mouse_button_is_held(&game_state.input_manager, .Gameplay, .Right) {
		engine.world_map_set_tile(&game_world_map, hover_tile, Test_Map_Tile.Grass)
	}
}

test_scene_map_draw :: proc(game_state: ^engine.Game_State) {
	screen_size := engine.screen_get_size()
	engine.world_map_dual_grid_draw_tiles(
		&game_world_map,
		game_tileset,
		game_state.camera,
		screen_size,
		Test_Map_Tile.Path,
	)
	if test_scene_map_show_chunk_borders {
		test_scene_map_draw_chunk_debug(game_state)
	}
}

// Yellow outlines for every loaded chunk + white outline for the hovered
// tile, drawn in world space so you can see chunk streaming while panning.
// NOTE: no per-chunk text labels here — 300+ text draws per frame (each a
// font-atlas batch break) tanked FPS. Chunk coords are in the World UI panel.
test_scene_map_draw_chunk_debug :: proc(game_state: ^engine.Game_State) {
	chunk_pixel_width := f32(game_world_map.chunk_tile_width * game_world_map.tile_size)
	chunk_pixel_height := f32(game_world_map.chunk_tile_height * game_world_map.tile_size)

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

	hover_tile := engine.world_map_pixel_position_to_tile_position(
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
