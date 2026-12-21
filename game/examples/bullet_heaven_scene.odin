package game

import "../../engine"
import "base:runtime"
import "core:fmt"
import "core:math"

// Particle burst sizes. Hits stay short and deaths send a larger ring.
BH_HIT_PARTICLES :: 3
BH_DEATH_PARTICLES :: 12
BH_HIT_PARTICLE_SEED :: 41
BH_DEATH_PARTICLE_SEED :: 42

// Bullet_Heaven_Scene_Data owns the slice world, the shared atlas sprites,
// particles, and sound counters.
Bullet_Heaven_Scene_Data :: struct {
	world:             Bullet_Heaven_World,
	print_accum:       f32,
	atlas:             engine.Texture_Atlas,
	has_atlas:         bool,
	player_tile:       engine.Texture_Atlas_Tile,
	enemy_tile:        engine.Texture_Atlas_Tile,
	shot_tile:         engine.Texture_Atlas_Tile,
	gem_tile:          engine.Texture_Atlas_Tile,
	particle_tile:     engine.Texture_Atlas_Tile,
	has_tiles:         bool,
	has_particle_tile: bool,
	particle_pool:     engine.Particle_Pool,
	hit_emitter:       engine.Particle_Emitter,
	death_emitter:     engine.Particle_Emitter,
	last_hits:         int,
	last_kills:        int,
	last_pickups:      int,
	sfx_timer:         f32,
}

bullet_heaven_scene_init :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	allocator: runtime.Allocator,
) {
	scene := &scene_data.(Bullet_Heaven_Scene_Data)
	bh_world_init(&scene.world, allocator, example_play_seed(7))
	scene.atlas, scene.has_atlas = example_load_atlas(
		EXAMPLE_SHARED_ATLAS_IMAGE,
		EXAMPLE_SHARED_ATLAS_DESCRIPTOR,
		allocator,
	)
	if scene.has_atlas {
		player, player_ok := engine.texture_atlas_get_tile(scene.atlas, "player")
		enemy, enemy_ok := engine.texture_atlas_get_tile(scene.atlas, "enemy")
		shot, shot_ok := engine.texture_atlas_get_tile(scene.atlas, "shot")
		gem, gem_ok := engine.texture_atlas_get_tile(scene.atlas, "gem")
		particle, particle_ok := engine.texture_atlas_get_tile(scene.atlas, "particle")
		scene.player_tile = player
		scene.enemy_tile = enemy
		scene.shot_tile = shot
		scene.gem_tile = gem
		scene.particle_tile = particle
		scene.has_tiles = player_ok && enemy_ok && shot_ok && gem_ok
		scene.has_particle_tile = particle_ok
	}
	bh_scene_particles_init(scene, allocator)
}

