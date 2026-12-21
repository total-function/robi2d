package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:math"
import "core:time"

// Stealth presentation constants.
STEALTH_HUD_WIDTH :: 360
STEALTH_HUD_HEIGHT :: 430
STEALTH_DARKNESS :: 0.72
STEALTH_FOOTSTEP_MAX_DISTANCE :: 340
STEALTH_FOOTSTEP_CALM_SECONDS :: 0.70
STEALTH_FOOTSTEP_ALERT_SECONDS :: 0.30
STEALTH_CLEAR_COLOR :: engine.Color{10, 12, 20, 255}
STEALTH_FLOOR_COLOR :: engine.Color{26, 30, 44, 255}
STEALTH_FLOOR_ALT_COLOR :: engine.Color{30, 35, 50, 255}
STEALTH_WALL_COLOR :: engine.Color{70, 76, 96, 255}
STEALTH_WALL_EDGE_COLOR :: engine.Color{104, 112, 138, 255}
STEALTH_EXIT_COLOR :: engine.Color{80, 220, 130, 255}
STEALTH_PLAYER_COLOR :: engine.Color{230, 200, 90, 255}
STEALTH_GUARD_COLOR :: engine.Color{220, 176, 90, 255}
STEALTH_GUARD_ALERT_COLOR :: engine.Color{250, 80, 70, 255}
STEALTH_CALM_VISION_COLOR :: engine.Color{235, 210, 90, 38}
STEALTH_ALERT_VISION_COLOR :: engine.Color{250, 60, 50, 62}
STEALTH_LIGHT_COLOR :: engine.Color{255, 220, 130, 255}

// Stealth_Light_Mode selects the light pass or the shape-drawn fallback.
Stealth_Light_Mode :: enum {
	Shader,
	Shape_Vignette,
}

// Stealth_Scene_Data owns the room, the post-process pass, and the HUD state.
Stealth_Scene_Data :: struct {
	world:            Stealth_World,
	post_process:     engine.Post_Process,
	light_pass_index: int,
	light_mode:       Stealth_Light_Mode,
	footstep_timer:   [STEALTH_MAX_GUARDS]f32,
	message:          string,
	log_timer:        f32,
	step_ms:          f64,
	step_count:       int,
}

when ODIN_OS == .JS {
	@(private = "file")
	_STEALTH_LIGHT_VERTEX :: #load("../../engine/shaders/post_process_vertex_webgl.glsl")
	@(private = "file")
	_STEALTH_LIGHT_FRAGMENT :: #load("shaders/stealth_light_webgl.glsl")
} else {
	@(private = "file")
	_STEALTH_LIGHT_VERTEX :: #load("../../engine/shaders/post_process_vertex_gl.glsl")
	@(private = "file")
	_STEALTH_LIGHT_FRAGMENT :: #load("shaders/stealth_light_gl.glsl")
}

// stealth_scene_init builds the room and tries the light pass. A missing render
// target or a broken shader falls back to the shape vignette.
stealth_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Stealth_Scene_Data)
	scene^ = {}
	scene.light_pass_index = -1
	stealth_world_init(&scene.world, allocator)
	_stealth_scene_restart(scene)

	screen := engine.screen_get_physical_size()
	render_target_ready := false
	if screen.x > 0 && screen.y > 0 {
		render_target_ready = engine.post_process_init(
			&scene.post_process,
			int(screen.x),
			int(screen.y),
			allocator,
		)
	}
	if !render_target_ready {
		engine.logger_warn("stealth: post-process target unavailable, using shape vignette")
	}

	shader_ready := false
	if render_target_ready {
		shader, shader_ok := _stealth_scene_load_light_shader()
		if shader_ok {
			pass := engine.Post_Process_Pass {
				shader      = shader,
				enabled     = true,
				owns_shader = true,
			}
			scene.light_pass_index = engine.post_process_add_pass(&scene.post_process, pass)
			shader_ready = true
		}
	}
	scene.light_mode = _stealth_scene_light_mode(render_target_ready, shader_ready)
}

