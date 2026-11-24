package game

import "../../engine"
import "base:runtime"

// Physics puzzle geometry and tuning. The solver works in world pixels, so
// gravity uses the demo scale of 32 pixels per meter.
PHYSICS_PUZZLE_PIXELS_PER_METER :: 32
PHYSICS_PUZZLE_GRAVITY :: engine.Vec2{0, 9.81 * PHYSICS_PUZZLE_PIXELS_PER_METER}
// PHYSICS_PUZZLE_ANCHOR_START is the crane trolley at rest.
PHYSICS_PUZZLE_ANCHOR_START :: engine.Vec2{0, -240}
// PHYSICS_PUZZLE_ANCHOR_MIN_X and MAX_X bound the crane rail.
PHYSICS_PUZZLE_ANCHOR_MIN_X :: -260
PHYSICS_PUZZLE_ANCHOR_MAX_X :: 260
// PHYSICS_PUZZLE_ROPE_SEGMENTS is the rope length in segments.
PHYSICS_PUZZLE_ROPE_SEGMENTS :: 16
// PHYSICS_PUZZLE_CRATE_HALF is half the crate edge in pixels.
PHYSICS_PUZZLE_CRATE_HALF :: 26
// PHYSICS_PUZZLE_CRATE_START is the crate center when it hangs at rest.
PHYSICS_PUZZLE_CRATE_START :: engine.Vec2{0, 0}
// PHYSICS_PUZZLE_CRATE_MASS is the crate mass in solver units.
PHYSICS_PUZZLE_CRATE_MASS :: 4
// PHYSICS_PUZZLE_CRATE_ANCHOR is the rope attachment in crate local space. It
// sits above the crate top so the rope particle stays out of the crate contact.
PHYSICS_PUZZLE_CRATE_ANCHOR :: engine.Vec2{0, -PHYSICS_PUZZLE_CRATE_HALF - 6}
// PHYSICS_PUZZLE_GOAL_CENTER_X is the goal pad center on the x axis.
PHYSICS_PUZZLE_GOAL_CENTER_X :: 190
// PHYSICS_PUZZLE_GOAL_TOP is the goal pad top edge.
PHYSICS_PUZZLE_GOAL_TOP :: 250
// PHYSICS_PUZZLE_GOAL_WIDTH is the goal pad width.
PHYSICS_PUZZLE_GOAL_WIDTH :: 150
// PHYSICS_PUZZLE_GOAL_HEIGHT is the drawn goal pad height.
PHYSICS_PUZZLE_GOAL_HEIGHT :: 18
// PHYSICS_PUZZLE_FLOOR_Y is the catch floor below the goal.
PHYSICS_PUZZLE_FLOOR_Y :: 320
// PHYSICS_PUZZLE_WORLD_HALF_WIDTH is the visible world half width.
PHYSICS_PUZZLE_WORLD_HALF_WIDTH :: 500
// PHYSICS_PUZZLE_GOAL_MARGIN keeps the crate center clear of the pad edges.
PHYSICS_PUZZLE_GOAL_MARGIN :: 8
// PHYSICS_PUZZLE_LANDING_SPEED is the largest vertical speed for a win.
PHYSICS_PUZZLE_LANDING_SPEED :: 40

@(private = "file")
_physics_puzzle_crate_points := [4]engine.Vec2 {
	{-PHYSICS_PUZZLE_CRATE_HALF, -PHYSICS_PUZZLE_CRATE_HALF},
	{PHYSICS_PUZZLE_CRATE_HALF, -PHYSICS_PUZZLE_CRATE_HALF},
	{PHYSICS_PUZZLE_CRATE_HALF, PHYSICS_PUZZLE_CRATE_HALF},
	{-PHYSICS_PUZZLE_CRATE_HALF, PHYSICS_PUZZLE_CRATE_HALF},
}

