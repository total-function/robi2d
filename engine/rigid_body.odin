package engine

import "base:runtime"
import "core:math"

// RIGID_WORLD_DEFAULT_ITERATIONS is the default velocity and joint iteration count.
RIGID_WORLD_DEFAULT_ITERATIONS :: 10
// RIGID_CONTACT_SLOP is the overlap left uncorrected to stop resting jitter, in pixels.
RIGID_CONTACT_SLOP :: 0.5
// RIGID_CONTACT_BIAS scales the position correction mixed into the velocity solve.
RIGID_CONTACT_BIAS :: 0.2
// RIGID_MAX_POLYGON_POINTS is the largest polygon a rigid body accepts.
RIGID_MAX_POLYGON_POINTS :: 16

// Rigid_Body_Kind selects whether gravity and contacts move a body.
Rigid_Body_Kind :: enum {
	Dynamic,
	Static,
}

// Rigid_Shape_Kind selects the collision shape.
Rigid_Shape_Kind :: enum {
	Circle,
	// Polygon points are local and must form a convex polygon.
	Polygon,
	// Chain points are world positions of a static one-sided surface. The body
	// position and rotation are ignored.
	Chain,
}

// Rigid_Body_Handle identifies one body in a Rigid_World. The index stays valid
// until rigid_world_clear.
Rigid_Body_Handle :: struct {
	index: int,
}

// RIGID_BODY_HANDLE_NONE is the invalid body handle.
RIGID_BODY_HANDLE_NONE :: Rigid_Body_Handle {
	index = -1,
}

// Rigid_Shape is the collision shape of one body.
Rigid_Shape :: struct {
	kind:   Rigid_Shape_Kind,
	radius: f32,
	// points are local for Polygon and world positions for Chain.
	points: []Vec2,
}

// Rigid_Body is one circle, polygon, or chain. position is the center of mass
// and rotation is in radians.
Rigid_Body :: struct {
	handle:           Rigid_Body_Handle,
	kind:             Rigid_Body_Kind,
	shape:            Rigid_Shape,
	position:         Vec2,
	rotation:         f32,
	velocity:         Vec2,
	angular_velocity: f32,
	mass:             f32,
	inverse_mass:     f32,
	inertia:          f32,
	inverse_inertia:  f32,
	friction:         f32,
	restitution:      f32,
	linear_damping:   f32,
	angular_damping:  f32,
}

// Rigid_Joint is one revolute joint. The two local anchors stay at the same
// world point while both bodies may rotate.
// Rigid_Joint_Kind selects the joint constraint.
Rigid_Joint_Kind :: enum {
	// Revolute pins two anchors together and lets both bodies rotate.
	Revolute,
	// Slider keeps one anchor on a line through the other anchor and adds a
	// spring along that line. The wheel can still spin.
	Slider,
}

// Rigid_Joint is one revolute or slider joint.
Rigid_Joint :: struct {
	kind:           Rigid_Joint_Kind,
	body_a:         Rigid_Body_Handle,
	body_b:         Rigid_Body_Handle,
	local_anchor_a: Vec2,
	local_anchor_b: Vec2,
	// Slider fields. local_axis points from anchor_a toward anchor_b.
	local_axis:     Vec2,
	rest_offset:    f32,
	stiffness:      f32,
	damping:        f32,
	min_offset:     f32,
	max_offset:     f32,
	// offset is the travel measured in the last step, for display and tests.
	offset:         f32,
}

// Rigid_Contact is one contact point generated for a step.
Rigid_Contact :: struct {
	// body_a is dynamic. body_b is dynamic or RIGID_BODY_HANDLE_NONE for a chain.
	body_a:           Rigid_Body_Handle,
	body_b:           Rigid_Body_Handle,
	// normal points from body_b to body_a.
	normal:           Vec2,
	point:            Vec2,
	penetration:      f32,
	normal_impulse:   f32,
	tangent_impulse:  f32,
	normal_mass:      f32,
	tangent_mass:     f32,
	ra:               Vec2,
	rb:               Vec2,
	friction:         f32,
	// restitution_bias is the target separating speed from the restitution.
	restitution_bias: f32,
}

// Rigid_World owns rigid bodies, joints, and the contacts of the current step.
Rigid_World :: struct {
	bodies:     [dynamic]Rigid_Body,
	joints:     [dynamic]Rigid_Joint,
	contacts:   [dynamic]Rigid_Contact,
	// gravity is in pixels per second squared.
	gravity:    Vec2,
	iterations: int,
	allocator:  runtime.Allocator,
}

// rigid_world_init creates an empty world. Call rigid_world_destroy when done.
rigid_world_init :: proc(world: ^Rigid_World, allocator := context.allocator) {
	world.allocator = allocator
	world.bodies = make([dynamic]Rigid_Body, 0, 8, allocator)
	world.joints = make([dynamic]Rigid_Joint, 0, 8, allocator)
	world.contacts = make([dynamic]Rigid_Contact, 0, 32, allocator)
	world.iterations = RIGID_WORLD_DEFAULT_ITERATIONS
}

