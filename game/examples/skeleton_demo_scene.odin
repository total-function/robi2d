package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:math"

// SKELETON_DEMO_CLIP is the compiled clip that the scene plays.
SKELETON_DEMO_CLIP :: "wave"
// SKELETON_DEMO_CAMERA_TARGET centers the stage on screen.
SKELETON_DEMO_CAMERA_TARGET :: engine.Vec2{0, 0}
// SKELETON_DEMO_HERO_POSITION puts the hero root on the stage.
SKELETON_DEMO_HERO_POSITION :: engine.Vec2{0, 150}
// SKELETON_DEMO_FLOOR_Y is the world y of the floor line under the hero.
SKELETON_DEMO_FLOOR_Y :: f32(210)
// SKELETON_DEMO_MAX_DELTA caps one animation step in seconds.
SKELETON_DEMO_MAX_DELTA :: f32(1.0 / 30.0)

// Skeleton_Demo_Scene_Data holds the loaded rig and the fallback clock.
Skeleton_Demo_Scene_Data :: struct {
	// skeleton is the compiled hero rig. A zero value draws the shape fallback.
	skeleton:           engine.Skeleton,
	// clock advances every update and drives the shape fallback.
	clock:              f32,
	// event_count counts the events polled since the last restart.
	event_count:        int,
	// camera_initialized sets the camera once on the first update.
	camera_initialized: bool,
}

// skeleton_demo_scene_init loads the compiled rig from the embedded bytes.
skeleton_demo_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	scene^ = {}

	bytes, found := example_asset_bytes(EXAMPLE_SKELETON_RIG)
	if !found {
		engine.logger_warnf("skeleton demo: cannot read %s", EXAMPLE_SKELETON_RIG)
		return
	}
	skeleton, err := engine.skeleton_load_from_bytes(bytes, allocator)
	if err != .None {
		engine.logger_warnf(
			"skeleton demo: %s: %s",
			EXAMPLE_SKELETON_RIG,
			engine.skeleton_error_string(err),
		)
		return
	}
	scene.skeleton = skeleton
	if !engine.skeleton_play(&scene.skeleton, SKELETON_DEMO_CLIP) {
		engine.logger_warnf("skeleton demo: clip %q is missing", SKELETON_DEMO_CLIP)
	}
}

// skeleton_demo_scene_update advances the clip and drains its events.
skeleton_demo_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	if !scene.camera_initialized {
		engine_state.camera.target = SKELETON_DEMO_CAMERA_TARGET
		engine_state.camera.zoom = 1
		engine_state.camera.mode = .Static
		scene.camera_initialized = true
	}

	input := &engine_state.input_manager
	if engine.keyboard_key_went_down(input, .Gameplay, .Space) ||
	   engine.keyboard_key_went_down(input, .Gameplay, .R) {
		_skeleton_demo_scene_restart(scene, game_data)
	}

	delta_time := min(engine_state.time.delta, SKELETON_DEMO_MAX_DELTA)
	if delta_time > 0 {
		scene.clock += delta_time
	}
	engine.skeleton_update(&scene.skeleton, delta_time)
	for {
		event, found := engine.skeleton_poll_event(&scene.skeleton)
		if !found {
			break
		}
		scene.event_count += 1
		engine.logger_infof("skeleton demo: %q at %.2f s", event.name, event.time)
	}

	game_data.debug_stats.sprites = engine.skeleton_slot_count(&scene.skeleton)
}

// skeleton_demo_scene_draw draws the stage, the hero, and the HUD.
skeleton_demo_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	engine.camera_begin(engine_state.camera)
	_skeleton_demo_scene_draw_stage()
	if engine.skeleton_slot_count(&scene.skeleton) > 0 && game_data.assets.has_skeleton_atlas {
		engine.skeleton_draw(
			&scene.skeleton,
			game_data.assets.skeleton_atlas,
			SKELETON_DEMO_HERO_POSITION,
		)
	} else {
		_skeleton_demo_scene_draw_fallback(scene)
	}
	engine.camera_end()
	_skeleton_demo_scene_draw_hud(&engine_state.ui.ctx, scene, game_data)
}

// skeleton_demo_scene_destroy frees the loaded rig.
skeleton_demo_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	engine.skeleton_destroy(&scene.skeleton)
}

