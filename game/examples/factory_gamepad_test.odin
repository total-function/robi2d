#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
factory_scene_gamepad_moves_cursor_and_clamps_at_edges :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a fresh factory scene with its cursor at the starting cell
	scene_data: Example_Scene_Data = Factory_Scene_Data{}
	game_data: Example_Data
	factory_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Factory_Scene_Data)
	testing.expect_value(t, scene.cursor_row, 7)
	testing.expect_value(t, scene.cursor_col, 7)

	// When the D-pad right is held for one frame, before the delay, and past it
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(
		&test_input,
		buttons_held = {engine.Gamepad_Button.Left_Face_Right},
	)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	testing.expect_value(t, scene.cursor_col, 8)
	_factory_scene_handle_gamepad(scene, &test_input.input, 0.1)
	testing.expect_value(t, scene.cursor_col, 8)
	_factory_scene_handle_gamepad(scene, &test_input.input, EXAMPLE_GAMEPAD_REPEAT_DELAY)
	testing.expect_value(t, scene.cursor_col, 9)

	// When the cursor is at the right edge and right repeats
	_example_gamepad_test_setup(&test_input)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	scene.cursor_col = FACTORY_SIZE - 1
	_example_gamepad_test_setup(
		&test_input,
		buttons_held = {engine.Gamepad_Button.Left_Face_Right},
	)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	// Then the cursor stays on the grid
	testing.expect_value(t, scene.cursor_col, FACTORY_SIZE - 1)

	// Given the left stick pushes up while the cursor is at the top edge
	_example_gamepad_test_setup(&test_input)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	scene.cursor_row = 0
	test_input.state.axes[engine.Gamepad_Axis.Left_Stick_Y] = -1
	_example_gamepad_test_current = test_input.state
	// When the stick is read
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	// Then the cursor stays on the grid
	testing.expect_value(t, scene.cursor_row, 0)
}

@(test)
factory_scene_gamepad_places_erases_rotates_and_cycles :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a factory scene with Belt selected and the cursor on an empty cell
	scene_data: Example_Scene_Data = Factory_Scene_Data{}
	game_data: Example_Data
	factory_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Factory_Scene_Data)
	scene.selected = .Belt
	scene.direction = .East
	scene.cursor_row = 3
	scene.cursor_col = 3
	test_input: _Example_Gamepad_Test_Input

	// When A is pressed
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Down},
	)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	// Then the selected building lands at the cursor
	cell := scene.grid.cells[3][3]
	testing.expect_value(t, cell.building, Factory_Building.Belt)
	testing.expect_value(t, cell.direction, Factory_Direction.East)
	testing.expect_value(t, scene.message, "Machine placed.")

	// When X is pressed
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Left},
	)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	// Then the placement direction turns
	testing.expect_value(t, scene.direction, Factory_Direction.South)

	// When Y is pressed over the placed machine
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Right_Face_Up})
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	// Then the machine at the cursor turns
	cell = scene.grid.cells[3][3]
	testing.expect_value(t, cell.direction, Factory_Direction.South)
	testing.expect_value(t, scene.message, "Machine rotated.")

	// When B is pressed over the placed machine
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Right},
	)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	// Then the cell is cleared
	cell = scene.grid.cells[3][3]
	testing.expect_value(t, cell.building, Factory_Building.None)
	testing.expect_value(t, scene.message, "Cell cleared.")

	// When RB cycles forward through the palette
	scene.selected = .Belt
	for expected in ([4]Factory_Building{.Assembler, .Chest, .None, .Miner}) {
		_example_gamepad_test_setup(
			&test_input,
			buttons_down = {engine.Gamepad_Button.Right_Shoulder},
		)
		_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
		testing.expect_value(t, scene.selected, expected)
	}
	// When LB cycles backward
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	testing.expect_value(t, scene.selected, Factory_Building.None)

	// When A is pressed with erase selected
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Down},
	)
	_factory_scene_handle_gamepad(scene, &test_input.input, 1.0 / 60.0)
	// Then the cell stays clear with the clear message
	cell = scene.grid.cells[3][3]
	testing.expect_value(t, cell.building, Factory_Building.None)
	testing.expect_value(t, scene.message, "Cell cleared.")
}

@(test)
factory_scene_camera_stays_static_with_the_panel_offset :: proc(t: ^testing.T) {
	// Given a camera in another mode
	camera: engine.Camera
	camera.mode = .Interactive

	// When the factory updates the camera
	_factory_scene_update_camera(&camera)

	// Then it is static, zoomed to 1, and shifted clear of the HUD
	testing.expect_value(t, camera.mode, engine.Camera_Mode.Static)
	testing.expect_value(t, camera.zoom, f32(1))
	testing.expect_value(t, camera.target.x, f32(FACTORY_HUD_WIDTH) / 2)
	testing.expect_value(t, camera.target.y, f32(0))
}
