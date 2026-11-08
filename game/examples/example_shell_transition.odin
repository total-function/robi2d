package game

import "../../engine"

// EXAMPLE_SCENE_FADE_DURATION is the length of each half of a scene switch in
// seconds.
EXAMPLE_SCENE_FADE_DURATION :: 0.18

// Example_Scene_Transition_Phase is the stage of a fade-out, switch, fade-in
// sequence.
Example_Scene_Transition_Phase :: enum {
	// None means no transition is running.
	None,
	// Fade_Out darkens the current scene before the switch.
	Fade_Out,
	// Fade_In clears the new scene after the switch.
	Fade_In,
}

// example_shell_transition_start fades to black, switches to target, then fades
// the new scene in. A running fade keeps its current stage and stores target
// for the next switch.
example_shell_transition_start :: proc(data: ^Example_Data, target: Example_Id) {
	switch data.scene_transition_phase {
	case .Fade_Out:
		data.scene_transition_target = target
		return
	case .Fade_In:
		data.scene_transition_queued = target
		return
	case .None:
	}

	data.scene_transition_target = target
	data.scene_transition_phase = .Fade_Out
	engine.fade_start(&data.scene_fade, engine.COLOR_BLACK, 0, 1, EXAMPLE_SCENE_FADE_DURATION)
}

// example_shell_transition_update advances the fade and switches the scene at
// full black. It also captures a delayed switch from a scene that does not call
// the helper. Call it before scene_manager_update_scene.
example_shell_transition_update :: proc(data: ^Example_Data, engine_state: ^engine.Engine_State) {
	// Take a queued switch before the scene manager applies it without a fade.
	if queued, has_queued := data.scene_manager.pending_scene.?; has_queued {
		data.scene_manager.pending_scene = nil
		example_shell_transition_start(data, queued)
	}

	delta_time := engine_state.time.delta
	if delta_time <= 0 {
		delta_time = EXAMPLE_SCENE_FADE_DURATION
	}

	switch data.scene_transition_phase {
	case .None:
		return
	case .Fade_Out:
		engine.fade_update(&data.scene_fade, delta_time)
		if !engine.fade_finished(data.scene_fade) {
			return
		}
		target := data.scene_transition_target
		if queued, has_queued := data.scene_transition_queued.?; has_queued {
			target = queued
			data.scene_transition_queued = nil
		}
		engine.scene_manager_switch_scene_instant(&data.scene_manager, target, engine_state)
		data.scene_transition_phase = .Fade_In
		engine.fade_start(&data.scene_fade, engine.COLOR_BLACK, 1, 0, EXAMPLE_SCENE_FADE_DURATION)
	case .Fade_In:
		engine.fade_update(&data.scene_fade, delta_time)
		if !engine.fade_finished(data.scene_fade) {
			return
		}
		data.scene_transition_phase = .None
		if queued, has_queued := data.scene_transition_queued.?; has_queued {
			data.scene_transition_queued = nil
			example_shell_transition_start(data, queued)
		}
	}
}

// example_shell_transition_draw fills the frame with the current fade. Call it
// after the scene draw and before the UI render. A headless run has no screen,
// so the draw is skipped there.
example_shell_transition_draw :: proc(data: ^Example_Data) {
	engine.fade_draw(data.scene_fade)
}
