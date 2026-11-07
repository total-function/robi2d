package engine

import "core:math"

// The rigid layer runs on the same extended position based dynamics (XPBD)
// model as the soft bodies. Each fixed step predicts body poses, solves joint
// and contact constraints by position, then recovers velocity from the pose
// change. Physics_World keeps the same public API, so callers do not change.

// _RIGID_XPBD_SLOP is the contact overlap left uncorrected, in pixels.
_RIGID_XPBD_SLOP :: 0.05
// _RIGID_XPBD_RESTITUTION_SPEED is the approach speed, in pixels per second,
// below which restitution is ignored. It stops a resting body from bouncing.
_RIGID_XPBD_RESTITUTION_SPEED :: 40

// _Rigid_XPBD_Contact is one contact for a substep. Predicted anchors drive
// the normal constraint. Start anchors drive friction, so the motion of the
// substep becomes the tangent error.
_Rigid_XPBD_Contact :: struct {
	body_a:              Rigid_Body_Handle,
	body_b:              Rigid_Body_Handle,
	local_a:             Vec2,
	local_b:             Vec2,
	start_local_a:       Vec2,
	start_local_b:       Vec2,
	normal:              Vec2,
	// world_point is the fixed anchor for a chain contact.
	world_point:         Vec2,
	penetration:         f32,
	friction:            f32,
	restitution:         f32,
	pre_normal_velocity: f32,
	normal_lambda:       f32,
	tangent_lambda:      f32,
}

// _Rigid_Physics_World is the private solver state of a Physics_World.
_Rigid_Physics_World :: struct {
	contacts:          [dynamic]_Rigid_XPBD_Contact,
	previous_position: [dynamic]Vec2,
	previous_rotation: [dynamic]f32,
}

_rigid_xpbd_init :: proc(solver: ^_Rigid_Physics_World, allocator := context.allocator) {
	solver.contacts = make([dynamic]_Rigid_XPBD_Contact, 0, 32, allocator)
	solver.previous_position = make([dynamic]Vec2, 0, 8, allocator)
	solver.previous_rotation = make([dynamic]f32, 0, 8, allocator)
}

_rigid_xpbd_clear :: proc(solver: ^_Rigid_Physics_World) {
	clear(&solver.contacts)
	clear(&solver.previous_position)
	clear(&solver.previous_rotation)
}

_rigid_xpbd_destroy :: proc(solver: ^_Rigid_Physics_World) {
	delete(solver.contacts)
	delete(solver.previous_position)
	delete(solver.previous_rotation)
	solver^ = {}
}

// _rigid_xpbd_predict integrates rigid bodies for one substep and rebuilds
// contacts against the predicted poses.
_rigid_xpbd_predict :: proc(world: ^Physics_World, substep_time: f32) {
	if len(world.rigid_solver.previous_position) < len(world.rigid_bodies) {
		resize(&world.rigid_solver.previous_position, len(world.rigid_bodies))
		resize(&world.rigid_solver.previous_rotation, len(world.rigid_bodies))
	}

	for &body, index in world.rigid_bodies {
		world.rigid_solver.previous_position[index] = body.position
		world.rigid_solver.previous_rotation[index] = body.rotation
		if body.kind == .Static {
			continue
		}
		if body.sleeping {
			body.velocity = {}
			body.angular_velocity = 0
			continue
		}
		body.velocity += world.gravity * substep_time
		if body.linear_damping > 0 {
			body.velocity *= 1 / (1 + body.linear_damping * substep_time)
		}
		if body.angular_damping > 0 {
			body.angular_velocity *= 1 / (1 + body.angular_damping * substep_time)
		}
	}

	// Springs change velocity before the pose prediction, so the change
	// shows up in the position and is kept by the velocity recovery.
	_rigid_wake_jointed_bodies(world)
	_rigid_apply_joint_springs(world, substep_time)

	for &body in world.rigid_bodies {
		if body.kind == .Static || body.sleeping {
			continue
		}
		body.position += body.velocity * substep_time
		body.rotation += body.angular_velocity * substep_time
	}

	clear(&world.rigid_contacts)
	_rigid_world_generate_contacts(world, substep_time)
	_rigid_xpbd_build_contacts(world)
}

// _rigid_dormant reports that a body is static or sleeping, so it does not
// need to move or solve a joint.
@(private)
_rigid_dormant :: proc(body: ^Rigid_Body) -> bool {
	return body.kind == .Static || body.sleeping
}

