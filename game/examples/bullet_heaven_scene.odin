package game

import "../../engine"
import "base:runtime"
import "core:fmt"

// Bullet_Heaven_Scene_Data owns the slice world and the metrics timer.
Bullet_Heaven_Scene_Data :: struct {
	world:       Bullet_Heaven_World,
	print_accum: f32,
}

bullet_heaven_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Bullet_Heaven_Scene_Data)
	bh_world_init(&scene.world, allocator, 7)
}

bullet_heaven_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Bullet_Heaven_Scene_Data)
	world := &scene.world

	engine_state.camera.target = {0, 0}
	direction := engine.Vec2{0, 0}
	input := &engine_state.input_manager
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		direction.x -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		direction.x += 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .W) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Up) {
		direction.y -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .S) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Down) {
		direction.y += 1
	}
	if direction.x != 0 || direction.y != 0 {
		direction = engine.vec_normalize(direction)
	}

	bh_world_move_player(world, direction, engine_state.time.delta)
	bh_world_update(world, engine_state.time.delta)

	game_data.debug_stats.entities = int(engine.object_pool_len(world.enemies))
	game_data.debug_stats.projectiles = int(engine.object_pool_len(world.projectiles))
	game_data.debug_stats.particles = len(world.particles)
}

bullet_heaven_scene_draw :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Bullet_Heaven_Scene_Data)
	world := &scene.world
	ctx := &engine_state.ui.ctx

	engine.camera_begin(engine_state.camera)
	engine.shapes_draw_rectangle_outline(
		{
			-BH_WORLD_HALF_WIDTH,
			-BH_WORLD_HALF_HEIGHT,
			BH_WORLD_HALF_WIDTH * 2,
			BH_WORLD_HALF_HEIGHT * 2,
		},
		2,
		engine.COLOR_DARK_GRAY,
	)

	for handle in bh_scene_gem_handles(world) {
		gem, found := engine.object_pool_get(&world.gems, handle)
		if found {
			engine.shapes_draw_circle(gem.position, 5, engine.COLOR_GREEN, 6)
		}
	}

	for particle in world.particles {
		radius := 4 * (1 - particle.age / particle.lifetime)
		engine.shapes_draw_circle(particle.position, max(radius, 0.5), particle.color, 6)
	}

	for handle in bh_scene_enemy_handles(world) {
		enemy, found := engine.object_pool_get(&world.enemies, handle)
		if found {
			engine.shapes_draw_circle(enemy.position, enemy.radius, engine.COLOR_RED, 6)
		}
	}

	for handle in bh_scene_projectile_handles(world) {
		projectile, found := engine.object_pool_get(&world.projectiles, handle)
		if found {
			engine.shapes_draw_circle(projectile.position, 3, engine.COLOR_YELLOW, 6)
		}
	}

	engine.shapes_draw_circle(world.player_pos, BH_PLAYER_RADIUS, engine.COLOR_WHITE, 12)
	engine.shapes_draw_circle_outline(
		world.player_pos,
		BH_PLAYER_RADIUS + 2,
		2,
		engine.COLOR_LIGHT_BLUE,
		12,
	)
	engine.camera_end()

	bullet_heaven_hud_draw(ctx, world, game_data, engine_state)

	scene.print_accum += engine_state.time.delta
	if scene.print_accum >= 1 {
		scene.print_accum -= 1
		state := engine.draw_get_state()
		engine.logger_infof(
			"bullet_heaven: enemies=%d projectiles=%d gems=%d frame=%.2fms draw_calls=%d vertices=%d",
			engine.object_pool_len(world.enemies),
			engine.object_pool_len(world.projectiles),
			engine.object_pool_len(world.gems),
			engine.engine_get_frame_time() * 1000,
			state.draw_count,
			state.vertex_count,
		)
	}
}

bullet_heaven_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Bullet_Heaven_Scene_Data)
	bh_world_destroy(&scene.world)
}