// skeleton_demo_scene_create returns the skeleton demo scene.
skeleton_demo_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Skeleton_Demo_Scene_Data{},
		scene_init = skeleton_demo_scene_init,
		scene_update = skeleton_demo_scene_update,
		scene_draw = skeleton_demo_scene_draw,
		scene_destroy = skeleton_demo_scene_destroy,
	}
}

// _skeleton_demo_scene_restart rewinds the clip and clears the event count.
@(private)
_skeleton_demo_scene_restart :: proc(scene: ^Skeleton_Demo_Scene_Data, game_data: ^Example_Data) {
	scene.clock = 0
	scene.event_count = 0
	_ = engine.skeleton_play(&scene.skeleton, SKELETON_DEMO_CLIP)
	example_play_sfx(game_data, game_data.assets.click, 0.5)
}

// _skeleton_demo_scene_draw_stage draws a backdrop, a floor, and two posts.
@(private)
_skeleton_demo_scene_draw_stage :: proc() {
	engine.shapes_draw_rectangle(engine.Rect{-420, -260, 840, 470}, engine.COLOR_DARK_BLUE)
	engine.shapes_draw_rectangle_outline(engine.Rect{-420, -260, 840, 470}, 2, engine.COLOR_BLUE)
	engine.shapes_draw_rectangle(
		engine.Rect{-520, SKELETON_DEMO_FLOOR_Y - 6, 1040, 18},
		engine.COLOR_DARK_GRAY,
	)
	engine.shapes_draw_line(
		{-520, SKELETON_DEMO_FLOOR_Y},
		{520, SKELETON_DEMO_FLOOR_Y},
		3,
		engine.COLOR_GRAY,
	)
	for post_x in ([2]f32{-360, 360}) {
		engine.shapes_draw_rectangle(
			engine.Rect{post_x - 8, -260, 16, 470},
			engine.COLOR_DARK_GRAY,
		)
		engine.shapes_draw_circle({post_x, -250}, 10, engine.COLOR_LIGHT_YELLOW)
	}
}

// _skeleton_demo_scene_draw_fallback animates simple shapes when the rig or the
// atlas is missing.
@(private)
_skeleton_demo_scene_draw_fallback :: proc(scene: ^Skeleton_Demo_Scene_Data) {
	base := engine.Vec2{SKELETON_DEMO_HERO_POSITION.x, SKELETON_DEMO_FLOOR_Y - 36}
	swing := math.sin(scene.clock * 2 * math.PI) * 0.7

	body := engine.rect_from_center_size(base, {44, 72})
	engine.shapes_draw_rectangle(body, engine.COLOR_LIGHT_BLUE)
	engine.shapes_draw_rectangle_outline(body, 2, engine.COLOR_DARK_BLUE)
	engine.shapes_draw_circle({base.x, base.y - 54}, 16, engine.COLOR_LIGHT_GRAY)
	engine.shapes_draw_circle_outline({base.x, base.y - 54}, 16, 2, engine.COLOR_DARK_GRAY)

	arm_start := engine.Vec2{base.x + 20, base.y - 24}
	arm_end := arm_start + engine.vec_rotate({0, 44}, swing)
	engine.shapes_draw_line(arm_start, arm_end, 8, engine.COLOR_LIGHT_BLUE)
	engine.shapes_draw_circle(arm_end, 7, engine.COLOR_LIGHT_GRAY)
}

// _skeleton_demo_scene_draw_hud draws the clip name, time, counts, and buttons.
@(private)
_skeleton_demo_scene_draw_hud :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Skeleton_Demo_Scene_Data,
	game_data: ^Example_Data,
) {
	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{420, 250},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Skeleton demo", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Clip %s   Time %.2f s",
				SKELETON_DEMO_CLIP,
				engine.skeleton_time(&scene.skeleton),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		slot_count := engine.skeleton_slot_count(&scene.skeleton)
		switch {
		case slot_count == 0:
			engine.ui_label(ctx, "Fallback: rig missing")
		case !game_data.assets.has_skeleton_atlas:
			engine.ui_label(ctx, "Fallback: atlas missing")
		case:
			engine.ui_label(
				ctx,
				fmt.tprintf("Slots %d   Events %d", slot_count, scene.event_count),
			)
		}
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Space or R restarts the clip.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Restart") {
			_skeleton_demo_scene_restart(scene, game_data)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			example_shell_transition_start(game_data, .Launcher)
		}
	}
}
