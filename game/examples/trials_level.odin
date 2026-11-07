package game

import "../../engine"
import "base:runtime"
import "core:math"

// Trials slice constants. Sizes are world pixels and the timer is seconds.
TRIALS_FINISH_X :: 1180
TRIALS_SPAWN :: engine.Vec2{120, 560}
TRIALS_WHEEL_RADIUS :: 16
TRIALS_CHASSIS_MASS :: 2.2
TRIALS_WHEEL_MASS :: 0.45
TRIALS_MOTOR_TORQUE :: 4600
TRIALS_MOTOR_REACTION :: 0.45
TRIALS_BRAKE_TORQUE :: 4200
TRIALS_BRAKE_REACTION :: 0.4
TRIALS_LEAN_ANGLE :: 0.35
TRIALS_LEAN_STIFFNESS :: 140000
TRIALS_LEAN_DAMPING :: 12000
TRIALS_MAX_WHEEL_SPEED :: 48

// TRIALS_CHASSIS is the triangle frame. The two lower vertices are the wheel
// axles. The points are local and centered near the center of mass.
TRIALS_CHASSIS := [?]engine.Vec2{{-32, 8}, {0, -22}, {32, 8}}
TRIALS_REAR_MOUNT :: engine.Vec2{-12, -6}
TRIALS_FRONT_MOUNT :: engine.Vec2{14, -14}
TRIALS_REAR_AXIS :: engine.Vec2{-20, 14}
TRIALS_FRONT_AXIS :: engine.Vec2{18, 22}
TRIALS_REAR_REST :: 30
TRIALS_FRONT_REST :: 32
TRIALS_SPRING_STIFFNESS :: 80
TRIALS_SPRING_DAMPING :: 8
TRIALS_TRAVEL_MIN :: 10
TRIALS_TRAVEL_MAX :: 38

// TRIALS_TERRAIN is the smooth course surface. The last point is the end of the
// course and every point is a vertex of the drawn and collided chain.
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

// Trials_World owns the rigid world and the bike handles. It has no input or
// drawing dependency, so a headless test can settle, drive, reset, and measure
// the bike.
Trials_World :: struct {
	world:         engine.Physics_World,
	chassis:       engine.Rigid_Body_Handle,
	rear_wheel:    engine.Rigid_Body_Handle,
	front_wheel:   engine.Rigid_Body_Handle,
	rear_joint:    int,
	front_joint:   int,
	alloc:         runtime.Allocator,
	timer:         f32,
	finished:      bool,
	contact_count: int,
}

// trials_world_init creates the rigid world.
trials_world_init :: proc(world: ^Trials_World, allocator: runtime.Allocator) {
	world.alloc = allocator
	trials_world_reset(world)
}

// trials_world_reset rebuilds the terrain, chassis, wheels, and joints.
trials_world_reset :: proc(world: ^Trials_World) {
	if world.world.allocator.procedure != nil {
		engine.physics_world_destroy(&world.world)
	}
	engine.physics_world_init(&world.world, world.alloc)
	world.world.gravity = {0, 9.81 * 32}

	_ = engine.physics_rigid_add_chain(&world.world, TRIALS_TERRAIN[:])
	world.chassis = engine.physics_rigid_add_polygon(
		&world.world,
		TRIALS_SPAWN,
		TRIALS_CHASSIS[:],
		TRIALS_CHASSIS_MASS,
		.Dynamic,
		0.4,
	)
	rear_axis := engine.vec_normalize(TRIALS_REAR_AXIS)
	front_axis := engine.vec_normalize(TRIALS_FRONT_AXIS)
	rear_mount := TRIALS_SPAWN + TRIALS_REAR_MOUNT
	front_mount := TRIALS_SPAWN + TRIALS_FRONT_MOUNT
	rear_position := rear_mount + rear_axis * TRIALS_REAR_REST
	front_position := front_mount + front_axis * TRIALS_FRONT_REST
	world.rear_wheel = engine.physics_rigid_add_circle(
		&world.world,
		rear_position,
		TRIALS_WHEEL_RADIUS,
		TRIALS_WHEEL_MASS,
		.Dynamic,
		1.0,
	)
	world.front_wheel = engine.physics_rigid_add_circle(
		&world.world,
		front_position,
		TRIALS_WHEEL_RADIUS,
		TRIALS_WHEEL_MASS,
		.Dynamic,
		1.0,
	)
	world.rear_joint = len(world.world.rigid_joints)
	_ = engine.physics_joint_add_slider(
		&world.world,
		world.chassis,
		world.rear_wheel,
		rear_mount,
		rear_position,
		rear_axis,
		TRIALS_REAR_REST,
		TRIALS_SPRING_STIFFNESS,
		TRIALS_SPRING_DAMPING,
		TRIALS_TRAVEL_MIN,
		TRIALS_TRAVEL_MAX,
	)
	world.front_joint = len(world.world.rigid_joints)
	_ = engine.physics_joint_add_slider(
		&world.world,
		world.chassis,
		world.front_wheel,
		front_mount,
		front_position,
		front_axis,
		TRIALS_FRONT_REST,
		TRIALS_SPRING_STIFFNESS,
		TRIALS_SPRING_DAMPING,
		TRIALS_TRAVEL_MIN,
		TRIALS_TRAVEL_MAX,
	)

	if body, found := engine.physics_rigid_get(&world.world, world.chassis); found {
		body.linear_damping = 0.05
		body.angular_damping = 0.35
		body.restitution = 0.05
	}
	if body, found := engine.physics_rigid_get(&world.world, world.rear_wheel); found {
		body.angular_damping = 0.12
	}
	if body, found := engine.physics_rigid_get(&world.world, world.front_wheel); found {
		body.angular_damping = 0.12
	}

	world.timer = 0
	world.finished = false
	world.contact_count = 0
}