// Physics_Puzzle_World holds the crane puzzle state. It owns one soft rope, one
// rigid crate, one soft-to-rigid joint, and one goal pad.
Physics_Puzzle_World :: struct {
	solver:   engine.Physics_World,
	rope:     engine.Soft_Body_Handle,
	crate:    engine.Rigid_Body_Handle,
	joint:    engine.Soft_Rigid_Joint_Handle,
	// anchor is the crane trolley position in world pixels.
	anchor:   engine.Vec2,
	// goal is the pad rect. The crate must rest on its top edge.
	goal:     engine.Rect,
	released: bool,
	won:      bool,
	missed:   bool,
	// attempts counts crate drops. A reset keeps the count.
	attempts: int,
	// elapsed is seconds since the last reset.
	elapsed:  f32,
}

// physics_puzzle_world_init creates an empty solver and builds the puzzle.
// Call physics_puzzle_world_destroy when done.
physics_puzzle_world_init :: proc(world: ^Physics_Puzzle_World, allocator: runtime.Allocator) {
	world^ = {}
	engine.physics_world_init(&world.solver, allocator)
	world.solver.gravity = PHYSICS_PUZZLE_GRAVITY
	world.solver.damping = 0.999
	world.solver.soft_iterations = 4
	world.solver.soft_rigid_friction = 0.3
	world.solver.rigid_iterations = 12
	physics_puzzle_world_reset(world)
}

// physics_puzzle_world_destroy frees the solver and its bodies.
physics_puzzle_world_destroy :: proc(world: ^Physics_Puzzle_World) {
	engine.physics_world_destroy(&world.solver)
	world^ = {}
}

// physics_puzzle_world_reset clears the solver and rebuilds the rope, crate,
// goal, and crane state. The attempt count is kept.
physics_puzzle_world_reset :: proc(world: ^Physics_Puzzle_World) {
	engine.physics_world_clear(&world.solver)
	world.anchor = PHYSICS_PUZZLE_ANCHOR_START
	world.goal = engine.Rect {
		x = PHYSICS_PUZZLE_GOAL_CENTER_X - PHYSICS_PUZZLE_GOAL_WIDTH / 2,
		y = PHYSICS_PUZZLE_GOAL_TOP,
		w = PHYSICS_PUZZLE_GOAL_WIDTH,
		h = PHYSICS_PUZZLE_GOAL_HEIGHT,
	}
	world.released = false
	world.won = false
	world.missed = false
	world.elapsed = 0

	crate_top := PHYSICS_PUZZLE_CRATE_START + PHYSICS_PUZZLE_CRATE_ANCHOR
	world.rope = engine.physics_soft_add_rope(
		&world.solver,
		world.anchor,
		crate_top,
		PHYSICS_PUZZLE_ROPE_SEGMENTS,
		.Pinned,
	)
	world.crate = engine.physics_rigid_add_polygon(
		&world.solver,
		PHYSICS_PUZZLE_CRATE_START,
		_physics_puzzle_crate_points[:],
		PHYSICS_PUZZLE_CRATE_MASS,
		.Dynamic,
		0.6,
	)
	if crate_body, found := engine.physics_rigid_get(&world.solver, world.crate); found {
		crate_body.linear_damping = 3.0
		crate_body.angular_damping = 3.0
	}
	joint, ok := engine.physics_joint_add_soft_rigid(
		&world.solver,
		world.rope,
		PHYSICS_PUZZLE_ROPE_SEGMENTS,
		world.crate,
		PHYSICS_PUZZLE_CRATE_ANCHOR,
	)
	if ok {
		world.joint = joint
	} else {
		world.joint = engine.SOFT_RIGID_JOINT_HANDLE_NONE
	}

	_ = engine.physics_rigid_add_chain(
		&world.solver,
		[]engine.Vec2{{world.goal.x, world.goal.y}, {world.goal.x + world.goal.w, world.goal.y}},
	)
	_ = engine.physics_rigid_add_chain(
		&world.solver,
		[]engine.Vec2 {
			{-PHYSICS_PUZZLE_WORLD_HALF_WIDTH, PHYSICS_PUZZLE_FLOOR_Y},
			{PHYSICS_PUZZLE_WORLD_HALF_WIDTH, PHYSICS_PUZZLE_FLOOR_Y},
		},
	)
}

