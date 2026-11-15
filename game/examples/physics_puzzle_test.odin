#+build !js
package game

import "../../engine"
import "core:testing"
import "core:time"

@(private)
physics_puzzle_test_init :: proc(world: ^Physics_Puzzle_World) {
	physics_puzzle_world_init(world, context.allocator)
}

@(private)
physics_puzzle_test_step :: proc(world: ^Physics_Puzzle_World, count: int) {
	for _ in 0 ..< count {
		physics_puzzle_world_step(world, 1.0 / 60.0)
	}
}

@(private)
physics_puzzle_test_move_to_goal :: proc(world: ^Physics_Puzzle_World) {
	goal_x := f32(PHYSICS_PUZZLE_GOAL_CENTER_X)
	for _ in 0 ..< 400 {
		delta := goal_x - world.anchor.x
		if abs(delta) < 0.5 {
			break
		}
		step := clamp(delta, -1.0, 1.0)
		_ = physics_puzzle_world_move_anchor(world, step)
		physics_puzzle_world_step(world, 1.0 / 60.0)
	}
}

@(test)
physics_puzzle_rope_is_stable_at_rest :: proc(t: ^testing.T) {
	// Given a crane with a crate hanging from the rope
	world: Physics_Puzzle_World
	physics_puzzle_test_init(&world)
	defer physics_puzzle_world_destroy(&world)

	start_positions: [PHYSICS_PUZZLE_ROPE_SEGMENTS + 1]engine.Vec2
	for index in 0 ..< len(start_positions) {
		position, found := engine.physics_soft_particle_position(&world.solver, world.rope, index)
		testing.expect(t, found)
		start_positions[index] = position
	}

	// When 180 fixed steps run
	physics_puzzle_test_step(&world, 180)

	// Then every particle is finite and still near its start
	body, found := engine.physics_soft_get(&world.solver, world.rope)
	testing.expect(t, found)
	if !found {
		return
	}
	for index in 0 ..< body.particle_count {
		particle := world.solver.particles[body.particle_start + index]
		testing.expectf(t, particle.position.x == particle.position.x, "particle %d x", index)
		testing.expectf(t, particle.position.y == particle.position.y, "particle %d y", index)
		testing.expectf(
			t,
			engine.vec_distance(particle.position, start_positions[index]) < 12,
			"particle %d drift: %v",
			index,
			engine.vec_distance(particle.position, start_positions[index]),
		)
	}
}

@(test)
physics_puzzle_crate_reaches_the_goal :: proc(t: ^testing.T) {
	// Given a crane that can slide over the goal pad
	world: Physics_Puzzle_World
	physics_puzzle_test_init(&world)
	defer physics_puzzle_world_destroy(&world)

	// When the crane moves over the goal and the crate is released
	physics_puzzle_test_move_to_goal(&world)
	physics_puzzle_test_step(&world, 240)
	testing.expect(t, physics_puzzle_world_release(&world))
	physics_puzzle_test_step(&world, 240)

	// Then the crate rests inside the goal
	testing.expect(t, world.won, "the crate landed on the goal pad")
	testing.expect_value(t, world.missed, false)
	testing.expect_value(t, world.attempts, 1)
	crate := physics_puzzle_world_crate_position(&world)
	testing.expectf(
		t,
		crate.x > world.goal.x && crate.x < world.goal.x + world.goal.w,
		"crate x: %v",
		crate.x,
	)
}

@(test)
physics_puzzle_reset_restores_the_puzzle :: proc(t: ^testing.T) {
	// Given a released crate that has fallen
	world: Physics_Puzzle_World
	physics_puzzle_test_init(&world)
	defer physics_puzzle_world_destroy(&world)
	physics_puzzle_test_move_to_goal(&world)
	_ = physics_puzzle_world_release(&world)
	physics_puzzle_test_step(&world, 120)
	testing.expect(t, world.released)

	// When the puzzle resets
	physics_puzzle_world_reset(&world)

	// Then the crate, rope, and goal state are back at the start
	testing.expect_value(t, world.released, false)
	testing.expect_value(t, world.won, false)
	testing.expect_value(t, world.missed, false)
	testing.expect_value(t, world.attempts, 1)
	testing.expect_value(t, world.anchor, PHYSICS_PUZZLE_ANCHOR_START)
	crate := physics_puzzle_world_crate_position(&world)
	testing.expectf(
		t,
		engine.vec_distance(crate, PHYSICS_PUZZLE_CRATE_START) < 0.5,
		"crate reset: %v",
		crate,
	)
	body, found := engine.physics_soft_get(&world.solver, world.rope)
	testing.expect(t, found)
	if !found {
		return
	}
	for index in 0 ..< body.particle_count {
		position := world.solver.particles[body.particle_start + index].position
		expected :=
			PHYSICS_PUZZLE_ANCHOR_START +
			(PHYSICS_PUZZLE_CRATE_START +
					PHYSICS_PUZZLE_CRATE_ANCHOR -
					PHYSICS_PUZZLE_ANCHOR_START) *
				(f32(index) / f32(PHYSICS_PUZZLE_ROPE_SEGMENTS))
		testing.expectf(
			t,
			engine.vec_distance(position, expected) < 0.5,
			"rope particle %d reset drift: %v",
			index,
			engine.vec_distance(position, expected),
		)
	}
	testing.expect_value(t, world.goal.y, f32(PHYSICS_PUZZLE_GOAL_TOP))
	testing.expect(t, world.joint.index >= 0, "the rope joint is rebuilt")
}

@(test)
physics_puzzle_step_cost_is_under_budget :: proc(t: ^testing.T) {
	// Given a settled crane
	world: Physics_Puzzle_World
	physics_puzzle_test_init(&world)
	defer physics_puzzle_world_destroy(&world)
	physics_puzzle_test_step(&world, 30)

	// When 60 fixed steps run
	steps := 60
	start := time.tick_now()
	for _ in 0 ..< steps {
		physics_puzzle_world_step(&world, 1.0 / 60.0)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(steps)

	// Then the average step stays under the 2 ms physics puzzle budget
	engine.logger_infof("physics puzzle step: %.4f ms", average_ms)
	testing.expectf(t, average_ms < 2.0, "physics puzzle step: %.4f ms", average_ms)
}
