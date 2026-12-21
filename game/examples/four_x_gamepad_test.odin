#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
four_x_gamepad_cursor_moves_and_clamps_to_map_bounds :: proc(t: ^testing.T) {
	// Given a fresh four x scene
	scene_data: Example_Scene_Data = Four_X_Scene_Data{}
	game_data: Example_Data
	four_x_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Four_X_Scene_Data)

	// Then the cursor starts on the first player unit
	testing.expect_value(t, scene.cursor, engine.Tile_Position{4, 4})

	// When the cursor moves far past each corner
	_four_x_scene_move_cursor(scene, -30, -30)
	// Then it clamps to the top-left tile
	testing.expect_value(t, scene.cursor, engine.Tile_Position{0, 0})
	_four_x_scene_move_cursor(scene, 30, 30)
	// And it clamps to the bottom-right tile
	testing.expect_value(
		t,
		scene.cursor,
		engine.Tile_Position{FOUR_X_MAP_WIDTH - 1, FOUR_X_MAP_HEIGHT - 1},
	)
	_four_x_scene_move_cursor(scene, -1, 0)
	testing.expect_value(
		t,
		scene.cursor,
		engine.Tile_Position{FOUR_X_MAP_WIDTH - 2, FOUR_X_MAP_HEIGHT - 1},
	)

	// Given a world with no player units
	empty_world: Four_X_World
	// Then the start cursor falls back to the center tile
	testing.expect_value(
		t,
		_four_x_scene_player_start_cursor(&empty_world),
		engine.Tile_Position{4, 4},
	)
}

@(test)
four_x_gamepad_actions_select_move_end_turn_and_reset :: proc(t: ^testing.T) {
	// Given a fresh four x scene
	scene_data: Example_Scene_Data = Four_X_Scene_Data{}
	game_data: Example_Data
	four_x_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Four_X_Scene_Data)
	world := &scene.world

	// When A activates the cursor on the starting player unit
	four_x_scene_click(scene, scene.cursor)
	// Then that unit is selected
	testing.expect_value(t, scene.selected, 0)
	testing.expect_value(t, scene.message, "Selected Warrior. Moves left 2.")

	// When B clears the selection
	_four_x_scene_clear_selection(scene)
	// Then nothing is selected
	testing.expect_value(t, scene.selected, -1)
	testing.expect_value(t, scene.message, "Selection cleared.")

	// When A selects the unit again and A activates an adjacent tile
	four_x_scene_click(scene, {4, 4})
	four_x_scene_click(scene, {5, 4})
	// Then the unit moves to that tile
	testing.expect_value(t, world.units[0].position, engine.Tile_Position{5, 4})
	testing.expect_value(t, world.units[0].moves, 1)
	testing.expect_value(t, scene.message, "Unit moved. Moves left 1.")

	// When the end turn helper runs
	_four_x_scene_end_turn(scene)
	// Then the turn advances
	testing.expect_value(t, world.turn, 2)
	testing.expect_value(t, scene.message, "Turn 2 begins.")

	// Given the selected unit is dead
	world.units[scene.selected].hp = 0
	// When the end turn helper runs again
	_four_x_scene_end_turn(scene)
	// Then the dead selection clears
	testing.expect_value(t, scene.selected, -1)

	// When the reset helper runs
	_four_x_scene_reset(scene)
	// Then the world, selection, cursor, and message reset
	testing.expect_value(t, world.turn, 1)
	testing.expect_value(t, world.units[0].position, engine.Tile_Position{4, 4})
	testing.expect_value(t, scene.selected, -1)
	testing.expect_value(t, scene.cursor, engine.Tile_Position{4, 4})
	testing.expect_value(t, scene.message, "World reset.")
}

@(test)
four_x_gamepad_cycles_living_player_units :: proc(t: ^testing.T) {
	// Given a fresh four x scene with two player units
	scene_data: Example_Scene_Data = Four_X_Scene_Data{}
	game_data: Example_Data
	four_x_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Four_X_Scene_Data)
	world := &scene.world
	scene.selected = -1

	// When the next unit helper runs
	_four_x_scene_cycle_player(scene, 1)
	// Then the first player unit is selected and the cursor moves to it
	testing.expect_value(t, scene.selected, 0)
	testing.expect_value(t, scene.cursor, world.units[0].position)

	// When it runs again
	_four_x_scene_cycle_player(scene, 1)
	// Then the second player unit is selected
	testing.expect_value(t, scene.selected, 1)
	testing.expect_value(t, scene.cursor, world.units[1].position)

	// When it runs again
	_four_x_scene_cycle_player(scene, 1)
	// Then the selection wraps to the first player unit
	testing.expect_value(t, scene.selected, 0)

	// When the previous unit helper runs
	_four_x_scene_cycle_player(scene, -1)
	// Then the selection wraps backwards
	testing.expect_value(t, scene.selected, 1)
	testing.expect_value(t, scene.cursor, world.units[1].position)

	// Given the second player unit is dead
	world.units[1].hp = 0
	// When cycling from the first player unit
	scene.selected = 0
	_four_x_scene_cycle_player(scene, 1)
	// Then only the living player unit is selected
	testing.expect_value(t, scene.selected, 0)
	testing.expect_value(t, scene.cursor, world.units[0].position)

	// Given no player units are alive
	world.units[0].hp = 0
	// When cycling runs
	_four_x_scene_cycle_player(scene, 1)
	// Then the selection stays unchanged
	testing.expect_value(t, scene.selected, 0)
}
