package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// Trials_Scene_Data owns the rigid world and the tire tile from the shared atlas.
Trials_Scene_Data :: struct {
	world:       Trials_World,
	atlas:       engine.Texture_Atlas,
	has_atlas:   bool,
	tire_tile:   engine.Texture_Atlas_Tile,
	has_tire:    bool,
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
		EXAMPLE_SHARED_ATLAS_IMAGE,
		EXAMPLE_SHARED_ATLAS_DESCRIPTOR,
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
	input := &engine_state.input_manager
	screen := engine.screen_get_size()
	engine_state.camera.mode = .Static
	engine_state.camera.target = {640, 360}
	engine_state.camera.zoom = clamp(min(screen.x / 1280, screen.y / 720), 0.25, 4)

	if engine.keyboard_key_went_down(input, .Gameplay, .R) ||
	   example_gamepad_button_went_down(input, .Left_Shoulder) {
		trials_world_reset(&scene.world)
	}

	center := trials_world_center(&scene.world)
	if center.y > 900 || center.x > 1320 {
		trials_world_reset(&scene.world)
	}

	game_data.debug_stats.entities = 3
}

trials_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Trials_Scene_Data)
	throttle, lean := _trials_scene_input(&engine_state.input_manager)
	trials_world_step(&scene.world, fixed_delta_time, throttle, lean)
}

// _trials_scene_input combines keyboard and gamepad controls into throttle and
// lean values clamped to -1..1. Up/Right_Trigger accelerates and Down/Left_Trigger
// brakes. Left leans back and right leans forward.
@(private)
_trials_scene_input :: proc(input: ^engine.Input_Manager) -> (throttle, lean: f32) {
	if engine.keyboard_key_is_held(input, .Gameplay, .W) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Up) {
		throttle += 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .S) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Down) {
		throttle -= 1
	}
	if example_gamepad_button_held(input, .Left_Face_Up) {throttle += 1}
	if example_gamepad_button_held(input, .Left_Face_Down) {throttle -= 1}
	throttle += example_gamepad_axis(input, .Right_Trigger)
	throttle -= example_gamepad_axis(input, .Left_Trigger)
	throttle -= example_gamepad_axis(input, .Left_Stick_Y)

	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		lean -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		lean += 1
	}
	if example_gamepad_button_held(input, .Left_Face_Left) {lean -= 1}
	if example_gamepad_button_held(input, .Left_Face_Right) {lean += 1}
	lean += example_gamepad_axis(input, .Left_Stick_X)

	return clamp(throttle, -1, 1), clamp(lean, -1, 1)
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
		engine.logger_infof(
			"trials: time=%.1f x=%.0f speed=%.0f pitch=%.2f travel=%.0f/%.0f contacts=%d",
			world.timer,
			trials_world_center(world).x,
			trials_world_speed(world),
			trials_world_rotation(world),
			trials_world_rear_travel(world),
			trials_world_front_travel(world),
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
		scene_fixed_update = trials_scene_fixed_update,
		scene_update = trials_scene_update,
		scene_draw = trials_scene_draw,
		scene_destroy = trials_scene_destroy,
	}
}

