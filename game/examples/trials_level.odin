package game

import "../../engine"
import "base:runtime"
import "core:math"

// Trials slice constants. Sizes are world pixels and the timer is in seconds.
TRIALS_TILE_SIZE :: 16
TRIALS_MAP_WIDTH :: 80
TRIALS_MAP_HEIGHT :: 48
TRIALS_GROUND_ROW :: 40
TRIALS_FINISH_X :: 1180
TRIALS_SPAWN :: engine.Vec2{120, 560}
TRIALS_BLOB_RADIUS :: 26
TRIALS_BLOB_SEGMENTS :: 14
TRIALS_MOVE_ACCEL :: 900
TRIALS_MAX_SPEED :: 360

// Trials_Level holds the solid tile map for the course.
Trials_Level :: struct {
	tiles: engine.World_Map(int),
}

// Trials_World holds the solver, the blob, and the run state. It has no input
// or drawing dependency, so a headless test can settle, reset, and measure it.
Trials_World :: struct {
	level:    Trials_Level,
	solver:   engine.XPBD_Solver,
	blob:     engine.XPBD_Body_Handle,
	alloc:    runtime.Allocator,
	timer:    f32,
	finished: bool,
}

// trials_level_init creates the tile map and paints the course.
trials_level_init :: proc(level: ^Trials_Level, allocator: runtime.Allocator) {
	engine.world_map_init(
		&level.tiles,
		{
			tile_size = TRIALS_TILE_SIZE,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
			extent = engine.Tile_Position{5, 3},
			allocator = allocator,
		},
	)
	for x in 0 ..< TRIALS_MAP_WIDTH {
		for y in TRIALS_GROUND_ROW ..< TRIALS_MAP_HEIGHT {
			engine.world_map_set(&level.tiles, {x, y}, 1)
		}
	}

	// Obstacle one: a staircase slope up.
	for x in 37 ..< 48 {
		top := 39 - (x - 37) / 2
		for y in top ..< TRIALS_GROUND_ROW {
			engine.world_map_set(&level.tiles, {x, y}, 1)
		}
	}
	// Obstacle two: a low bump.
	for x in 52 ..< 57 {
		for y in 37 ..< TRIALS_GROUND_ROW {
			engine.world_map_set(&level.tiles, {x, y}, 1)
		}
	}
	// Obstacle three: a descending ramp.
	for x in 64 ..< 74 {
		top := 35 + (x - 64) / 2
		for y in top ..< TRIALS_GROUND_ROW {
			engine.world_map_set(&level.tiles, {x, y}, 1)
		}
	}
}

// trials_level_destroy frees the tile map.
trials_level_destroy :: proc(level: ^Trials_Level) {
	engine.world_map_destroy(&level.tiles)
}

// trials_level_is_solid reports whether a tile blocks the blob.
trials_level_is_solid :: proc(tile: int) -> bool {
	return tile != 0
}

// trials_world_init creates the level, the solver, and the blob.
trials_world_init :: proc(world: ^Trials_World, allocator: runtime.Allocator) {
	world.alloc = allocator
	trials_level_init(&world.level, allocator)
	trials_world_reset(world)
}

// trials_world_reset rebuilds the solver and the blob, and clears the timer.
trials_world_reset :: proc(world: ^Trials_World) {
	if world.solver.allocator.procedure != nil {
		engine.xpbd_solver_destroy(&world.solver)
	}
	engine.xpbd_solver_init(&world.solver, world.alloc)
	world.solver.gravity = {0, 9.81 * 32}
	world.blob = engine.xpbd_body_add_blob(
		&world.solver,
		TRIALS_SPAWN,
		TRIALS_BLOB_RADIUS,
		TRIALS_BLOB_SEGMENTS,
	)
	engine.xpbd_body_set_shape_stiffness(&world.solver, world.blob, 0.9)
	world.timer = 0
	world.finished = false
}

