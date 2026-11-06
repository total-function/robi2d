#+build !js
package engine

import "core:testing"

@(test)
minimap_build_fills_loaded_tiles_and_fog :: proc(t: ^testing.T) {
	// Given a loaded map with one set tile
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 1})
	minimap := Minimap {
		width  = 2,
		height = 1,
		pixels = make([]Color, 2),
	}
	defer delete(minimap.pixels)

	// When the minimap is built around the loaded chunk
	loaded := minimap_build(
		&minimap,
		&world_map,
		Minimap_Options(Test_Tile) {
			origin = {0, 0},
			fog = COLOR_BLACK,
			layers = []Minimap_Layer(Test_Tile) {
				{layer = 0, color_for = proc(tile: Test_Tile) -> Color {
						return tile.type == 1 ? COLOR_WHITE : COLOR_TRANSPARENT
					}},
			},
		},
	)

	// Then both pixels are loaded and the colors follow the tile
	testing.expect_value(t, loaded, 2)
	testing.expect_value(t, minimap.pixels[0], COLOR_WHITE)
	testing.expect_value(t, minimap.pixels[1], COLOR_BLACK)
}

@(test)
minimap_build_marks_unloaded_chunks_as_fog :: proc(t: ^testing.T) {
	// Given a minimap far from the only loaded chunk
	world_map := test_world_map_make()
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 1})
	minimap := Minimap {
		width  = 2,
		height = 2,
		pixels = make([]Color, 4),
	}
	defer delete(minimap.pixels)

	// When
	loaded := minimap_build(
		&minimap,
		&world_map,
		Minimap_Options(Test_Tile) {
			origin = {100, 100},
			fog = COLOR_BLACK,
			layers = []Minimap_Layer(Test_Tile) {
				{layer = 0, color_for = proc(tile: Test_Tile) -> Color {return COLOR_WHITE}},
			},
		},
	)

	// Then no pixel is loaded and every pixel is fog
	testing.expect_value(t, loaded, 0)
	for pixel in minimap.pixels {
		testing.expect_value(t, pixel, COLOR_BLACK)
	}
}

@(test)
minimap_build_paints_layers_in_order :: proc(t: ^testing.T) {
	// Given a map with a terrain tile and a decoration tile
	world_map := test_world_map_make(layer_count = 2)
	defer world_map_destroy(&world_map)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 1}, layer = 0)
	world_map_set(&world_map, {0, 0}, Test_Tile{type = 2}, layer = 1)
	minimap := Minimap {
		width  = 1,
		height = 1,
		pixels = make([]Color, 1),
	}
	defer delete(minimap.pixels)

	// When both layers are composed
	minimap_build(
		&minimap,
		&world_map,
		Minimap_Options(Test_Tile) {
			fog = COLOR_BLACK,
			layers = []Minimap_Layer(Test_Tile) {
				{layer = 0, color_for = proc(tile: Test_Tile) -> Color {return COLOR_WHITE}},
				{layer = 1, color_for = proc(tile: Test_Tile) -> Color {
						return tile.type == 2 ? COLOR_RED : COLOR_TRANSPARENT
					}},
			},
		},
	)

	// Then the decoration wins where it is opaque
	testing.expect_value(t, minimap.pixels[0], COLOR_RED)
}

@(test)
minimap_tile_to_texture_uses_the_window_origin :: proc(t: ^testing.T) {
	// Given a minimap whose top-left tile is {10, 20}
	minimap := Minimap {
		width  = 8,
		height = 8,
		origin = {10, 20},
	}

	// When
	pixel, inside := minimap_tile_to_texture(minimap, {12, 23})
	outside, outside_inside := minimap_tile_to_texture(minimap, {9, 20})

	// Then
	testing.expect(t, inside, "expected a tile inside the window")
	testing.expect_value(t, pixel, [2]int{2, 3})
	testing.expect(t, !outside_inside, "expected a tile outside the window")
	testing.expect_value(t, outside, [2]int{-1, 0})
}

@(test)
minimap_set_pixel_rejects_out_of_bounds :: proc(t: ^testing.T) {
	// Given a 2x2 minimap
	minimap := Minimap {
		width  = 2,
		height = 2,
		pixels = make([]Color, 4),
	}
	defer delete(minimap.pixels)

	// When
	inside := minimap_set_pixel(&minimap, 1, 1, COLOR_WHITE)
	outside := minimap_set_pixel(&minimap, 2, 0, COLOR_WHITE)

	// Then
	testing.expect(t, inside, "expected an in-bounds pixel to be written")
	testing.expect(t, !outside, "expected an out-of-bounds pixel to be rejected")
	testing.expect_value(t, minimap.pixels[3], COLOR_WHITE)
}

@(test)
minimap_set_marker_draws_around_the_tile :: proc(t: ^testing.T) {
	// Given a 3x3 minimap with the origin at {10, 10}
	minimap := Minimap {
		width  = 3,
		height = 3,
		origin = {10, 10},
		pixels = make([]Color, 9),
	}
	defer delete(minimap.pixels)

	// When a radius-1 marker is set on the center tile
	inside := minimap_set_marker(&minimap, {11, 11}, COLOR_WHITE, 1)

	// Then the full 3x3 window is marked
	testing.expect(t, inside, "expected a marker inside the window")
	for pixel in minimap.pixels {
		testing.expect_value(t, pixel, COLOR_WHITE)
	}
}
