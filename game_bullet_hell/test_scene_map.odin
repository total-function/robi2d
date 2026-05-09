package game_bullet_hell

import "../engine"

SCENE_MAP_WIDTH_IN_PIXELS :: 1000
SCENE_MAP_HEIGHT_IN_PIXELS :: 1000

SCENE_MAP_GRID_WIDTH_IN_PIXELS :: 100
SCENE_MAP_GRID_HEIGHT_IN_PIXELS :: 100

SCENE_MAP_NUMBER_OF_COLLUMNS :: 10
SCENE_MAP_NUMBER_OF_ROWS :: 10

//TODO: create propelry a 2d map
Scene_Map :: struct {}

scene_map_update :: proc(scene_map: ^Scene_Map) {}

scene_map_draw :: proc(scene_map: Scene_Map, camera: engine.Camera) {
	for i in -10 ..= 10 {
		thickness := camera.zoom * (i == 0 ? 4 : 1)
		color := i == 0 ? engine.COLOR_LIGHT_GREEN : engine.COLOR_GREEN

		engine.shapes_draw_line(
			engine.Shapes_Line {
				start = {SCENE_MAP_GRID_WIDTH_IN_PIXELS * f32(i), -SCENE_MAP_HEIGHT_IN_PIXELS},
				end = {SCENE_MAP_GRID_WIDTH_IN_PIXELS * f32(i), SCENE_MAP_HEIGHT_IN_PIXELS},
				thickness = thickness,
				color = color,
			},
		)
		engine.shapes_draw_line(
			engine.Shapes_Line {
				start = {-SCENE_MAP_WIDTH_IN_PIXELS, SCENE_MAP_GRID_HEIGHT_IN_PIXELS * f32(i)},
				end = {SCENE_MAP_WIDTH_IN_PIXELS, SCENE_MAP_GRID_HEIGHT_IN_PIXELS * f32(i)},
				thickness = thickness,
				color = color,
			},
		)

		if i == 0 {
			engine.shapes_draw_line(
				engine.Shapes_Line {
					start = {0, -SCENE_MAP_HEIGHT_IN_PIXELS},
					end = {0, SCENE_MAP_HEIGHT_IN_PIXELS},
					thickness = 1,
					color = engine.COLOR_RED,
				},
			)
			engine.shapes_draw_line(
				engine.Shapes_Line {
					start = {-SCENE_MAP_WIDTH_IN_PIXELS, 0},
					end = {SCENE_MAP_WIDTH_IN_PIXELS, 0},
					thickness = 1,
					color = engine.COLOR_RED,
				},
			)
		}
	}

	// k2.draw_circle({}, 200, k2.color_alpha(COLOR_RED, 80))
	// k2.draw_circle_outline({}, 200, 20, k2.color_alpha(COLOR_WHITE, 80))
}
