package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:strings"

// PLATFORMER_CAMERA_ZOOM keeps the player large on screen.
PLATFORMER_CAMERA_ZOOM :: 2
// PLATFORMER_ATLAS_WIDTH and PLATFORMER_ATLAS_HEIGHT size the in-code atlas.
PLATFORMER_ATLAS_WIDTH :: 256
PLATFORMER_ATLAS_HEIGHT :: 32
// PLATFORMER_ATLAS_FRAME is the player frame edge in texels.
PLATFORMER_ATLAS_FRAME :: 16
// PLATFORMER_PARTICLE_X is the atlas x of the dust tile.
PLATFORMER_PARTICLE_X :: 128
// PLATFORMER_TILE_ROW_Y is the atlas y of the map tile row.
PLATFORMER_TILE_ROW_Y :: 16
// PLATFORMER_GRASS_SIZE is the dual-grid tileset edge in texels.
PLATFORMER_GRASS_SIZE :: 64

// Platformer_Touch_Input is the touch overlay state for one frame.
Platformer_Touch_Input :: struct {
	move_x:           f32,
	jump_pressed:     bool,
	interact_pressed: bool,
}

// Platformer_Scene_Data holds the platformer world and its in-code art.
Platformer_Scene_Data :: struct {
	world:              Platformer_World,
	action_map:         engine.Input_Action_Map(Platformer_Action),
	atlas:              engine.Texture_Atlas,
	has_atlas:          bool,
	grass_texture:      engine.Texture,
	has_grass:          bool,
	terrain_tiles:      [PLATFORMER_TILE_COUNT]engine.Texture_Atlas_Tile,
	object_tiles:       [PLATFORMER_TILE_COUNT]engine.Texture_Atlas_Tile,
	object_animations:  [PLATFORMER_TILE_COUNT]engine.Texture_Atlas_Animation,
	player_animations:  Platformer_Player_Animations,
	camera_initialized: bool,
	log_timer:          f32,
}

// platformer_scene_init builds the in-code atlas, the world, and the input map.
platformer_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Platformer_Scene_Data)
	scene^ = {}

	engine.input_map_init(&scene.action_map, 0.2, allocator)
	platformer_scene_bind_defaults(&scene.action_map)

	scene.has_atlas = _platformer_scene_atlas_build(scene, allocator)
	platformer_world_init(&scene.world, scene.player_animations, allocator)
	if scene.has_atlas {
		if tile, found := engine.texture_atlas_get_tile(scene.atlas, "particle"); found {
			platformer_world_set_particle_tile(&scene.world, tile)
		}
	}

	grass, grass_ok := _platformer_scene_grass_build()
	scene.grass_texture = grass
	scene.has_grass = grass_ok
}

// platformer_scene_update reads input, follows the player, and streams chunks.
platformer_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Platformer_Scene_Data)
	screen_size := engine.screen_get_size()

	input := &scene.world.input
	input.move_x = _platformer_scene_move_x(
		&engine_state.input_manager,
		engine.input_action_axis(
			scene.action_map,
			&engine_state.input_manager,
			.Gameplay,
			Platformer_Action.Move_X,
		),
	)
	touch := platformer_scene_touch_input(screen_size)
	if touch.move_x != 0 {
		input.move_x = touch.move_x
	}
	if engine.input_action_went_down(
		   scene.action_map,
		   &engine_state.input_manager,
		   .Gameplay,
		   Platformer_Action.Jump,
	   ) ||
	   touch.jump_pressed {
		input.jump_pressed = true
	}
	if engine.input_action_went_down(
		   scene.action_map,
		   &engine_state.input_manager,
		   .Gameplay,
		   Platformer_Action.Interact,
	   ) ||
	   touch.interact_pressed {
		input.interact_pressed = true
	}
	if engine.input_action_went_down(
		scene.action_map,
		&engine_state.input_manager,
		.Gameplay,
		Platformer_Action.Restart,
	) {
		platformer_scene_reset(scene)
	}

	if !scene.camera_initialized {
		engine_state.camera.target = scene.world.player.position
		scene.camera_initialized = true
	}
	engine_state.camera.zoom = PLATFORMER_CAMERA_ZOOM
	engine_state.camera.rotation = 0
	engine.camera_follow(
		&engine_state.camera,
		scene.world.player.position,
		zoom = PLATFORMER_CAMERA_ZOOM,
	)

	engine.world_map_update(&scene.world.world_map, engine_state.camera, screen_size, 1, 2)

	saved_chunks := 0
	for state in scene.world.chunks {
		if state.saved {
			saved_chunks += 1
		}
	}
	game_data.debug_stats.entities = platformer_world_active_enemy_count(&scene.world)
	game_data.debug_stats.particles = engine.particle_pool_len(&scene.world.particles)
	game_data.debug_stats.sprites = len(scene.world.world_map.chunks)

	scene.log_timer += engine_state.time.delta
	if scene.log_timer >= 2 {
		scene.log_timer -= 2
		engine.logger_infof(
			"platformer: chunks=%d saved=%d enemies=%d coins=%d state=%v finished=%v x=%.0f y=%.0f",
			len(scene.world.world_map.chunks),
			saved_chunks,
			platformer_world_active_enemy_count(&scene.world),
			scene.world.coins,
			platformer_world_animation_state(&scene.world),
			scene.world.finished,
			scene.world.player.position.x,
			scene.world.player.position.y,
		)
	}
}

