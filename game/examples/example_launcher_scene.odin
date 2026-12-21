package game

import "../../engine"
import "base:runtime"

// LAUNCHER_GROUP_COUNT is the number of genre tabs on the launcher.
LAUNCHER_GROUP_COUNT :: 5
// LAUNCHER_SLIDE_SECONDS is the length of the launcher window slide-in.
LAUNCHER_SLIDE_SECONDS :: 0.22
// LAUNCHER_SLIDE_DISTANCE is how far the window starts below its resting place,
// in screen pixels.
LAUNCHER_SLIDE_DISTANCE :: 36

// Launcher_Scene_Data is the launcher scene state.
Launcher_Scene_Data :: struct {
	// active_group is the selected genre tab index.
	active_group: int,
	// open_seconds counts the time since the scene switch, for the slide-in.
	open_seconds: f32,
}

// launcher_scene_init resets the selected genre tab and the slide timer on every
// switch in.
launcher_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	launcher := &scene_data.(Launcher_Scene_Data)
	launcher.active_group = 0
	launcher.open_seconds = 0
}

// launcher_scene_update advances the slide-in timer.
launcher_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	launcher := &scene_data.(Launcher_Scene_Data)
	launcher.open_seconds += engine_state.time.delta
}

// launcher_scene_draw draws one genre tab with its example buttons.
launcher_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	launcher := &scene_data.(Launcher_Scene_Data)
	ctx := &engine_state.ui.ctx

	launcher_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{560, 400},
		.Middle_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	// The window slides up into place with an eased motion on each switch in.
	progress := clamp(launcher.open_seconds / LAUNCHER_SLIDE_SECONDS, 0, 1)
	slide := i32((1 - engine.ease_out_cubic(progress)) * LAUNCHER_SLIDE_DISTANCE)
	launcher_rect.y += slide
	if engine.ui_hud_window(ctx, "Robi2D Examples", launcher_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {32, -1}, 32)
		if game_data.assets.has_atlas {
			if logo, found := engine.texture_atlas_get_tile(game_data.assets.atlas, "logo");
			   found {
				engine.ui_image(ctx, game_data.assets.atlas.texture, logo.source)
			} else {
				engine.ui_dummy(ctx, 32, 32)
			}
		} else {
			engine.ui_dummy(ctx, 32, 32)
		}
		engine.ui_label(ctx, "Robi2D Examples")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "One small, playable slice per engine feature.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_separator(ctx)

		launcher.active_group = clamp(launcher.active_group, 0, LAUNCHER_GROUP_COUNT - 1)
		engine.ui_tab_bar(ctx, _launcher_group_tabs[:], &launcher.active_group)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, _launcher_group_tabs[launcher.active_group])
		_launcher_draw_group(ctx, game_data, launcher.active_group)

		engine.ui_layout_row(ctx, {-1})
		engine.ui_separator(ctx)
		engine.ui_layout_row(ctx, {230, 230}, 32)
		if .SUBMIT in engine.ui_button(ctx, "Settings") {
			game_data.show_settings = true
		}
		if .SUBMIT in engine.ui_button(ctx, "Quit") {
			game_data.quit_requested = true
		}

		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "P or Escape pauses. F3 toggles the debug overlay.")
	}
}

// launcher_scene_destroy releases nothing.
launcher_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {}

// launcher_scene_create returns the launcher scene.
launcher_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Launcher_Scene_Data{},
		scene_init = launcher_scene_init,
		scene_update = launcher_scene_update,
		scene_draw = launcher_scene_draw,
		scene_destroy = launcher_scene_destroy,
	}
}

// _launcher_draw_group lays out one genre as pairs of buttons, so the list never
// becomes one long column.
@(private)
_launcher_draw_group :: proc(ctx: ^engine.UI_Context, game_data: ^Example_Data, group: int) {
	ids := _launcher_group_ids[group]
	for index := 0; index < len(ids); index += 2 {
		engine.ui_layout_row(ctx, {244, 244}, 38)
		for offset in 0 ..< 2 {
			child := index + offset
			if child >= len(ids) {
				engine.ui_dummy(ctx, 244, 38)
				continue
			}
			id := ids[child]
			options := engine.UI_Options{.ALIGN_CENTER}
			if child == 0 {
				options += {.DEFAULT_FOCUS}
			}
			if .SUBMIT in engine.ui_button(ctx, _launcher_label(id), options = options) {
				example_play_sfx(game_data, game_data.assets.click, 0.5)
				example_shell_transition_start(game_data, id)
			}
		}
	}
}

// _launcher_group_tabs names the genre tabs in display order.
@(private)
_launcher_group_tabs := [LAUNCHER_GROUP_COUNT]string {
	"Action",
	"Strategy",
	"Sim",
	"Physics",
	"Roguelikes",
}

// _launcher_group_ids maps each genre tab to its examples.
@(private)
_launcher_group_ids := [LAUNCHER_GROUP_COUNT][]Example_Id {
	[]Example_Id{.Bullet_Heaven, .Platformer, .Stealth, .Bunnymark, .Skeleton_Demo},
	[]Example_Id{.Auto_Chess, .Rts, .Tower_Defense, .Four_X},
	[]Example_Id{.Factory, .Colony},
	[]Example_Id{.Trials, .Physics_Puzzle},
	[]Example_Id{.Roguelike},
}

@(private)
_launcher_label :: proc(id: Example_Id) -> string {
	switch id {
	case .Launcher:
		return "Launcher"
	case .Bullet_Heaven:
		return "Bullet heaven"
	case .Auto_Chess:
		return "Auto chess"
	case .Trials:
		return "Trials physics"
	case .Factory:
		return "Factory"
	case .Rts:
		return "RTS"
	case .Colony:
		return "Colony sim"
	case .Four_X:
		return "4X"
	case .Bunnymark:
		return "Bunnymark"
	case .Platformer:
		return "Platformer"
	case .Physics_Puzzle:
		return "Physics puzzle"
	case .Tower_Defense:
		return "Tower defense"
	case .Roguelike:
		return "Roguelike"
	case .Stealth:
		return "Stealth"
	case .Skeleton_Demo:
		return "Skeleton demo"
	}
	return "Example"
}