// trials_world_destroy frees the solver and the level.
trials_world_destroy :: proc(world: ^Trials_World) {
	if world.solver.allocator.procedure != nil {
		engine.xpbd_solver_destroy(&world.solver)
	}
	trials_level_destroy(&world.level)
	world^ = {}
}

// trials_world_step advances one fixed step. move is -1, 0, or 1.
trials_world_step :: proc(world: ^Trials_World, fixed_delta_time: f32, move: f32) {
	if world.finished {
		return
	}
	trials_world_apply_move(world, move, fixed_delta_time)
	engine.xpbd_solver_step(&world.solver, fixed_delta_time)
	engine.xpbd_solver_collide_blobs(&world.solver, restitution = 0, correction_factor = 0.2)
	engine.xpbd_solver_collide_tiles(
		&world.solver,
		&world.level.tiles,
		trials_level_is_solid,
		0,
		0.35,
	)

	world.timer += fixed_delta_time
	center := trials_world_center(world)
	if center.x >= TRIALS_FINISH_X {
		world.finished = true
	}
}

// trials_world_apply_move adds a horizontal push to every blob particle.
trials_world_apply_move :: proc(world: ^Trials_World, move: f32, fixed_delta_time: f32) {
	if move == 0 {
		return
	}
	body, found := engine.xpbd_solver_get_body(&world.solver, world.blob)
	if !found {
		return
	}
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := &world.solver.particles[index]
		particle.velocity.x += move * TRIALS_MOVE_ACCEL * fixed_delta_time
		particle.velocity.x = clamp(particle.velocity.x, -TRIALS_MAX_SPEED, TRIALS_MAX_SPEED)
	}
}

// trials_world_center returns the average particle position of the blob.
trials_world_center :: proc(world: ^Trials_World) -> engine.Vec2 {
	body, found := engine.xpbd_solver_get_body(&world.solver, world.blob)
	if !found {
		return TRIALS_SPAWN
	}
	center := engine.Vec2{0, 0}
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		center += world.solver.particles[index].position
	}
	return center / f32(body.particle_count)
}

// trials_world_teleport moves the blob center to position. It returns false
// when the body is missing.
trials_world_teleport :: proc(world: ^Trials_World, position: engine.Vec2) -> bool {
	_, found := engine.xpbd_solver_get_body(&world.solver, world.blob)
	if !found {
		return false
	}
	center := trials_world_center(world)
	return engine.xpbd_body_translate(&world.solver, world.blob, position - center)
}

// trials_world_contacts counts blob particles that overlap a solid tile.
trials_world_contacts :: proc(world: ^Trials_World) -> int {
	body, found := engine.xpbd_solver_get_body(&world.solver, world.blob)
	if !found {
		return 0
	}
	contacts := 0
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := world.solver.particles[index]
		tile_x := int(math.floor(particle.position.x / TRIALS_TILE_SIZE))
		tile_y := int(math.floor(particle.position.y / TRIALS_TILE_SIZE))
		tile, tile_found := engine.world_map_get(&world.level.tiles, {tile_x, tile_y})
		if tile_found && trials_level_is_solid(tile) {
			contacts += 1
			continue
		}
		// A particle can touch a tile edge from the neighboring cell.
		for offset_y in -1 ..= 1 {
			for offset_x in -1 ..= 1 {
				neighbor_tile, neighbor_found := engine.world_map_get(
					&world.level.tiles,
					{tile_x + offset_x, tile_y + offset_y},
				)
				if !neighbor_found || !trials_level_is_solid(neighbor_tile) {
					continue
				}
				rect := engine.Rect {
					f32(tile_x + offset_x) * TRIALS_TILE_SIZE,
					f32(tile_y + offset_y) * TRIALS_TILE_SIZE,
					TRIALS_TILE_SIZE,
					TRIALS_TILE_SIZE,
				}
				_, hit := engine.collision_circle_rect(
					{center = particle.position, radius = particle.radius},
					rect,
				)
				if hit {
					contacts += 1
				}
			}
		}
	}
	return contacts
}