// _RIGID_MAX_SUBSTEPS bounds the adaptive substep count.
@(private)
_RIGID_MAX_SUBSTEPS :: 64

// _rigid_body_feature_size returns the smallest local extent of a shape. A
// fast body must not travel more than half of this in one substep.
@(private)
_rigid_body_feature_size :: proc(body: Rigid_Body) -> f32 {
	switch body.shape.kind {
	case .Circle:
		return body.shape.radius * 2
	case .Polygon:
		if len(body.shape.points) == 0 {
			return 0
		}
		minimum_x := body.shape.points[0].x
		maximum_x := minimum_x
		minimum_y := body.shape.points[0].y
		maximum_y := minimum_y
		for point in body.shape.points[1:] {
			minimum_x = min(minimum_x, point.x)
			maximum_x = max(maximum_x, point.x)
			minimum_y = min(minimum_y, point.y)
			maximum_y = max(maximum_y, point.y)
		}
		return min(maximum_x - minimum_x, maximum_y - minimum_y)
	case .Chain:
		return 0
	}
	return 0
}

// _swept_circle_point finds the first motion-segment hit against a circle.
@(private)
_swept_circle_point :: proc(
	start, motion, center: Vec2,
	radius: f32,
	time: ^f32,
	normal: ^Vec2,
) -> bool {
	coefficient_a := vec_length_squared(motion)
	if coefficient_a <= 1e-8 {
		return false
	}
	relative := start - center
	coefficient_b := 2 * vec_dot(relative, motion)
	coefficient_c := vec_length_squared(relative) - radius * radius
	discriminant := coefficient_b * coefficient_b - 4 * coefficient_a * coefficient_c
	if discriminant < 0 {
		return false
	}
	root := math.sqrt_f32(discriminant)
	candidate := (-coefficient_b - root) / (2 * coefficient_a)
	if candidate < 0 || candidate > 1 {
		candidate = (-coefficient_b + root) / (2 * coefficient_a)
	}
	if candidate < 0 || candidate > 1 || candidate >= time^ {
		return false
	}
	hit_point := start + motion * candidate
	delta := hit_point - center
	length := vec_length(delta)
	if length <= 1e-6 {
		return false
	}
	time^ = candidate
	normal^ = delta / length
	return true
}

// _swept_circle_segment finds the first motion-segment hit against a segment
// capsule. The motion starts outside the capsule.
@(private)
_swept_circle_segment :: proc(
	start, motion, point_a, point_b: Vec2,
	radius: f32,
	time: ^f32,
	normal: ^Vec2,
) -> bool {
	hit := false
	if _swept_circle_point(start, motion, point_a, radius, time, normal) {
		hit = true
	}
	if _swept_circle_point(start, motion, point_b, radius, time, normal) {
		hit = true
	}

	edge := point_b - point_a
	length_squared := vec_length_squared(edge)
	if length_squared <= 1e-8 {
		return hit
	}
	length := math.sqrt_f32(length_squared)
	edge_normal := Vec2{-edge.y, edge.x} / length
	start_distance := vec_dot(start - point_a, edge_normal)
	end_distance := vec_dot(start + motion - point_a, edge_normal)
	if abs(start_distance) <= radius {
		return hit
	}
	target := start_distance > 0 ? radius : -radius
	denominator := end_distance - start_distance
	if abs(denominator) <= 1e-8 {
		return hit
	}
	candidate := (target - start_distance) / denominator
	if candidate < 0 || candidate > 1 || candidate >= time^ {
		return hit
	}
	hit_point := start + motion * candidate
	projection := vec_dot(hit_point - point_a, edge) / length_squared
	if projection < 0 || projection > 1 {
		return hit
	}
	time^ = candidate
	normal^ = start_distance > 0 ? edge_normal : -edge_normal
	return true
}