// stealth_scene_update reads the reset key, moves the camera, plays guard
// footsteps, and refreshes the HUD text.
stealth_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Stealth_Scene_Data)
	world := &scene.world
	input := &engine_state.input_manager

	if engine.keyboard_key_went_down(input, .Gameplay, .R) ||
	   example_gamepad_button_went_down(input, .Left_Shoulder) {
		_stealth_scene_restart(scene)
	}
	_stealth_scene_update_camera(&engine_state.camera)
	if world.state == .Playing {
		_stealth_scene_update_footsteps(scene, game_data, engine_state)
	}

	switch world.state {
	case .Playing:
		if world.alert == .Alert {
			scene.message = "A guard saw you. Break line of sight."
		} else if world.exposure == .Lit {
			scene.message = "You are in the light. Guards see across the room."
		} else {
			scene.message = "Stay in shadow and sneak to the green exit."
		}
	case .Won:
		scene.message = "You reached the exit."
	case .Lost:
		scene.message = "A guard caught you."
	}

	game_data.debug_stats.entities = 1 + world.guard_count
	game_data.debug_stats.particles = world.vision_rays
	game_data.debug_stats.sprites = world.guard_count

	scene.log_timer += engine_state.time.delta
	if scene.log_timer >= 1 {
		scene.log_timer -= 1
		average_ms: f64
		if scene.step_count > 0 {
			average_ms = scene.step_ms / f64(scene.step_count)
		}
		draw_state := engine.draw_get_frame_state()
		engine.logger_infof(
			"stealth: state=%v alert=%v exposure=%v guards=%d rays=%d step=%.4f ms draws=%d vertices=%d",
			world.state,
			world.alert,
			world.exposure,
			world.guard_count,
			world.vision_rays,
			average_ms,
			draw_state.draw_count,
			draw_state.vertex_count,
		)
		scene.step_ms = 0
		scene.step_count = 0
	}
}

// stealth_scene_fixed_update advances the room by one fixed step. Movement
// comes from the held keys, left stick, and D-pad, so a scripted run stays
// deterministic.
stealth_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Stealth_Scene_Data)
	if scene.world.state != .Playing {
		return
	}

	input := &engine_state.input_manager
	move := _stealth_scene_move_vector(input)

	start := time.tick_now()
	stealth_world_step(&scene.world, move, fixed_delta_time)
	elapsed := time.tick_diff(start, time.tick_now())
	scene.step_ms += time.duration_seconds(elapsed) * 1000
	scene.step_count += 1
}

// _stealth_scene_move_vector combines held keys with the left stick and D-pad.
// The result has length at most 1 so diagonal movement is not faster.
@(private)
_stealth_scene_move_vector :: proc(input: ^engine.Input_Manager) -> engine.Vec2 {
	move := example_gamepad_move(input)
	if engine.keyboard_key_is_held(input, .Gameplay, .W) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Up) {
		move.y -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .S) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Down) {
		move.y += 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		move.x -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		move.x += 1
	}
	length := engine.vec_length(move)
	if length > 1 {
		move /= length
	}
	return move
}

// stealth_scene_draw draws the room through the light pass, then the HUD and
// the result panel.
stealth_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Stealth_Scene_Data)
	ctx := &engine_state.ui.ctx

	_stealth_scene_resize_post_process(scene)
	post_process_active := scene.post_process.initialized
	if post_process_active {
		engine.post_process_begin(&scene.post_process, STEALTH_CLEAR_COLOR)
	}

	engine.camera_begin(engine_state.camera)
	_stealth_scene_draw_room(scene)
	_stealth_scene_draw_lights(scene)
	_stealth_scene_draw_vision(scene)
	_stealth_scene_draw_guards(scene)
	_stealth_scene_draw_player(scene)
	engine.camera_end()

	if post_process_active {
		engine.post_process_end(&scene.post_process)
		if scene.light_mode == .Shader {
			_stealth_scene_update_light_uniforms(scene, engine_state)
		}
		engine.post_process_draw(&scene.post_process)
	}
	if scene.light_mode == .Shape_Vignette {
		_stealth_scene_draw_vignette()
	}

	_stealth_scene_draw_hud(ctx, scene, game_data)
	_stealth_scene_draw_result(ctx, scene, game_data)
}