// rigid_world_clear removes every body, joint, and contact but keeps the
// allocated storage.
rigid_world_clear :: proc(world: ^Rigid_World) {
	for body in world.bodies {
		delete(body.shape.points, world.allocator)
	}
	clear(&world.bodies)
	clear(&world.joints)
	clear(&world.contacts)
}

// rigid_world_destroy frees every body shape and the world arrays.
rigid_world_destroy :: proc(world: ^Rigid_World) {
	rigid_world_clear(world)
	delete(world.bodies)
	delete(world.joints)
	delete(world.contacts)
	world^ = {}
}

// rigid_body_add_circle adds a circle body. The position is the center of mass.
@(require_results)
rigid_body_add_circle :: proc(
	world: ^Rigid_World,
	position: Vec2,
	radius: f32,
	mass: f32,
	kind: Rigid_Body_Kind = .Dynamic,
	friction: f32 = 0.5,
	restitution: f32 = 0,
) -> Rigid_Body_Handle {
	assert(radius > 0, "rigid_body_add_circle: radius must be > 0")
	assert(kind == .Static || mass > 0, "rigid_body_add_circle: mass must be > 0")

	body := Rigid_Body {
		kind = kind,
		shape = {kind = .Circle, radius = radius},
		position = position,
		friction = friction,
		restitution = restitution,
	}
	_rigid_body_set_mass(&body, mass)
	body.handle = Rigid_Body_Handle {
		index = len(world.bodies),
	}
	append(&world.bodies, body)
	return body.handle
}

// rigid_body_add_polygon adds a convex polygon body. points are local positions
// and must contain 3 to RIGID_MAX_POLYGON_POINTS vertices. The body origin is
// the center of mass, so center the points before the call. The points are
// copied into the world allocator.
@(require_results)
rigid_body_add_polygon :: proc(
	world: ^Rigid_World,
	position: Vec2,
	points: []Vec2,
	mass: f32,
	kind: Rigid_Body_Kind = .Dynamic,
	friction: f32 = 0.5,
	restitution: f32 = 0,
) -> Rigid_Body_Handle {
	assert(
		len(points) >= 3 && len(points) <= RIGID_MAX_POLYGON_POINTS,
		"rigid_body_add_polygon: points must be 3 to RIGID_MAX_POLYGON_POINTS",
	)
	assert(kind == .Static || mass > 0, "rigid_body_add_polygon: mass must be > 0")

	cloned := make([]Vec2, len(points), world.allocator)
	copy(cloned, points)
	_rigid_polygon_make_clockwise(cloned)

	body := Rigid_Body {
		kind = kind,
		shape = {kind = .Polygon, points = cloned},
		position = position,
		friction = friction,
		restitution = restitution,
	}
	_rigid_body_set_mass(&body, mass)
	body.handle = Rigid_Body_Handle {
		index = len(world.bodies),
	}
	append(&world.bodies, body)
	return body.handle
}

// rigid_body_add_chain adds a static one-sided surface. points are world
// positions. Contacts push dynamic bodies above the surface, never below it.
@(require_results)
rigid_body_add_chain :: proc(world: ^Rigid_World, points: []Vec2) -> Rigid_Body_Handle {
	assert(len(points) >= 2, "rigid_body_add_chain: points must have at least 2 entries")
	cloned := make([]Vec2, len(points), world.allocator)
	copy(cloned, points)
	body := Rigid_Body {
		kind = .Static,
		shape = {kind = .Chain, points = cloned},
		inverse_mass = 0,
		inverse_inertia = 0,
	}
	body.handle = Rigid_Body_Handle {
		index = len(world.bodies),
	}
	append(&world.bodies, body)
	return body.handle
}

// rigid_body_get returns the body for a handle.
rigid_body_get :: proc(
	world: ^Rigid_World,
	handle: Rigid_Body_Handle,
) -> (
	body: ^Rigid_Body,
	found: bool,
) {
	if handle.index < 0 || handle.index >= len(world.bodies) {
		return nil, false
	}
	return &world.bodies[handle.index], true
}

// rigid_body_world_point converts a local point to world space.
rigid_body_world_point :: proc(body: Rigid_Body, local: Vec2) -> Vec2 {
	return body.position + vec_rotate(local, body.rotation)
}

// rigid_body_local_point converts a world point to local space.
rigid_body_local_point :: proc(body: Rigid_Body, world: Vec2) -> Vec2 {
	return vec_rotate(world - body.position, -body.rotation)
}

// rigid_body_apply_impulse adds an impulse at a world point.
rigid_body_apply_impulse :: proc(body: ^Rigid_Body, impulse: Vec2, world_point: Vec2) {
	if body.kind == .Static {
		return
	}
	body.velocity += impulse * body.inverse_mass
	body.angular_velocity +=
		body.inverse_inertia * _rigid_cross(world_point - body.position, impulse)
}

// rigid_body_apply_angular_impulse adds an angular impulse.
rigid_body_apply_angular_impulse :: proc(body: ^Rigid_Body, impulse: f32) {
	if body.kind == .Static {
		return
	}
	body.angular_velocity += impulse * body.inverse_inertia
}

