package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:math"

// Trials_Scene_Data owns the physics world, the tire atlas, and the display
// state that does not belong to the simulation.
Trials_Scene_Data :: struct {
	world:       Trials_World,
	atlas:       engine.Texture_Atlas,
	has_atlas:   bool,
	tire_tile:   engine.Texture_Atlas_Tile,
	has_tire:    bool,
	lean:        f32,
	print_accum: f32,
}

trials_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Trials_Scene_Data)
	trials_world_init(&scene.world, allocator)
	scene.atlas, scene.has_atlas = example_load_atlas(
		EXAMPLE_TRIALS_ATLAS_IMAGE,
		EXAMPLE_TRIALS_ATLAS_DESCRIPTOR,
		allocator,
	)
	if scene.has_atlas {
		tire, found := engine.texture_atlas_get_tile(scene.atlas, "tire")
		scene.tire_tile = tire
		scene.has_tire = found
	}
}

trials_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Trials_Scene_Data)
	screen := engine.screen_get_size()
	engine_state.camera.target = {640, 360}
	engine_state.camera.zoom = clamp(min(screen.x / 1280, screen.y / 720), 0.25, 4)

	if engine.keyboard_key_went_down(&engine_state.input_manager, .Gameplay, .R) {
		trials_world_reset(&scene.world)
	}

	center := trials_world_center(&scene.world)
	if center.y > 900 || center.x > 1320 {
		trials_world_reset(&scene.world)
	}

	game_data.debug_stats.entities = 1
}

trials_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Trials_Scene_Data)
	input := &engine_state.input_manager

	// Up accelerates, down brakes. Left leans back, right leans forward.
	throttle: f32
	if engine.keyboard_key_is_held(input, .Gameplay, .W) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Up) {
		throttle += 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .S) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Down) {
		throttle -= 1
	}

	lean_input: f32
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		lean_input -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		lean_input += 1
	}
	target_lean := lean_input * 0.42
	scene.lean += (target_lean - scene.lean) * clamp(fixed_delta_time * 9, 0, 1)

	trials_world_step(&scene.world, fixed_delta_time, throttle)
}

trials_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Trials_Scene_Data)
	world := &scene.world
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	engine.shapes_draw_rectangle({0, -360, 1280, 1600}, engine.COLOR_DARK_BLUE)

	// The course is filled in vertical strips, so a concave hill renders
	// correctly without a triangle fan.
	for x := 0; x < 1280; x += 4 {
		height := trials_level_height(f32(x))
		engine.shapes_draw_rectangle({f32(x), height, 4, 1240 - height}, engine.COLOR_DARK_BROWN)
	}
	engine.shapes_draw_polyline(TRIALS_TERRAIN[:], 4, engine.COLOR_BROWN)
	engine.shapes_draw_polyline(TRIALS_TERRAIN[:], 1, engine.COLOR_LIGHT_GRAY)

	finish_height := trials_level_height(TRIALS_FINISH_X)
	engine.shapes_draw_line(
		{f32(TRIALS_FINISH_X), finish_height - 220},
		{f32(TRIALS_FINISH_X), finish_height},
		4,
		engine.COLOR_GREEN,
	)
	engine.shapes_draw_rectangle(
		{f32(TRIALS_FINISH_X), finish_height - 220, 44, 26},
		engine.COLOR_GREEN,
	)

	trials_draw_bike(scene, world)

	engine.camera_end()

	scene.print_accum += engine_state.time.delta
	if scene.print_accum >= 1 {
		scene.print_accum -= 1
		center := trials_world_center(world)
		engine.logger_infof(
			"trials: time=%.1f x=%.0f y=%.0f ground=%.0f contacts=%d",
			world.timer,
			center.x,
			center.y,
			trials_level_height(center.x),
			trials_world_contacts(world),
		)
	}

	trials_hud_draw(ctx, scene, game_data)
}

trials_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Trials_Scene_Data)
	if scene.has_atlas {
		engine.texture_atlas_destroy(&scene.atlas)
	}
	trials_world_destroy(&scene.world)
}