// stealth_scene_destroy frees the light pass and the room.
stealth_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Stealth_Scene_Data)
	engine.post_process_destroy(&scene.post_process)
	stealth_world_destroy(&scene.world)
	scene^ = {}
}

// stealth_scene_create returns the stealth slice scene.
stealth_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Stealth_Scene_Data{},
		scene_init = stealth_scene_init,
		scene_update = stealth_scene_update,
		scene_fixed_update = stealth_scene_fixed_update,
		scene_draw = stealth_scene_draw,
		scene_destroy = stealth_scene_destroy,
	}
}

@(private)
_stealth_scene_light_mode :: proc(
	render_target_ready: bool,
	shader_ready: bool,
) -> Stealth_Light_Mode {
	if render_target_ready && shader_ready {
		return .Shader
	}
	return .Shape_Vignette
}

@(private)
_stealth_scene_load_light_shader :: proc() -> (shader: engine.Shader, ok: bool) {
	loaded, err := engine.shader_load_from_bytes(_STEALTH_LIGHT_VERTEX, _STEALTH_LIGHT_FRAGMENT)
	if !engine.asset_error_ok(err) {
		message := engine.shader_get_last_error()
		if len(message) > 0 {
			engine.logger_errorf("stealth: light shader failed: %s", message)
		} else {
			engine.logger_error("stealth: light shader failed")
		}
		return {}, false
	}
	return loaded, true
}

@(private)
_stealth_scene_restart :: proc(scene: ^Stealth_Scene_Data) {
	stealth_world_reset(&scene.world)
	for index in 0 ..< STEALTH_MAX_GUARDS {
		scene.footstep_timer[index] = 0.2 + f32(index) * 0.25
	}
	scene.step_ms = 0
	scene.step_count = 0
}

@(private)
_stealth_scene_update_camera :: proc(camera: ^engine.Camera) {
	screen := engine.screen_get_size()
	world_width := f32(STEALTH_WORLD_WIDTH)
	world_height := f32(STEALTH_WORLD_HEIGHT)
	available_width := max(
		screen.x - STEALTH_HUD_WIDTH - EXAMPLE_PANEL_MARGIN * 3,
		f32(STEALTH_HUD_WIDTH),
	)
	available_height := max(screen.y - EXAMPLE_PANEL_MARGIN * 2, f32(STEALTH_HUD_WIDTH))
	camera.mode = .Static
	camera.rotation = 0
	camera.zoom = clamp(
		min(available_width / world_width, available_height / world_height),
		0.35,
		2,
	)
	camera.target = {
		world_width / 2 - (f32(STEALTH_HUD_WIDTH) * 0.5) / camera.zoom,
		world_height / 2,
	}
}

@(private)
_stealth_scene_update_footsteps :: proc(
	scene: ^Stealth_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	world := &scene.world
	clip := game_data.assets.click
	if clip == engine.Audio_Clip_None {
		return
	}
	for index in 0 ..< world.guard_count {
		scene.footstep_timer[index] -= engine_state.time.delta
		if scene.footstep_timer[index] > 0 {
			continue
		}
		guard := world.guards[index]
		scene.footstep_timer[index] =
			guard.alerted ? STEALTH_FOOTSTEP_ALERT_SECONDS : STEALTH_FOOTSTEP_CALM_SECONDS
		placement := engine.audio_spatial_placement(
			world.player_position,
			guard.position,
			STEALTH_FOOTSTEP_MAX_DISTANCE,
		)
		if placement.attenuation <= 0 {
			continue
		}
		volume := placement.attenuation * (guard.alerted ? 0.45 : 0.3)
		engine.audio_clip_play(clip, volume, placement.pan, 1, game_data.sfx_bus)
	}
}