// platformer_scene_fixed_update advances physics and animation.
platformer_scene_fixed_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
	fixed_delta_time: f32,
) {
	scene := &scene_data.(Platformer_Scene_Data)
	platformer_world_step(&scene.world, scene.world.input, fixed_delta_time)
}

// platformer_scene_draw draws the chunk layers, entities, touch hints, and HUD.
platformer_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Platformer_Scene_Data)
	ctx := &engine_state.ui.ctx
	screen_size := engine.screen_get_size()

	engine.camera_begin(engine_state.camera)
	if scene.has_grass {
		engine.world_map_render_draw_dual_grid(
			&scene.world.world_map,
			engine.Dual_Grid_Draw_Options(Platformer_Tile) {
				layer = int(Platformer_Layer.Decoration),
				texture = scene.grass_texture,
				active_type = .Decor,
			},
			engine_state.camera,
			screen_size,
		)
	}
	if scene.has_atlas {
		engine.world_map_render_draw_plain(
			&scene.world.world_map,
			engine.Plain_Draw_Options(Platformer_Tile) {
				layer = int(Platformer_Layer.Terrain),
				atlas = scene.atlas,
				tiles = scene.terrain_tiles[:],
			},
			engine_state.camera,
			screen_size,
		)
		engine.world_map_render_draw_plain(
			&scene.world.world_map,
			engine.Plain_Draw_Options(Platformer_Tile) {
				layer = int(Platformer_Layer.Objects),
				atlas = scene.atlas,
				tiles = scene.object_tiles[:],
			},
			engine_state.camera,
			screen_size,
		)
		engine.world_map_render_draw_animated(
			&scene.world.world_map,
			engine.Animated_Draw_Options(Platformer_Tile) {
				layer = int(Platformer_Layer.Objects),
				atlas = scene.atlas,
				animations = scene.object_animations[:],
			},
			engine_state.camera,
			screen_size,
			engine_state.time.elapsed,
		)
	}

	_platformer_scene_draw_checkpoint(scene)
	_platformer_scene_draw_enemies(scene)
	_platformer_scene_draw_player(scene)
	if scene.has_atlas {
		engine.particle_pool_draw(&scene.world.particles, scene.atlas)
	}
	engine.camera_end()

	_platformer_scene_draw_touch_hints(screen_size)
	_platformer_scene_hud_draw(ctx, scene, game_data)
}

// platformer_scene_destroy frees the world, atlas, grass texture, and input map.
platformer_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Platformer_Scene_Data)
	platformer_world_destroy(&scene.world)
	engine.input_map_destroy(&scene.action_map)
	if scene.has_atlas {
		engine.texture_atlas_destroy(&scene.atlas)
	}
	if scene.has_grass {
		engine.texture_destroy(scene.grass_texture)
	}
}

// platformer_scene_create returns the platformer scene.
platformer_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Platformer_Scene_Data{},
		scene_init = platformer_scene_init,
		scene_update = platformer_scene_update,
		scene_fixed_update = platformer_scene_fixed_update,
		scene_draw = platformer_scene_draw,
		scene_destroy = platformer_scene_destroy,
	}
}

