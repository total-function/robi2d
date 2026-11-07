package game

import "../../engine"
import "base:runtime"
import "core:math"

// Trials slice constants. Sizes are world pixels and the timer is seconds.
TRIALS_FINISH_X :: 1180
TRIALS_SPAWN :: engine.Vec2{120, 560}
TRIALS_WHEEL_RADIUS :: 22
TRIALS_WHEEL_SEGMENTS :: 16
TRIALS_MOVE_ACCEL :: 900
TRIALS_MAX_SPEED :: 360

// TRIALS_TERRAIN is the smooth course surface. The last point is the end of the
// course and every point is a vertex of the drawn and collided line.
TRIALS_TERRAIN := [?]engine.Vec2 {
	{0, 640},
	{220, 640},
	{300, 622},
	{380, 590},
	{470, 590},
	{540, 630},
	{600, 640},
	{680, 612},
	{760, 570},
	{850, 570},
	{930, 620},
	{990, 640},
	{1040, 625},
	{1090, 600},
	{1140, 620},
	{1180, 640},
	{1280, 640},
}

// Trials_World holds the solver, the wheel, and the run state. It has no input
// or drawing dependency, so a headless test can settle, drive, reset, and
// measure it.
Trials_World :: struct {
	solver:   engine.XPBD_Solver,
	wheel:    engine.XPBD_Body_Handle,
	alloc:    runtime.Allocator,
	timer:    f32,
	finished: bool,
}

// trials_world_init creates the solver and the wheel.
trials_world_init :: proc(world: ^Trials_World, allocator: runtime.Allocator) {
	world.alloc = allocator
	trials_world_reset(world)
}

// trials_world_reset rebuilds the solver and the wheel, and clears the timer.
trials_world_reset :: proc(world: ^Trials_World) {
	if world.solver.allocator.procedure != nil {
		engine.xpbd_solver_destroy(&world.solver)
	}
	engine.xpbd_solver_init(&world.solver, world.alloc)
	world.solver.gravity = {0, 9.81 * 32}
	world.wheel = engine.xpbd_body_add_blob(
		&world.solver,
		TRIALS_SPAWN,
		TRIALS_WHEEL_RADIUS,
		TRIALS_WHEEL_SEGMENTS,
		particle_radius = 4,
	)
	engine.xpbd_body_set_shape_stiffness(&world.solver, world.wheel, 1.0)
	world.timer = 0
	world.finished = false
}

// trials_world_destroy frees the solver.
trials_world_destroy :: proc(world: ^Trials_World) {
	if world.solver.allocator.procedure != nil {
		engine.xpbd_solver_destroy(&world.solver)
	}
	world^ = {}
}

// trials_world_step advances one fixed step. move is -1, 0, or 1.
trials_world_step :: proc(world: ^Trials_World, fixed_delta_time: f32, move: f32) {
	if world.finished {
		return
	}
	trials_world_apply_move(world, move, fixed_delta_time)
	engine.xpbd_solver_step(&world.solver, fixed_delta_time)
	trials_world_collide_terrain(world, fixed_delta_time)

	world.timer += fixed_delta_time
	center := trials_world_center(world)
	if center.x >= TRIALS_FINISH_X {
		world.finished = true
	}
}

// trials_world_apply_move accelerates on positive input and brakes on
// negative input. Down must slow the wheel, not drive it backward.
trials_world_apply_move :: proc(world: ^Trials_World, move: f32, fixed_delta_time: f32) {
	if move == 0 {
		return
	}
	body, found := engine.xpbd_solver_get_body(&world.solver, world.wheel)
	if !found {
		return
	}
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := &world.solver.particles[index]
		if move > 0 {
			particle.velocity.x += move * TRIALS_MOVE_ACCEL * fixed_delta_time
			particle.velocity.x = clamp(particle.velocity.x, -TRIALS_MAX_SPEED, TRIALS_MAX_SPEED)
		} else {
			particle.velocity.x *= max(1 - fixed_delta_time * 7, 0)
			if abs(particle.velocity.x) < 2 {
				particle.velocity.x = 0
			}
		}
	}
}

