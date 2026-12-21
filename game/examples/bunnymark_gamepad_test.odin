#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
bunnymark_gamepad_buttons_change_sprite_counts :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a world with 1000 sprites and a gamepad
	world: Bunnymark_World
	bunnymark_world_init(&world, context.allocator, 1)
	defer bunnymark_world_destroy(&world)
	bunnymark_world_set_count(&world, 1000)
	test_input: _Example_Gamepad_Test_Input

	// When A goes down
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Down},
	)
	_bunnymark_scene_gamepad_update(&world, &test_input.input)

	// Then it adds 1000 sprites
	testing.expect_value(t, len(world.bunnies), 2000)

	// When B goes down
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Right},
	)
	_bunnymark_scene_gamepad_update(&world, &test_input.input)

	// Then it removes 1000 sprites
	testing.expect_value(t, len(world.bunnies), 1000)

	// When Y goes down from 1000
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Right_Face_Up})
	_bunnymark_scene_gamepad_update(&world, &test_input.input)

	// Then it moves to the next preset
	testing.expect_value(t, len(world.bunnies), 5000)

	// When X goes down
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Left},
	)
	_bunnymark_scene_gamepad_update(&world, &test_input.input)

	// Then it clears every sprite
	testing.expect_value(t, len(world.bunnies), 0)
}

@(test)
bunnymark_preset_cycle_picks_next_higher_and_wraps :: proc(t: ^testing.T) {
	// When the count is a preset
	next_first := _bunnymark_scene_next_preset_count(1000)
	next_second := _bunnymark_scene_next_preset_count(5000)
	next_third := _bunnymark_scene_next_preset_count(10000)

	// Then it steps up to the next preset
	testing.expect_value(t, next_first, 5000)
	testing.expect_value(t, next_second, 10000)
	testing.expect_value(t, next_third, 20000)

	// When the count is at or above the last preset
	wrap_last := _bunnymark_scene_next_preset_count(20000)
	wrap_over := _bunnymark_scene_next_preset_count(25000)

	// Then it wraps back to the first preset
	testing.expect_value(t, wrap_last, 1000)
	testing.expect_value(t, wrap_over, 1000)

	// When the count sits between presets
	between := _bunnymark_scene_next_preset_count(2000)
	empty := _bunnymark_scene_next_preset_count(0)

	// Then it picks the next higher preset
	testing.expect_value(t, between, 5000)
	testing.expect_value(t, empty, 1000)
}

@(test)
bunnymark_camera_zoom_fits_arena_and_clamps :: proc(t: ^testing.T) {
	// Given the 1280x720 reference screen
	fit := _bunnymark_scene_camera_zoom({1280, 720})

	// Then the zoom is 1
	testing.expect_value(t, fit, f32(1))

	// When the screen is larger and smaller than the arena
	large := _bunnymark_scene_camera_zoom({2560, 1440})
	small := _bunnymark_scene_camera_zoom({100, 100})

	// Then the zoom clamps to the allowed range
	testing.expect_value(t, large, f32(2))
	testing.expect_value(t, small, f32(0.25))
}
