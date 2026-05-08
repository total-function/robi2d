package engine

import k2 "../vendor/karl2d"

SCENE_MAP_WIDTH_IN_PIXELS :: 1000
SCENE_MAP_HEIGHT_IN_PIXELS :: 1000

SCENE_MAP_GRID_WIDTH_IN_PIXELS :: 100
SCENE_MAP_GRID_HEIGHT_IN_PIXELS :: 100

SCENE_MAP_NUMBER_OF_COLLUMNS :: 10
SCENE_MAP_NUMBER_OF_ROWS :: 10

//TODO: create propelry a 2d map
Scene_Map :: struct {}

scene_map_update :: proc(scene_map: ^Scene_Map) {}

scene_map_draw :: proc(scene_map: Scene_Map, camera: Camera) {
	for i in -10 ..= 10 {
		thickness := camera.zoom * (i == 0 ? 4 : 1)
		color := i == 0 ? COLOR_LIGHT_GREEN : COLOR_GREEN

		k2.draw_line(
			{SCENE_MAP_GRID_WIDTH_IN_PIXELS * f32(i), -SCENE_MAP_HEIGHT_IN_PIXELS},
			{SCENE_MAP_GRID_WIDTH_IN_PIXELS * f32(i), SCENE_MAP_HEIGHT_IN_PIXELS},
			thickness,
			color,
		)
		k2.draw_line(
			{-SCENE_MAP_WIDTH_IN_PIXELS, SCENE_MAP_GRID_HEIGHT_IN_PIXELS * f32(i)},
			{SCENE_MAP_WIDTH_IN_PIXELS, SCENE_MAP_GRID_HEIGHT_IN_PIXELS * f32(i)},
			thickness,
			color,
		)

		if i == 0 {
			k2.draw_line(
				{0, -SCENE_MAP_HEIGHT_IN_PIXELS},
				{0, SCENE_MAP_HEIGHT_IN_PIXELS},
				1,
				COLOR_RED,
			)
			k2.draw_line(
				{-SCENE_MAP_WIDTH_IN_PIXELS, 0},
				{SCENE_MAP_WIDTH_IN_PIXELS, 0},
				1,
				COLOR_RED,
			)
		}
	}

	// k2.draw_circle({}, 200, k2.color_alpha(COLOR_RED, 80))
	// k2.draw_circle_outline({}, 200, 20, k2.color_alpha(COLOR_WHITE, 80))
}