bullet_heaven_scene_update :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	scene := &scene_data.(Bullet_Heaven_Scene_Data)
	world := &scene.world

	screen := engine.screen_get_size()
	engine_state.camera.mode = .Static
	engine_state.camera.target = {0, 0}
	engine_state.camera.zoom = clamp(
		min(screen.x / (BH_WORLD_HALF_WIDTH * 2), screen.y / (BH_WORLD_HALF_HEIGHT * 2)),
		0.5,
		2,
	)
	keyboard_direction := engine.Vec2{0, 0}
	input := &engine_state.input_manager
	if engine.keyboard_key_is_held(input, .Gameplay, .A) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Left) {
		keyboard_direction.x -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .D) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Right) {
		keyboard_direction.x += 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .W) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Up) {
		keyboard_direction.y -= 1
	}
	if engine.keyboard_key_is_held(input, .Gameplay, .S) ||
	   engine.keyboard_key_is_held(input, .Gameplay, .Down) {
		keyboard_direction.y += 1
	}
	direction := bh_scene_move_direction(keyboard_direction, example_gamepad_move(input))

	bh_world_move_player(world, direction, engine_state.time.delta)
	bh_world_update(world, engine_state.time.delta)
	bh_scene_particles_emit(scene)
	engine.particle_pool_update(&scene.particle_pool, engine_state.time.delta)

	// One effect per frame at most, so a heavy swarm cannot flood the mixer.
	scene.sfx_timer = max(scene.sfx_timer - engine_state.time.delta, 0)
	if scene.sfx_timer <= 0 {
		if world.kills > scene.last_kills {
			example_play_sfx(game_data, game_data.assets.explosion, 0.45)
			scene.sfx_timer = 0.12
		} else if world.pickups > scene.last_pickups {
			example_play_sfx(game_data, game_data.assets.pickup, 0.3)
			scene.sfx_timer = 0.04
		} else if world.hits > scene.last_hits {
			example_play_sfx(game_data, game_data.assets.hit, 0.25)
			scene.sfx_timer = 0.06
		}
	}
	scene.last_hits = world.hits
	scene.last_kills = world.kills
	scene.last_pickups = world.pickups

	game_data.debug_stats.entities = int(engine.object_pool_len(world.enemies))
	game_data.debug_stats.projectiles = int(engine.object_pool_len(world.projectiles))
	game_data.debug_stats.particles = engine.particle_pool_len(&scene.particle_pool)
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
	half := engine.camera_visible_half_extents(engine_state.camera, engine.screen_get_size())
	background := engine.texture_get_rect(game_data.assets.background)
	if game_data.assets.has_background && background.w > 0 && background.h > 0 {
		scale := max(half.x * 2 / background.w, half.y * 2 / background.h)
		size := engine.Vec2{background.w * scale, background.h * scale}
		example_draw_shared_background_rect(game_data, {-size.x / 2, -size.y / 2, size.x, size.y})
	}
	engine.shapes_draw_rectangle_outline(
		{
			-BH_WORLD_HALF_WIDTH,
			-BH_WORLD_HALF_HEIGHT,
			BH_WORLD_HALF_WIDTH * 2,
			BH_WORLD_HALF_HEIGHT * 2,
		},
		2,
		engine.COLOR_LIGHT_GRAY,
	)

	for handle in bh_scene_gem_handles(world) {
		gem, found := engine.object_pool_get(&world.gems, handle)
		if !found {
			continue
		}
		if scene.has_tiles {
			engine.texture_draw_fit(
				scene.atlas.texture,
				scene.gem_tile.source,
				engine.rect_from_center_size(gem.position, {10, 10}),
			)
		} else {
			engine.shapes_draw_circle(gem.position, 5, engine.COLOR_GREEN, 6)
		}
	}

	if scene.has_particle_tile {
		engine.particle_pool_draw(&scene.particle_pool, scene.atlas)
	} else {
		bh_scene_particles_draw_shapes(scene)
	}

	for handle in bh_scene_enemy_handles(world) {
		enemy, found := engine.object_pool_get(&world.enemies, handle)
		if !found {
			continue
		}
		if scene.has_tiles {
			engine.texture_draw_fit(
				scene.atlas.texture,
				scene.enemy_tile.source,
				engine.rect_from_center_size(enemy.position, {18, 18}),
			)
		} else {
			engine.shapes_draw_circle(enemy.position, enemy.radius, engine.COLOR_RED, 6)
		}
	}

	for handle in bh_scene_projectile_handles(world) {
		projectile, found := engine.object_pool_get(&world.projectiles, handle)
		if !found {
			continue
		}
		if scene.has_tiles {
			engine.texture_draw_fit(
				scene.atlas.texture,
				scene.shot_tile.source,
				engine.rect_from_center_size(projectile.position, {10, 10}),
			)
		} else {
			engine.shapes_draw_circle(projectile.position, 3, engine.COLOR_YELLOW, 6)
		}
	}

	if scene.has_tiles {
		engine.texture_draw_fit(
			scene.atlas.texture,
			scene.player_tile.source,
			engine.rect_from_center_size(world.player_pos, {26, 26}),
		)
	} else {
		engine.shapes_draw_circle(world.player_pos, BH_PLAYER_RADIUS, engine.COLOR_WHITE, 12)
		engine.shapes_draw_circle_outline(
			world.player_pos,
			BH_PLAYER_RADIUS + 2,
			2,
			engine.COLOR_LIGHT_BLUE,
			12,
		)
	}
	engine.camera_end()

	bullet_heaven_hud_draw(ctx, world, scene, game_data, engine_state)

	scene.print_accum += engine_state.time.delta
	if scene.print_accum >= 1 {
		scene.print_accum -= 1
		state := engine.draw_get_state()
		engine.logger_infof(
			"bullet_heaven: enemies=%d projectiles=%d gems=%d particles=%d frame=%.2fms draw_calls=%d vertices=%d",
			engine.object_pool_len(world.enemies),
			engine.object_pool_len(world.projectiles),
			engine.object_pool_len(world.gems),
			engine.particle_pool_len(&scene.particle_pool),
			engine.engine_get_frame_time() * 1000,
			state.draw_count,
			state.vertex_count,
		)
	}
}

bullet_heaven_scene_destroy :: proc(scene_data: ^Example_Scene_Data, game_data: ^Example_Data) {
	scene := &scene_data.(Bullet_Heaven_Scene_Data)
	if scene.has_atlas {
		engine.texture_atlas_destroy(&scene.atlas)
	}
	bh_scene_particles_destroy(scene)
	bh_world_destroy(&scene.world)
}

