#+build !js
package engine

import "core:testing"

@(test)
rigid_circle_settles_on_chain :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	chain := physics_rigid_add_chain(&world, []Vec2{{-100, 100}, {100, 100}})
	circle := physics_rigid_add_circle(&world, {0, 40}, 10, 1, .Dynamic, 1)

	contacts_seen := false
	for _ in 0 ..< 120 {
		physics_world_step(&world, 1.0 / 60.0)
		if len(world.rigid_contacts) > 0 {
			contacts_seen = true
		}
	}

	body, found := physics_rigid_get(&world, circle)
	testing.expect(t, found)
	testing.expect(t, chain.index >= 0)
	if !found {
		return
	}
	testing.expectf(t, abs(body.position.y - 90) < 2, "circle rest y: %v", body.position.y)
	testing.expectf(t, abs(body.velocity.y) < 2, "circle rest velocity: %v", body.velocity.y)
	testing.expect(t, contacts_seen, "the circle touched the chain")
}

@(test)
rigid_polygon_rests_on_chain :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	_ = physics_rigid_add_chain(&world, []Vec2{{-100, 100}, {100, 100}})
	points := []Vec2{{-10, -10}, {10, -10}, {10, 10}, {-10, 10}}
	box := physics_rigid_add_polygon(&world, {0, 70}, points, 1, .Dynamic, 0.8)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expectf(t, abs(body.position.y - 90) < 3, "box rest y: %v", body.position.y)
	testing.expect(t, body.position.y == body.position.y, "box stays finite")
	testing.expectf(t, abs(body.angular_velocity) < 2, "box spin: %v", body.angular_velocity)
}

@(test)
rigid_revolute_joint_holds :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	points := []Vec2{{-20, -10}, {20, -10}, {20, 10}, {-20, 10}}
	chassis := physics_rigid_add_polygon(&world, {0, 0}, points, 2, .Dynamic, 0.5)
	wheel := physics_rigid_add_circle(&world, {30, 0}, 8, 0.5, .Dynamic, 1)
	testing.expect(t, physics_joint_add_revolute(&world, chassis, wheel, {30, 0}))

	for _ in 0 ..< 120 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	testing.expect_value(t, len(world.rigid_joints), 1)
	joint := world.rigid_joints[0]
	a, found_a := physics_rigid_get(&world, joint.body_a)
	b, found_b := physics_rigid_get(&world, joint.body_b)
	testing.expect(t, found_a && found_b)
	if !found_a || !found_b {
		return
	}
	anchor_a := a.position + vec_rotate(joint.local_anchor_a, a.rotation)
	anchor_b := b.position + vec_rotate(joint.local_anchor_b, b.rotation)
	testing.expectf(
		t,
		vec_distance(anchor_a, anchor_b) < 2,
		"joint drift: %v",
		vec_distance(anchor_a, anchor_b),
	)
}

@(test)
rigid_wheel_rolls_on_chain :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	_ = physics_rigid_add_chain(&world, []Vec2{{-200, 100}, {200, 100}})
	wheel := physics_rigid_add_circle(&world, {0, 89}, 10, 1, .Dynamic, 1)
	body, found := physics_rigid_get(&world, wheel)
	testing.expect(t, found)
	if !found {
		return
	}
	body.angular_velocity = 6

	for _ in 0 ..< 60 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	testing.expectf(t, body.position.x > 5, "wheel moved x: %v", body.position.x)
	testing.expectf(t, abs(body.position.y - 90) < 2, "wheel stays on ground: %v", body.position.y)
	testing.expect(t, !body.sleeping, "a rolling wheel stays awake")
	testing.expect(t, body.position.x == body.position.x, "wheel stays finite")
}

@(test)
rigid_polygon_inertia_is_positive :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)

	points := []Vec2{{-10, -10}, {10, -10}, {10, 10}, {-10, 10}}
	handle := physics_rigid_add_polygon(&world, {0, 0}, points, 2, .Dynamic, 0.5)
	body, found := physics_rigid_get(&world, handle)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expect(t, body.inertia > 0)
	testing.expect(t, body.inertia == body.inertia)
}