// _swept_polygon_polygon returns the first entry time for two convex polygons
// with linear relative motion. Rotation during the step is ignored.
@(private)
_swept_polygon_polygon :: proc(
	a, b: ^Rigid_Body,
	relative_motion: Vec2,
) -> (
	time: f32,
	normal: Vec2,
	hit: bool,
) {
	points_a: [RIGID_MAX_POLYGON_POINTS]Vec2
	points_b: [RIGID_MAX_POLYGON_POINTS]Vec2
	for point, index in a.shape.points {
		points_a[index] = physics_rigid_world_point(a^, point)
	}
	for point, index in b.shape.points {
		points_b[index] = physics_rigid_world_point(b^, point)
	}
	center_a := _rigid_polygon_center(points_a[:len(a.shape.points)])
	center_b := _rigid_polygon_center(points_b[:len(b.shape.points)])

	entry: f32 = -1e30
	exit: f32 = 1e30
	best_entry: f32 = -1e30
	best_normal: Vec2
	found := false

	for owner in 0 ..< 2 {
		points := owner == 0 ? points_a[:len(a.shape.points)] : points_b[:len(b.shape.points)]
		body_center := owner == 0 ? center_a : center_b
		other_center := owner == 0 ? center_b : center_a
		for index in 0 ..< len(points) {
			p := points[index]
			q := points[(index + 1) % len(points)]
			edge := q - p
			length := vec_length(edge)
			if length <= 1e-6 {
				continue
			}
			axis := Vec2{edge.y, -edge.x} / length
			if vec_dot(axis, other_center - body_center) <= 0 {
				continue
			}
			min_a, max_a := _rigid_project_points(points_a[:len(a.shape.points)], axis)
			min_b, max_b := _rigid_project_points(points_b[:len(b.shape.points)], axis)
			d0 := min_a - max_b
			d1 := max_a - min_b
			speed := vec_dot(relative_motion, axis)
			entry_axis: f32
			exit_axis: f32
			if abs(speed) <= 1e-8 {
				if d0 > 0 || d1 < 0 {
					return 0, {}, false
				}
				continue
			} else if speed > 0 {
				entry_axis = -d1 / speed
				exit_axis = -d0 / speed
			} else {
				entry_axis = -d0 / speed
				exit_axis = -d1 / speed
			}
			entry = max(entry, entry_axis)
			exit = min(exit, exit_axis)
			if entry > exit {
				return 0, {}, false
			}
			if entry_axis > best_entry {
				best_entry = entry_axis
				best_normal = owner == 0 ? -axis : axis
				found = true
			}
		}
	}

	if !found || best_entry < 0 || best_entry > 1 {
		return 0, {}, false
	}
	return best_entry, best_normal, true
}

