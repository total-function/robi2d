package game_test

import "../../engine"

// Same grass base the vendor dual-grid example draws under every
// transition tile (its art has transparent pixels).
MAP_BACKGROUND_COLOR :: engine.COLOR_LIGHT_GREEN

Tile_Type :: enum {
	Grass,
	Path,
}

TILE_SIZE :: 16
CHUNK_TILE_W :: 16
CHUNK_TILE_H :: 16

GAME_TILESET_RELATIVE_FILE_PATH :: "assets/tileset_path.png"

game_world_map: engine.World_Map(Tile_Type)
game_tileset: engine.Dual_Grid_Tileset

// Debug overlay toggle (also flipped from the World Map UI window).
show_chunk_borders := true

scene_map_init :: proc() {
	engine.world_map_init(&game_world_map, TILE_SIZE, CHUNK_TILE_W, CHUNK_TILE_H, nil)

	game_tileset = engine.dual_grid_tileset_make(
		engine.texture_load_from_bytes(#load(GAME_TILESET_RELATIVE_FILE_PATH)),
		TILE_SIZE,
	)

	// Paint a demo world that spans several 16x16 chunks (including
	// negative tiles) so panning/zooming visibly loads and drops chunks.
	path_tiles := [?]engine.Grid_Map_Position {
		{0, 0}, {1, 0}, {2, 0}, {3, 0}, {4, 0}, {5, 0}, {6, 0},
		{6, 1}, {6, 2}, {6, 3}, {6, 4}, {6, 5}, {6, 6},
		{7, 6}, {8, 6}, {9, 6}, {10, 6}, {11, 6}, {12, 6},
		{12, 7}, {12, 8}, {12, 9}, {12, 10}, {12, 11}, {12, 12},
		// Second arm stretching into the next chunks to the east.
		{13, 12}, {14, 12}, {15, 12}, {16, 12}, {17, 12}, {18, 12}, {19, 12}, {20, 12},
		{20, 13}, {20, 14}, {20, 15}, {20, 16}, {20, 17},
		// Negative-space arm so floor-div on negatives is visible.
		{-1, 0}, {-2, 0}, {-3, 0}, {-4, 0}, {-5, -1}, {-6, -2}, {-7, -2}, {-8, -2},
	}
	for tile_position in path_tiles {
		engine.world_map_set_tile(&game_world_map, tile_position, Tile_Type.Path)
	}
}

scene_map_destroy :: proc() {
	engine.texture_destroy(game_tileset.texture)
	engine.world_map_destroy(&game_world_map)
}

scene_map_update :: proc(game_state: ^engine.Game_State) {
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
		engine.world_map_set_tile(&game_world_map, hover_tile, Tile_Type.Path)
	}
	if engine.mouse_button_is_held(&game_state.input_manager, .Gameplay, .Right) {
		engine.world_map_set_tile(&game_world_map, hover_tile, Tile_Type.Grass)
	}
}

scene_map_draw :: proc(game_state: ^engine.Game_State) {
	screen_size := engine.screen_get_size()
	engine.world_map_dual_grid_draw_tiles(
		&game_world_map,
		game_tileset,
		game_state.camera,
		screen_size,
		Tile_Type.Path,
		MAP_BACKGROUND_COLOR,
	)
	if show_chunk_borders {
		scene_map_draw_chunk_debug(game_state)
	}
}

// Yellow outlines for every loaded chunk + white outline for the hovered
// tile, drawn in world space so you can see chunk streaming while panning.
// NOTE: no per-chunk text labels here — 300+ text draws per frame (each a
// font-atlas batch break) tanked FPS. Chunk coords are in the World Map UI.
scene_map_draw_chunk_debug :: proc(game_state: ^engine.Game_State) {
	chunk_pixel_w := f32(game_world_map.chunk_tile_w * game_world_map.tile_size)
	chunk_pixel_h := f32(game_world_map.chunk_tile_h * game_world_map.tile_size)

	for entry in game_world_map.chunks {
		origin := engine.Vec2{f32(entry.position.x) * chunk_pixel_w, f32(entry.position.y) * chunk_pixel_h}
		engine.shapes_draw_rectangle_outline(
			engine.rect_create(origin, {chunk_pixel_w, chunk_pixel_h}),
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
		engine.rect_create(hover_origin, {f32(game_world_map.tile_size), f32(game_world_map.tile_size)}),
		2,
		engine.COLOR_WHITE,
	)
}