@(test)
rigid_joint_allows_rotation :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)

	points := []Vec2{{-20, -10}, {20, -10}, {20, 10}, {-20, 10}}
	chassis := physics_rigid_add_polygon(&world, {0, 0}, points, 2, .Dynamic, 0.5)
	wheel := physics_rigid_add_circle(&world, {30, 0}, 8, 0.5, .Dynamic, 1)
	_ = physics_joint_add_revolute(&world, chassis, wheel, {30, 0})
	body, _ := physics_rigid_get(&world, chassis)
	body.angular_velocity = 2

	for _ in 0 ..< 60 {
		physics_world_step(&world, 1.0 / 60.0)
	}
	testing.expectf(t, abs(body.rotation) > 0.1, "joint must allow rotation: %v", body.rotation)
	testing.expectf(
		t,
		abs(body.angular_velocity) > 0.1,
		"spin survives: %v",
		body.angular_velocity,
	)
}

@(test)
rigid_box_stack_settles :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	ground_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	_ = physics_rigid_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 0.8)
	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	bottom := physics_rigid_add_polygon(&world, {0, 50}, box_points, 1, .Dynamic, 0.8)
	top := physics_rigid_add_polygon(&world, {0, 0}, box_points, 1, .Dynamic, 0.8)

	stack_contacts_seen := false
	for _ in 0 ..< 300 {
		physics_world_step(&world, 1.0 / 60.0)
		if len(world.rigid_contacts) >= 3 {
			stack_contacts_seen = true
		}
	}

	bottom_body, bottom_found := physics_rigid_get(&world, bottom)
	top_body, top_found := physics_rigid_get(&world, top)
	testing.expect(t, bottom_found && top_found)
	if !bottom_found || !top_found {
		return
	}
	testing.expectf(
		t,
		abs(bottom_body.position.y - 60) < 3,
		"bottom box y: %v",
		bottom_body.position.y,
	)
	testing.expectf(t, abs(top_body.position.y - 20) < 4, "top box y: %v", top_body.position.y)
	testing.expectf(t, abs(top_body.rotation) < 0.12, "top box tip: %v", top_body.rotation)
	testing.expect(t, stack_contacts_seen, "a stack needs two-point contacts")
	testing.expect(t, top_body.position.y == top_body.position.y, "stack stays finite")
}

@(test)
rigid_box_rests_on_slope_with_friction :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	slope_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	slope := physics_rigid_add_polygon(&world, {0, 100}, slope_points, 1, .Static, 0.9)
	if body, found := physics_rigid_get(&world, slope); found {
		body.rotation = -0.1
	}
	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	box := physics_rigid_add_polygon(&world, {0, 30}, box_points, 1, .Dynamic, 0.9)

	for _ in 0 ..< 240 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expectf(t, body.position.y < 80, "box rests on the slope: %v", body.position.y)
	testing.expectf(t, body.position.y > 30, "box does not fall through: %v", body.position.y)
	testing.expectf(t, abs(body.velocity.x) < 8, "friction holds the box: %v", body.velocity.x)
	testing.expect(t, body.position.y == body.position.y, "slope stays finite")
}

@(test)
rigid_cloth_rests_on_box :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	cloth := physics_soft_add_cloth(&world, {-35, -70}, 5, 4, 14, .Free)
	box_points := []Vec2{{-60, -30}, {60, -30}, {60, 30}, {-60, 30}}
	_ = physics_rigid_add_polygon(&world, {0, 20}, box_points, 1, .Static, 0.5)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_soft_get(&world, cloth)
	testing.expect(t, found)
	if !found {
		return
	}
	box_top: f32 = -10
	for index in body.particle_start ..< body.particle_start + body.particle_count {
		particle := world.particles[index]
		testing.expect(t, particle.position.x == particle.position.x, "cloth stays finite")
		testing.expectf(
			t,
			particle.position.y <= box_top + 1,
			"cloth particle rests above the box: %v",
			particle.position.y,
		)
	}
}

