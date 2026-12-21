#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
launcher_scene_init_resets_active_group :: proc(t: ^testing.T) {
	// Given a launcher scene on another genre tab
	scene_data: Example_Scene_Data = Launcher_Scene_Data {
		active_group = 3,
	}
	game_data: Example_Data

	// When the launcher scene initializes
	launcher_scene_init(&scene_data, &game_data, context.allocator)

	// Then the first genre tab is selected
	launcher := &scene_data.(Launcher_Scene_Data)
	testing.expect_value(t, launcher.active_group, 0)
}

@(test)
launcher_scene_update_resets_camera_to_fixed_view :: proc(t: ^testing.T) {
	// Given a launcher scene and a camera left in Follow mode, moved, and zoomed
	scene_data: Example_Scene_Data = Launcher_Scene_Data{}
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	state.camera.mode = .Follow
	state.camera.target = {120, -45}
	state.camera.zoom = 2

	// When the launcher scene updates
	launcher_scene_update(&scene_data, &game_data, state)

	// Then the camera returns to the fixed centered view
	testing.expect_value(t, state.camera.mode, engine.Camera_Mode.Static)
	testing.expect_value(t, state.camera.target, engine.Vec2{0, 0})
	testing.expect_value(t, state.camera.zoom, f32(1))

	// And a later update keeps that view without changing the selected tab
	state.camera.mode = .GoTo
	state.camera.target = {-30, 80}
	state.camera.zoom = 3
	launcher_scene_update(&scene_data, &game_data, state)

	testing.expect_value(t, state.camera.mode, engine.Camera_Mode.Static)
	testing.expect_value(t, state.camera.target, engine.Vec2{0, 0})
	testing.expect_value(t, state.camera.zoom, f32(1))
	launcher := &scene_data.(Launcher_Scene_Data)
	testing.expect_value(t, launcher.active_group, 0)
}