// platformer_scene_bind_defaults adds keyboard, gamepad, and action bindings.
platformer_scene_bind_defaults :: proc(action_map: ^engine.Input_Action_Map(Platformer_Action)) {
	engine.input_bind(action_map, .Move_X, engine.input_keyboard_binding(.D))
	engine.input_bind(action_map, .Move_X, engine.input_keyboard_binding(.Right))
	engine.input_bind(action_map, .Move_X, engine.input_keyboard_binding(.A, direction = -1))
	engine.input_bind(action_map, .Move_X, engine.input_keyboard_binding(.Left, direction = -1))
	engine.input_bind(action_map, .Move_X, engine.input_gamepad_axis_binding(0, .Left_Stick_X))
	engine.input_bind(action_map, .Move_X, engine.input_gamepad_button_binding(0, .Left_Face_Left))
	engine.input_bind(
		action_map,
		.Move_X,
		engine.input_gamepad_button_binding(0, .Left_Face_Right),
	)

	engine.input_bind(action_map, .Jump, engine.input_keyboard_binding(.Space))
	engine.input_bind(action_map, .Jump, engine.input_keyboard_binding(.W))
	engine.input_bind(action_map, .Jump, engine.input_keyboard_binding(.Up))
	engine.input_bind(action_map, .Jump, engine.input_gamepad_button_binding(0, .Right_Face_Down))
	engine.input_bind(action_map, .Jump, engine.input_gamepad_button_binding(0, .Left_Face_Up))

	engine.input_bind(action_map, .Interact, engine.input_keyboard_binding(.E))
	engine.input_bind(
		action_map,
		.Interact,
		engine.input_gamepad_button_binding(0, .Right_Face_Left),
	)

	engine.input_bind(action_map, .Restart, engine.input_keyboard_binding(.R))
	engine.input_bind(action_map, .Restart, engine.input_gamepad_button_binding(0, .Left_Shoulder))
}

// _platformer_scene_move_x combines the action map axis with D-pad left and
// right. A gamepad button binding has no sign, so the D-pad wins when held.
@(private)
_platformer_scene_move_x :: proc(input: ^engine.Input_Manager, action_axis: f32) -> f32 {
	left := example_gamepad_button_held(input, .Left_Face_Left)
	right := example_gamepad_button_held(input, .Left_Face_Right)
	if left || right {
		if left && right {
			return 0
		}
		return right ? 1 : -1
	}
	return action_axis
}

// platformer_scene_reset restarts the level and keeps the built art.
platformer_scene_reset :: proc(scene: ^Platformer_Scene_Data) {
	platformer_world_reset(&scene.world)
	if scene.has_atlas {
		if tile, found := engine.texture_atlas_get_tile(scene.atlas, "particle"); found {
			platformer_world_set_particle_tile(&scene.world, tile)
		}
	}
	scene.camera_initialized = false
}

// platformer_scene_touch_input reads the four on-screen touch zones.
platformer_scene_touch_input :: proc(screen_size: engine.Vec2) -> Platformer_Touch_Input {
	result := Platformer_Touch_Input{}
	left, right, jump, interact := _platformer_scene_touch_zones(screen_size)
	for touch in engine.touch_get_all() {
		if touch.went_up {
			continue
		}
		point := touch.position
		if engine.rect_is_point_in(point, left) {
			result.move_x = -1
		} else if engine.rect_is_point_in(point, right) {
			result.move_x = 1
		}
		if touch.went_down && engine.rect_is_point_in(point, jump) {
			result.jump_pressed = true
		}
		if touch.went_down && engine.rect_is_point_in(point, interact) {
			result.interact_pressed = true
		}
	}
	return result
}

// _platformer_scene_touch_zones lays out the touch buttons for the screen size.
@(private = "file")
_platformer_scene_touch_zones :: proc(
	screen_size: engine.Vec2,
) -> (
	left: engine.Rect,
	right: engine.Rect,
	jump: engine.Rect,
	interact: engine.Rect,
) {
	button := min(f32(76), screen_size.x * 0.11)
	margin := f32(22)
	bottom := screen_size.y - margin - button
	left = {margin, bottom, button, button}
	right = {margin + button + 12, bottom, button, button}
	jump = {screen_size.x - margin - button, bottom, button, button}
	interact = {jump.x - button - 12, bottom, button, button}
	return left, right, jump, interact
}

