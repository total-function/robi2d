package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:math/rand"

// BUNNYMARK_MIN_COUNT and BUNNYMARK_MAX_COUNT bound the live sprite count.
BUNNYMARK_MIN_COUNT :: 0
BUNNYMARK_MAX_COUNT :: 20000
// BUNNYMARK_WORLD_SIZE is the visible bounce area in world pixels.
BUNNYMARK_WORLD_HALF_WIDTH :: 640
BUNNYMARK_WORLD_HALF_HEIGHT :: 360
BUNNYMARK_BUNNY_SIZE :: 16
// BUNNYMARK_PRESET_COUNTS are the counts the Y button cycles through.
BUNNYMARK_PRESET_COUNTS :: [4]int{1000, 5000, 10000, 20000}
// BUNNYMARK_CAMERA_ZOOM_MIN and BUNNYMARK_CAMERA_ZOOM_MAX bound the fit zoom.
BUNNYMARK_CAMERA_ZOOM_MIN :: f32(0.25)
BUNNYMARK_CAMERA_ZOOM_MAX :: f32(2)

// Bunny is one sprite with a position and a velocity in world pixels.
Bunny :: struct {
	position: engine.Vec2,
	velocity: engine.Vec2,
}

// Bunnymark_World holds the sprite state. It has no GPU or input dependency, so
// a headless test can spawn and cull sprites.
Bunnymark_World :: struct {
	bunnies: [dynamic]Bunny,
	rng:     rand.Default_Random_State,
	alloc:   runtime.Allocator,
}

// bunnymark_world_init creates an empty world. Call bunnymark_world_destroy
// when done.
bunnymark_world_init :: proc(world: ^Bunnymark_World, allocator: runtime.Allocator, seed: u64) {
	world.alloc = allocator
	world.rng = rand.create(seed)
	world.bunnies = make([dynamic]Bunny, 0, 1024, allocator)
}

// bunnymark_world_destroy frees the sprite array.
bunnymark_world_destroy :: proc(world: ^Bunnymark_World) {
	delete(world.bunnies)
	world^ = {}
}

// bunnymark_world_clear removes every sprite and keeps the array capacity.
bunnymark_world_clear :: proc(world: ^Bunnymark_World) {
	clear(&world.bunnies)
}

// bunnymark_world_spawn adds count sprites at random positions and speeds.
bunnymark_world_spawn :: proc(world: ^Bunnymark_World, count: int) {
	for _ in 0 ..< count {
		if len(world.bunnies) >= BUNNYMARK_MAX_COUNT {
			return
		}
		append(
			&world.bunnies,
			Bunny {
				position = {
					example_rand_float(
						&world.rng,
						-BUNNYMARK_WORLD_HALF_WIDTH,
						BUNNYMARK_WORLD_HALF_WIDTH,
					),
					example_rand_float(
						&world.rng,
						-BUNNYMARK_WORLD_HALF_HEIGHT,
						BUNNYMARK_WORLD_HALF_HEIGHT,
					),
				},
				velocity = {
					example_rand_float(&world.rng, -120, 120),
					example_rand_float(&world.rng, -120, 120),
				},
			},
		)
	}
}

// bunnymark_world_cull trims the live sprite count to at most count sprites.
bunnymark_world_cull :: proc(world: ^Bunnymark_World, count: int) {
	target := clamp(count, 0, len(world.bunnies))
	resize(&world.bunnies, target)
}

// bunnymark_world_set_count grows or trims the world to exactly count sprites.
bunnymark_world_set_count :: proc(world: ^Bunnymark_World, count: int) {
	target := clamp(count, BUNNYMARK_MIN_COUNT, BUNNYMARK_MAX_COUNT)
	if target <= len(world.bunnies) {
		bunnymark_world_cull(world, target)
		return
	}
	bunnymark_world_spawn(world, target - len(world.bunnies))
}