// _rigid_sweep_fast_bodies moves a fast dynamic body to its first hit before
// the substep loop. Circles use their radius. Polygons use their bounding
// circle, which is conservative and can stop up to the corner radius early.
@(private)
_rigid_sweep_fast_bodies :: proc(world: ^Physics_World, delta_time: f32) {
	for &body in world.rigid_bodies {
		if body.kind != .Dynamic || body.sleeping || body.shape.kind == .Chain {
			continue
		}
		sweep_radius: f32
		switch body.shape.kind {
		case .Circle:
			sweep_radius = body.shape.radius
		case .Polygon:
			sweep_radius = _rigid_body_bounding_radius(body)
		case .Chain:
			continue
		}
		motion := body.velocity * delta_time
		if vec_length(motion) <= sweep_radius {
			continue
		}
		start := body.position
		best_time: f32 = 2
		best_normal: Vec2
		best_other: ^Rigid_Body
		best_other_velocity: Vec2

		for &other in world.rigid_bodies {
			if other.handle.index == body.handle.index {
				continue
			}
			if _rigid_bodies_joined(world, body.handle, other.handle) {
				continue
			}
			// A fast pair is handled by the lower index, so a moving body
			// against a slow body still runs here.
			if other.kind == .Dynamic && other.shape.kind != .Chain && !other.sleeping {
				other_sweep_radius: f32
				if other.shape.kind == .Circle {
					other_sweep_radius = other.shape.radius
				} else {
					other_sweep_radius = _rigid_body_bounding_radius(other)
				}
				other_motion := other.velocity * delta_time
				if vec_length(other_motion) > other_sweep_radius &&
				   other.handle.index < body.handle.index {
					continue
				}
			}

			other_motion: Vec2
			other_velocity: Vec2
			if other.kind == .Dynamic && !other.sleeping {
				other_motion = other.velocity * delta_time
				other_velocity = other.velocity
			}
			relative_motion := motion - other_motion
			saved_time := best_time

			switch other.shape.kind {
			case .Circle:
				if _swept_circle_point(
					start,
					relative_motion,
					other.position,
					sweep_radius + other.shape.radius,
					&best_time,
					&best_normal,
				) {}
			case .Polygon:
				if body.shape.kind == .Polygon {
					swept_time, swept_normal, swept_hit := _swept_polygon_polygon(
						&body,
						&other,
						relative_motion,
					)
					if swept_hit && swept_time < best_time {
						best_time = swept_time
						best_normal = swept_normal
					}
				} else {
					for index in 0 ..< len(other.shape.points) {
						point_a := physics_rigid_world_point(other, other.shape.points[index])
						point_b := physics_rigid_world_point(
							other,
							other.shape.points[(index + 1) % len(other.shape.points)],
						)
						if _swept_circle_segment(
							start,
							relative_motion,
							point_a,
							point_b,
							sweep_radius,
							&best_time,
							&best_normal,
						) {}
					}
				}
			case .Chain:
				segment_count := len(other.shape.points) - 1
				if other.shape.closed {
					segment_count = len(other.shape.points)
				}
				for index in 0 ..< segment_count {
					if _swept_circle_segment(
						start,
						relative_motion,
						other.shape.points[index],
						other.shape.points[(index + 1) % len(other.shape.points)],
						sweep_radius,
						&best_time,
						&best_normal,
					) {}
				}
			}

			if best_time < saved_time {
				best_other = &other
				best_other_velocity = other_velocity
			}
		}

		if best_time <= 1 {
			body.position = start + motion * best_time
			relative_velocity := body.velocity - best_other_velocity
			normal_velocity := vec_dot(relative_velocity, best_normal)
			weight_a := body.inverse_mass
			weight_b: f32
			if best_other != nil && best_other.kind == .Dynamic {
				weight_b = best_other.inverse_mass
			}
			total_weight := weight_a + weight_b
			if normal_velocity < 0 && total_weight > 0 {
				body.velocity -= best_normal * (normal_velocity * weight_a / total_weight)
				if weight_b > 0 {
					best_other.velocity +=
						best_normal * (normal_velocity * weight_b / total_weight)
					_rigid_wake_body(best_other)
				}
			}
			body.sleeping = false
			body.sleep_time = 0
		}
	}
}

// _physics_substep_count raises the substep count when a fast rigid body would
// move more than half the smallest shape feature in one substep.
@(private)
_physics_substep_count :: proc(world: ^Physics_World, delta_time: f32) -> int {
	base := max(world.substeps, 1)
	if !world.rigid_enabled {
		return base
	}
	maximum_travel: f32
	minimum_feature: f32 = 1e30
	for &body in world.rigid_bodies {
		if body.shape.kind == .Chain {
			continue
		}
		feature := _rigid_body_feature_size(body)
		if feature > 0 {
			minimum_feature = min(minimum_feature, feature)
		}
		if body.kind != .Dynamic || body.sleeping {
			continue
		}
		linear := vec_length(body.velocity)
		angular := abs(body.angular_velocity) * _rigid_body_bounding_radius(body)
		maximum_travel = max(maximum_travel, (linear + angular) * delta_time)
	}
	if maximum_travel <= 0 {
		return base
	}
	if minimum_feature == 1e30 || minimum_feature < 1 {
		minimum_feature = 1
	}
	needed := int(maximum_travel / (minimum_feature * 0.5)) + 1
	return clamp(max(base, needed), base, _RIGID_MAX_SUBSTEPS)
}

// _rigid_body_is_moving reports that a body is awake and above the sleep
// speed. A slow awake body must not wake its resting neighbors, or a stack
// can trade sleep back and forth forever.
@(private)
_rigid_body_is_moving :: proc(world: ^Physics_World, body: ^Rigid_Body) -> bool {
	if body.kind != .Dynamic || body.sleeping {
		return false
	}
	return(
		vec_length_squared(body.velocity) >
			world.rigid_sleep_linear_speed * world.rigid_sleep_linear_speed ||
		abs(body.angular_velocity) > world.rigid_sleep_angular_speed \
	)
}

// _rigid_wake_jointed_bodies wakes a sleeping body when its joint partner is
// awake. A static partner does not wake a sleeping body.
@(private)
_rigid_wake_jointed_bodies :: proc(world: ^Physics_World) {
	for &joint in world.rigid_joints {
		a, found_a := physics_rigid_get(world, joint.body_a)
		b, found_b := physics_rigid_get(world, joint.body_b)
		if !found_a || !found_b {
			continue
		}
		if a.sleeping && _rigid_body_is_moving(world, b) {
			_rigid_wake_body(a)
		}
		if b.sleeping && _rigid_body_is_moving(world, a) {
			_rigid_wake_body(b)
		}
	}
}