@(test)
rigid_slider_spring_holds_the_wheel :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	bracket_points := []Vec2{{-20, -10}, {20, -10}, {20, 10}, {-20, 10}}
	bracket := physics_rigid_add_polygon(&world, {0, 0}, bracket_points, 1, .Static, 0.5)
	wheel := physics_rigid_add_circle(&world, {3, 30}, 8, 0.5, .Dynamic, 1)
	testing.expect(
		t,
		physics_joint_add_slider(
			&world,
			bracket,
			wheel,
			{0, 0},
			{3, 30},
			{0, 1},
			30,
			100,
			10,
			10,
			50,
		),
	)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_rigid_get(&world, wheel)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expectf(
		t,
		abs(body.position.x) < 0.5,
		"slider keeps the wheel on the line: %v",
		body.position.x,
	)
	testing.expectf(
		t,
		body.position.y > 20 && body.position.y < 40,
		"spring travel: %v",
		body.position.y,
	)
	testing.expectf(
		t,
		abs(world.rigid_joints[0].offset - body.position.y) < 0.5,
		"offset matches travel",
	)
	testing.expect(t, body.position.y == body.position.y, "slider stays finite")
}

@(test)
rigid_six_box_stack_settles :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	ground_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	_ = physics_rigid_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 0.8)

	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	boxes: [6]Rigid_Body_Handle
	for index in 0 ..< 6 {
		boxes[index] = physics_rigid_add_polygon(
			&world,
			{0, 50 - f32(index) * 40},
			box_points,
			1,
			.Dynamic,
			0.8,
		)
	}

	for _ in 0 ..< 600 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	for handle, index in boxes {
		body, found := physics_rigid_get(&world, handle)
		testing.expect(t, found)
		if !found {
			continue
		}
		expected := 60 - f32(index) * 40
		testing.expectf(
			t,
			abs(body.position.y - expected) < 6,
			"box %d y: %v expected %v",
			index,
			body.position.y,
			expected,
		)
		testing.expectf(t, abs(body.rotation) < 0.3, "box %d tip: %v", index, body.rotation)
		testing.expect(t, body.position.y == body.position.y, "stack stays finite")
	}
}

@(test)
rigid_cloth_pushes_a_dynamic_box :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	// No gravity, so any motion comes from the cloth coupling. The cloth is
	// given a downward velocity instead.
	world.gravity = {}

	cloth := physics_soft_add_cloth(&world, {-35, -90}, 5, 4, 14, .Free)
	physics_soft_set_velocity(&world, cloth, {0, 300})
	box_points := []Vec2{{-60, -30}, {60, -30}, {60, 30}, {-60, 30}}
	box := physics_rigid_add_polygon(&world, {0, 20}, box_points, 5, .Dynamic, 0.5)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
		body, _ := physics_rigid_get(&world, box)
		if body.position.y > 20.5 {
			break
		}
	}

	body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	_, cloth_found := physics_soft_get(&world, cloth)
	testing.expect(t, cloth_found)
	if !found {
		return
	}
	testing.expectf(t, body.position.y > 20.5, "cloth pushes the box down: %v", body.position.y)
	testing.expect(t, body.position.y < 200, "box stays bounded")
	testing.expect(t, body.position.y == body.position.y, "box stays finite")
}

@(test)
rigid_circle_bounces_with_restitution :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	ground_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	_ = physics_rigid_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 1.2)
	circle := physics_rigid_add_circle(&world, {0, 40}, 10, 1, .Dynamic, 1, 1)

	bounced := false
	for _ in 0 ..< 240 {
		physics_world_step(&world, 1.0 / 60.0)
		body, found := physics_rigid_get(&world, circle)
		if found && body.velocity.y < -50 {
			bounced = true
			break
		}
	}
	testing.expect(t, bounced, "circle leaves the ground after impact")
}