bullet_heaven_scene_create :: proc() -> engine.Scene(Example_Scene_Data, Example_Data) {
	return {
		scene_data = Bullet_Heaven_Scene_Data{},
		scene_init = bullet_heaven_scene_init,
		scene_update = bullet_heaven_scene_update,
		scene_draw = bullet_heaven_scene_draw,
		scene_destroy = bullet_heaven_scene_destroy,
	}
}

// bh_scene_enemy_handles returns a frame scratch list of enemy handles. It
// uses the world scratch, so do not call it from inside another iteration.
@(private)
bh_scene_enemy_handles :: proc(world: ^Bullet_Heaven_World) -> []engine.Object_Handle {
	return bh_world_enemy_handles(world)
}

@(private)
bh_scene_gem_handles :: proc(world: ^Bullet_Heaven_World) -> []engine.Object_Handle {
	clear(&world.query_scratch)
	iterator := engine.object_pool_iterator_make(&world.gems)
	for {
		_, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		append(&world.query_scratch, handle)
	}
	return world.query_scratch[:]
}

@(private)
bh_scene_projectile_handles :: proc(world: ^Bullet_Heaven_World) -> []engine.Object_Handle {
	clear(&world.scratch)
	iterator := engine.object_pool_iterator_make(&world.projectiles)
	for {
		_, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		append(&world.scratch, handle)
	}
	return world.scratch[:]
}

// bullet_heaven_hud_draw draws the HP bar, XP bar, timer, and end panels.
@(private)
bullet_heaven_hud_draw :: proc(
	ctx: ^engine.UI_Context,
	world: ^Bullet_Heaven_World,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	hud_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{460, 150},
		.Top_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Bullet heaven", hud_rect, {.RESPONSIVE}) {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_progressbar(
			ctx,
			world.player_hp,
			BH_PLAYER_MAX_HP,
			fmt.tprintf("HP %d / %d", int(world.player_hp), BH_PLAYER_MAX_HP),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_progressbar(
			ctx,
			f32(world.xp),
			f32(bh_world_xp_next(world.level)),
			fmt.tprintf(
				"XP %d / %d  Level %d",
				world.xp,
				bh_world_xp_next(world.level),
				world.level,
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(
			ctx,
			fmt.tprintf(
				"Time %.1f / %d s   Kills %d   Enemies %d",
				world.elapsed,
				BH_RUN_SECONDS,
				world.kills,
				engine.object_pool_len(world.enemies),
			),
		)
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, "WASD or arrows move. You fire automatically.")
	}

	switch world.state {
	case .Playing:
	case .Upgrade:
		upgrade_rect := engine.ui_anchor_rect(
			engine.ui_screen_size(),
			{420, 200},
			.Middle_Center,
			EXAMPLE_PANEL_MARGIN,
		)
		if engine.ui_hud_window(ctx, "Level up", upgrade_rect, {.RESPONSIVE}) {
			engine.ui_layout_row(ctx, {-1})
			engine.ui_label(ctx, "Pick one upgrade.")
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Damage +8") {
				bh_world_choose_upgrade(world, .Damage)
			}
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Fire rate +25%") {
				bh_world_choose_upgrade(world, .Fire_Rate)
			}
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Move speed +12%") {
				bh_world_choose_upgrade(world, .Move_Speed)
			}
		}
	case .Won, .Lost:
		end_rect := engine.ui_anchor_rect(
			engine.ui_screen_size(),
			{380, 210},
			.Middle_Center,
			EXAMPLE_PANEL_MARGIN,
		)
		title := world.state == .Won ? "You survived" : "You were overrun"
		if engine.ui_hud_window(ctx, title, end_rect, {.RESPONSIVE}) {
			engine.ui_layout_row(ctx, {-1})
			engine.ui_label(
				ctx,
				fmt.tprintf(
					"Time %.1f s   Kills %d   Level %d",
					world.elapsed,
					world.kills,
					world.level,
				),
			)
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Restart") {
				bh_world_reset(world)
			}
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
				engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
			}
		}
	}
}