// trials_world_destroy frees the rigid world.
trials_world_destroy :: proc(world: ^Trials_World) {
	if world.world.allocator.procedure != nil {
		engine.physics_world_destroy(&world.world)
	}
	world^ = {}
}

// trials_world_step advances one fixed step. throttle and lean are -1, 0, or 1.
trials_world_step :: proc(world: ^Trials_World, fixed_delta_time: f32, throttle: f32, lean: f32) {
	if world.finished {
		return
	}
	chassis, chassis_found := engine.physics_rigid_get(&world.world, world.chassis)
	rear, rear_found := engine.physics_rigid_get(&world.world, world.rear_wheel)
	if !chassis_found || !rear_found {
		return
	}

	if throttle > 0 {
		engine.physics_rigid_apply_torque(rear, TRIALS_MOTOR_TORQUE * throttle, fixed_delta_time)
		rear.angular_velocity = clamp(
			rear.angular_velocity,
			-TRIALS_MAX_WHEEL_SPEED,
			TRIALS_MAX_WHEEL_SPEED,
		)
		engine.physics_rigid_apply_torque(
			chassis,
			-TRIALS_MOTOR_TORQUE * TRIALS_MOTOR_REACTION * throttle,
			fixed_delta_time,
		)
	} else if throttle < 0 {
		brake_impulse := trials_brake_body(&world.world, world.rear_wheel, fixed_delta_time)
		_ = trials_brake_body(&world.world, world.front_wheel, fixed_delta_time)
		engine.physics_rigid_apply_angular_impulse(chassis, -brake_impulse * TRIALS_BRAKE_REACTION)
	}

	if lean != 0 {
		// Aim for the terrain pitch plus a bounded lean angle. A constant torque
		// would keep rotating and loop the bike out.
		target_pitch := trials_level_slope(chassis.position.x) + lean * TRIALS_LEAN_ANGLE
		error := target_pitch - chassis.rotation
		for error > math.PI {
			error -= 2 * math.PI
		}
		for error < -math.PI {
			error += 2 * math.PI
		}
		error = clamp(error, -0.8, 0.8)
		torque := error * TRIALS_LEAN_STIFFNESS - chassis.angular_velocity * TRIALS_LEAN_DAMPING
		torque = clamp(torque, -50000, 50000)
		engine.physics_rigid_apply_torque(chassis, torque, fixed_delta_time)
	}

	engine.physics_world_step(&world.world, fixed_delta_time)
	world.contact_count = len(world.world.rigid_contacts)
	world.timer += fixed_delta_time
	if chassis.position.x >= TRIALS_FINISH_X {
		world.finished = true
	}
}

// trials_brake_body applies a brake torque against the wheel spin. It returns
// the angular impulse so the caller can add the reaction to the chassis.
@(private)
trials_brake_body :: proc(
	world: ^engine.Physics_World,
	handle: engine.Rigid_Body_Handle,
	delta_time: f32,
) -> f32 {
	body, found := engine.physics_rigid_get(world, handle)
	if !found {
		return 0
	}
	maximum := TRIALS_BRAKE_TORQUE * delta_time
	impulse := clamp(-body.angular_velocity * body.inertia, -maximum, maximum)
	engine.physics_rigid_apply_angular_impulse(body, impulse)
	return impulse
}

// trials_world_center returns the chassis center.
trials_world_center :: proc(world: ^Trials_World) -> engine.Vec2 {
	body, found := engine.physics_rigid_get(&world.world, world.chassis)
	if !found {
		return TRIALS_SPAWN
	}
	return body.position
}

// trials_world_rotation returns the chassis rotation in radians.
trials_world_rotation :: proc(world: ^Trials_World) -> f32 {
	body, found := engine.physics_rigid_get(&world.world, world.chassis)
	if !found {
		return 0
	}
	return body.rotation
}

// trials_world_speed returns the forward speed in pixels per second.
trials_world_speed :: proc(world: ^Trials_World) -> f32 {
	body, found := engine.physics_rigid_get(&world.world, world.chassis)
	if !found {
		return 0
	}
	return body.velocity.x
}

// trials_world_rear_travel returns the rear suspension offset.
trials_world_rear_travel :: proc(world: ^Trials_World) -> f32 {
	if world.rear_joint < 0 || world.rear_joint >= len(world.world.rigid_joints) {
		return 0
	}
	return world.world.rigid_joints[world.rear_joint].offset
}

// trials_world_front_travel returns the front suspension offset.
trials_world_front_travel :: proc(world: ^Trials_World) -> f32 {
	if world.front_joint < 0 || world.front_joint >= len(world.world.rigid_joints) {
		return 0
	}
	return world.world.rigid_joints[world.front_joint].offset
}

// trials_world_contacts returns the contact count of the last step.
trials_world_contacts :: proc(world: ^Trials_World) -> int {
	return world.contact_count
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