@(test)
rigid_stack_sleeps_and_wakes_on_impulse :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	ground_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	_ = physics_rigid_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 0.8)
	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	bottom := physics_rigid_add_polygon(&world, {0, 50}, box_points, 1, .Dynamic, 0.8)
	top := physics_rigid_add_polygon(&world, {0, 0}, box_points, 1, .Dynamic, 0.8)

	for _ in 0 ..< 240 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	bottom_body, bottom_found := physics_rigid_get(&world, bottom)
	top_body, top_found := physics_rigid_get(&world, top)
	testing.expect(t, bottom_found && top_found)
	if !bottom_found || !top_found {
		return
	}
	testing.expect(t, bottom_body.sleeping, "bottom box sleeps")
	testing.expect(t, top_body.sleeping, "top box sleeps")
	testing.expect(t, bottom_body.velocity == Vec2{}, "sleeping body has no velocity")

	physics_rigid_apply_impulse(top_body, {30, 0}, top_body.position)
	testing.expect(t, !top_body.sleeping, "an impulse wakes the body")
}

@(test)
rigid_sleeping_box_wakes_on_contact :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	ground_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	_ = physics_rigid_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 0.8)
	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	box := physics_rigid_add_polygon(&world, {0, 60}, box_points, 1, .Dynamic, 0.8)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}
	box_body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expect(t, box_body.sleeping, "the box settles and sleeps")

	_ = physics_rigid_add_circle(&world, {0, -80}, 10, 1, .Dynamic, 0.5)
	for _ in 0 ..< 120 {
		physics_world_step(&world, 1.0 / 60.0)
		if !box_body.sleeping {
			break
		}
	}
	testing.expect(t, !box_body.sleeping, "a contacting body wakes the box")
}

@(test)
rigid_joint_wakes_a_sleeping_partner :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}

	points := []Vec2{{-20, -10}, {20, -10}, {20, 10}, {-20, 10}}
	chassis := physics_rigid_add_polygon(&world, {0, 0}, points, 2, .Dynamic, 0.5)
	wheel := physics_rigid_add_circle(&world, {30, 0}, 8, 0.5, .Dynamic, 1)
	_ = physics_joint_add_revolute(&world, chassis, wheel, {30, 0})

	for _ in 0 ..< 120 {
		physics_world_step(&world, 1.0 / 60.0)
	}
	chassis_body, chassis_found := physics_rigid_get(&world, chassis)
	wheel_body, wheel_found := physics_rigid_get(&world, wheel)
	testing.expect(t, chassis_found && wheel_found)
	if !chassis_found || !wheel_found {
		return
	}
	testing.expect(t, chassis_body.sleeping && wheel_body.sleeping, "the pair sleeps")

	physics_rigid_apply_impulse(chassis_body, {100, 0}, chassis_body.position)
	physics_world_step(&world, 1.0 / 60.0)

	testing.expect(t, !chassis_body.sleeping, "the impulse wakes the chassis")
	testing.expect(t, !wheel_body.sleeping, "the joint wakes the wheel")
}

@(test)
rigid_fast_circle_does_not_tunnel :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}

	wall_points := []Vec2{{-4, -100}, {4, -100}, {4, 100}, {-4, 100}}
	_ = physics_rigid_add_polygon(&world, {200, 0}, wall_points, 1, .Static, 0.5)
	circle := physics_rigid_add_circle(&world, {-100, 0}, 5, 1, .Dynamic, 0.5)
	body, found := physics_rigid_get(&world, circle)
	testing.expect(t, found)
	if !found {
		return
	}
	body.velocity = {6000, 0}

	for _ in 0 ..< 10 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	testing.expectf(t, body.position.x > 0, "circle travels toward the wall: %v", body.position.x)
	testing.expectf(t, body.position.x < 215, "circle stays before the wall: %v", body.position.x)
	testing.expect(t, body.position.x == body.position.x, "circle stays finite")
}

