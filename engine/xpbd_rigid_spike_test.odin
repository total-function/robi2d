package engine

// This file is a spike, not engine API. It runs rigid bodies through an XPBD
// position solve to see whether one solver can replace sequential impulses.
// It reuses the Rigid_World storage, shapes, narrow phase, and joints, and
// replaces only the solver. Delete it or promote it after the spike review.

import "core:math"
import "core:testing"

// _SPIKE_SUBSTEPS is the XPBD substep count for the spike.
_SPIKE_SUBSTEPS :: 8
// _SPIKE_ITERATIONS is the constraint pass count per substep.
_SPIKE_ITERATIONS :: 4
// _SPIKE_SLOP is the contact overlap left uncorrected, in pixels.
_SPIKE_SLOP :: 0.05

// _XPBD_Rigid_Contact is one position contact for a substep.
_XPBD_Rigid_Contact :: struct {
	body_a:         Rigid_Body_Handle,
	body_b:         Rigid_Body_Handle,
	local_a:        Vec2,
	local_b:        Vec2,
	start_local_a:  Vec2,
	start_local_b:  Vec2,
	normal:         Vec2,
	penetration:    f32,
	friction:       f32,
	normal_lambda:  f32,
	tangent_lambda: f32,
}

// _XPBD_Rigid_Spike is the temporary solver state.
_XPBD_Rigid_Spike :: struct {
	contacts:          [dynamic]_XPBD_Rigid_Contact,
	previous_position: [dynamic]Vec2,
	previous_rotation: [dynamic]f32,
}

_xpbd_rigid_spike_init :: proc(spike: ^_XPBD_Rigid_Spike, allocator := context.allocator) {
	spike.contacts = make([dynamic]_XPBD_Rigid_Contact, 0, 32, allocator)
	spike.previous_position = make([dynamic]Vec2, 0, 8, allocator)
	spike.previous_rotation = make([dynamic]f32, 0, 8, allocator)
}

_xpbd_rigid_spike_destroy :: proc(spike: ^_XPBD_Rigid_Spike) {
	delete(spike.contacts)
	delete(spike.previous_position)
	delete(spike.previous_rotation)
	spike^ = {}
}

// _xpbd_rigid_spike_step advances one fixed step with substeps and position
// iterations. Contacts are rebuilt each substep, then solved as unilateral
// normal constraints plus Coulomb limited tangent constraints.
_xpbd_rigid_spike_step :: proc(
	world: ^Rigid_World,
	spike: ^_XPBD_Rigid_Spike,
	delta_time: f32,
	substeps := _SPIKE_SUBSTEPS,
	iterations := _SPIKE_ITERATIONS,
) {
	if !(delta_time > 0) || substeps <= 0 || iterations <= 0 {
		return
	}
	h := delta_time / f32(substeps)
	for _ in 0 ..< substeps {
		if len(spike.previous_position) < len(world.bodies) {
			resize(&spike.previous_position, len(world.bodies))
			resize(&spike.previous_rotation, len(world.bodies))
		}

		// Predict positions and remember the start for the velocity update.
		for &body, index in world.bodies {
			spike.previous_position[index] = body.position
			spike.previous_rotation[index] = body.rotation
			if body.kind == .Static {
				continue
			}
			body.velocity += world.gravity * h
			body.position += body.velocity * h
			body.rotation += body.angular_velocity * h
		}

		// Rebuild contacts against the predicted positions, then copy the
		// world contact data into local anchors for the position solve.
		clear(&world.contacts)
		_rigid_world_generate_contacts(world, h)
		clear(&spike.contacts)
		for contact in world.contacts {
			body_a, found_a := rigid_body_get(world, contact.body_a)
			body_b, found_b := rigid_body_get(world, contact.body_b)
			if !found_a || !found_b {
				continue
			}
			if body_a.kind != .Dynamic {
				continue
			}
			// The predicted anchors drive the normal constraint. The anchors
			// from the start of the substep drive friction, so the motion of
			// the substep becomes the tangent error.
			start_a := Rigid_Body {
				position = spike.previous_position[contact.body_a.index],
				rotation = spike.previous_rotation[contact.body_a.index],
			}
			start_b := Rigid_Body {
				position = spike.previous_position[contact.body_b.index],
				rotation = spike.previous_rotation[contact.body_b.index],
			}
			append(
				&spike.contacts,
				_XPBD_Rigid_Contact {
					body_a = contact.body_a,
					body_b = contact.body_b,
					local_a = rigid_body_local_point(body_a^, contact.point),
					local_b = rigid_body_local_point(body_b^, contact.point),
					start_local_a = rigid_body_local_point(start_a, contact.point),
					start_local_b = rigid_body_local_point(start_b, contact.point),
					normal = contact.normal,
					penetration = max(contact.penetration - _SPIKE_SLOP, 0),
					friction = math.sqrt_f32(contact.friction),
				},
			)
		}

		for _ in 0 ..< iterations {
			for &joint in world.joints {
				if joint.kind == .Revolute {
					_xpbd_rigid_solve_revolute(world, &joint)
				}
			}
			for &contact in spike.contacts {
				_xpbd_rigid_solve_contact(world, &contact)
			}
		}

		// Recover velocities from the position change.
		for &body, index in world.bodies {
			if body.kind == .Static {
				body.velocity = {}
				body.angular_velocity = 0
				continue
			}
			body.velocity = (body.position - spike.previous_position[index]) / h
			body.angular_velocity = (body.rotation - spike.previous_rotation[index]) / h
		}
	}
}