@(private)
_stealth_scene_ray_distance :: proc(
	world: ^Stealth_World,
	origin: engine.Vec2,
	angle: f32,
	max_distance: f32,
) -> f32 {
	ray := engine.Ray {
		origin       = origin,
		direction    = engine.vec_from_angle(angle),
		max_distance = max_distance,
	}
	hit, _, found := engine.ray_world_map(&world.tile_map, ray, stealth_world_tile_blocks_sight)
	if found {
		return clamp(hit.distance, 0, max_distance)
	}
	return max_distance
}

@(private)
_stealth_scene_resize_post_process :: proc(scene: ^Stealth_Scene_Data) {
	if !scene.post_process.initialized {
		return
	}
	physical := engine.screen_get_physical_size()
	width := int(physical.x)
	height := int(physical.y)
	if width <= 0 || height <= 0 {
		return
	}
	if width == scene.post_process.width && height == scene.post_process.height {
		return
	}
	if !engine.post_process_resize(&scene.post_process, width, height) {
		engine.logger_warn("stealth: post-process resize failed")
	}
}

@(private)
_stealth_scene_draw_room :: proc(scene: ^Stealth_Scene_Data) {
	world := &scene.world
	for row in 0 ..< STEALTH_MAP_HEIGHT {
		for column in 0 ..< STEALTH_MAP_WIDTH {
			tile, found := engine.world_map_get(&world.tile_map, {column, row})
			if !found {
				continue
			}
			rect := engine.Rect {
				f32(column * STEALTH_TILE_SIZE),
				f32(row * STEALTH_TILE_SIZE),
				STEALTH_TILE_SIZE,
				STEALTH_TILE_SIZE,
			}
			if tile == .Wall {
				engine.shapes_draw_rectangle(rect, STEALTH_WALL_COLOR)
				engine.shapes_draw_rectangle_outline(rect, 1, STEALTH_WALL_EDGE_COLOR)
				continue
			}
			color := STEALTH_FLOOR_COLOR
			if (column + row) % 2 == 0 {
				color = STEALTH_FLOOR_ALT_COLOR
			}
			engine.shapes_draw_rectangle(rect, color)
		}
	}

	exit_rect := engine.Rect {
		f32(STEALTH_EXIT_TILE.x * STEALTH_TILE_SIZE),
		f32(STEALTH_EXIT_TILE.y * STEALTH_TILE_SIZE),
		STEALTH_TILE_SIZE,
		STEALTH_TILE_SIZE,
	}
	pulse := 0.5 + 0.5 * math.sin_f32(world.elapsed * 4)
	exit_color := engine.Color {
		STEALTH_EXIT_COLOR.r,
		STEALTH_EXIT_COLOR.g,
		STEALTH_EXIT_COLOR.b,
		u8(170 + pulse * 70),
	}
	engine.shapes_draw_rectangle(exit_rect, exit_color)
	engine.shapes_draw_rectangle_outline(exit_rect, 2, engine.COLOR_WHITE)
}

@(private)
_stealth_scene_draw_lights :: proc(scene: ^Stealth_Scene_Data) {
	world := &scene.world
	for index in 0 ..< world.light_count {
		light := world.lights[index]
		if light.radius <= 0 {
			continue
		}
		engine.shapes_draw_circle(
			light.position,
			light.radius,
			engine.Color{255, 220, 130, 18},
			48,
		)
		engine.shapes_draw_circle(light.position, 7, STEALTH_LIGHT_COLOR, 16)
		engine.shapes_draw_circle_outline(light.position, 7, 2, engine.COLOR_WHITE, 16)
	}
}