@(test)
rigid_large_static_holds_a_box :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	ground_points := []Vec2{{-600, -20}, {600, -20}, {600, 20}, {-600, 20}}
	_ = physics_rigid_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 0.8)
	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	box := physics_rigid_add_polygon(&world, {0, 50}, box_points, 1, .Dynamic, 0.8)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expectf(t, abs(body.position.y - 60) < 3, "box rest y: %v", body.position.y)
	testing.expect(t, body.position.y == body.position.y, "box stays finite")
}

@(test)
rigid_many_large_statics_hold_boxes :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	platform_points := []Vec2{{-300, -20}, {300, -20}, {300, 20}, {-300, 20}}
	box_points := []Vec2{{-15, -15}, {15, -15}, {15, 15}, {-15, 15}}
	boxes: [8]Rigid_Body_Handle
	for index in 0 ..< 8 {
		x := -f32(7) * 400 + f32(index) * 800
		_ = physics_rigid_add_polygon(&world, {x, 100}, platform_points, 1, .Static, 0.8)
		boxes[index] = physics_rigid_add_polygon(&world, {x, 50}, box_points, 1, .Dynamic, 0.8)
	}

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	for handle, index in boxes {
		body, found := physics_rigid_get(&world, handle)
		testing.expect(t, found)
		if !found {
			continue
		}
		testing.expectf(
			t,
			abs(body.position.y - 65) < 3,
			"box %d rest y: %v",
			index,
			body.position.y,
		)
		testing.expect(t, body.position.y == body.position.y, "box stays finite")
	}
}

@(test)
rigid_extreme_speed_sweep_stops_at_wall :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}

	wall_points := []Vec2{{-4, -100}, {4, -100}, {4, 100}, {-4, 100}}
	_ = physics_rigid_add_polygon(&world, {200, 0}, wall_points, 1, .Static, 0.5)

	bullet := physics_rigid_add_circle(&world, {-100, 0}, 5, 1, .Dynamic, 0.5)
	miss := physics_rigid_add_circle(&world, {-100, 300}, 5, 1, .Dynamic, 0.5)
	bullet_body, bullet_found := physics_rigid_get(&world, bullet)
	miss_body, miss_found := physics_rigid_get(&world, miss)
	testing.expect(t, bullet_found && miss_found)
	if !bullet_found || !miss_found {
		return
	}
	bullet_body.velocity = {60000, 0}
	miss_body.velocity = {60000, 0}

	physics_world_step(&world, 1.0 / 60.0)

	testing.expectf(
		t,
		bullet_body.position.x > 100 && bullet_body.position.x < 215,
		"bullet stops at the wall: %v",
		bullet_body.position.x,
	)
	testing.expectf(t, miss_body.position.x > 500, "miss keeps moving: %v", miss_body.position.x)
	testing.expect(t, bullet_body.position.x == bullet_body.position.x, "bullet stays finite")
}

@(test)
rigid_extreme_speed_hits_a_moving_box :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}

	box_points := []Vec2{{-4, -50}, {4, -50}, {4, 50}, {-4, 50}}
	box := physics_rigid_add_polygon(&world, {200, 0}, box_points, 10, .Dynamic, 0.5)
	bullet := physics_rigid_add_circle(&world, {-100, 0}, 5, 1, .Dynamic, 0.5)
	box_body, box_found := physics_rigid_get(&world, box)
	bullet_body, bullet_found := physics_rigid_get(&world, bullet)
	testing.expect(t, box_found && bullet_found)
	if !box_found || !bullet_found {
		return
	}
	box_body.velocity = {-1000, 0}
	bullet_body.velocity = {60000, 0}

	physics_world_step(&world, 1.0 / 60.0)

	testing.expectf(
		t,
		bullet_body.position.x > 100 && bullet_body.position.x < box_body.position.x - 4,
		"bullet stays before the moving box: bullet %v box %v",
		bullet_body.position.x,
		box_body.position.x,
	)
	testing.expectf(
		t,
		abs(bullet_body.velocity.x) < 60000,
		"bullet slows on impact: %v",
		bullet_body.velocity.x,
	)
	testing.expect(t, box_body.position.x == box_body.position.x, "box stays finite")
	testing.expect(t, bullet_body.position.x == bullet_body.position.x, "bullet stays finite")
}