// trials_draw_bike draws the triangle chassis, both wheel tires, and the rider.
@(private)
trials_draw_bike :: proc(scene: ^Trials_Scene_Data, world: ^Trials_World) {
	chassis, chassis_found := engine.physics_rigid_get(&world.world, world.chassis)
	rear, rear_found := engine.physics_rigid_get(&world.world, world.rear_wheel)
	front, front_found := engine.physics_rigid_get(&world.world, world.front_wheel)
	if !chassis_found || !rear_found || !front_found {
		return
	}

	points: [len(TRIALS_CHASSIS)]engine.Vec2
	for point, index in TRIALS_CHASSIS {
		points[index] = engine.physics_rigid_world_point(chassis^, point)
	}
	engine.shapes_draw_polygon(points[:], engine.COLOR_ORANGE)
	engine.shapes_draw_polygon_outline(points[:], 2, engine.COLOR_BLACK)

	local_to_world :: proc(body: engine.Rigid_Body, local: engine.Vec2) -> engine.Vec2 {
		return engine.physics_rigid_world_point(body, local)
	}

	seat_a := local_to_world(chassis^, {-18, -12})
	seat_b := local_to_world(chassis^, {2, -10})
	engine.shapes_draw_line(seat_a, seat_b, 4, engine.COLOR_DARK_GRAY)
	bar_a := local_to_world(chassis^, {20, -22})
	bar_b := local_to_world(chassis^, {28, -28})
	engine.shapes_draw_line(bar_a, bar_b, 3, engine.COLOR_LIGHT_GRAY)
	rear_mount := local_to_world(chassis^, TRIALS_REAR_MOUNT)
	front_mount := local_to_world(chassis^, TRIALS_FRONT_MOUNT)
	trials_draw_suspension(rear_mount, rear.position)
	trials_draw_suspension(front_mount, front.position)

	trials_draw_tire(scene, rear^)
	trials_draw_tire(scene, front^)

	hip := local_to_world(chassis^, {-6, -20})
	shoulder := local_to_world(chassis^, {6, -38})
	head := local_to_world(chassis^, {12, -47})
	hand := local_to_world(chassis^, {24, -25})
	peg := local_to_world(chassis^, {-2, -8})
	engine.shapes_draw_line(hip, shoulder, 6, engine.COLOR_YELLOW)
	engine.shapes_draw_line(shoulder, hand, 3, engine.COLOR_WHITE)
	engine.shapes_draw_line(hip, peg, 4, engine.COLOR_WHITE)
	engine.shapes_draw_circle(head, 5, engine.COLOR_CYAN, 10)
	engine.shapes_draw_circle_outline(head, 5, 1, engine.COLOR_BLACK, 10)
}

// trials_draw_suspension draws the fork or swingarm line and a spring zigzag.
@(private)
trials_draw_suspension :: proc(from, to: engine.Vec2) {
	direction := to - from
	length := engine.vec_length(direction)
	if length <= 1 {
		return
	}
	engine.shapes_draw_line(from, to, 3, engine.COLOR_GRAY)

	direction /= length
	perpendicular := engine.Vec2{-direction.y, direction.x}
	points: [8]engine.Vec2
	points[0] = from
	coils := 6
	for index in 1 ..= coils {
		t := f32(index) / f32(coils + 1)
		side: f32 = index % 2 == 0 ? 6 : -6
		points[index] = from + direction * (length * t) + perpendicular * side
	}
	points[coils + 1] = to
	engine.shapes_draw_polyline(points[:coils + 2], 2, engine.COLOR_YELLOW)
}

@(private)
trials_draw_tire :: proc(scene: ^Trials_Scene_Data, body: engine.Rigid_Body) {
	if scene.has_tire {
		engine.texture_atlas_draw_tile(scene.atlas, scene.tire_tile, body.position, body.rotation)
		return
	}
	engine.shapes_draw_circle(body.position, TRIALS_WHEEL_RADIUS, engine.COLOR_BLACK, 16)
	engine.shapes_draw_circle(body.position, TRIALS_WHEEL_RADIUS - 4, engine.COLOR_GRAY, 16)
	engine.shapes_draw_circle(body.position, 4, engine.COLOR_YELLOW, 8)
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
		{430, 240},
		.Top_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Trials physics", hud_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt.tprintf("Time: %.2f s", world.timer))
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			world.finished ? "Finished. Press R or LB to run again." : "Reach the green flag.",
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"X %.0f / %d   Speed %.0f   Contacts %d",
				center.x,
				TRIALS_FINISH_X,
				trials_world_speed(world),
				trials_world_contacts(world),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Suspension rear %.0f front %.0f",
				trials_world_rear_travel(world),
				trials_world_front_travel(world),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "W/S, Up/Down, RT/LT, or stick Y throttle and brake.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "A/D, Left/Right, or stick X lean. R or LB resets.")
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
