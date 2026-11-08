// Package game is the Robi2D examples app. It holds the shared shell and one
// scene per example. See docs/plans/examples.md.
package game

import "../../engine"
import "core:math/rand"

// Example_Id names every scene the examples app registers.
Example_Id :: enum {
	Launcher,
	Bullet_Heaven,
	Auto_Chess,
	Trials,
	Factory,
	Rts,
	Colony,
	Four_X,
	Bunnymark,
}

// Example_Action names every rebindable shell action.
Example_Action :: enum {
	Pause,
	Debug,
}

// Example_Wave groups the examples that share a milestone.
Example_Wave :: enum {
	One,
	Two,
	Three,
}

// example_wave returns the wave that owns an example.
example_wave :: proc(id: Example_Id) -> Example_Wave {
	switch id {
	case .Launcher, .Bullet_Heaven, .Auto_Chess, .Trials, .Bunnymark:
		return .One
	case .Factory, .Rts:
		return .Two
	case .Colony, .Four_X:
		return .Three
	}
	return .One
}

// Example_Scene_Data holds one variant per scene. Each scene casts to its own
// variant at the top of its callbacks.
Example_Scene_Data :: union {
	Launcher_Scene_Data,
	Bullet_Heaven_Scene_Data,
	Auto_Chess_Scene_Data,
	Trials_Scene_Data,
	Factory_Scene_Data,
	Rts_Scene_Data,
	Colony_Scene_Data,
	Four_X_Scene_Data,
	Bunnymark_Scene_Data,
	Placeholder_Scene_Data,
}

// Debug_Stats holds the per-frame counts a scene wants in the debug overlay.
// A scene that has nothing to report leaves the fields at zero.
Debug_Stats :: struct {
	entities:    int,
	projectiles: int,
	particles:   int,
	sprites:     int,
}

// Example_Data is the shared state that outlives every scene. The scene manager
// passes it to every callback, and the engine never reads it.
Example_Data :: struct {
	scene_manager:  engine.Scene_Manager(Example_Id, Example_Scene_Data, Example_Data),
	action_map:     engine.Input_Action_Map(Example_Action),
	music_bus:      engine.Audio_Bus,
	sfx_bus:        engine.Audio_Bus,
	settings:       Example_Settings,
	assets:         Example_Shared_Assets,
	debug_stats:    Debug_Stats,
	paused:         bool,
	show_settings:  bool,
	show_debug:     bool,
	quit_requested: bool,
}

// example_scene_create returns the scene for one example id. The launcher and
// the wave one and wave two examples have their own scenes. Later waves return
// a placeholder until their scene file lands.
example_scene_create :: proc(id: Example_Id) -> engine.Scene(Example_Scene_Data, Example_Data) {
	switch id {
	case .Launcher:
		return launcher_scene_create()
	case .Bullet_Heaven:
		return bullet_heaven_scene_create()
	case .Auto_Chess:
		return auto_chess_scene_create()
	case .Trials:
		return trials_scene_create()
	case .Factory:
		return factory_scene_create()
	case .Rts:
		return rts_scene_create()
	case .Colony:
		return colony_scene_create()
	case .Four_X:
		return four_x_scene_create()
	case .Bunnymark:
		return bunnymark_scene_create()
	}
	return placeholder_scene_create(id)
}

// example_register_scenes registers one scene per example id.
example_register_scenes :: proc(
	scene_manager: ^engine.Scene_Manager(Example_Id, Example_Scene_Data, Example_Data),
) {
	for id in Example_Id {
		engine.scene_manager_add_scene(scene_manager, id, example_scene_create(id))
	}
}

// example_rand_float wraps the engine helper with a seeded state.
example_rand_float :: proc(state: ^rand.Default_Random_State, min, max: f32) -> f32 {
	generator := rand.default_random_generator(state)
	return engine.rand_float(&generator, min, max)
}

// example_rand_int wraps the engine helper with a seeded state.
example_rand_int :: proc(state: ^rand.Default_Random_State, min, max: int) -> int {
	generator := rand.default_random_generator(state)
	return engine.rand_int(&generator, min, max)
}

// example_is_game_scene reports whether id is an example, not the launcher.
example_is_game_scene :: proc(id: Example_Id) -> bool {
	return id != .Launcher
}
