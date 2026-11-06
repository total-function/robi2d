# Pause menu recipe

Goal: pause gameplay with one action, then draw a menu over the frozen scene.

Put the pause flag in the play scene data. `game/_template/play_scene.odin` also
keeps a settings panel flag:

```odin
Play_Scene_Data :: struct {
	paused:        bool,
	show_settings: bool,
}
```

Toggle it in `scene_update` with an input action:

```odin
play := &scene_data.(Play_Scene_Data)
if engine.input_action_went_down(
	game_data.action_map,
	&engine_state.input_manager,
	.Global,
	.Pause,
) {
	play.paused = !play.paused
	play.show_settings = false
}
if play.paused {
	return
}
// Gameplay update goes here.
```

Draw the world first, then the overlay in screen space. The overlay goes after
`camera_end`, so it is not affected by the camera:

```odin
ctx := &engine_state.ui.ctx

engine.camera_begin(engine_state.camera)
engine.shapes_draw_rectangle({-32, -32, 64, 64}, engine.COLOR_WHITE)
engine.camera_end()

if !play.paused {
	return
}

pause_rect := engine.ui_anchor_rect(
	engine.ui_screen_size(),
	{360, 240},
	.Middle_Center,
	TEMPLATE_PANEL_MARGIN,
)
if engine.ui_hud_window(ctx, "Paused", pause_rect, {.RESPONSIVE}) {
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Resume") {
		play.paused = false
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Main Menu") {
		engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Menu)
	}
}
```

Draw the overlay after the world and before `ui_end` and `ui_render`. The game
loop already opened the UI with `ui_begin`, so the scene can add widgets.

Source: `game/_template/play_scene.odin` (`play_scene_update`,
`play_scene_draw`).