trials_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Trials_Scene_Data{},
		scene_init = trials_scene_init,
		scene_update = trials_scene_update,
		scene_fixed_update = trials_scene_fixed_update,
		scene_draw = trials_scene_draw,
		scene_destroy = trials_scene_destroy,
	}
}

// trials_draw_bike draws the tire from the atlas and a bike frame and rider on
// top of it. The physics body is the rear tire; the front tire follows the
// terrain, so the bike pitch matches the slope.
@(private)
trials_draw_bike :: proc(scene: ^Trials_Scene_Data, world: ^Trials_World) {
	rear := trials_world_center(world)
	front_x := rear.x + 64
	front_y := trials_level_height(front_x) - TRIALS_WHEEL_RADIUS
	base_pitch := math.atan2(front_y - rear.y, front_x - rear.x)
	pitch := base_pitch + scene.lean

	local :: proc(origin: engine.Vec2, pitch: f32, point: engine.Vec2) -> engine.Vec2 {
		return origin + engine.vec_rotate(point, pitch)
	}

	seat := local(rear, pitch, {-12, -42})
	bar := local(rear, pitch, {46, -52})
	peg := local(rear, pitch, {-2, -16})
	front := local(rear, pitch, {64, 0})
	// A forward lean must not push the cosmetic front tire through the ground.
	front.y = min(front.y, trials_level_height(front.x) - TRIALS_WHEEL_RADIUS)

	frame_color := engine.COLOR_ORANGE
	engine.shapes_draw_line(rear, seat, 4, frame_color)
	engine.shapes_draw_line(seat, bar, 4, frame_color)
	engine.shapes_draw_line(seat, peg, 3, engine.COLOR_GRAY)
	engine.shapes_draw_line(peg, rear, 3, engine.COLOR_GRAY)
	engine.shapes_draw_line(bar, front, 5, engine.COLOR_LIGHT_GRAY)
	engine.shapes_draw_line(bar, local(rear, pitch, {52, -60}), 3, engine.COLOR_LIGHT_GRAY)

	trials_draw_tire(scene, rear, TRIALS_WHEEL_RADIUS * 2)
	trials_draw_tire(scene, front, TRIALS_WHEEL_RADIUS * 2)

	hip := local(rear, pitch, {-6, -48})
	shoulder := local(rear, pitch, {12, -74})
	head := local(rear, pitch, {20, -86})
	engine.shapes_draw_line(hip, shoulder, 8, engine.COLOR_YELLOW)
	engine.shapes_draw_line(shoulder, bar, 4, engine.COLOR_WHITE)
	engine.shapes_draw_line(hip, peg, 5, engine.COLOR_WHITE)
	engine.shapes_draw_circle(head, 9, engine.COLOR_CYAN, 12)
	engine.shapes_draw_circle_outline(head, 9, 2, engine.COLOR_BLACK, 12)
}

@(private)
trials_draw_tire :: proc(scene: ^Trials_Scene_Data, center: engine.Vec2, diameter: f32) {
	if scene.has_tire {
		engine.texture_draw_fit(
			scene.atlas.texture,
			scene.tire_tile.source,
			engine.rect_from_center_size(center, {diameter, diameter}),
		)
		return
	}
	engine.shapes_draw_circle(center, diameter / 2, engine.COLOR_BLACK, 14)
	engine.shapes_draw_circle(center, diameter / 2 - 4, engine.COLOR_GRAY, 14)
	engine.shapes_draw_circle(center, diameter / 2 - 9, engine.COLOR_DARK_RED, 14)
	engine.shapes_draw_circle(center, 4, engine.COLOR_YELLOW, 8)
}

// trials_hud_draw draws the timer, speed, contacts, and controls.
@(private)
trials_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Trials_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	center := trials_world_center(world)
	hud_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{410, 220},
		.Top_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Trials physics", hud_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Time: %.2f s", world.timer))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			world.finished ? "Finished. Press R to run again." : "Reach the green flag.",
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"X %.0f / %d   Contacts %d",
				center.x,
				TRIALS_FINISH_X,
				trials_world_contacts(world),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Up/Down throttle and brake. Left/Right lean. R resets.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			trials_world_reset(world)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}
