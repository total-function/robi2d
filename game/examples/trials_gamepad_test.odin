#+build !js
package game

import "../../engine"
import "core:testing"

@(private)
_trials_gamepad_test_pad :: proc(
	test_input: ^_Example_Gamepad_Test_Input,
	buttons_held: []engine.Gamepad_Button = nil,
	buttons_down: []engine.Gamepad_Button = nil,
	stick: engine.Vec2 = {},
	right_trigger: f32 = 0,
	left_trigger: f32 = 0,
) {
	_example_gamepad_test_setup(
		test_input,
		buttons_held = buttons_held,
		buttons_down = buttons_down,
	)
	test_input.state.axes[.Left_Stick_X] = stick.x
	test_input.state.axes[.Left_Stick_Y] = stick.y
	test_input.state.axes[.Right_Trigger] = right_trigger
	test_input.state.axes[.Left_Trigger] = left_trigger
	_example_gamepad_test_current = test_input.state
	engine.input_script_apply(&test_input.input, {})
}

@(test)
trials_gamepad_triggers_and_stick_map_throttle_and_brake :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a full right trigger
	test_input: _Example_Gamepad_Test_Input
	_trials_gamepad_test_pad(&test_input, right_trigger = 1)

	// When input is read
	throttle, lean := _trials_scene_input(&test_input.input)
	// Then it accelerates at full throttle with no lean
	testing.expect_value(t, throttle, f32(1))
	testing.expect_value(t, lean, f32(0))

	// Given a full left trigger
	_trials_gamepad_test_pad(&test_input, left_trigger = 1)
	// When input is read
	throttle, lean = _trials_scene_input(&test_input.input)
	// Then it brakes at full strength with no lean
	testing.expect_value(t, throttle, f32(-1))
	testing.expect_value(t, lean, f32(0))

	// Given the left stick up and right
	_trials_gamepad_test_pad(&test_input, stick = {0.8, -0.8})
	// When input is read
	throttle, lean = _trials_scene_input(&test_input.input)
	// Then the stick values map to throttle and lean
	testing.expect_value(t, throttle, f32(0.8))
	testing.expect_value(t, lean, f32(0.8))

	// Given both a throttle trigger and a brake trigger
	_trials_gamepad_test_pad(&test_input, right_trigger = 0.8, left_trigger = 0.5)
	// When input is read
	throttle, lean = _trials_scene_input(&test_input.input)
	// Then the combined value is analog and clamped
	testing.expect(t, abs(throttle - 0.3) < 0.001, "expected combined throttle near 0.3")
	testing.expect_value(t, lean, f32(0))

	// Given the D-pad up and right trigger both active
	_trials_gamepad_test_pad(
		&test_input,
		buttons_held = {engine.Gamepad_Button.Left_Face_Up},
		right_trigger = 1,
	)
	// When input is read
	throttle, lean = _trials_scene_input(&test_input.input)
	// Then throttle clamps to 1 and lean stays 0
	testing.expect_value(t, throttle, f32(1))
	testing.expect_value(t, lean, f32(0))
}

@(test)
trials_gamepad_dpad_and_stick_map_lean :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	test_input: _Example_Gamepad_Test_Input

	// Given D-pad left
	_trials_gamepad_test_pad(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Left})
	// When input is read
	throttle, lean := _trials_scene_input(&test_input.input)
	// Then the bike leans back
	testing.expect_value(t, throttle, f32(0))
	testing.expect_value(t, lean, f32(-1))

	// Given D-pad right
	_trials_gamepad_test_pad(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Right})
	// When input is read
	throttle, lean = _trials_scene_input(&test_input.input)
	// Then the bike leans forward
	testing.expect_value(t, lean, f32(1))

	// Given the left stick left
	_trials_gamepad_test_pad(&test_input, stick = {-0.6, 0})
	// When input is read
	throttle, lean = _trials_scene_input(&test_input.input)
	// Then the stick leans back
	testing.expect_value(t, throttle, f32(0))
	testing.expect_value(t, lean, f32(-0.6))
}

@(test)
trials_keyboard_still_maps_throttle_brake_and_lean :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a gamepad with no input and scripted keyboard keys
	test_input: _Example_Gamepad_Test_Input
	_trials_gamepad_test_pad(&test_input)
	engine.input_script_apply(&test_input.input, held = {.W, .D})

	// When input is read
	throttle, lean := _trials_scene_input(&test_input.input)
	// Then the keyboard drives the same throttle and lean values
	testing.expect_value(t, throttle, f32(1))
	testing.expect_value(t, lean, f32(1))

	// Given the brake and lean-back keys held
	engine.input_script_apply(&test_input.input, held = {.S, .A})
	// When input is read
	throttle, lean = _trials_scene_input(&test_input.input)
	// Then the opposite keys still brake and lean back
	testing.expect_value(t, throttle, f32(-1))
	testing.expect_value(t, lean, f32(-1))
}

@(test)
trials_gamepad_lb_and_keyboard_r_reset_bike_and_timer :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a running bike
	scene_data: Example_Scene_Data = Trials_Scene_Data{}
	scene := &scene_data.(Trials_Scene_Data)
	trials_world_init(&scene.world, context.allocator)
	defer trials_world_destroy(&scene.world)
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input

	scene.world.timer = 4
	_trials_gamepad_test_pad(&test_input)
	state.input_manager = test_input.input
	engine.input_script_apply(&state.input_manager, {}, pressed = {.R})

	// When R is pressed
	trials_scene_update(&scene_data, &game_data, state)
	// Then the bike and timer reset
	testing.expect_value(t, scene.world.timer, f32(0))
	testing.expect_value(t, trials_world_center(&scene.world), TRIALS_SPAWN)

	// Given the timer has run again
	scene.world.timer = 4
	_trials_gamepad_test_pad(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	state.input_manager = test_input.input

	// When LB is pressed
	trials_scene_update(&scene_data, &game_data, state)
	// Then the bike and timer reset
	testing.expect_value(t, scene.world.timer, f32(0))
	testing.expect_value(t, trials_world_center(&scene.world), TRIALS_SPAWN)
}

@(test)
trials_camera_stays_static_and_fits_the_course :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a scene whose camera was left in Follow mode by a previous scene
	scene_data: Example_Scene_Data = Trials_Scene_Data{}
	scene := &scene_data.(Trials_Scene_Data)
	trials_world_init(&scene.world, context.allocator)
	defer trials_world_destroy(&scene.world)
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	state.camera.mode = .Follow
	state.camera.target = {-100, 200}
	state.camera.zoom = 9
	test_input: _Example_Gamepad_Test_Input
	_trials_gamepad_test_pad(&test_input)
	state.input_manager = test_input.input

	// When the scene updates
	trials_scene_update(&scene_data, &game_data, state)

	// Then the camera is static and fitted to the course
	screen := engine.screen_get_size()
	expected_zoom := clamp(min(screen.x / 1280, screen.y / 720), 0.25, 4)
	testing.expect_value(t, state.camera.mode, engine.Camera_Mode.Static)
	testing.expect_value(t, state.camera.target, engine.Vec2{640, 360})
	testing.expect_value(t, state.camera.zoom, expected_zoom)
}