// _rigid_joint_dormant reports that a joint cannot move this substep.
@(private)
_rigid_joint_dormant :: proc(world: ^Physics_World, joint: ^Rigid_Joint) -> bool {
	a, found_a := physics_rigid_get(world, joint.body_a)
	b, found_b := physics_rigid_get(world, joint.body_b)
	if !found_a || !found_b {
		return true
	}
	return _rigid_dormant(a) && _rigid_dormant(b)
}

// _rigid_xpbd_solve runs rigid joints and contacts for one substep.
_rigid_xpbd_solve :: proc(world: ^Physics_World, _substep_time: f32) {
	_rigid_wake_jointed_bodies(world)
	iterations := world.rigid_iterations > 0 ? world.rigid_iterations : 1
	for _ in 0 ..< iterations {
		for &joint in world.rigid_joints {
			if _rigid_joint_dormant(world, &joint) {
				continue
			}
			switch joint.kind {
			case .Revolute:
				_rigid_xpbd_solve_revolute(world, &joint)
			case .Slider:
				_rigid_xpbd_solve_slider(world, &joint)
			}
		}
		for &contact in world.rigid_solver.contacts {
			_rigid_xpbd_solve_contact(world, &contact)
		}
	}
}

// _rigid_xpbd_recover derives rigid velocity from the pose change, then adds
// restitution.
_rigid_xpbd_recover :: proc(world: ^Physics_World, substep_time: f32) {
	for &body, index in world.rigid_bodies {
		if body.kind == .Static || body.sleeping {
			body.velocity = {}
			body.angular_velocity = 0
			continue
		}
		body.velocity =
			(body.position - world.rigid_solver.previous_position[index]) / substep_time
		body.angular_velocity =
			(body.rotation - world.rigid_solver.previous_rotation[index]) / substep_time
	}
	_rigid_xpbd_apply_restitution(world)
	_rigid_update_sleep(world, substep_time)
}

// _rigid_update_sleep puts slow bodies to sleep and wakes them when sleeping is
// disabled.
@(private)
_rigid_update_sleep :: proc(world: ^Physics_World, substep_time: f32) {
	for &body in world.rigid_bodies {
		if body.kind != .Dynamic {
			continue
		}
		if !world.rigid_sleep_enabled {
			body.sleeping = false
			body.sleep_time = 0
			continue
		}
		if body.sleeping {
			body.velocity = {}
			body.angular_velocity = 0
			continue
		}
		linear_limit := world.rigid_sleep_linear_speed
		angular_limit := world.rigid_sleep_angular_speed
		linear_speed_squared := vec_length_squared(body.velocity)
		slow :=
			linear_speed_squared <= linear_limit * linear_limit &&
			abs(body.angular_velocity) <= angular_limit
		if slow {
			body.sleep_time += substep_time
		} else {
			// Keep the timer through a small contact transient, but clear it
			// when the body is clearly moving.
			tolerated :=
				linear_speed_squared <= linear_limit * linear_limit * 16 &&
				abs(body.angular_velocity) <= angular_limit * 4
			if !tolerated {
				body.sleep_time = 0
			}
		}
		if body.sleep_time >= world.rigid_sleep_time {
			body.sleeping = true
			body.velocity = {}
			body.angular_velocity = 0
		}
	}
}