// _xpbd_rigid_solve_revolute projects two anchors back together with a 2x2
// block solve. C is the vector from anchor_b to anchor_a.
_xpbd_rigid_solve_revolute :: proc(world: ^Rigid_World, joint: ^Rigid_Joint) {
	a, found_a := rigid_body_get(world, joint.body_a)
	b, found_b := rigid_body_get(world, joint.body_b)
	if !found_a || !found_b {
		return
	}
	ra := vec_rotate(joint.local_anchor_a, a.rotation)
	rb := vec_rotate(joint.local_anchor_b, b.rotation)
	error := (a.position + ra) - (b.position + rb)

	// A = J M^-1 J^T for the two scalar rows.
	m11 :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * ra.y * ra.y +
		b.inverse_inertia * rb.y * rb.y
	m12 := -a.inverse_inertia * ra.x * ra.y - b.inverse_inertia * rb.x * rb.y
	m22 :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * ra.x * ra.x +
		b.inverse_inertia * rb.x * rb.x
	determinant := m11 * m22 - m12 * m12
	if determinant <= 1e-9 {
		return
	}
	lambda := Vec2 {
		-(m22 * error.x - m12 * error.y) / determinant,
		-(-m12 * error.x + m11 * error.y) / determinant,
	}

	a.position += lambda * a.inverse_mass
	a.rotation += a.inverse_inertia * _rigid_cross(ra, lambda)
	b.position -= lambda * b.inverse_mass
	b.rotation -= b.inverse_inertia * _rigid_cross(rb, lambda)
}