// bh_scene_move_direction combines keyboard and gamepad movement and clamps
// the result to length 1 so diagonals are not faster.
@(private)
bh_scene_move_direction :: proc(keyboard: engine.Vec2, gamepad: engine.Vec2) -> engine.Vec2 {
	direction := keyboard + gamepad
	if engine.vec_length_squared(direction) > 1 {
		direction = engine.vec_normalize(direction)
	}
	return direction
}

// bh_scene_particles_init allocates the particle pool and configures the hit and
// death bursts. Call bh_scene_particles_destroy when the scene ends.
@(private)
bh_scene_particles_init :: proc(scene: ^Bullet_Heaven_Scene_Data, allocator: runtime.Allocator) {
	engine.particle_pool_init(&scene.particle_pool, BH_MAX_PARTICLES, allocator)
	engine.particle_emitter_init(
		&scene.hit_emitter,
		engine.Particle_Emitter_Config {
			lifetime_min = 0.16,
			lifetime_max = 0.3,
			speed_min = 50,
			speed_max = 150,
			spread = 2 * math.PI,
			start_color = engine.COLOR_YELLOW,
			end_color = engine.COLOR_ORANGE,
			start_size = {5, 5},
			end_size = {1, 1},
			spin_min = -5,
			spin_max = 5,
			tile = scene.particle_tile,
		},
		BH_HIT_PARTICLE_SEED,
	)
	engine.particle_emitter_init(
		&scene.death_emitter,
		engine.Particle_Emitter_Config {
			lifetime_min = 0.3,
			lifetime_max = 0.6,
			speed_min = 60,
			speed_max = 240,
			spread = 2 * math.PI,
			start_color = engine.COLOR_ORANGE,
			end_color = engine.COLOR_RED,
			start_size = {9, 9},
			end_size = {1, 1},
			spin_min = -6,
			spin_max = 6,
			tile = scene.particle_tile,
		},
		BH_DEATH_PARTICLE_SEED,
	)
}

// bh_scene_particles_destroy frees the particle pool.
@(private)
bh_scene_particles_destroy :: proc(scene: ^Bullet_Heaven_Scene_Data) {
	engine.particle_pool_destroy(&scene.particle_pool)
}

// bh_scene_particles_emit drains the world hit and death queue into bursts. It
// stops early when the pool is full.
@(private)
bh_scene_particles_emit :: proc(scene: ^Bullet_Heaven_Scene_Data) {
	for {
		effect, found := bh_world_take_effect(&scene.world)
		if !found {
			return
		}
		switch effect.kind {
		case .Hit:
			scene.hit_emitter.position = effect.position
			engine.particle_emitter_burst(
				&scene.hit_emitter,
				&scene.particle_pool,
				BH_HIT_PARTICLES,
			)
		case .Death:
			scene.death_emitter.position = effect.position
			engine.particle_emitter_burst(
				&scene.death_emitter,
				&scene.particle_pool,
				BH_DEATH_PARTICLES,
			)
		}
	}
}

// bh_scene_particles_draw_shapes draws the pool with circles when the atlas has
// no particle tile.
@(private)
bh_scene_particles_draw_shapes :: proc(scene: ^Bullet_Heaven_Scene_Data) {
	for particle in scene.particle_pool.particles {
		if particle.lifetime <= 0 {
			continue
		}
		life := clamp(particle.age / particle.lifetime, 0, 1)
		radius := max(particle.start_size.x * (1 - life) * 0.5, 0.5)
		engine.shapes_draw_circle(particle.position, radius, particle.start_color, 6)
	}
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
	scene: ^Bullet_Heaven_Scene_Data,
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
		engine.ui_label(ctx, "WASD, arrows, or left stick/D-pad move. You fire automatically.")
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
			engine.ui_label(ctx, "Pick one upgrade. A confirms.")
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in
			   engine.ui_button(ctx, "Damage +8", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
				example_play_sfx(game_data, game_data.assets.click, 0.5)
				bh_world_choose_upgrade(world, .Damage)
			}
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Fire rate +25%") {
				example_play_sfx(game_data, game_data.assets.click, 0.5)
				bh_world_choose_upgrade(world, .Fire_Rate)
			}
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Move speed +12%") {
				example_play_sfx(game_data, game_data.assets.click, 0.5)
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
			if .SUBMIT in
			   engine.ui_button(ctx, "Restart", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
				example_play_sfx(game_data, game_data.assets.click, 0.5)
				bh_world_reset(world)
				engine.particle_pool_clear(&scene.particle_pool)
				scene.last_hits = 0
				scene.last_kills = 0
				scene.last_pickups = 0
				scene.sfx_timer = 0
			}
			engine.ui_layout_row(ctx, {-1})
			if .SUBMIT in engine.ui_button(ctx, "Back to launcher") {
				engine.scene_manager_switch_scene_delayed(&game_data.scene_manager, .Launcher)
			}
		}
	}
}
