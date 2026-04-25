package kill_the_sun_prot

import k2 "karl2d"

WORLD_WIDTH_IN_PIXELS :: 1000
WORLD_HEIGHT_IN_PIXELS :: 1000

WORLD_GRID_WIDTH_IN_PIXELS :: 100
WORLD_GRID_HEIGHT_IN_PIXELS :: 100

WORLD_NUMBER_OF_COLLUMNS :: 10
WORLD_NUMBER_OF_ROWS :: 10

world_draw :: proc(camera: Camera) {
	for i in -10 ..= 10 {
		thickness := camera.zoom * (i == 0 ? 4 : 1)
		color := i == 0 ? k2.LIGHT_GREEN : k2.GREEN

		k2.draw_line(
			{WORLD_GRID_WIDTH_IN_PIXELS * f32(i), -WORLD_HEIGHT_IN_PIXELS},
			{WORLD_GRID_WIDTH_IN_PIXELS * f32(i), WORLD_HEIGHT_IN_PIXELS},
			thickness,
			color,
		)
		k2.draw_line(
			{-WORLD_WIDTH_IN_PIXELS, WORLD_GRID_HEIGHT_IN_PIXELS * f32(i)},
			{WORLD_WIDTH_IN_PIXELS, WORLD_GRID_HEIGHT_IN_PIXELS * f32(i)},
			thickness,
			color,
		)

		if i == 0 {
			k2.draw_line({0, -WORLD_HEIGHT_IN_PIXELS}, {0, WORLD_HEIGHT_IN_PIXELS}, 1, k2.RED)
			k2.draw_line({-WORLD_WIDTH_IN_PIXELS, 0}, {WORLD_WIDTH_IN_PIXELS, 0}, 1, k2.RED)
		}
	}

	k2.draw_circle({}, 200, k2.color_alpha(k2.RED, 80))
	k2.draw_circle_outline({}, 200, 20, k2.color_alpha(k2.WHITE, 80))
}