@(private = "file")
_platformer_scene_draw_touch_hints :: proc(screen_size: engine.Vec2) {
	left, right, jump, interact := _platformer_scene_touch_zones(screen_size)
	tint := engine.Color{255, 255, 255, 42}
	edge := engine.Color{255, 255, 255, 90}
	engine.shapes_draw_rectangle(left, tint)
	engine.shapes_draw_rectangle(right, tint)
	engine.shapes_draw_rectangle(jump, tint)
	engine.shapes_draw_rectangle(interact, tint)
	engine.shapes_draw_rectangle_outline(left, 2, edge)
	engine.shapes_draw_rectangle_outline(right, 2, edge)
	engine.shapes_draw_rectangle_outline(jump, 2, edge)
	engine.shapes_draw_rectangle_outline(interact, 2, edge)
}

@(private = "file")
_platformer_scene_draw_checkpoint :: proc(scene: ^Platformer_Scene_Data) {
	center := platformer_world_tile_center(&scene.world, PLATFORMER_CHECKPOINT_TILE)
	pole_top := engine.Vec2{center.x, center.y - 14}
	engine.shapes_draw_line({center.x, center.y + 6}, pole_top, 2, engine.COLOR_LIGHT_GRAY)
	flag_color := engine.COLOR_GRAY
	if scene.world.has_checkpoint {
		flag_color = engine.COLOR_GREEN
	}
	engine.shapes_draw_rectangle({pole_top.x + 1, pole_top.y, 9, 6}, flag_color)
}

@(private = "file")
_platformer_scene_draw_enemies :: proc(scene: ^Platformer_Scene_Data) {
	for enemy in scene.world.enemies {
		if !enemy.active {
			continue
		}
		switch enemy.kind {
		case .Walker:
			rect := engine.rect_from_center_size(enemy.position, {12, 12})
			engine.shapes_draw_rectangle(rect, engine.COLOR_DARK_RED)
			engine.shapes_draw_rectangle({rect.x + 3, rect.y + 4, 2, 2}, engine.COLOR_WHITE)
			engine.shapes_draw_rectangle({rect.x + 7, rect.y + 4, 2, 2}, engine.COLOR_WHITE)
		case .Hopper:
			engine.shapes_draw_circle(enemy.position, 6, engine.COLOR_PURPLE, 12)
			engine.shapes_draw_circle(
				{enemy.position.x - 2, enemy.position.y - 2},
				1.5,
				engine.COLOR_WHITE,
				8,
			)
		}
	}
}

@(private = "file")
_platformer_scene_draw_player :: proc(scene: ^Platformer_Scene_Data) {
	if scene.has_atlas {
		engine.sprite_animation_state_machine_draw(
			scene.atlas,
			&scene.world.player.state_machine,
			scene.world.player.position,
		)
		return
	}
	rect := engine.rect_from_center_size(
		scene.world.player.position,
		{PLATFORMER_PLAYER_HALF.x * 2, PLATFORMER_PLAYER_HALF.y * 2},
	)
	engine.shapes_draw_rectangle(rect, engine.COLOR_LIGHT_BLUE)
}

@(private = "file")
_platformer_scene_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	scene: ^Platformer_Scene_Data,
	game_data: ^Example_Data,
) {
	rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{390, 270},
		.Top_Left,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Platformer", rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf("Coins %d   Checkpoints %d", scene.world.coins, scene.world.checkpoints),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf("State: %v", platformer_world_animation_state(&scene.world)),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Chunks %d   Enemies %d   Dust %d",
				len(scene.world.world_map.chunks),
				platformer_world_active_enemy_count(&scene.world),
				engine.particle_pool_len(&scene.world.particles),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "A/D, stick, or D-pad runs. Space or A jumps.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "E or X opens doors or breaks blocks.")
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Restart (R or LB)") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			platformer_scene_reset(scene)
		}
		engine.ui_layout_row(ctx, {-1})
		if scene.world.finished {
			engine.ui_label(ctx, "Exit reached.")
		} else if scene.world.has_checkpoint {
			engine.ui_label(ctx, "Checkpoint set. Reach the exit on the right.")
		} else {
			engine.ui_label(ctx, "Reach the green exit on the right.")
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
			example_play_sfx(game_data, game_data.assets.click, 0.5)
			engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
		}
	}
}

