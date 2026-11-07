package engine

import "core:testing"

@(test)
rigid_circle_settles_on_chain :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	chain := rigid_body_add_chain(&world, []Vec2{{-100, 100}, {100, 100}})
	circle := rigid_body_add_circle(&world, {0, 40}, 10, 1, .Dynamic, 1)

	for _ in 0 ..< 120 {
		rigid_world_step(&world, 1.0 / 60.0)
	}

	body, found := rigid_body_get(&world, circle)
	testing.expect(t, found)
	testing.expect(t, chain.index >= 0)
	if !found {
		return
	}
	testing.expectf(t, abs(body.position.y - 90) < 2, "circle rest y: %v", body.position.y)
	testing.expectf(t, abs(body.velocity.y) < 2, "circle rest velocity: %v", body.velocity.y)
	testing.expect(t, len(world.contacts) > 0)
}

@(test)
rigid_polygon_rests_on_chain :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	_ = rigid_body_add_chain(&world, []Vec2{{-100, 100}, {100, 100}})
	points := []Vec2{{-10, -10}, {10, -10}, {10, 10}, {-10, 10}}
	box := rigid_body_add_polygon(&world, {0, 70}, points, 1, .Dynamic, 0.8)

	for _ in 0 ..< 180 {
		rigid_world_step(&world, 1.0 / 60.0)
	}

	body, found := rigid_body_get(&world, box)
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
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	points := []Vec2{{-20, -10}, {20, -10}, {20, 10}, {-20, 10}}
	chassis := rigid_body_add_polygon(&world, {0, 0}, points, 2, .Dynamic, 0.5)
	wheel := rigid_body_add_circle(&world, {30, 0}, 8, 0.5, .Dynamic, 1)
	testing.expect(t, rigid_joint_add_revolute(&world, chassis, wheel, {30, 0}))

	for _ in 0 ..< 120 {
		rigid_world_step(&world, 1.0 / 60.0)
	}

	testing.expect_value(t, len(world.joints), 1)
	joint := world.joints[0]
	a, found_a := rigid_body_get(&world, joint.body_a)
	b, found_b := rigid_body_get(&world, joint.body_b)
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
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	_ = rigid_body_add_chain(&world, []Vec2{{-200, 100}, {200, 100}})
	wheel := rigid_body_add_circle(&world, {0, 89}, 10, 1, .Dynamic, 1)
	body, found := rigid_body_get(&world, wheel)
	testing.expect(t, found)
	if !found {
		return
	}
	body.angular_velocity = 6

	for _ in 0 ..< 60 {
		rigid_world_step(&world, 1.0 / 60.0)
	}

	testing.expectf(t, body.position.x > 5, "wheel moved x: %v", body.position.x)
	testing.expectf(t, abs(body.position.y - 90) < 2, "wheel stays on ground: %v", body.position.y)
	testing.expect(t, body.position.x == body.position.x, "wheel stays finite")
}

@(test)
rigid_polygon_inertia_is_positive :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)

	points := []Vec2{{-10, -10}, {10, -10}, {10, 10}, {-10, 10}}
	handle := rigid_body_add_polygon(&world, {0, 0}, points, 2, .Dynamic, 0.5)
	body, found := rigid_body_get(&world, handle)
	testing.expect(t, found)
	if !found {
		return
	}
	testing.expect(t, body.inertia > 0)
	testing.expect(t, body.inertia == body.inertia)
}

@(test)
rigid_joint_allows_rotation :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)

	points := []Vec2{{-20, -10}, {20, -10}, {20, 10}, {-20, 10}}
	chassis := rigid_body_add_polygon(&world, {0, 0}, points, 2, .Dynamic, 0.5)
	wheel := rigid_body_add_circle(&world, {30, 0}, 8, 0.5, .Dynamic, 1)
	_ = rigid_joint_add_revolute(&world, chassis, wheel, {30, 0})
	body, _ := rigid_body_get(&world, chassis)
	body.angular_velocity = 2

	for _ in 0 ..< 60 {
		rigid_world_step(&world, 1.0 / 60.0)
	}
	testing.expectf(t, abs(body.rotation) > 0.1, "joint must allow rotation: %v", body.rotation)
	testing.expectf(
		t,
		abs(body.angular_velocity) > 0.1,
		"spin survives: %v",
		body.angular_velocity,
	)
}