// _xpbd_rigid_solve_contact solves one non-penetration constraint, then a
// tangent constraint clamped by the normal response. Lambda values accumulate
// across iterations within a substep, so friction scales with the normal push.
_xpbd_rigid_solve_contact :: proc(world: ^Rigid_World, contact: ^_XPBD_Rigid_Contact) {
	a, found_a := rigid_body_get(world, contact.body_a)
	b, found_b := rigid_body_get(world, contact.body_b)
	if !found_a || !found_b {
		return
	}
	ra := vec_rotate(contact.local_a, a.rotation)
	rb := vec_rotate(contact.local_b, b.rotation)
	normal := contact.normal

	// Normal constraint: separate the predicted contact points by the
	// measured penetration.
	error := vec_dot(normal, (a.position + ra) - (b.position + rb)) - contact.penetration
	weight_normal :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * _rigid_cross(ra, normal) * _rigid_cross(ra, normal) +
		b.inverse_inertia * _rigid_cross(rb, normal) * _rigid_cross(rb, normal)
	if weight_normal > 0 {
		delta := -error / weight_normal
		next := max(contact.normal_lambda + delta, 0)
		delta = next - contact.normal_lambda
		contact.normal_lambda = next
		impulse := normal * delta
		a.position += impulse * a.inverse_mass
		a.rotation += a.inverse_inertia * _rigid_cross(ra, impulse)
		b.position -= impulse * b.inverse_mass
		b.rotation -= b.inverse_inertia * _rigid_cross(rb, impulse)
	}

	// Tangent constraint: static friction while the clamp allows it. Use the
	// start anchors so the motion since the substep start is the error.
	tangent := Vec2{-normal.y, normal.x}
	ra = vec_rotate(contact.start_local_a, a.rotation)
	rb = vec_rotate(contact.start_local_b, b.rotation)
	tangent_error := vec_dot(tangent, (a.position + ra) - (b.position + rb))
	weight_tangent :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * _rigid_cross(ra, tangent) * _rigid_cross(ra, tangent) +
		b.inverse_inertia * _rigid_cross(rb, tangent) * _rigid_cross(rb, tangent)
	if weight_tangent <= 0 {
		return
	}
	delta := -tangent_error / weight_tangent
	limit := contact.friction * contact.normal_lambda
	next := clamp(contact.tangent_lambda + delta, -limit, limit)
	delta = next - contact.tangent_lambda
	contact.tangent_lambda = next
	impulse := tangent * delta
	a.position += impulse * a.inverse_mass
	a.rotation += a.inverse_inertia * _rigid_cross(ra, impulse)
	b.position -= impulse * b.inverse_mass
	b.rotation -= b.inverse_inertia * _rigid_cross(rb, impulse)
}

@(test)
xpbd_spike_three_box_stack_settles :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	spike: _XPBD_Rigid_Spike
	_xpbd_rigid_spike_init(&spike)
	defer _xpbd_rigid_spike_destroy(&spike)

	ground_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	_ = rigid_body_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 0.8)

	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	bottom := rigid_body_add_polygon(&world, {0, 50}, box_points, 1, .Dynamic, 0.8)
	middle := rigid_body_add_polygon(&world, {0, 10}, box_points, 1, .Dynamic, 0.8)
	top := rigid_body_add_polygon(&world, {0, -30}, box_points, 1, .Dynamic, 0.8)

	for _ in 0 ..< 300 {
		_xpbd_rigid_spike_step(&world, &spike, 1.0 / 60.0)
	}

	bottom_body, bottom_found := rigid_body_get(&world, bottom)
	middle_body, middle_found := rigid_body_get(&world, middle)
	top_body, top_found := rigid_body_get(&world, top)
	testing.expect(t, bottom_found && middle_found && top_found)
	if !bottom_found || !middle_found || !top_found {
		return
	}
	testing.expectf(
		t,
		abs(bottom_body.position.y - 60) < 3,
		"bottom y: %v",
		bottom_body.position.y,
	)
	testing.expectf(
		t,
		abs(middle_body.position.y - 20) < 4,
		"middle y: %v",
		middle_body.position.y,
	)
	testing.expectf(t, abs(top_body.position.y + 20) < 5, "top y: %v", top_body.position.y)
	testing.expectf(t, abs(top_body.rotation) < 0.12, "top tip: %v", top_body.rotation)
	testing.expect(t, top_body.position.y == top_body.position.y, "stack stays finite")
}