@(private)
_stealth_scene_draw_vision :: proc(scene: ^Stealth_Scene_Data) {
	world := &scene.world
	segments := 10
	vision_range := stealth_world_vision_range_for_target(world, world.player_position)
	for index in 0 ..< world.guard_count {
		guard := world.guards[index]
		color := STEALTH_CALM_VISION_COLOR
		if guard.alerted {
			color = STEALTH_ALERT_VISION_COLOR
		}
		start_angle := guard.facing - STEALTH_VISION_HALF_ANGLE
		end_angle := guard.facing + STEALTH_VISION_HALF_ANGLE
		previous_angle := start_angle
		previous :=
			guard.position +
			engine.vec_from_angle(previous_angle) *
				_stealth_scene_ray_distance(world, guard.position, previous_angle, vision_range)
		for segment in 1 ..= segments {
			t := f32(segment) / f32(segments)
			angle := start_angle + (end_angle - start_angle) * t
			current :=
				guard.position +
				engine.vec_from_angle(angle) *
					_stealth_scene_ray_distance(world, guard.position, angle, vision_range)
			engine.shapes_draw_triangle_vertices(guard.position, previous, current, color)
			previous = current
		}
	}
}

@(private)
_stealth_scene_draw_guards :: proc(scene: ^Stealth_Scene_Data) {
	world := &scene.world
	for index in 0 ..< world.guard_count {
		guard := world.guards[index]
		color := STEALTH_GUARD_COLOR
		if guard.alerted {
			color = STEALTH_GUARD_ALERT_COLOR
		}
		engine.shapes_draw_circle(guard.position, STEALTH_GUARD_RADIUS, color, 18)
		engine.shapes_draw_circle_outline(
			guard.position,
			STEALTH_GUARD_RADIUS,
			2,
			engine.COLOR_BLACK,
			18,
		)
		facing_tip := guard.position + engine.vec_from_angle(guard.facing) * 20
		engine.shapes_draw_line(guard.position, facing_tip, 3, engine.COLOR_WHITE)
		if guard.alerted {
			engine.shapes_draw_circle_outline(
				guard.position,
				STEALTH_GUARD_RADIUS + 6,
				2,
				STEALTH_GUARD_ALERT_COLOR,
				18,
			)
		}
	}
}

@(private)
_stealth_scene_draw_player :: proc(scene: ^Stealth_Scene_Data) {
	world := &scene.world
	engine.shapes_draw_circle(
		world.player_position,
		STEALTH_PLAYER_RADIUS,
		STEALTH_PLAYER_COLOR,
		18,
	)
	engine.shapes_draw_circle_outline(
		world.player_position,
		STEALTH_PLAYER_RADIUS,
		2,
		engine.COLOR_BLACK,
		18,
	)
}

@(private)
_stealth_scene_draw_vignette :: proc() {
	screen := engine.screen_get_size()
	if screen.x <= 0 || screen.y <= 0 {
		return
	}
	band := min(screen.x, screen.y) * 0.16
	for layer in 0 ..< 3 {
		thickness := band * (1 - f32(layer) * 0.33)
		alpha := u8(40 + layer * 26)
		color := engine.Color{4, 6, 14, alpha}
		engine.shapes_draw_rectangle({0, 0, screen.x, thickness}, color)
		engine.shapes_draw_rectangle({0, screen.y - thickness, screen.x, thickness}, color)
		engine.shapes_draw_rectangle({0, 0, thickness, screen.y}, color)
		engine.shapes_draw_rectangle({screen.x - thickness, 0, thickness, screen.y}, color)
	}
}

@(private)
_stealth_scene_update_light_uniforms :: proc(
	scene: ^Stealth_Scene_Data,
	engine_state: ^engine.Engine_State,
) {
	if scene.light_pass_index < 0 || scene.light_pass_index >= len(scene.post_process.passes) {
		return
	}
	shader := scene.post_process.passes[scene.light_pass_index].shader
	if shader.handle == engine.SHADER_NONE {
		return
	}
	screen := engine.screen_get_size()
	if screen.x <= 0 || screen.y <= 0 {
		return
	}

	world := &scene.world
	west_light := engine.Vec4{}
	if world.light_count > 0 {
		west_light = _stealth_scene_light_uv(
			engine_state.camera,
			world.lights[0].position,
			world.lights[0].radius,
			screen,
		)
	}
	east_light := engine.Vec4{}
	if world.light_count > 1 {
		east_light = _stealth_scene_light_uv(
			engine_state.camera,
			world.lights[1].position,
			world.lights[1].radius,
			screen,
		)
	}
	_stealth_scene_set_shader_vec4(shader, "params0", west_light)
	_stealth_scene_set_shader_vec4(shader, "params1", east_light)
	_stealth_scene_set_shader_vec4(shader, "params2", {})
	_stealth_scene_set_shader_vec4(
		shader,
		"params3",
		{STEALTH_DARKNESS, screen.y / screen.x, 0, 0},
	)
}