// rigid_body_apply_torque adds torque for delta_time seconds.
rigid_body_apply_torque :: proc(body: ^Rigid_Body, torque: f32, delta_time: f32) {
	rigid_body_apply_angular_impulse(body, torque * delta_time)
}

// rigid_joint_add_revolute joins two bodies at a world point. The bodies may
// rotate around the point. The joint also turns off collision between the pair.
rigid_joint_add_revolute :: proc(
	world: ^Rigid_World,
	body_a: Rigid_Body_Handle,
	body_b: Rigid_Body_Handle,
	world_anchor: Vec2,
) -> bool {
	a, found_a := rigid_body_get(world, body_a)
	b, found_b := rigid_body_get(world, body_b)
	if !found_a || !found_b {
		return false
	}
	append(
		&world.joints,
		Rigid_Joint {
			kind = .Revolute,
			body_a = body_a,
			body_b = body_b,
			local_anchor_a = rigid_body_local_point(a^, world_anchor),
			local_anchor_b = rigid_body_local_point(b^, world_anchor),
		},
	)
	return true
}

// rigid_joint_add_slider keeps the body_b anchor on a line through the body_a
// anchor along world_axis, and adds a spring along that line. The travel is
// clamped softly to min_offset and max_offset. The wheel may still rotate.
rigid_joint_add_slider :: proc(
	world: ^Rigid_World,
	body_a: Rigid_Body_Handle,
	body_b: Rigid_Body_Handle,
	world_anchor_a: Vec2,
	world_anchor_b: Vec2,
	world_axis: Vec2,
	rest_offset: f32,
	stiffness: f32,
	damping: f32,
	min_offset: f32,
	max_offset: f32,
) -> bool {
	a, found_a := rigid_body_get(world, body_a)
	b, found_b := rigid_body_get(world, body_b)
	if !found_a || !found_b {
		return false
	}
	axis := vec_normalize(world_axis)
	if vec_length(axis) <= 0.0001 {
		return false
	}
	append(
		&world.joints,
		Rigid_Joint {
			kind = .Slider,
			body_a = body_a,
			body_b = body_b,
			local_anchor_a = rigid_body_local_point(a^, world_anchor_a),
			local_anchor_b = rigid_body_local_point(b^, world_anchor_b),
			local_axis = vec_rotate(axis, -a.rotation),
			rest_offset = rest_offset,
			stiffness = stiffness,
			damping = damping,
			min_offset = min_offset,
			max_offset = max_offset,
		},
	)
	return true
}

// rigid_world_collide_particles pushes XPBD particles out of rigid circles and
// polygons. It is a one-way coupling: the rigid body keeps its velocity, so use
// it with a static box or heavy prop. Chain bodies are skipped because the XPBD
// solver owns its terrain collision. Call it after xpbd_solver_step.
rigid_world_collide_particles :: proc(
	world: ^Rigid_World,
	solver: ^XPBD_Solver,
	friction: f32 = 0.2,
) {
	for &particle in solver.particles {
		if particle.inverse_mass <= 0 {
			continue
		}
		for &body in world.bodies {
			normal: Vec2
			contact_point: Vec2
			penetration: f32
			hit := false
			switch body.shape.kind {
			case .Chain:
				continue
			case .Circle:
				delta := particle.position - body.position
				distance := vec_length(delta)
				minimum := body.shape.radius + particle.radius
				if distance >= minimum || distance <= 1e-6 {
					continue
				}
				normal = delta / distance
				contact_point = body.position + normal * body.shape.radius
				penetration = minimum - distance
				hit = true
			case .Polygon:
				particle_body := Rigid_Body {
					position = particle.position,
					shape = {kind = .Circle, radius = particle.radius},
				}
				normal, contact_point, penetration, hit = _rigid_circle_polygon_contact(
					particle_body,
					body,
				)
			}
			if !hit {
				continue
			}

			particle.position += normal * penetration
			body_velocity := Vec2{0, 0}
			if body.kind == .Dynamic {
				r := contact_point - body.position
				body_velocity = _rigid_point_velocity(body, r)
			}
			relative := particle.velocity - body_velocity
			normal_velocity := vec_dot(relative, normal)
			if normal_velocity < 0 {
				particle.velocity -= normal * normal_velocity
			}
			tangent := Vec2{-normal.y, normal.x}
			tangent_velocity := vec_dot(relative, tangent)
			particle.velocity -= tangent * tangent_velocity * clamp(friction, 0, 1)
		}
	}
}

// rigid_world_step advances one fixed step.
rigid_world_step :: proc(world: ^Rigid_World, delta_time: f32) {
	if delta_time <= 0 {
		return
	}

	for &body in world.bodies {
		if body.kind == .Static {
			continue
		}
		body.velocity += world.gravity * delta_time
		if body.linear_damping > 0 {
			body.velocity *= 1 / (1 + body.linear_damping * delta_time)
		}
		if body.angular_damping > 0 {
			body.angular_velocity *= 1 / (1 + body.angular_damping * delta_time)
		}
	}

	_rigid_apply_joint_springs(world, delta_time)
	clear(&world.contacts)
	_rigid_world_generate_contacts(world, delta_time)

	for _ in 0 ..< world.iterations {
		for &contact in world.contacts {
			_rigid_solve_contact(world, &contact, delta_time)
		}
		for &joint in world.joints {
			_rigid_solve_joint(world, &joint, delta_time)
		}
	}

	for &body in world.bodies {
		if body.kind == .Static {
			continue
		}
		body.position += body.velocity * delta_time
		body.rotation += body.angular_velocity * delta_time
	}
}

