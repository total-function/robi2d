package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// PHYSICS_PUZZLE_CAMERA_TARGET centers the crane and the goal on screen.
PHYSICS_PUZZLE_CAMERA_TARGET :: engine.Vec2{0, 30}
// PHYSICS_PUZZLE_CRANE_SPEED is the crane travel in pixels per second.
PHYSICS_PUZZLE_CRANE_SPEED :: 260
// PHYSICS_PUZZLE_GRAB_RADIUS is the mouse distance that grabs the crane.
PHYSICS_PUZZLE_GRAB_RADIUS :: 46

// Physics_Puzzle_Scene_Data holds the crane world and the per-frame input
// state.
Physics_Puzzle_Scene_Data :: struct {
	world:              Physics_Puzzle_World,
	dragging:           bool,
	camera_initialized: bool,
	win_announced:      bool,
	log_timer:          f32,
}

// physics_puzzle_scene_init builds the crane puzzle.
physics_puzzle_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Physics_Puzzle_Scene_Data)
	scene^ = {}
	physics_puzzle_world_init(&scene.world, allocator)
}

// physics_puzzle_scene_update reads keys, gamepad, and the mouse, moves the
// crane, and handles release and reset.
physics_puzzle_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Physics_Puzzle_Scene_Data)
	scene.camera_initialized = true
	_physics_puzzle_scene_update_camera(&engine_state.camera)

	input := &engine_state.input_manager
	if _physics_puzzle_scene_reset_pressed(input) {
		physics_puzzle_scene_reset(scene)
		example_play_sfx(game_data, game_data.assets.click, 0.5)
		physics_puzzle_scene_update_debug(scene, game_data)
		return
	}

	delta_time := min(engine_state.time.delta, 1.0 / 30.0)
	move_axis := _physics_puzzle_scene_move_axis(input)
	if move_axis != 0 {
		_ = physics_puzzle_world_move_anchor(
			&scene.world,
			move_axis * PHYSICS_PUZZLE_CRANE_SPEED * delta_time,
		)
	}

	physics_puzzle_scene_update_mouse(scene, engine_state, delta_time)

	if _physics_puzzle_scene_release_pressed(input) {
		if physics_puzzle_world_release(&scene.world) {
			example_play_sfx(game_data, game_data.assets.click, 0.6)
		}
	}

	if scene.world.won && !scene.win_announced {
		scene.win_announced = true
		example_play_sfx(game_data, game_data.assets.pickup, 0.7)
	}

	scene.log_timer += engine_state.time.delta
	if scene.log_timer >= 2 {
		scene.log_timer -= 2
		crate := physics_puzzle_world_crate_position(&scene.world)
		engine.logger_infof(
			"physics puzzle: crane=%.0f attempts=%d released=%v won=%v missed=%v crate=%.0f,%.0f",
			scene.world.anchor.x,
			scene.world.attempts,
			scene.world.released,
			scene.world.won,
			scene.world.missed,
			crate.x,
			crate.y,
		)
	}

	physics_puzzle_scene_update_debug(scene, game_data)
}

// _physics_puzzle_scene_update_camera keeps the crane puzzle camera fixed.
@(private)
_physics_puzzle_scene_update_camera :: proc(camera: ^engine.Camera) {
	camera.target = PHYSICS_PUZZLE_CAMERA_TARGET
	camera.zoom = 1
	camera.rotation = 0
	camera.mode = .Static
}

// _physics_puzzle_scene_reset_pressed reports whether the reset key or left
// shoulder went down this frame.
@(private)
_physics_puzzle_scene_reset_pressed :: proc(input: ^engine.Input_Manager) -> bool {
	return(
		engine.keyboard_key_went_down(input, .Gameplay, .R) ||
		example_gamepad_button_went_down(input, .Left_Shoulder) \
	)
}