// trials_world_collide_terrain resolves every wheel particle against the smooth
// terrain segments. Segment contacts do not snag on a tile corner.
trials_world_collide_terrain :: proc(world: ^Trials_World, fixed_delta_time: f32) {
	body, found := engine.xpbd_solver_get_body(&world.solver, world.wheel)
	if !found {
		return
	}
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := &world.solver.particles[index]
		for segment_index in 0 ..< len(TRIALS_TERRAIN) - 1 {
			a := TRIALS_TERRAIN[segment_index]
			b := TRIALS_TERRAIN[segment_index + 1]
			closest := trials_segment_closest_point(particle.position, a, b)
			delta := particle.position - closest
			distance := engine.vec_length(delta)
			if distance >= particle.radius {
				continue
			}

			normal: engine.Vec2
			if distance > 0.0001 {
				normal = delta / distance
			} else {
				segment := engine.vec_normalize(b - a)
				normal = {-segment.y, segment.x}
			}
			if normal.y > 0 {
				normal = -normal
			}

			particle.position += normal * (particle.radius - distance)
			normal_velocity := engine.vec_dot(particle.velocity, normal)
			if normal_velocity < 0 {
				particle.velocity -= normal * normal_velocity
			}
			tangent_velocity :=
				particle.velocity - normal * engine.vec_dot(particle.velocity, normal)
			particle.velocity -= tangent_velocity * clamp(fixed_delta_time * 4, 0, 0.2)
		}

		// The segment pass is thin. A particle can pass it in one step, so the
		// height field also clamps every particle to the surface. This is what
		// keeps the tire from sinking into a slope.
		height := trials_level_height(particle.position.x)
		limit := height - particle.radius
		if particle.position.y > limit {
			particle.position.y = limit
			if particle.velocity.y > 0 {
				particle.velocity.y = 0
			}
			particle.velocity.x *= 0.995
		}
	}
}

// trials_segment_closest_point returns the closest point on segment a to b.
trials_segment_closest_point :: proc(
	point: engine.Vec2,
	a: engine.Vec2,
	b: engine.Vec2,
) -> engine.Vec2 {
	segment := b - a
	length_squared := engine.vec_length_squared(segment)
	if length_squared <= 0.0001 {
		return a
	}
	t := clamp(engine.vec_dot(point - a, segment) / length_squared, 0, 1)
	return a + segment * t
}

// trials_level_height returns the terrain height at x.
trials_level_height :: proc(x: f32) -> f32 {
	for index in 0 ..< len(TRIALS_TERRAIN) - 1 {
		a := TRIALS_TERRAIN[index]
		b := TRIALS_TERRAIN[index + 1]
		if x < a.x || x > b.x {
			continue
		}
		t := (x - a.x) / max(b.x - a.x, 0.001)
		return a.y + (b.y - a.y) * t
	}
	return TRIALS_TERRAIN[len(TRIALS_TERRAIN) - 1].y
}

// trials_level_slope returns the terrain slope at x as radians.
trials_level_slope :: proc(x: f32) -> f32 {
	ahead := trials_level_height(x + 12)
	behind := trials_level_height(x - 12)
	return math.atan2(ahead - behind, 24)
}

// trials_world_center returns the average particle position of the wheel.
trials_world_center :: proc(world: ^Trials_World) -> engine.Vec2 {
	body, found := engine.xpbd_solver_get_body(&world.solver, world.wheel)
	if !found {
		return TRIALS_SPAWN
	}
	center := engine.Vec2{0, 0}
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		center += world.solver.particles[index].position
	}
	return center / f32(body.particle_count)
}

// trials_world_teleport moves the wheel center to position. It returns false
// when the body is missing.
trials_world_teleport :: proc(world: ^Trials_World, position: engine.Vec2) -> bool {
	_, found := engine.xpbd_solver_get_body(&world.solver, world.wheel)
	if !found {
		return false
	}
	center := trials_world_center(world)
	return engine.xpbd_body_translate(&world.solver, world.wheel, position - center)
}

// trials_world_contacts counts wheel particles that touch the terrain.
trials_world_contacts :: proc(world: ^Trials_World) -> int {
	body, found := engine.xpbd_solver_get_body(&world.solver, world.wheel)
	if !found {
		return 0
	}
	contacts := 0
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := world.solver.particles[index]
		for segment_index in 0 ..< len(TRIALS_TERRAIN) - 1 {
			closest := trials_segment_closest_point(
				particle.position,
				TRIALS_TERRAIN[segment_index],
				TRIALS_TERRAIN[segment_index + 1],
			)
			if engine.vec_distance(particle.position, closest) <= particle.radius + 0.5 {
				contacts += 1
				break
			}
		}
	}
	return contacts
}