// bunnymark_world_update moves sprites and bounces them off the area edges.
bunnymark_world_update :: proc(world: ^Bunnymark_World, delta_time: f32) {
	if delta_time <= 0 {
		return
	}
	for &bunny in world.bunnies {
		bunny.position += bunny.velocity * delta_time
		if bunny.position.x < -BUNNYMARK_WORLD_HALF_WIDTH {
			bunny.position.x = -BUNNYMARK_WORLD_HALF_WIDTH
			bunny.velocity.x = abs(bunny.velocity.x)
		} else if bunny.position.x > BUNNYMARK_WORLD_HALF_WIDTH {
			bunny.position.x = BUNNYMARK_WORLD_HALF_WIDTH
			bunny.velocity.x = -abs(bunny.velocity.x)
		}
		if bunny.position.y < -BUNNYMARK_WORLD_HALF_HEIGHT {
			bunny.position.y = -BUNNYMARK_WORLD_HALF_HEIGHT
			bunny.velocity.y = abs(bunny.velocity.y)
		} else if bunny.position.y > BUNNYMARK_WORLD_HALF_HEIGHT {
			bunny.position.y = BUNNYMARK_WORLD_HALF_HEIGHT
			bunny.velocity.y = -abs(bunny.velocity.y)
		}
	}
}

// Bunnymark_Scene_Data holds the world, the sprite texture, the print timer, and
// the last complete frame draw totals.
Bunnymark_Scene_Data :: struct {
	world:       Bunnymark_World,
	texture:     engine.Texture,
	has_texture: bool,
	print_accum: f32,
	frame_state: engine.Draw_State,
}

bunnymark_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Bunnymark_Scene_Data)
	bunnymark_world_init(&scene.world, allocator, example_play_seed(1))
	count := 1000
	if example_sprites_override > 0 {
		count = example_sprites_override
	}
	bunnymark_world_set_count(&scene.world, count)
	scene.texture, scene.has_texture = example_load_texture(EXAMPLE_BUNNYMARK_BUNNY)
	if !scene.has_texture {
		scene.texture, scene.has_texture = _bunnymark_build_texture()
	}
}

bunnymark_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Bunnymark_Scene_Data)
	engine_state.camera.mode = .Static
	engine_state.camera.target = {0, 0}
	engine_state.camera.zoom = _bunnymark_scene_camera_zoom(engine.screen_get_size())
	_bunnymark_scene_gamepad_update(&scene.world, &engine_state.input_manager)
	// The frame totals still hold the previous frame here. `screen_clear` resets
	// them later in the step.
	scene.frame_state = engine.draw_get_frame_state()
	bunnymark_world_update(&scene.world, engine_state.time.delta)
	game_data.debug_stats.sprites = len(scene.world.bunnies)
}

bunnymark_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Bunnymark_Scene_Data)
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	if scene.has_texture {
		source := engine.texture_get_rect(scene.texture)
		for bunny in scene.world.bunnies {
			engine.texture_draw_rect(
				scene.texture,
				source,
				bunny.position,
				origin = {BUNNYMARK_BUNNY_SIZE / 2, BUNNYMARK_BUNNY_SIZE / 2},
			)
		}
	} else {
		size := engine.Vec2{BUNNYMARK_BUNNY_SIZE, BUNNYMARK_BUNNY_SIZE}
		for bunny in scene.world.bunnies {
			engine.shapes_draw_rectangle(
				engine.rect_from_center_size(bunny.position, size),
				engine.COLOR_WHITE,
			)
		}
	}
	engine.camera_end()

	_panel_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{460, 205},
		.Bottom_Left,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Bunnymark", _panel_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "A sprite throughput benchmark, not a game.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "A +1k  B -1k  X clear  Y presets. Or use the buttons.")
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, fmt_assets_sprites(len(scene.world.bunnies)))
		engine.ui_layout_row(ctx, {100, 100, 100, 100}, 32)
		if .SUBMIT in engine.ui_button(ctx, "1k") {
			bunnymark_world_set_count(&scene.world, 1000)
		}
		if .SUBMIT in engine.ui_button(ctx, "5k") {
			bunnymark_world_set_count(&scene.world, 5000)
		}
		if .SUBMIT in engine.ui_button(ctx, "10k") {
			bunnymark_world_set_count(&scene.world, 10000)
		}
		if .SUBMIT in engine.ui_button(ctx, "20k") {
			bunnymark_world_set_count(&scene.world, 20000)
		}
		engine.ui_layout_row(ctx, {100, 100, 100, 100}, 32)
		if .SUBMIT in engine.ui_button(ctx, "+1k") {
			bunnymark_world_spawn(&scene.world, 1000)
		}
		if .SUBMIT in engine.ui_button(ctx, "-1k") {
			bunnymark_world_cull(&scene.world, len(scene.world.bunnies) - 1000)
		}
		if .SUBMIT in engine.ui_button(ctx, "Clear") {
			bunnymark_world_clear(&scene.world)
		}
	}

	scene.print_accum += engine_state.time.delta
	if scene.print_accum >= 1 {
		scene.print_accum -= 1
		queued := engine.draw_get_state()
		engine.logger_infof(
			"bunnymark: sprites=%d frame=%.2fms frame_draw_calls=%d frame_vertices=%d queued_draw_calls=%d queued_vertices=%d drawn_vertices=%d",
			len(scene.world.bunnies),
			engine.engine_get_frame_time() * 1000,
			scene.frame_state.draw_count,
			scene.frame_state.vertex_count,
			queued.draw_count,
			queued.vertex_count,
			len(scene.world.bunnies) * 6,
		)
	}
}