@(test)
xpbd_spike_revolute_holds_its_anchor :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	spike: _XPBD_Rigid_Spike
	_xpbd_rigid_spike_init(&spike)
	defer _xpbd_rigid_spike_destroy(&spike)

	pin := rigid_body_add_circle(&world, {0, 0}, 4, 1, .Static, 0.5)
	box_points := []Vec2{{-20, -10}, {20, -10}, {20, 10}, {-20, 10}}
	arm := rigid_body_add_polygon(&world, {50, 0}, box_points, 1, .Dynamic, 0.5)
	testing.expect(t, rigid_joint_add_revolute(&world, pin, arm, {0, 0}))

	worst := f32(0)
	for _ in 0 ..< 240 {
		_xpbd_rigid_spike_step(&world, &spike, 1.0 / 60.0)
		anchor_a, found_a := rigid_body_get(&world, pin)
		anchor_b, found_b := rigid_body_get(&world, arm)
		if !found_a || !found_b {
			return
		}
		world_a := rigid_body_world_point(anchor_a^, world.joints[0].local_anchor_a)
		world_b := rigid_body_world_point(anchor_b^, world.joints[0].local_anchor_b)
		worst = max(worst, vec_distance(world_a, world_b))
	}

	testing.expectf(t, worst < 2, "revolute drift: %.3f px", worst)
	arm_body, found := rigid_body_get(&world, arm)
	testing.expect(t, found)
	if found {
		testing.expect(t, arm_body.position.y == arm_body.position.y, "arm stays finite")
	}
}

@(test)
xpbd_spike_wheel_rolls_from_spin :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	spike: _XPBD_Rigid_Spike
	_xpbd_rigid_spike_init(&spike)
	defer _xpbd_rigid_spike_destroy(&spike)

	ground_points := []Vec2{{-1000, -20}, {1000, -20}, {1000, 20}, {-1000, 20}}
	_ = rigid_body_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 1.0)

	wheel := rigid_body_add_circle(&world, {-300, 64}, 16, 1, .Dynamic, 1.0)
	wheel_body, found := rigid_body_get(&world, wheel)
	testing.expect(t, found)
	if !found {
		return
	}
	// Spin only. Friction should convert it into forward rolling.
	wheel_body.angular_velocity = 10

	for _ in 0 ..< 240 {
		_xpbd_rigid_spike_step(&world, &spike, 1.0 / 60.0)
	}

	testing.expectf(
		t,
		wheel_body.position.x > -250,
		"wheel moved forward: %v",
		wheel_body.position.x,
	)
	testing.expectf(
		t,
		abs(wheel_body.position.y - 64) < 3,
		"wheel stays on ground: %v",
		wheel_body.position.y,
	)
	slip := wheel_body.velocity.x - wheel_body.angular_velocity * 16
	testing.expectf(t, abs(slip) < 8, "wheel rolls without much slip: %v", slip)
	testing.expect(t, wheel_body.position.x == wheel_body.position.x, "wheel stays finite")
}

@(test)
xpbd_spike_six_box_stack_settles :: proc(t: ^testing.T) {
	world: Rigid_World
	rigid_world_init(&world)
	defer rigid_world_destroy(&world)
	world.gravity = {0, 300}

	spike: _XPBD_Rigid_Spike
	_xpbd_rigid_spike_init(&spike)
	defer _xpbd_rigid_spike_destroy(&spike)

	ground_points := []Vec2{{-200, -20}, {200, -20}, {200, 20}, {-200, 20}}
	_ = rigid_body_add_polygon(&world, {0, 100}, ground_points, 1, .Static, 0.8)

	box_points := []Vec2{{-20, -20}, {20, -20}, {20, 20}, {-20, 20}}
	boxes: [6]Rigid_Body_Handle
	for index in 0 ..< 6 {
		boxes[index] = rigid_body_add_polygon(
			&world,
			{0, 50 - f32(index) * 40},
			box_points,
			1,
			.Dynamic,
			0.8,
		)
	}

	for _ in 0 ..< 600 {
		_xpbd_rigid_spike_step(&world, &spike, 1.0 / 60.0)
	}

	for handle, index in boxes {
		body, found := rigid_body_get(&world, handle)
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