@(private)
_rigid_body_set_mass :: proc(body: ^Rigid_Body, mass: f32) {
	if body.kind == .Static || mass <= 0 {
		body.mass = 0
		body.inverse_mass = 0
		body.inertia = 0
		body.inverse_inertia = 0
		return
	}
	body.mass = mass
	body.inverse_mass = 1 / mass
	body.inertia = _rigid_body_inertia(body^, mass)
	body.inverse_inertia = body.inertia > 0 ? 1 / body.inertia : 0
}

@(private)
_rigid_body_inertia :: proc(body: Rigid_Body, mass: f32) -> f32 {
	if body.shape.kind == .Circle {
		return 0.5 * mass * body.shape.radius * body.shape.radius
	}
	if body.shape.kind != .Polygon || len(body.shape.points) < 3 {
		return 0
	}
	area := f32(0)
	integral := f32(0)
	points := body.shape.points
	for index in 0 ..< len(points) {
		p := points[index]
		q := points[(index + 1) % len(points)]
		cross := _rigid_cross(p, q)
		area += cross
		integral += cross * (vec_dot(p, p) + vec_dot(p, q) + vec_dot(q, q))
	}
	area *= 0.5
	if abs(area) <= 1e-6 {
		return mass
	}
	// I = (mass / (6 * area)) * integral, with integral from the polygon formula
	// divided by 12 and area signed.
	inertia := mass * abs(integral) / (12 * abs(area))
	return max(inertia, mass)
}

@(private)
_rigid_polygon_make_clockwise :: proc(points: []Vec2) {
	area := f32(0)
	for index in 0 ..< len(points) {
		p := points[index]
		q := points[(index + 1) % len(points)]
		area += _rigid_cross(p, q)
	}
	if area < 0 {
		// Reverse in place.
		for index in 0 ..< len(points) / 2 {
			other := len(points) - 1 - index
			points[index], points[other] = points[other], points[index]
		}
	}
}

@(private)
_rigid_cross :: proc(a, b: Vec2) -> f32 {
	return a.x * b.y - a.y * b.x
}

@(private)
_rigid_cross_sv :: proc(angular_velocity: f32, r: Vec2) -> Vec2 {
	return {-angular_velocity * r.y, angular_velocity * r.x}
}

@(private)
_rigid_point_velocity :: proc(body: Rigid_Body, r: Vec2) -> Vec2 {
	return body.velocity + _rigid_cross_sv(body.angular_velocity, r)
}

@(private)
_rigid_bodies_joined :: proc(world: ^Rigid_World, a, b: Rigid_Body_Handle) -> bool {
	for joint in world.joints {
		if (joint.body_a.index == a.index && joint.body_b.index == b.index) ||
		   (joint.body_a.index == b.index && joint.body_b.index == a.index) {
			return true
		}
	}
	return false
}

@(private)
_rigid_world_generate_contacts :: proc(world: ^Rigid_World, delta_time: f32) {
	for a_index in 0 ..< len(world.bodies) {
		a := &world.bodies[a_index]
		if a.shape.kind == .Chain {
			continue
		}
		for b_index in a_index + 1 ..< len(world.bodies) {
			b := &world.bodies[b_index]
			if b.shape.kind == .Chain {
				continue
			}
			if a.kind == .Static && b.kind == .Static {
				continue
			}
			if _rigid_bodies_joined(world, a.handle, b.handle) {
				continue
			}
			_rigid_pair_contacts(world, a, b, delta_time)
		}
	}

	for &chain in world.bodies {
		if chain.shape.kind != .Chain {
			continue
		}
		for &moving_body in world.bodies {
			if moving_body.kind != .Dynamic || moving_body.shape.kind == .Chain {
				continue
			}
			if moving_body.shape.kind == .Circle {
				_rigid_chain_circle_contacts(world, &chain, &moving_body, delta_time)
			} else {
				_rigid_chain_polygon_contacts(world, &chain, &moving_body, delta_time)
			}
		}
	}
}

@(private)
_rigid_pair_contacts :: proc(world: ^Rigid_World, a, b: ^Rigid_Body, delta_time: f32) {
	if a.shape.kind == .Circle && b.shape.kind == .Circle {
		circle_a := Circle {
			center = a.position,
			radius = a.shape.radius,
		}
		circle_b := Circle {
			center = b.position,
			radius = b.shape.radius,
		}
		contact, hit := collision_circle_circle(circle_a, circle_b)
		if hit {
			_rigid_add_contact(
				world,
				a,
				b,
				contact.normal,
				contact.point,
				contact.depth,
				delta_time,
			)
		}
		return
	}
	if a.shape.kind == .Circle && b.shape.kind == .Polygon {
		normal, point, depth, hit := _rigid_circle_polygon_contact(a^, b^)
		if hit {
			_rigid_add_contact(world, a, b, normal, point, depth, delta_time)
		}
		return
	}
	if a.shape.kind == .Polygon && b.shape.kind == .Circle {
		normal, point, depth, hit := _rigid_circle_polygon_contact(b^, a^)
		if hit {
			_rigid_add_contact(world, b, a, normal, point, depth, delta_time)
		}
		return
	}
	if a.shape.kind == .Polygon && b.shape.kind == .Polygon {
		_rigid_polygon_polygon_contacts(world, a, b, delta_time)
	}
}