bunnymark_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Bunnymark_Scene_Data)
	if scene.has_texture {
		engine.texture_destroy(scene.texture)
	}
	bunnymark_world_destroy(&scene.world)
}

bunnymark_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Bunnymark_Scene_Data{},
		scene_init = bunnymark_scene_init,
		scene_update = bunnymark_scene_update,
		scene_draw = bunnymark_scene_draw,
		scene_destroy = bunnymark_scene_destroy,
	}
}

// _bunnymark_scene_camera_zoom scales the 1280x720 arena to fit the screen.
@(private)
_bunnymark_scene_camera_zoom :: proc(screen: engine.Vec2) -> f32 {
	fit := min(
		screen.x / f32(BUNNYMARK_WORLD_HALF_WIDTH * 2),
		screen.y / f32(BUNNYMARK_WORLD_HALF_HEIGHT * 2),
	)
	return clamp(fit, BUNNYMARK_CAMERA_ZOOM_MIN, BUNNYMARK_CAMERA_ZOOM_MAX)
}

// _bunnymark_scene_next_preset_count returns the next preset above current, or
// wraps back to the first preset.
@(private)
_bunnymark_scene_next_preset_count :: proc(current: int) -> int {
	for preset in BUNNYMARK_PRESET_COUNTS {
		if preset > current {
			return preset
		}
	}
	return BUNNYMARK_PRESET_COUNTS[0]
}

// _bunnymark_scene_gamepad_update applies direct gamepad buttons to the world.
@(private)
_bunnymark_scene_gamepad_update :: proc(world: ^Bunnymark_World, input: ^engine.Input_Manager) {
	if example_gamepad_button_went_down(input, .Right_Face_Down) {
		bunnymark_world_spawn(world, 1000)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Right) {
		bunnymark_world_cull(world, len(world.bunnies) - 1000)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Left) {
		bunnymark_world_clear(world)
	}
	if example_gamepad_button_went_down(input, .Right_Face_Up) {
		bunnymark_world_set_count(world, _bunnymark_scene_next_preset_count(len(world.bunnies)))
	}
}

// _bunnymark_build_texture builds the 16x16 bunny in code. It is the fallback
// when the asset pack is missing, and it keeps the benchmark self-contained.
@(private)
_bunnymark_build_texture :: proc() -> (engine.Texture, bool) {
	created, err := engine.texture_create(16, 16, .RGBA_8_Norm)
	if !engine.asset_error_ok(err) {
		return {}, false
	}
	pixels := make([]u8, 16 * 16 * 4, context.temp_allocator)
	for y in 0 ..< 16 {
		for x in 0 ..< 16 {
			index := (y * 16 + x) * 4
			inside := x >= 3 && x <= 12 && y >= 5 && y <= 13
			ear := (x >= 4 && x <= 6 || x >= 9 && x <= 11) && y >= 1 && y <= 6
			if !inside && !ear {
				continue
			}
			pixels[index + 0] = 245
			pixels[index + 1] = 245
			pixels[index + 2] = 250
			pixels[index + 3] = 255
		}
	}
	if !engine.texture_update(created, pixels, {0, 0, 16, 16}) {
		engine.texture_destroy(created)
		return {}, false
	}
	engine.texture_set_filter(created, .Point)
	return created, true
}

@(private)
fmt_assets_sprites :: proc(count: int) -> string {
	return fmt.tprintf("Sprites: %d", count)
}
