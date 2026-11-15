// Package game is the Robi2D examples app. It holds the shared shell and one
// scene per example. See docs/archive/examples.md.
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
	Platformer,
	Physics_Puzzle,
	Tower_Defense,
	Roguelike,
	Stealth,
	Skeleton_Demo,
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
	Four_A,
	Four_B,
	Five,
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
	case .Platformer, .Physics_Puzzle, .Tower_Defense:
		return .Four_A
	case .Roguelike, .Stealth:
		return .Four_B
	case .Skeleton_Demo:
		return .Five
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
	Platformer_Scene_Data,
	Physics_Puzzle_Scene_Data,
	Tower_Defense_Scene_Data,
	Roguelike_Scene_Data,
	Stealth_Scene_Data,
	Skeleton_Demo_Scene_Data,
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
	scene_manager:           engine.Scene_Manager(Example_Id, Example_Scene_Data, Example_Data),
	action_map:              engine.Input_Action_Map(Example_Action),
	music_bus:               engine.Audio_Bus,
	sfx_bus:                 engine.Audio_Bus,
	settings:                Example_Settings,
	assets:                  Example_Shared_Assets,
	debug_stats:             Debug_Stats,
	// scene_fade covers the frame during a scene switch.
	scene_fade:              engine.Fade,
	// scene_transition_phase is the current stage of the fade.
	scene_transition_phase:  Example_Scene_Transition_Phase,
	// scene_transition_target is the scene to switch to at full black.
	scene_transition_target: Example_Id,
	// scene_transition_queued is the next scene, requested while a fade runs.
	scene_transition_queued: Maybe(Example_Id),
	paused:                  bool,
	show_settings:           bool,
	show_debug:              bool,
	quit_requested:          bool,
}

// example_scene_create returns the scene for one example id. Every current id
// has its own scene. An id added before its scene file lands returns a
// placeholder.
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
	case .Platformer:
		return platformer_scene_create()
	case .Physics_Puzzle:
		return physics_puzzle_scene_create()
	case .Tower_Defense:
		return tower_defense_scene_create()
	case .Roguelike:
		return roguelike_scene_create()
	case .Stealth:
		return stealth_scene_create()
	case .Skeleton_Demo:
		return skeleton_demo_scene_create()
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