// _rigid_polygon_polygon_contacts builds up to two contacts with the reference
// face clipping method. Two points keep a box stack from tipping on one corner.
@(private)
_rigid_polygon_polygon_contacts :: proc(world: ^Rigid_World, a, b: ^Rigid_Body, delta_time: f32) {
	points_a: [RIGID_MAX_POLYGON_POINTS]Vec2
	points_b: [RIGID_MAX_POLYGON_POINTS]Vec2
	for point, index in a.shape.points {
		points_a[index] = rigid_body_world_point(a^, point)
	}
	for point, index in b.shape.points {
		points_b[index] = rigid_body_world_point(b^, point)
	}

	center_a := _rigid_polygon_center(points_a[:len(a.shape.points)])
	center_b := _rigid_polygon_center(points_b[:len(b.shape.points)])

	best_overlap: f32 = 1e30
	reference: ^Rigid_Body
	incident: ^Rigid_Body
	reference_a: Vec2
	reference_b: Vec2
	reference_normal: Vec2
	found := false

	for owner in 0 ..< 2 {
		body := owner == 0 ? a : b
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
			normal := Vec2{edge.y, -edge.x} / length
			// Only a face that points toward the other body can be the
			// reference face. Without this check, the opposite face of the
			// same box can win the SAT tie and put contacts on the wrong side.
			if vec_dot(normal, other_center - body_center) <= 0 {
				continue
			}
			min_a, max_a := _rigid_project_points(points_a[:len(a.shape.points)], normal)
			min_b, max_b := _rigid_project_points(points_b[:len(b.shape.points)], normal)
			overlap := min(max_a, max_b) - max(min_a, min_b)
			if overlap <= 0 {
				return
			}
			if overlap < best_overlap {
				best_overlap = overlap
				reference = body
				incident = owner == 0 ? b : a
				reference_a = p
				reference_b = q
				reference_normal = normal
				found = true
			}
		}
	}
	if !found {
		return
	}

	incident_points :=
		incident == a ? points_a[:len(a.shape.points)] : points_b[:len(b.shape.points)]
	best_dot: f32 = 1e30
	incident_a: Vec2
	incident_b: Vec2
	for index in 0 ..< len(incident_points) {
		p := incident_points[index]
		q := incident_points[(index + 1) % len(incident_points)]
		edge := q - p
		length := vec_length(edge)
		if length <= 1e-6 {
			continue
		}
		normal := Vec2{edge.y, -edge.x} / length
		dot := vec_dot(normal, reference_normal)
		if dot < best_dot {
			best_dot = dot
			incident_a = p
			incident_b = q
		}
	}

	tangent := vec_normalize(reference_b - reference_a)
	first_clip: [2]Vec2
	first_count := _rigid_clip_segment(
		incident_a,
		incident_b,
		-tangent,
		-vec_dot(reference_a, tangent),
		&first_clip,
	)
	if first_count < 2 {
		return
	}
	second_clip: [2]Vec2
	second_count := _rigid_clip_segment(
		first_clip[0],
		first_clip[1],
		tangent,
		vec_dot(reference_b, tangent),
		&second_clip,
	)
	if second_count < 2 {
		return
	}

	added := 0
	for point in second_clip[:second_count] {
		separation := vec_dot(point - reference_a, reference_normal)
		if separation > 0 {
			continue
		}
		_rigid_add_contact(
			world,
			incident,
			reference,
			reference_normal,
			point,
			-separation,
			delta_time,
		)
		added += 1
	}
	if added > 0 {
		return
	}

	contact, hit := collision_polygon_polygon(
		Polygon{points = points_a[:len(a.shape.points)]},
		Polygon{points = points_b[:len(b.shape.points)]},
	)
	if hit {
		_rigid_add_contact(world, a, b, contact.normal, contact.point, contact.depth, delta_time)
	}
}

@(private)
_rigid_polygon_center :: proc(points: []Vec2) -> Vec2 {
	center: Vec2
	for point in points {
		center += point
	}
	return center / f32(len(points))
}

@(private)
_rigid_project_points :: proc(points: []Vec2, axis: Vec2) -> (minimum, maximum: f32) {
	minimum = vec_dot(points[0], axis)
	maximum = minimum
	for point in points[1:] {
		projection := vec_dot(point, axis)
		minimum = min(minimum, projection)
		maximum = max(maximum, projection)
	}
	return
}