@(private = "file")
_platformer_scene_atlas_build :: proc(
	scene: ^Platformer_Scene_Data,
	allocator: runtime.Allocator,
) -> bool {
	pixels := make(
		[]u8,
		PLATFORMER_ATLAS_WIDTH * PLATFORMER_ATLAS_HEIGHT * 4,
		context.temp_allocator,
	)
	defer delete(pixels, context.temp_allocator)

	_platformer_scene_paint_player_frames(pixels)
	_platformer_scene_fill_rect(
		pixels,
		PLATFORMER_PARTICLE_X,
		0,
		PLATFORMER_ATLAS_FRAME,
		PLATFORMER_ATLAS_FRAME,
		engine.COLOR_WHITE,
	)
	for cell in 0 ..< 12 {
		_platformer_scene_paint_tile(pixels, cell)
	}

	texture, texture_error := engine.texture_load_from_bytes_raw(
		pixels,
		PLATFORMER_ATLAS_WIDTH,
		PLATFORMER_ATLAS_HEIGHT,
		.RGBA_8_Norm,
	)
	if !engine.asset_error_ok(texture_error) {
		engine.logger_warn("platformer: in-code atlas upload failed; using shapes")
		return false
	}
	engine.texture_set_filter(texture, .Point)
	scene.atlas.texture = texture
	scene.atlas.allocator = allocator

	scene.atlas.tile_entries = make([]engine.Texture_Atlas_Tile_Entry, 12, allocator)
	scene.atlas.tile_entries[0] = _platformer_scene_tile_entry(
		"breakable",
		_platformer_scene_cell_source(6),
		{},
		allocator,
	)
	scene.atlas.tile_entries[1] = _platformer_scene_tile_entry(
		"coin",
		_platformer_scene_cell_source(3),
		{},
		allocator,
	)
	scene.atlas.tile_entries[2] = _platformer_scene_tile_entry(
		"door",
		_platformer_scene_cell_source(4),
		{},
		allocator,
	)
	scene.atlas.tile_entries[3] = _platformer_scene_tile_entry(
		"exit",
		_platformer_scene_cell_source(7),
		{},
		allocator,
	)
	scene.atlas.tile_entries[4] = _platformer_scene_tile_entry(
		"one_way",
		_platformer_scene_cell_source(2),
		{},
		allocator,
	)
	scene.atlas.tile_entries[5] = _platformer_scene_tile_entry(
		"open_door",
		_platformer_scene_cell_source(5),
		{},
		allocator,
	)
	scene.atlas.tile_entries[6] = _platformer_scene_tile_entry(
		"particle",
		{PLATFORMER_PARTICLE_X, 0, PLATFORMER_ATLAS_FRAME, PLATFORMER_ATLAS_FRAME},
		{8, 8},
		allocator,
	)
	scene.atlas.tile_entries[7] = _platformer_scene_tile_entry(
		"player_fall",
		_platformer_scene_frame_source(6),
		{8, 8},
		allocator,
	)
	scene.atlas.tile_entries[8] = _platformer_scene_tile_entry(
		"player_idle",
		_platformer_scene_frame_source(0),
		{8, 8},
		allocator,
	)
	scene.atlas.tile_entries[9] = _platformer_scene_tile_entry(
		"player_jump",
		_platformer_scene_frame_source(4),
		{8, 8},
		allocator,
	)
	scene.atlas.tile_entries[10] = _platformer_scene_tile_entry(
		"player_run",
		_platformer_scene_frame_source(2),
		{8, 8},
		allocator,
	)
	scene.atlas.tile_entries[11] = _platformer_scene_tile_entry(
		"tile_ground",
		_platformer_scene_cell_source(1),
		{},
		allocator,
	)

	scene.atlas.animation_entries = make([]engine.Texture_Atlas_Animation_Entry, 5, allocator)
	scene.atlas.animation_entries[0] = _platformer_scene_animation_entry(
		"fall",
		_platformer_scene_frame_pair(6),
		8,
		{8, 8},
		allocator,
	)
	scene.atlas.animation_entries[1] = _platformer_scene_animation_entry(
		"idle",
		_platformer_scene_frame_pair(0),
		8,
		{8, 8},
		allocator,
	)
	scene.atlas.animation_entries[2] = _platformer_scene_animation_entry(
		"jump",
		_platformer_scene_frame_pair(4),
		8,
		{8, 8},
		allocator,
	)
	scene.atlas.animation_entries[3] = _platformer_scene_animation_entry(
		"run",
		_platformer_scene_frame_pair(2),
		8,
		{8, 8},
		allocator,
	)
	scene.atlas.animation_entries[4] = _platformer_scene_animation_entry(
		"torch",
		_platformer_scene_torch_pair(),
		6,
		{},
		allocator,
	)

	if animation, found := engine.texture_atlas_get_animation(scene.atlas, "idle"); found {
		scene.player_animations.idle = animation
	}
	if animation, found := engine.texture_atlas_get_animation(scene.atlas, "run"); found {
		scene.player_animations.run = animation
	}
	if animation, found := engine.texture_atlas_get_animation(scene.atlas, "jump"); found {
		scene.player_animations.jump = animation
	}
	if animation, found := engine.texture_atlas_get_animation(scene.atlas, "fall"); found {
		scene.player_animations.fall = animation
	}
	scene.terrain_tiles[int(Platformer_Tile.Ground)] = _platformer_scene_cell_tile(1)
	scene.terrain_tiles[int(Platformer_Tile.One_Way)] = _platformer_scene_cell_tile(2)
	scene.object_tiles[int(Platformer_Tile.Coin)] = _platformer_scene_cell_tile(3)
	scene.object_tiles[int(Platformer_Tile.Door)] = _platformer_scene_cell_tile(4)
	scene.object_tiles[int(Platformer_Tile.Open_Door)] = _platformer_scene_cell_tile(5)
	scene.object_tiles[int(Platformer_Tile.Breakable)] = _platformer_scene_cell_tile(6)
	scene.object_tiles[int(Platformer_Tile.Exit)] = _platformer_scene_cell_tile(7)
	if animation, found := engine.texture_atlas_get_animation(scene.atlas, "torch"); found {
		scene.object_animations[int(Platformer_Tile.Torch)] = animation
	}
	return true
}