// physics_puzzle_world_step advances the solver by one fixed step. It checks
// the win and miss state after the step.
physics_puzzle_world_step :: proc(world: ^Physics_Puzzle_World, fixed_delta_time: f32) {
	engine.physics_world_step(&world.solver, fixed_delta_time)
	world.elapsed += fixed_delta_time
	physics_puzzle_world_check_result(world)
}

// physics_puzzle_world_move_anchor slides the crane by delta_x pixels. It
// returns false when the crane is released or already at a rail end.
physics_puzzle_world_move_anchor :: proc(world: ^Physics_Puzzle_World, delta_x: f32) -> bool {
	if world.released || world.won {
		return false
	}
	next_x := clamp(
		world.anchor.x + delta_x,
		f32(PHYSICS_PUZZLE_ANCHOR_MIN_X),
		f32(PHYSICS_PUZZLE_ANCHOR_MAX_X),
	)
	moved := next_x - world.anchor.x
	if moved == 0 {
		return false
	}
	world.anchor.x = next_x
	// The rope top is pinned. Translate the whole rope, so the pin keeps its
	// place and the free end carries the crate with it.
	_ = engine.physics_soft_translate(&world.solver, world.rope, {moved, 0})
	return true
}

// physics_puzzle_world_release removes the rope joint and drops the crate. It
// returns false when the crate is already released or won.
physics_puzzle_world_release :: proc(world: ^Physics_Puzzle_World) -> bool {
	if world.released || world.won {
		return false
	}
	if world.joint.index >= 0 {
		_ = engine.physics_joint_remove_soft_rigid(&world.solver, world.joint)
		world.joint = engine.SOFT_RIGID_JOINT_HANDLE_NONE
	}
	world.released = true
	world.attempts += 1
	_ = engine.physics_rigid_wake(&world.solver, world.crate)
	return true
}

// physics_puzzle_world_crate_position returns the crate center. It returns the
// start point for a stale handle.
physics_puzzle_world_crate_position :: proc(world: ^Physics_Puzzle_World) -> engine.Vec2 {
	body, found := engine.physics_rigid_get(&world.solver, world.crate)
	if !found {
		return PHYSICS_PUZZLE_CRATE_START
	}
	return body.position
}

// physics_puzzle_world_crate_points fills buffer with the crate corners in
// world space and returns the used slice.
physics_puzzle_world_crate_points :: proc(
	world: ^Physics_Puzzle_World,
	buffer: ^[4]engine.Vec2,
) -> []engine.Vec2 {
	body, found := engine.physics_rigid_get(&world.solver, world.crate)
	if !found {
		return buffer[:0]
	}
	for point, index in _physics_puzzle_crate_points {
		buffer[index] = engine.physics_rigid_world_point(body^, point)
	}
	return buffer[:]
}

// physics_puzzle_world_check_result sets won or missed from the crate pose.
@(private)
physics_puzzle_world_check_result :: proc(world: ^Physics_Puzzle_World) {
	if !world.released || world.won || world.missed {
		return
	}
	body, found := engine.physics_rigid_get(&world.solver, world.crate)
	if !found {
		return
	}
	bottom := body.position.y + PHYSICS_PUZZLE_CRATE_HALF
	inside_x :=
		body.position.x > world.goal.x + PHYSICS_PUZZLE_GOAL_MARGIN &&
		body.position.x < world.goal.x + world.goal.w - PHYSICS_PUZZLE_GOAL_MARGIN
	on_pad := abs(bottom - world.goal.y) <= 8
	if inside_x && on_pad && abs(body.velocity.y) <= PHYSICS_PUZZLE_LANDING_SPEED {
		world.won = true
		return
	}
	if bottom > world.goal.y + 20 {
		world.missed = true
	}
}