// _physics_puzzle_scene_release_pressed reports whether the release key or
// south face button went down this frame.
@(private)
_physics_puzzle_scene_release_pressed :: proc(input: ^engine.Input_Manager) -> bool {
	return(
		engine.keyboard_key_went_down(input, .Gameplay, .Space) ||
		example_gamepad_button_went_down(input, .Right_Face_Down) \
	)
}

// _physics_puzzle_scene_move_axis combines keys, the left stick, and the D-pad
// into one crane axis in the range -1 to 1.
@(private)
_physics_puzzle_scene_move_axis :: proc(input: ^engine.Input_Manager) -> f32 {
	move_axis: f32
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		move_axis -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		move_axis += 1
	}
	pad_axis := example_gamepad_axis(input, .Left_Stick_X)
	if example_gamepad_button_held(input, .Left_Face_Left) {
		pad_axis -= 1
	}
	if example_gamepad_button_held(input, .Left_Face_Right) {
		pad_axis += 1
	}
	move_axis += pad_axis
	return clamp(move_axis, -1, 1)
}

// physics_puzzle_scene_update_mouse drags the crane with the left mouse button.
@(private)
physics_puzzle_scene_update_mouse :: proc(
	scene: ^Physics_Puzzle_Scene_Data,
	engine_state: ^engine.Engine_State,
	delta_time: f32,
) {
	input := &engine_state.input_manager
	if engine.mouse_button_went_up(input, .Gameplay, .Left) {
		scene.dragging = false
	}
	if scene.world.released || scene.world.won {
		scene.dragging = false
		return
	}

	panel := physics_puzzle_scene_panel_rect()
	if physics_puzzle_scene_panel_contains(engine.mouse_get_position(), panel) {
		return
	}
	if engine.mouse_button_went_down(input, .Gameplay, .Left) {
		world_mouse := engine.mouse_get_world_position(&engine_state.camera)
		grab := engine.Vec2{scene.world.anchor.x, scene.world.anchor.y}
		scene.dragging = engine.vec_distance(world_mouse, grab) <= PHYSICS_PUZZLE_GRAB_RADIUS
	}
	if !scene.dragging || !engine.mouse_button_is_held(input, .Gameplay, .Left) {
		return
	}

	world_mouse := engine.mouse_get_world_position(&engine_state.camera)
	desired := clamp(
		world_mouse.x,
		f32(PHYSICS_PUZZLE_ANCHOR_MIN_X),
		f32(PHYSICS_PUZZLE_ANCHOR_MAX_X),
	)
	delta := desired - scene.world.anchor.x
	max_step := PHYSICS_PUZZLE_CRANE_SPEED * delta_time
	if abs(delta) > max_step {
		delta = delta < 0 ? -max_step : max_step
	}
	_ = physics_puzzle_world_move_anchor(&scene.world, delta)
}

// physics_puzzle_scene_update_debug reports the puzzle counts to the shell
// overlay.
@(private)
physics_puzzle_scene_update_debug :: proc(
	scene: ^Physics_Puzzle_Scene_Data,
	game_data: ^Example_Data,
) {
	game_data.debug_stats.entities = len(scene.world.solver.rigid_bodies)
	game_data.debug_stats.particles = len(scene.world.solver.particles)
	game_data.debug_stats.sprites = 0
}

// physics_puzzle_scene_fixed_update runs the solver at the fixed step.
physics_puzzle_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Physics_Puzzle_Scene_Data)
	physics_puzzle_world_step(&scene.world, fixed_delta_time)
}

// physics_puzzle_scene_draw draws the crane, rope, crate, goal, and HUD.
physics_puzzle_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Physics_Puzzle_Scene_Data)
	engine.camera_begin(engine_state.camera)
	physics_puzzle_scene_draw_world(scene, engine_state.time.fixed_alpha)
	engine.camera_end()
	physics_puzzle_scene_draw_hud(&engine_state.ui.ctx, scene, game_data)
}