// _rigid_clip_segment keeps the part of a segment on the negative side of a
// plane. It returns the number of points written to out.
@(private)
_rigid_clip_segment :: proc(
	a, b: Vec2,
	plane_normal: Vec2,
	plane_offset: f32,
	out: ^[2]Vec2,
) -> int {
	distance_a := vec_dot(a, plane_normal) - plane_offset
	distance_b := vec_dot(b, plane_normal) - plane_offset
	if distance_a <= 0 && distance_b <= 0 {
		out[0] = a
		out[1] = b
		return 2
	}
	if distance_a > 0 && distance_b > 0 {
		return 0
	}
	denominator := distance_a - distance_b
	if abs(denominator) <= 1e-8 {
		return 0
	}
	t := distance_a / denominator
	point := a + (b - a) * t
	if distance_a <= 0 {
		out[0] = a
		out[1] = point
	} else {
		out[0] = point
		out[1] = b
	}
	return 2
}

@(private)
_rigid_circle_polygon_contact :: proc(
	circle_body, polygon_body: Rigid_Body,
) -> (
	contact_normal: Vec2,
	point: Vec2,
	depth: f32,
	hit: bool,
) {
	center := circle_body.position
	radius := circle_body.shape.radius
	points := polygon_body.shape.points
	if len(points) < 3 {
		return {}, {}, 0, false
	}

	max_distance: f32 = -1e30
	closest_edge := -1
	closest_point := Vec2{0, 0}
	closest_normal := Vec2{0, 0}
	local_center := rigid_body_local_point(polygon_body, center)

	for index in 0 ..< len(points) {
		p := points[index]
		q := points[(index + 1) % len(points)]
		edge := q - p
		length := vec_length(edge)
		if length <= 1e-6 {
			continue
		}
		edge_normal := Vec2{edge.y, -edge.x} / length
		distance := vec_dot(local_center - p, edge_normal)
		if distance > radius {
			return {}, {}, 0, false
		}
		if distance > max_distance {
			max_distance = distance
			closest_edge = index
			closest_normal = edge_normal
			t := clamp(vec_dot(local_center - p, edge) / (length * length), 0, 1)
			closest_point = p + edge * t
		}
	}
	if closest_edge < 0 {
		return {}, {}, 0, false
	}

	if max_distance <= 0 {
		// The center is inside the polygon. Push out along the nearest edge.
		world_normal := vec_rotate(closest_normal, polygon_body.rotation)
		world_point := rigid_body_world_point(polygon_body, closest_point)
		return world_normal, world_point, radius - max_distance, true
	}

	world_closest := rigid_body_world_point(polygon_body, closest_point)
	delta := center - world_closest
	distance := vec_length(delta)
	if distance > radius {
		return {}, {}, 0, false
	}
	if distance > 1e-5 {
		contact_normal = delta / distance
	} else {
		contact_normal = vec_rotate(closest_normal, polygon_body.rotation)
	}
	return contact_normal, world_closest, radius - distance, true
}

@(private)
_rigid_chain_circle_contacts :: proc(
	world: ^Rigid_World,
	chain: ^Rigid_Body,
	body: ^Rigid_Body,
	delta_time: f32,
) {
	points := chain.shape.points
	for index in 0 ..< len(points) - 1 {
		p := points[index]
		q := points[index + 1]
		closest := _rigid_closest_point_on_segment(body^.position, p, q)
		delta := body^.position - closest
		distance := vec_length(delta)
		if distance > body^.shape.radius {
			continue
		}
		segment := q - p
		up := vec_normalize(Vec2{segment.y, -segment.x})
		if vec_dot(body^.position - closest, up) < -body^.shape.radius * 0.25 {
			continue
		}
		normal: Vec2
		if distance > 1e-5 {
			normal = delta / distance
		} else {
			normal = up
		}
		if normal.y > 0 {
			normal = -normal
		}
		depth := body^.shape.radius - distance
		_rigid_add_contact(world, body, nil, normal, closest, depth, delta_time)
	}
}

@(private)
_rigid_chain_polygon_contacts :: proc(
	world: ^Rigid_World,
	chain: ^Rigid_Body,
	body: ^Rigid_Body,
	delta_time: f32,
) {
	points := chain.shape.points
	for local in body.shape.points {
		vertex := rigid_body_world_point(body^, local)
		for index in 0 ..< len(points) - 1 {
			p := points[index]
			q := points[index + 1]
			if vertex.x < min(p.x, q.x) || vertex.x > max(p.x, q.x) {
				continue
			}
			if abs(q.x - p.x) <= 1e-5 {
				continue
			}
			t := (vertex.x - p.x) / (q.x - p.x)
			height := p.y + (q.y - p.y) * t
			depth := vertex.y - height
			if depth <= 0 {
				continue
			}
			segment := q - p
			normal := vec_normalize(Vec2{segment.y, -segment.x})
			if normal.y > 0 {
				normal = -normal
			}
			_rigid_add_contact(world, body, nil, normal, vertex, depth, delta_time)
		}
	}
}

@(private)
_rigid_closest_point_on_segment :: proc(point, a, b: Vec2) -> Vec2 {
	segment := b - a
	length_squared := vec_length_squared(segment)
	if length_squared <= 1e-6 {
		return a
	}
	t := clamp(vec_dot(point - a, segment) / length_squared, 0, 1)
	return a + segment * t
}