@(test)
rigid_box_stays_inside_closed_chain :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	loop_points := []Vec2{{-100, -100}, {100, -100}, {100, 100}, {-100, 100}}
	_ = physics_rigid_add_chain(&world, loop_points, topology = .Closed)
	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	box := physics_rigid_add_polygon(&world, {0, 0}, box_points, 1, .Dynamic, 0.8)

	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expectf(
		t,
		abs(body.position.y - 80) < 3,
		"box rests on the loop floor: %v",
		body.position.y,
	)
	testing.expectf(t, abs(body.position.x) < 5, "box stays inside the loop: %v", body.position.x)
	testing.expect(t, body.position.y < 100, "box does not fall through")
	testing.expect(t, body.position.y == body.position.y, "box stays finite")
}

@(test)
rigid_fast_box_does_not_tunnel :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}

	wall_points := []Vec2{{-4, -100}, {4, -100}, {4, 100}, {-4, 100}}
	_ = physics_rigid_add_polygon(&world, {200, 0}, wall_points, 1, .Static, 0.5)
	box_points := []Vec2{{-5, -5}, {5, -5}, {5, 5}, {-5, 5}}
	box := physics_rigid_add_polygon(&world, {-100, 0}, box_points, 1, .Dynamic, 0.5)
	body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	if !found {
		return
	}
	body.velocity = {60000, 0}

	physics_world_step(&world, 1.0 / 60.0)

	testing.expectf(
		t,
		body.position.x > 100 && body.position.x < 215,
		"fast box stops at the wall: %v",
		body.position.x,
	)
	testing.expect(t, body.position.x == body.position.x, "box stays finite")
}

@(test)
rigid_grazing_fast_box_passes :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {}

	wall_points := []Vec2{{-4, -100}, {4, -100}, {4, 100}, {-4, 100}}
	_ = physics_rigid_add_polygon(&world, {200, 0}, wall_points, 1, .Static, 0.5)
	box_points := []Vec2{{-5, -5}, {5, -5}, {5, 5}, {-5, 5}}
	box := physics_rigid_add_polygon(&world, {-100, 105.5}, box_points, 1, .Dynamic, 0.5)
	body, found := physics_rigid_get(&world, box)
	testing.expect(t, found)
	if !found {
		return
	}
	body.velocity = {60000, 0}

	physics_world_step(&world, 1.0 / 60.0)

	testing.expectf(t, body.position.x > 500, "grazing box passes: %v", body.position.x)
	testing.expect(t, body.position.x == body.position.x, "box stays finite")
}

@(test)
rigid_swept_polygon_misses_a_graze :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)

	wall_points := []Vec2{{-4, -100}, {4, -100}, {4, 100}, {-4, 100}}
	wall := physics_rigid_add_polygon(&world, {200, 0}, wall_points, 1, .Static, 0.5)
	box_points := []Vec2{{-5, -5}, {5, -5}, {5, 5}, {-5, 5}}
	box := physics_rigid_add_polygon(&world, {-100, 105.5}, box_points, 1, .Dynamic, 0.5)
	wall_body, wall_found := physics_rigid_get(&world, wall)
	box_body, box_found := physics_rigid_get(&world, box)
	testing.expect(t, wall_found && box_found)
	if !wall_found || !box_found {
		return
	}

	_, _, graze_hit := _swept_polygon_polygon(box_body, wall_body, {1000, 0})
	testing.expect(t, !graze_hit, "a graze above the wall misses")

	box_body.position.y = 0
	time, _, hit := _swept_polygon_polygon(box_body, wall_body, {1000, 0})
	testing.expect(t, hit, "a head-on path hits")
	testing.expect(t, time > 0 && time <= 1, "hit time is inside the step")
}