// physics_puzzle_scene_draw_world draws the puzzle shapes in world space.
@(private)
physics_puzzle_scene_draw_world :: proc(scene: ^Physics_Puzzle_Scene_Data, alpha: f32) {
	world := &scene.world

	// Floor and crane rail.
	engine.shapes_draw_line(
		{-PHYSICS_PUZZLE_WORLD_HALF_WIDTH, PHYSICS_PUZZLE_FLOOR_Y},
		{PHYSICS_PUZZLE_WORLD_HALF_WIDTH, PHYSICS_PUZZLE_FLOOR_Y},
		4,
		engine.COLOR_DARK_BROWN,
	)
	rail_left := engine.Vec2{f32(PHYSICS_PUZZLE_ANCHOR_MIN_X) - 40, world.anchor.y}
	rail_right := engine.Vec2{f32(PHYSICS_PUZZLE_ANCHOR_MAX_X) + 40, world.anchor.y}
	engine.shapes_draw_line(rail_left, rail_right, 6, engine.COLOR_DARK_GRAY)
	engine.shapes_draw_line(
		{rail_left.x, world.anchor.y},
		{rail_left.x, world.anchor.y - 18},
		4,
		engine.COLOR_GRAY,
	)
	engine.shapes_draw_line(
		{rail_right.x, world.anchor.y},
		{rail_right.x, world.anchor.y - 18},
		4,
		engine.COLOR_GRAY,
	)

	// Goal pad.
	goal_color := scene.world.won ? engine.COLOR_LIGHT_GREEN : engine.COLOR_DARK_GREEN
	engine.shapes_draw_rectangle(world.goal, goal_color)
	engine.shapes_draw_rectangle_outline(world.goal, 2, engine.COLOR_LIGHT_GRAY)
	engine.shapes_draw_line(
		{world.goal.x, world.goal.y},
		{world.goal.x + world.goal.w, world.goal.y},
		3,
		engine.COLOR_GREEN,
	)

	// Crane trolley.
	anchor_rect := engine.rect_from_center_size(world.anchor, {44, 18})
	engine.shapes_draw_rectangle(anchor_rect, engine.COLOR_LIGHT_BROWN)
	engine.shapes_draw_rectangle_outline(anchor_rect, 2, engine.COLOR_BROWN)
	engine.shapes_draw_circle(world.anchor, 5, engine.COLOR_LIGHT_YELLOW)

	physics_puzzle_scene_draw_rope(world, alpha)
	physics_puzzle_scene_draw_crate(world)
	physics_puzzle_scene_draw_hook(world)
}

// physics_puzzle_scene_draw_hook draws the short link from the rope end to the
// crate top.
@(private)
physics_puzzle_scene_draw_hook :: proc(world: ^Physics_Puzzle_World) {
	body, found := engine.physics_rigid_get(&world.solver, world.crate)
	if !found {
		return
	}
	hook := engine.physics_rigid_world_point(body^, PHYSICS_PUZZLE_CRATE_ANCHOR)
	top := engine.physics_rigid_world_point(body^, {0, -PHYSICS_PUZZLE_CRATE_HALF})
	engine.shapes_draw_line(hook, top, 4, engine.COLOR_ORANGE)
	engine.shapes_draw_circle(hook, 4, engine.COLOR_LIGHT_YELLOW)
}

// physics_puzzle_scene_draw_rope draws the rope as a polyline through its
// particles.
@(private)
physics_puzzle_scene_draw_rope :: proc(world: ^Physics_Puzzle_World, alpha: f32) {
	body, found := engine.physics_soft_get(&world.solver, world.rope)
	if !found {
		return
	}
	draw_alpha := clamp(alpha, 0, 1)
	for index in 0 ..< body.particle_count - 1 {
		start := engine.physics_particle_interpolated_position(
			world.solver.particles[body.particle_start + index],
			draw_alpha,
		)
		end := engine.physics_particle_interpolated_position(
			world.solver.particles[body.particle_start + index + 1],
			draw_alpha,
		)
		engine.shapes_draw_line(start, end, 4, engine.COLOR_ORANGE)
	}
	if body.particle_count > 0 {
		first := engine.physics_particle_interpolated_position(
			world.solver.particles[body.particle_start],
			draw_alpha,
		)
		last := engine.physics_particle_interpolated_position(
			world.solver.particles[body.particle_start + body.particle_count - 1],
			draw_alpha,
		)
		engine.shapes_draw_circle(first, 3, engine.COLOR_LIGHT_YELLOW)
		engine.shapes_draw_circle(last, 4, engine.COLOR_LIGHT_YELLOW)
	}
}