// _rigid_xpbd_build_contacts copies the narrow phase contacts into local
// anchors for the position solve.
_rigid_xpbd_build_contacts :: proc(world: ^Physics_World) {
	clear(&world.rigid_solver.contacts)
	for contact in world.rigid_contacts {
		body_a, found_a := physics_rigid_get(world, contact.body_a)
		if !found_a || body_a.kind != .Dynamic {
			continue
		}
		body_b: ^Rigid_Body
		if contact.body_b.index >= 0 {
			body_b, _ = physics_rigid_get(world, contact.body_b)
		}

		start_a := Rigid_Body {
			position = world.rigid_solver.previous_position[contact.body_a.index],
			rotation = world.rigid_solver.previous_rotation[contact.body_a.index],
		}
		start_b: Rigid_Body
		if body_b != nil {
			start_b = Rigid_Body {
				position = world.rigid_solver.previous_position[contact.body_b.index],
				rotation = world.rigid_solver.previous_rotation[contact.body_b.index],
			}
		}

		restitution := body_a.restitution
		if body_b != nil {
			restitution = max(restitution, body_b.restitution)
		}

		ra := vec_rotate(physics_rigid_local_point(body_a^, contact.point), body_a.rotation)
		va := _rigid_point_velocity(body_a^, ra)
		vb := Vec2{}
		if body_b != nil {
			rb := vec_rotate(physics_rigid_local_point(body_b^, contact.point), body_b.rotation)
			vb = _rigid_point_velocity(body_b^, rb)
		}

		append(
			&world.rigid_solver.contacts,
			_Rigid_XPBD_Contact {
				body_a = contact.body_a,
				body_b = contact.body_b,
				local_a = physics_rigid_local_point(body_a^, contact.point),
				local_b = body_b != nil ? physics_rigid_local_point(body_b^, contact.point) : {},
				start_local_a = physics_rigid_local_point(start_a, contact.point),
				start_local_b = body_b != nil ? physics_rigid_local_point(start_b, contact.point) : {},
				normal = contact.normal,
				world_point = contact.point,
				penetration = max(contact.penetration - _RIGID_XPBD_SLOP, 0),
				friction = contact.friction,
				restitution = restitution,
				pre_normal_velocity = vec_dot(va - vb, contact.normal),
			},
		)
	}
}