@(private = "file")
_platformer_scene_grass_build :: proc() -> (texture: engine.Texture, ok: bool) {
	pixels := make([]u8, PLATFORMER_GRASS_SIZE * PLATFORMER_GRASS_SIZE * 4, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)
	for y in 0 ..< PLATFORMER_GRASS_SIZE {
		for x in 0 ..< PLATFORMER_GRASS_SIZE {
			cell := (y / PLATFORMER_ATLAS_FRAME) * 4 + x / PLATFORMER_ATLAS_FRAME
			shade := (x * 3 + y * 5 + cell * 7) % 9
			color := engine.Color{u8(38 + shade), u8(72 + shade), u8(46 + shade), 255}
			if (x % 7 == 0 && y % 5 == 0) || (x % 11 == 0 && y % 13 == 0) {
				color = engine.Color{72, 118, 68, 255}
			}
			_platformer_scene_set_pixel(pixels, PLATFORMER_GRASS_SIZE, x, y, color)
		}
	}
	loaded, load_error := engine.texture_load_from_bytes_raw(
		pixels,
		PLATFORMER_GRASS_SIZE,
		PLATFORMER_GRASS_SIZE,
		.RGBA_8_Norm,
	)
	if !engine.asset_error_ok(load_error) {
		engine.logger_warn("platformer: grass tileset upload failed; decoration layer hidden")
		return {}, false
	}
	engine.texture_set_filter(loaded, .Point)
	return loaded, true
}