@(private)
_stealth_scene_light_uv :: proc(
	camera: engine.Camera,
	position: engine.Vec2,
	radius: f32,
	screen: engine.Vec2,
) -> engine.Vec4 {
	center := engine.camera_world_to_screen(camera, position)
	edge := engine.camera_world_to_screen(camera, position + engine.Vec2{radius, 0})
	radius_pixels := abs(edge.x - center.x)
	return {center.x / screen.x, 1 - center.y / screen.y, radius_pixels / screen.x, 0}
}

@(private)
_stealth_scene_set_shader_vec4 :: proc(shader: engine.Shader, name: string, value: engine.Vec4) {
	if location, found := engine.shader_get_constant_location(shader, name); found {
		engine.shader_set_vec4(shader, location, value)
	}
}

@(private)
_stealth_scene_draw_hud :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Stealth_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{STEALTH_HUD_WIDTH, STEALTH_HUD_HEIGHT},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Stealth", rect, {.RESPONSIVE}) {
		buf: [160]u8
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Stealth")
		engine.ui_layout_row(ctx, {-1})
		alert_text := "Hidden: no guard sees you"
		if world.alert == .Alert {
			alert_text = "ALERT: a guard saw you"
		}
		engine.ui_label(ctx, alert_text)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "Reach the green exit on the east wall.")
		engine.ui_layout_row(ctx, {-1})
		vision_range := stealth_world_vision_range_for_target(world, world.player_position)
		exposure_label := "Shadow"
		if world.exposure == .Lit {
			exposure_label = "Lit"
		}
		engine.ui_progressbar(
			ctx,
			vision_range,
			STEALTH_VISION_RANGE,
			fmt.bprintf(buf[:], "%s: guard sight %.0f px", exposure_label, vision_range),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, scene.message)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.bprintf(
				buf[:],
				"Vision rays %d   Step %.3f ms",
				world.vision_rays,
				_stealth_scene_average_step_ms(scene),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "WASD, arrows, stick, or D-pad sneaks. R or LB resets. P pauses.")
		engine.ui_layout_row(ctx, {-1, -1})
		if .SUBMIT in engine.ui_button(ctx, "Reset (R or LB)") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			_stealth_scene_restart(scene)
		}
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			example_shell_transition_start(game_data, .Launcher)
		}
	}
}

@(private)
_stealth_scene_draw_result :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Stealth_Scene_Data,
	game_data: ^Example_Data,
) {
	world := &scene.world
	if world.state == .Playing {
		return
	}
	title := world.state == .Won ? "Exit reached" : "Caught"
	message := "You slipped past both guards."
	if world.state == .Lost {
		message = "A guard caught you in the light."
	}
	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{420, 200},
		.Middle_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	result := engine.ui_modal(ctx, title, message, {"Retry", "Launcher"}, rect, {.AUTO_SIZE})
	switch result {
	case 0:
		example_play_sfx(game_data, game_data.assets.click, 0.5)
		_stealth_scene_restart(scene)
	case 1:
		example_play_sfx(game_data, game_data.assets.click, 0.5)
		engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
	}
}

@(private)
_stealth_scene_average_step_ms :: proc(scene: ^Stealth_Scene_Data) -> f64 {
	if scene.step_count <= 0 {
		return 0
	}
	return scene.step_ms / f64(scene.step_count)
}