// physics_puzzle_scene_draw_crate draws the crate polygon.
@(private)
physics_puzzle_scene_draw_crate :: proc(world: ^Physics_Puzzle_World) {
	points: [4]engine.Vec2
	corners := physics_puzzle_world_crate_points(world, &points)
	if len(corners) < 4 {
		return
	}
	fill := world.won ? engine.COLOR_LIGHT_GREEN : engine.COLOR_LIGHT_BROWN
	engine.shapes_draw_polygon(corners, fill)
	engine.shapes_draw_polygon_outline(corners, 2, engine.COLOR_DARK_BROWN)
}

// physics_puzzle_scene_draw_hud draws the control hint, attempt count, and win
// state.
@(private)
physics_puzzle_scene_draw_hud :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Physics_Puzzle_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	rect := physics_puzzle_scene_panel_rect()
	if engine.ui_hud_window(ctx, "Physics puzzle", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		attempt_text: [64]u8
		crane_text: [64]u8
		engine.ui_label(ctx, fmt.bprintf(attempt_text[:], "Attempts %d", world.attempts))
		engine.ui_label(ctx, fmt.bprintf(crane_text[:], "Crane x %.0f", world.anchor.x))
		switch {
		case world.won:
			engine.ui_label(ctx, "Goal reached. Press R to reset.")
		case world.missed:
			engine.ui_label(ctx, "Missed the pad. Press R to reset.")
		case world.released:
			engine.ui_label(ctx, "Crate released.")
		case:
			engine.ui_label(ctx, "Crate held by the crane.")
		}
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "A/D, arrows, stick, or D-pad moves the crane.")
		engine.ui_label(ctx, "Drag the trolley with the left mouse button.")
		engine.ui_label(ctx, "Space or A releases. R or LB resets.")

		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Reset (R or LB)") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			physics_puzzle_scene_reset(scene)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			example_shell_transition_start(game_data, .Launcher)
		}
	}
}

// physics_puzzle_scene_panel_rect returns the HUD rect used to block mouse
// drags over the panel.
@(private)
physics_puzzle_scene_panel_rect :: proc() -> engine.UI_Rect {
	return engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{360, 300},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
}

// physics_puzzle_scene_panel_contains reports whether a logical mouse point is
// inside the HUD panel.
@(private)
physics_puzzle_scene_panel_contains :: proc(point: engine.Vec2, panel: engine.UI_Rect) -> bool {
	return(
		point.x >= f32(panel.x) &&
		point.x <= f32(panel.x + panel.w) &&
		point.y >= f32(panel.y) &&
		point.y <= f32(panel.y + panel.h) \
	)
}

// physics_puzzle_scene_reset clears the puzzle and its win state.
@(private)
physics_puzzle_scene_reset :: proc(scene: ^Physics_Puzzle_Scene_Data) {
	physics_puzzle_world_reset(&scene.world)
	scene.dragging = false
	scene.win_announced = false
	scene.log_timer = 0
}

// physics_puzzle_scene_destroy frees the puzzle solver.
physics_puzzle_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Physics_Puzzle_Scene_Data)
	physics_puzzle_world_destroy(&scene.world)
}

// physics_puzzle_scene_create returns the crane puzzle scene.
physics_puzzle_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Physics_Puzzle_Scene_Data{},
		scene_init = physics_puzzle_scene_init,
		scene_update = physics_puzzle_scene_update,
		scene_fixed_update = physics_puzzle_scene_fixed_update,
		scene_draw = physics_puzzle_scene_draw,
		scene_destroy = physics_puzzle_scene_destroy,
	}
}