@(private = "file")
_platformer_scene_paint_player_frames :: proc(pixels: []u8) {
	body_colors := [?]engine.Color {
		{76, 150, 214, 255},
		{76, 150, 214, 255},
		{70, 182, 150, 255},
		{70, 182, 150, 255},
		{226, 186, 74, 255},
		{226, 186, 74, 255},
		{206, 108, 92, 255},
		{206, 108, 92, 255},
	}
	head_color := engine.Color{240, 205, 160, 255}
	eye_color := engine.Color{22, 24, 32, 255}
	for frame in 0 ..< 8 {
		base_x := frame * PLATFORMER_ATLAS_FRAME
		variant := frame % 2
		_platformer_scene_fill_rect(pixels, base_x + 5, 2, 6, 5, head_color)
		_platformer_scene_fill_rect(pixels, base_x + 6, 3, 2, 2, eye_color)
		_platformer_scene_fill_rect(pixels, base_x + 9, 3, 1, 2, eye_color)
		_platformer_scene_fill_rect(pixels, base_x + 5, 7, 6, 6, body_colors[frame])
		switch frame / 2 {
		case 0:
			_platformer_scene_fill_rect(pixels, base_x + 2, 8, 2, 4, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 12, 8, 2, 4, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 5, 13, 2, 3, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 9, 13, 2, 3, body_colors[frame])
		case 1:
			_platformer_scene_fill_rect(pixels, base_x + 2, 9, 2, 4, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 12, 7, 2, 4, body_colors[frame])
			if variant == 0 {
				_platformer_scene_fill_rect(pixels, base_x + 4, 13, 3, 3, body_colors[frame])
				_platformer_scene_fill_rect(pixels, base_x + 9, 12, 2, 4, body_colors[frame])
			} else {
				_platformer_scene_fill_rect(pixels, base_x + 5, 12, 2, 4, body_colors[frame])
				_platformer_scene_fill_rect(pixels, base_x + 9, 13, 3, 3, body_colors[frame])
			}
		case 2:
			_platformer_scene_fill_rect(pixels, base_x + 2, 4, 2, 5, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 12, 4, 2, 5, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 5, 13, 2, 2, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 9, 13, 2, 2, body_colors[frame])
		case 3:
			_platformer_scene_fill_rect(pixels, base_x + 1, 7, 3, 2, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 12, 7, 3, 2, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 4, 13, 3, 3, body_colors[frame])
			_platformer_scene_fill_rect(pixels, base_x + 9, 13, 3, 3, body_colors[frame])
		}
	}
}

@(private = "file")
_platformer_scene_paint_tile :: proc(pixels: []u8, cell: int) {
	base_x := cell * PLATFORMER_ATLAS_FRAME
	base_y := PLATFORMER_TILE_ROW_Y
	switch cell {
	case 1:
		_platformer_scene_fill_rect(
			pixels,
			base_x,
			base_y,
			PLATFORMER_ATLAS_FRAME,
			PLATFORMER_ATLAS_FRAME,
			{92, 66, 44, 255},
		)
		_platformer_scene_fill_rect(pixels, base_x, base_y, 16, 4, {72, 148, 68, 255})
		_platformer_scene_fill_rect(pixels, base_x + 2, base_y + 6, 2, 2, {116, 84, 54, 255})
		_platformer_scene_fill_rect(pixels, base_x + 11, base_y + 9, 2, 2, {116, 84, 54, 255})
	case 2:
		_platformer_scene_fill_rect(pixels, base_x, base_y, 16, 5, {158, 116, 72, 255})
		_platformer_scene_fill_rect(pixels, base_x, base_y + 4, 16, 1, {108, 78, 50, 255})
	case 3:
		_platformer_scene_fill_rect(pixels, base_x + 4, base_y + 4, 8, 8, {238, 194, 58, 255})
		_platformer_scene_fill_rect(pixels, base_x + 5, base_y + 5, 4, 4, {252, 232, 126, 255})
	case 4:
		_platformer_scene_fill_rect(pixels, base_x + 3, base_y, 10, 16, {126, 82, 48, 255})
		_platformer_scene_fill_rect(pixels, base_x + 4, base_y + 2, 8, 12, {150, 98, 56, 255})
		_platformer_scene_fill_rect(pixels, base_x + 10, base_y + 8, 2, 2, {238, 194, 58, 255})
	case 5:
		_platformer_scene_fill_rect(pixels, base_x + 3, base_y, 2, 16, {126, 82, 48, 255})
		_platformer_scene_fill_rect(pixels, base_x + 11, base_y, 2, 16, {126, 82, 48, 255})
		_platformer_scene_fill_rect(pixels, base_x + 3, base_y, 10, 2, {126, 82, 48, 255})
		_platformer_scene_fill_rect(pixels, base_x + 6, base_y + 7, 3, 3, {238, 194, 58, 255})
	case 6:
		_platformer_scene_fill_rect(pixels, base_x, base_y, 16, 16, {124, 124, 134, 255})
		_platformer_scene_fill_rect(pixels, base_x, base_y + 5, 16, 1, {78, 78, 88, 255})
		_platformer_scene_fill_rect(pixels, base_x, base_y + 11, 16, 1, {78, 78, 88, 255})
		_platformer_scene_fill_rect(pixels, base_x + 7, base_y + 2, 1, 9, {78, 78, 88, 255})
	case 7:
		_platformer_scene_fill_rect(pixels, base_x + 3, base_y + 5, 10, 11, {64, 176, 92, 255})
		_platformer_scene_fill_rect(pixels, base_x + 5, base_y + 8, 6, 8, {28, 108, 62, 255})
		_platformer_scene_fill_rect(pixels, base_x + 6, base_y + 2, 4, 3, {64, 176, 92, 255})
	case 8:
		_platformer_scene_fill_rect(pixels, base_x + 7, base_y + 9, 2, 7, {108, 78, 50, 255})
		_platformer_scene_fill_rect(pixels, base_x + 5, base_y + 2, 6, 7, {240, 138, 48, 255})
		_platformer_scene_fill_rect(pixels, base_x + 6, base_y + 1, 4, 3, {252, 214, 92, 255})
	case 10:
		_platformer_scene_fill_rect(pixels, base_x + 7, base_y + 9, 2, 7, {108, 78, 50, 255})
		_platformer_scene_fill_rect(pixels, base_x + 5, base_y + 2, 6, 7, {240, 138, 48, 255})
		_platformer_scene_fill_rect(pixels, base_x + 6, base_y + 2, 3, 4, {252, 214, 92, 255})
	}
}