@(private)
_rigid_add_contact :: proc(
	world: ^Rigid_World,
	a, b: ^Rigid_Body,
	normal: Vec2,
	point: Vec2,
	depth: f32,
	delta_time: f32,
) {
	body_a := a
	body_b := b
	contact_normal := normal
	if body_a == nil || body_a.kind != .Dynamic {
		if body_b != nil && body_b.kind == .Dynamic {
			body_a = b
			body_b = a
			contact_normal = -contact_normal
		} else {
			return
		}
	}
	if depth < 0 {
		return
	}

	contact := Rigid_Contact {
		body_a           = body_a.handle,
		body_b           = body_b != nil ? body_b.handle : RIGID_BODY_HANDLE_NONE,
		normal           = contact_normal,
		point            = point,
		penetration      = depth,
		friction         = body_b != nil ? math.sqrt(body_a.friction * body_b.friction) : body_a.friction,
		restitution_bias = body_b != nil ? max(body_a.restitution, body_b.restitution) : body_a.restitution,
		ra               = point - body_a.position,
		rb               = body_b != nil ? point - body_b.position : Vec2{0, 0},
	}
	_rigid_contact_set_mass(&contact, body_a, body_b)

	// Restitution only applies when the contact is approaching.
	va := _rigid_point_velocity(body_a^, contact.ra)
	vb := body_b != nil ? _rigid_point_velocity(body_b^, contact.rb) : Vec2{0, 0}
	approach := vec_dot(va - vb, normal)
	contact.restitution_bias *= max(-approach, 0)

	append(&world.contacts, contact)
}

@(private)
_rigid_contact_set_mass :: proc(contact: ^Rigid_Contact, a: ^Rigid_Body, b: ^Rigid_Body) {
	ra_cross_n := _rigid_cross(contact.ra, contact.normal)
	rb_cross_n := b != nil ? _rigid_cross(contact.rb, contact.normal) : 0
	normal_k :=
		a.inverse_mass +
		(b != nil ? b.inverse_mass : 0) +
		a.inverse_inertia * ra_cross_n * ra_cross_n +
		(b != nil ? b.inverse_inertia * rb_cross_n * rb_cross_n : 0)
	contact.normal_mass = normal_k > 0 ? 1 / normal_k : 0

	tangent := Vec2{-contact.normal.y, contact.normal.x}
	ra_cross_t := _rigid_cross(contact.ra, tangent)
	rb_cross_t := b != nil ? _rigid_cross(contact.rb, tangent) : 0
	tangent_k :=
		a.inverse_mass +
		(b != nil ? b.inverse_mass : 0) +
		a.inverse_inertia * ra_cross_t * ra_cross_t +
		(b != nil ? b.inverse_inertia * rb_cross_t * rb_cross_t : 0)
	contact.tangent_mass = tangent_k > 0 ? 1 / tangent_k : 0
}

@(private)
_rigid_solve_contact :: proc(world: ^Rigid_World, contact: ^Rigid_Contact, delta_time: f32) {
	a, found_a := rigid_body_get(world, contact.body_a)
	if !found_a {
		return
	}
	b, found_b := rigid_body_get(world, contact.body_b)

	va := _rigid_point_velocity(a^, contact.ra)
	vb := found_b ? _rigid_point_velocity(b^, contact.rb) : Vec2{0, 0}
	relative := va - vb

	virtual_velocity :=
		RIGID_CONTACT_BIAS / delta_time * max(contact.penetration - RIGID_CONTACT_SLOP, 0)
	virtual_velocity = min(virtual_velocity, 200)
	target := virtual_velocity + contact.restitution_bias

	normal_velocity := vec_dot(relative, contact.normal)
	lambda := (target - normal_velocity) * contact.normal_mass
	new_impulse := max(contact.normal_impulse + lambda, 0)
	delta := new_impulse - contact.normal_impulse
	contact.normal_impulse = new_impulse
	_rigid_apply_pair_impulse(a, b, contact.normal * delta, contact.ra, contact.rb)

	va = _rigid_point_velocity(a^, contact.ra)
	vb = found_b ? _rigid_point_velocity(b^, contact.rb) : Vec2{0, 0}
	relative = va - vb
	tangent := Vec2{-contact.normal.y, contact.normal.x}
	tangent_velocity := vec_dot(relative, tangent)
	lambda_t := -tangent_velocity * contact.tangent_mass
	max_friction := contact.friction * contact.normal_impulse
	new_tangent := clamp(contact.tangent_impulse + lambda_t, -max_friction, max_friction)
	delta_t := new_tangent - contact.tangent_impulse
	contact.tangent_impulse = new_tangent
	_rigid_apply_pair_impulse(a, b, tangent * delta_t, contact.ra, contact.rb)
}

@(private)
_rigid_apply_pair_impulse :: proc(a: ^Rigid_Body, b: ^Rigid_Body, impulse: Vec2, ra, rb: Vec2) {
	a.velocity += impulse * a.inverse_mass
	a.angular_velocity += a.inverse_inertia * _rigid_cross(ra, impulse)
	if b != nil && b.kind == .Dynamic {
		b.velocity -= impulse * b.inverse_mass
		b.angular_velocity -= b.inverse_inertia * _rigid_cross(rb, impulse)
	}
}