@(test)
soft_rigid_joint_holds_a_hanging_body :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	rope := physics_soft_add_rope(&world, {0, -100}, {0, -54}, 5, .Pinned)
	crate := physics_rigid_add_circle(&world, {0, -40}, 10, 1, .Dynamic, 0.5)
	joint, ok := physics_joint_add_soft_rigid(&world, rope, 5, crate, {0, -14})
	testing.expect(t, ok)
	testing.expect_value(t, joint.index, 0)

	for _ in 0 ..< 120 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_rigid_get(&world, crate)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expectf(t, abs(body.position.y + 40) < 4, "hanging y: %v", body.position.y)
	testing.expect(t, body.position.y == body.position.y, "body stays finite")

	particle, particle_found := physics_soft_particle_position(&world, rope, 5)
	testing.expect(t, particle_found)
	if !particle_found {
		return
	}
	anchor := physics_rigid_world_point(body^, {0, -14})
	testing.expectf(
		t,
		vec_distance(particle, anchor) < 1,
		"joint drift: %v",
		vec_distance(particle, anchor),
	)
}

@(test)
soft_rigid_joint_removal_releases_body :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	rope := physics_soft_add_rope(&world, {0, -100}, {0, -54}, 5, .Pinned)
	crate := physics_rigid_add_circle(&world, {0, -40}, 10, 1, .Dynamic, 0.5)
	joint, ok := physics_joint_add_soft_rigid(&world, rope, 5, crate, {0, -14})
	testing.expect(t, ok)
	for _ in 0 ..< 60 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	testing.expect(t, physics_joint_remove_soft_rigid(&world, joint))
	testing.expect(t, !physics_joint_remove_soft_rigid(&world, joint))
	testing.expect(t, physics_rigid_wake(&world, crate))

	for _ in 0 ..< 60 {
		physics_world_step(&world, 1.0 / 60.0)
	}

	body, found := physics_rigid_get(&world, crate)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expectf(t, body.position.y > 0, "released y: %v", body.position.y)
	testing.expect(t, body.position.y == body.position.y, "body stays finite")
}

@(test)
soft_rigid_joint_rejects_a_bad_particle :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)

	rope := physics_soft_add_rope(&world, {0, -100}, {0, -54}, 5, .Pinned)
	crate := physics_rigid_add_circle(&world, {0, -40}, 10, 1, .Dynamic, 0.5)
	_, ok := physics_joint_add_soft_rigid(&world, rope, 99, crate, {0, -14})
	testing.expect_value(t, ok, false)
	_, ok = physics_joint_add_soft_rigid(&world, SOFT_BODY_HANDLE_NONE, 0, crate, {0, -14})
	testing.expect_value(t, ok, false)
}

@(test)
soft_rigid_joint_wakes_a_sleeping_body :: proc(t: ^testing.T) {
	world: Physics_World
	physics_world_init(&world)
	defer physics_world_destroy(&world)
	world.gravity = {0, 300}

	rope := physics_soft_add_rope(&world, {0, -100}, {0, -54}, 5, .Pinned)
	crate := physics_rigid_add_circle(&world, {0, -40}, 10, 1, .Dynamic, 0.5)
	_, ok := physics_joint_add_soft_rigid(&world, rope, 5, crate, {0, -14})
	testing.expect(t, ok)
	body, found := physics_rigid_get(&world, crate)
	testing.expect(t, found)
	if !found {
		return
	}
	body.linear_damping = 3
	body.angular_damping = 3
	for _ in 0 ..< 180 {
		physics_world_step(&world, 1.0 / 60.0)
	}
	testing.expect(t, body.sleeping, "the crate sleeps at rest")

	// When the rope moves, the joint wakes the crate and carries it
	physics_soft_translate(&world, rope, {30, 0})
	physics_world_step(&world, 1.0 / 60.0)

	testing.expect(t, !body.sleeping, "the crate wakes with the rope")
	testing.expectf(t, body.position.x > 2, "the crate followed the rope: %v", body.position.x)
	testing.expect(t, body.position.x == body.position.x, "body stays finite")
}