@(private = "file")
_platformer_scene_fill_rect :: proc(
	pixels: []u8,
	x: int,
	y: int,
	width: int,
	height: int,
	color: engine.Color,
) {
	for offset_y in 0 ..< height {
		for offset_x in 0 ..< width {
			_platformer_scene_set_pixel(
				pixels,
				PLATFORMER_ATLAS_WIDTH,
				x + offset_x,
				y + offset_y,
				color,
			)
		}
	}
}

@(private = "file")
_platformer_scene_set_pixel :: proc(
	pixels: []u8,
	width: int,
	x: int,
	y: int,
	color: engine.Color,
) {
	if x < 0 || y < 0 || x >= width {
		return
	}
	index := (y * width + x) * 4
	if index < 0 || index + 3 >= len(pixels) {
		return
	}
	pixels[index] = color[0]
	pixels[index + 1] = color[1]
	pixels[index + 2] = color[2]
	pixels[index + 3] = color[3]
}

@(private = "file")
_platformer_scene_cell_source :: proc(cell: int) -> engine.Rect {
	return {
		f32(cell * PLATFORMER_ATLAS_FRAME),
		PLATFORMER_TILE_ROW_Y,
		PLATFORMER_ATLAS_FRAME,
		PLATFORMER_ATLAS_FRAME,
	}
}

@(private = "file")
_platformer_scene_frame_source :: proc(frame: int) -> engine.Rect {
	return {f32(frame * PLATFORMER_ATLAS_FRAME), 0, PLATFORMER_ATLAS_FRAME, PLATFORMER_ATLAS_FRAME}
}

@(private = "file")
_platformer_scene_cell_tile :: proc(cell: int) -> engine.Texture_Atlas_Tile {
	return {source = _platformer_scene_cell_source(cell), origin = {}}
}

@(private = "file")
_platformer_scene_frame_pair :: proc(first_frame: int) -> [2]engine.Rect {
	return {
		_platformer_scene_frame_source(first_frame),
		_platformer_scene_frame_source(first_frame + 1),
	}
}

@(private = "file")
_platformer_scene_torch_pair :: proc() -> [2]engine.Rect {
	return {_platformer_scene_cell_source(8), _platformer_scene_cell_source(10)}
}

@(private = "file")
_platformer_scene_tile_entry :: proc(
	name: string,
	source: engine.Rect,
	origin: engine.Vec2,
	allocator: runtime.Allocator,
) -> engine.Texture_Atlas_Tile_Entry {
	return {name = strings.clone(name, allocator), tile = {source = source, origin = origin}}
}

@(private = "file")
_platformer_scene_animation_entry :: proc(
	name: string,
	sources: [2]engine.Rect,
	fps: f32,
	origin: engine.Vec2,
	allocator: runtime.Allocator,
) -> engine.Texture_Atlas_Animation_Entry {
	copied_sources := make([]engine.Rect, len(sources), allocator)
	for index in 0 ..< len(sources) {
		copied_sources[index] = sources[index]
	}
	origins := make([]engine.Vec2, len(sources), allocator)
	for index in 0 ..< len(sources) {
		origins[index] = origin
	}
	return {
		name = strings.clone(name, allocator),
		animation = {
			sources = copied_sources,
			origins = origins,
			animation_type = .Forward,
			animation_speed = fps,
		},
	}
}