@(private)
_rigid_apply_joint_springs :: proc(world: ^Rigid_World, delta_time: f32) {
	for &joint in world.joints {
		if joint.kind != .Slider {
			continue
		}
		a, found_a := rigid_body_get(world, joint.body_a)
		b, found_b := rigid_body_get(world, joint.body_b)
		if !found_a || !found_b {
			continue
		}
		ra := vec_rotate(joint.local_anchor_a, a.rotation)
		rb := vec_rotate(joint.local_anchor_b, b.rotation)
		anchor_a := a.position + ra
		anchor_b := b.position + rb
		axis := vec_normalize(vec_rotate(joint.local_axis, a.rotation))
		offset := vec_dot(anchor_b - anchor_a, axis)
		joint.offset = offset

		va := _rigid_point_velocity(a^, ra)
		vb := _rigid_point_velocity(b^, rb)
		axis_velocity := vec_dot(vb - va, axis)
		force := -joint.stiffness * (offset - joint.rest_offset) - joint.damping * axis_velocity
		if offset < joint.min_offset {
			force += -joint.stiffness * 16 * (offset - joint.min_offset)
		}
		if offset > joint.max_offset {
			force += -joint.stiffness * 16 * (offset - joint.max_offset)
		}
		impulse := -axis * (force * delta_time)
		_rigid_apply_pair_impulse(a, b, impulse, ra, rb)
	}
}

@(private)
_rigid_solve_joint :: proc(world: ^Rigid_World, joint: ^Rigid_Joint, delta_time: f32) {
	switch joint.kind {
	case .Revolute:
		_rigid_solve_revolute(world, joint, delta_time)
	case .Slider:
		_rigid_solve_slider(world, joint, delta_time)
	}
}

@(private)
_rigid_solve_slider :: proc(world: ^Rigid_World, joint: ^Rigid_Joint, delta_time: f32) {
	a, found_a := rigid_body_get(world, joint.body_a)
	b, found_b := rigid_body_get(world, joint.body_b)
	if !found_a || !found_b {
		return
	}
	ra := vec_rotate(joint.local_anchor_a, a.rotation)
	rb := vec_rotate(joint.local_anchor_b, b.rotation)
	anchor_a := a.position + ra
	anchor_b := b.position + rb
	axis := vec_normalize(vec_rotate(joint.local_axis, a.rotation))
	delta := anchor_b - anchor_a
	offset := vec_dot(delta, axis)
	perpendicular := delta - axis * offset
	length := vec_length(perpendicular)
	if length <= 1e-4 {
		return
	}
	normal := perpendicular / length

	va := _rigid_point_velocity(a^, ra)
	vb := _rigid_point_velocity(b^, rb)
	relative := vec_dot(vb - va, normal)
	target := -(RIGID_CONTACT_BIAS / delta_time) * length

	rn_a := _rigid_cross(ra, normal)
	rn_b := _rigid_cross(rb, normal)
	effective :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * rn_a * rn_a +
		b.inverse_inertia * rn_b * rn_b
	if effective <= 0 {
		return
	}
	impulse := (relative - target) / effective
	_rigid_apply_pair_impulse(a, b, normal * impulse, ra, rb)
}

@(private)
_rigid_solve_revolute :: proc(world: ^Rigid_World, joint: ^Rigid_Joint, delta_time: f32) {
	a, found_a := rigid_body_get(world, joint.body_a)
	b, found_b := rigid_body_get(world, joint.body_b)
	if !found_a || !found_b {
		return
	}

	ra := vec_rotate(joint.local_anchor_a, a.rotation)
	rb := vec_rotate(joint.local_anchor_b, b.rotation)
	anchor_a := a.position + ra
	anchor_b := b.position + rb
	error := anchor_b - anchor_a

	va := _rigid_point_velocity(a^, ra)
	vb := _rigid_point_velocity(b^, rb)
	relative := va - vb
	target := (RIGID_CONTACT_BIAS / delta_time) * error
	target = {clamp(target.x, -300, 300), clamp(target.y, -300, 300)}
	rhs := target - relative

	k11 :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * ra.y * ra.y +
		b.inverse_inertia * rb.y * rb.y
	k12 := -a.inverse_inertia * ra.x * ra.y - b.inverse_inertia * rb.x * rb.y
	k22 :=
		a.inverse_mass +
		b.inverse_mass +
		a.inverse_inertia * ra.x * ra.x +
		b.inverse_inertia * rb.x * rb.x
	determinant := k11 * k22 - k12 * k12
	if abs(determinant) <= 1e-8 {
		return
	}
	inverse_determinant := 1 / determinant
	impulse := Vec2 {
		(rhs.x * k22 - rhs.y * k12) * inverse_determinant,
		(rhs.y * k11 - rhs.x * k12) * inverse_determinant,
	}
	_rigid_apply_pair_impulse(a, b, impulse, ra, rb)
}