// _rigid_xpbd_solve_revolute projects two anchors together with a 2x2 block
// solve. error is the vector from anchor_b to anchor_a.
_rigid_xpbd_solve_revolute :: proc(world: ^Physics_World, joint: ^Rigid_Joint) {
	a, found_a := physics_rigid_get(world, joint.body_a)
	b, found_b := physics_rigid_get(world, joint.body_b)
	if !found_a || !found_b {
		return
	}
	ra := vec_rotate(joint.local_anchor_a, a.rotation)
	rb := vec_rotate(joint.local_anchor_b, b.rotation)
	error := (a.position + ra) - (b.position + rb)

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

// _rigid_xpbd_solve_slider keeps the body_b anchor on the line through the
// body_a anchor. The spring itself is a velocity force applied before the
// prediction, so this pass only removes the perpendicular error.
_rigid_xpbd_solve_slider :: proc(world: ^Physics_World, joint: ^Rigid_Joint) {
	a, found_a := physics_rigid_get(world, joint.body_a)
	b, found_b := physics_rigid_get(world, joint.body_b)
	if !found_a || !found_b {
		return
	}
	ra := vec_rotate(joint.local_anchor_a, a.rotation)
	rb := vec_rotate(joint.local_anchor_b, b.rotation)
	axis := vec_normalize(vec_rotate(joint.local_axis, a.rotation))
	delta := (b.position + rb) - (a.position + ra)
	offset := vec_dot(delta, axis)
	perpendicular := delta - axis * offset
	length := vec_length(perpendicular)
	if length <= 1e-4 {
		return
	}
	normal := perpendicular / length

	rn_a := _rigid_cross(ra, normal)
	rn_b := _rigid_cross(rb, normal)
	weight :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * rn_a * rn_a +
		b.inverse_inertia * rn_b * rn_b
	if weight <= 0 {
		return
	}
	push := normal * (length / weight)
	a.position += push * a.inverse_mass
	a.rotation += a.inverse_inertia * _rigid_cross(ra, push)
	b.position -= push * b.inverse_mass
	b.rotation -= b.inverse_inertia * _rigid_cross(rb, push)
}

// _rigid_xpbd_solve_contact solves the normal constraint, then a tangent
// constraint clamped by the normal response. The lambda values accumulate
// across iterations inside one substep.
_rigid_xpbd_solve_contact :: proc(world: ^Physics_World, contact: ^_Rigid_XPBD_Contact) {
	a, found_a := physics_rigid_get(world, contact.body_a)
	if !found_a {
		return
	}
	body_b: ^Rigid_Body
	if contact.body_b.index >= 0 {
		body_b, _ = physics_rigid_get(world, contact.body_b)
	}

	ra := vec_rotate(contact.local_a, a.rotation)
	anchor_b := contact.world_point
	rb := Vec2{}
	inverse_mass_b: f32
	inverse_inertia_b: f32
	if body_b != nil {
		rb = vec_rotate(contact.local_b, body_b.rotation)
		anchor_b = body_b.position + rb
		inverse_mass_b = body_b.inverse_mass
		inverse_inertia_b = body_b.inverse_inertia
	}

	normal := contact.normal
	error := vec_dot(normal, (a.position + ra) - anchor_b) - contact.penetration
	cross_a := _rigid_cross(ra, normal)
	cross_b := _rigid_cross(rb, normal)
	weight_normal :=
		a.inverse_mass +
		inverse_mass_b +
		a.inverse_inertia * cross_a * cross_a +
		inverse_inertia_b * cross_b * cross_b
	if weight_normal > 0 {
		delta := -error / weight_normal
		next := max(contact.normal_lambda + delta, 0)
		delta = next - contact.normal_lambda
		contact.normal_lambda = next
		impulse := normal * delta
		a.position += impulse * a.inverse_mass
		a.rotation += a.inverse_inertia * _rigid_cross(ra, impulse)
		if body_b != nil {
			body_b.position -= impulse * body_b.inverse_mass
			body_b.rotation -= body_b.inverse_inertia * _rigid_cross(rb, impulse)
		}
	}

	// Friction uses the anchors from the start of the substep, so the motion
	// of the substep is the tangent error.
	tangent := Vec2{-normal.y, normal.x}
	ra = vec_rotate(contact.start_local_a, a.rotation)
	anchor_b = contact.world_point
	rb = Vec2{}
	if body_b != nil {
		rb = vec_rotate(contact.start_local_b, body_b.rotation)
		anchor_b = body_b.position + rb
	}
	tangent_error := vec_dot(tangent, (a.position + ra) - anchor_b)
	cross_a = _rigid_cross(ra, tangent)
	cross_b = _rigid_cross(rb, tangent)
	weight_tangent :=
		a.inverse_mass +
		inverse_mass_b +
		a.inverse_inertia * cross_a * cross_a +
		inverse_inertia_b * cross_b * cross_b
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
	if body_b != nil {
		body_b.position -= impulse * body_b.inverse_mass
		body_b.rotation -= body_b.inverse_inertia * _rigid_cross(rb, impulse)
	}
}

// _rigid_xpbd_apply_restitution adds separation speed after the position solve
// when a contact was approaching fast enough.
_rigid_xpbd_apply_restitution :: proc(world: ^Physics_World) {
	for &contact in world.rigid_solver.contacts {
		if contact.restitution <= 0 {
			continue
		}
		if contact.pre_normal_velocity > -_RIGID_XPBD_RESTITUTION_SPEED {
			continue
		}
		a, found_a := physics_rigid_get(world, contact.body_a)
		if !found_a {
			continue
		}
		body_b: ^Rigid_Body
		if contact.body_b.index >= 0 {
			body_b, _ = physics_rigid_get(world, contact.body_b)
		}
		ra := vec_rotate(contact.local_a, a.rotation)
		va := _rigid_point_velocity(a^, ra)
		vb := Vec2{}
		rb := Vec2{}
		inverse_mass_b: f32
		inverse_inertia_b: f32
		if body_b != nil {
			rb = vec_rotate(contact.local_b, body_b.rotation)
			vb = _rigid_point_velocity(body_b^, rb)
			inverse_mass_b = body_b.inverse_mass
			inverse_inertia_b = body_b.inverse_inertia
		}
		normal := contact.normal
		relative := vec_dot(va - vb, normal)
		target := -contact.restitution * contact.pre_normal_velocity
		if relative >= target {
			continue
		}
		cross_a := _rigid_cross(ra, normal)
		cross_b := _rigid_cross(rb, normal)
		weight :=
			a.inverse_mass +
			inverse_mass_b +
			a.inverse_inertia * cross_a * cross_a +
			inverse_inertia_b * cross_b * cross_b
		if weight <= 0 {
			continue
		}
		impulse := (target - relative) / weight
		vector := normal * impulse
		a.velocity += vector * a.inverse_mass
		a.angular_velocity += a.inverse_inertia * _rigid_cross(ra, vector)
		if body_b != nil {
			body_b.velocity -= vector * body_b.inverse_mass
			body_b.angular_velocity -= body_b.inverse_inertia * _rigid_cross(rb, vector)
		}
	}
}
