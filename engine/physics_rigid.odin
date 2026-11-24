package engine

import "core:math"
import "core:sort"

// PHYSICS_RIGID_DEFAULT_ITERATIONS is the default position iteration count per
// substep. More iterations make stacks steadier at a higher cost.
PHYSICS_RIGID_DEFAULT_ITERATIONS :: 10
// PHYSICS_RIGID_MAX_POLYGON_POINTS is the largest polygon a rigid body accepts.
PHYSICS_RIGID_MAX_POLYGON_POINTS :: 16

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

// Rigid_Body_Handle identifies one body in a Physics_World. The index stays valid
// until physics_world_clear.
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
	// closed makes a Chain a two-sided loop with a closing segment.
	closed: bool,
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
	// sleeping is true when the body is at rest and the solver skips it.
	sleeping:         bool,
	// sleep_time is how long the body has been below the sleep thresholds.
	sleep_time:       f32,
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

// Soft_Rigid_Joint_Handle identifies one soft-to-rigid joint. The index stays
// valid until physics_world_clear. A removed joint stays in the list with
// `removed` set, so other handles keep their index.
Soft_Rigid_Joint_Handle :: struct {
	index: int,
}

// SOFT_RIGID_JOINT_HANDLE_NONE is the invalid soft-to-rigid joint handle.
SOFT_RIGID_JOINT_HANDLE_NONE :: Soft_Rigid_Joint_Handle {
	index = -1,
}

// Soft_Rigid_Joint keeps one soft particle at a local point on a rigid body.
// The particle and the body share the position correction by inverse mass.
Soft_Rigid_Joint :: struct {
	soft_body:      Soft_Body_Handle,
	// particle_index is relative to the soft body's first particle.
	particle_index: int,
	rigid_body:     Rigid_Body_Handle,
	// local_anchor is in the rigid body's local space.
	local_anchor:   Vec2,
	// removed marks a joint that no longer acts. The slot is not reused.
	removed:        bool,
}

// Rigid_Contact is one contact point generated for a step. The XPBD solver
// keeps its own anchors and response values in private storage.
Rigid_Contact :: struct {
	// body_a is dynamic. body_b is dynamic or RIGID_BODY_HANDLE_NONE for a chain.
	body_a:      Rigid_Body_Handle,
	body_b:      Rigid_Body_Handle,
	// normal points from body_b to body_a.
	normal:      Vec2,
	point:       Vec2,
	penetration: f32,
	friction:    f32,
}

// physics_rigid_add_circle adds a circle body. The position is the center of mass.
@(require_results)
physics_rigid_add_circle :: proc(
	world: ^Physics_World,
	position: Vec2,
	radius: f32,
	mass: f32,
	kind: Rigid_Body_Kind = .Dynamic,
	friction: f32 = 0.5,
	restitution: f32 = 0,
) -> Rigid_Body_Handle {
	assert(radius > 0, "physics_rigid_add_circle: radius must be > 0")
	assert(kind == .Static || mass > 0, "physics_rigid_add_circle: mass must be > 0")

	body := Rigid_Body {
		kind = kind,
		shape = {kind = .Circle, radius = radius},
		position = position,
		friction = friction,
		restitution = restitution,
	}
	_rigid_body_set_mass(&body, mass)
	body.handle = Rigid_Body_Handle {
		index = len(world.rigid_bodies),
	}
	append(&world.rigid_bodies, body)
	return body.handle
}

// physics_rigid_add_polygon adds a convex polygon body. points are local positions
// and must contain 3 to PHYSICS_RIGID_MAX_POLYGON_POINTS vertices. The body origin is
// the center of mass, so center the points before the call. The points are
// copied into the world allocator.
@(require_results)
physics_rigid_add_polygon :: proc(
	world: ^Physics_World,
	position: Vec2,
	points: []Vec2,
	mass: f32,
	kind: Rigid_Body_Kind = .Dynamic,
	friction: f32 = 0.5,
	restitution: f32 = 0,
) -> Rigid_Body_Handle {
	assert(
		len(points) >= 3 && len(points) <= PHYSICS_RIGID_MAX_POLYGON_POINTS,
		"physics_rigid_add_polygon: points must be 3 to PHYSICS_RIGID_MAX_POLYGON_POINTS",
	)
	assert(kind == .Static || mass > 0, "physics_rigid_add_polygon: mass must be > 0")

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
		index = len(world.rigid_bodies),
	}
	append(&world.rigid_bodies, body)
	return body.handle
}

// Rigid_Chain_Topology selects whether a static chain is an open one-sided path
// or a closed two-sided loop.
Rigid_Chain_Topology :: enum {
	Open,
	Closed,
}

// physics_rigid_add_chain adds a static surface. points are world positions.
// Open chains are one-sided: contacts push dynamic bodies above the surface.
// Closed chains are two-sided loops with a closing segment.
@(require_results)
physics_rigid_add_chain :: proc(
	world: ^Physics_World,
	points: []Vec2,
	topology := Rigid_Chain_Topology.Open,
) -> Rigid_Body_Handle {
	assert(len(points) >= 2, "physics_rigid_add_chain: points must have at least 2 entries")
	cloned := make([]Vec2, len(points), world.allocator)
	copy(cloned, points)
	body := Rigid_Body {
		kind = .Static,
		shape = {kind = .Chain, points = cloned, closed = topology == .Closed},
		inverse_mass = 0,
		inverse_inertia = 0,
	}
	body.handle = Rigid_Body_Handle {
		index = len(world.rigid_bodies),
	}
	append(&world.rigid_bodies, body)
	return body.handle
}

// physics_rigid_get returns the body for a handle.
physics_rigid_get :: proc(
	world: ^Physics_World,
	handle: Rigid_Body_Handle,
) -> (
	body: ^Rigid_Body,
	found: bool,
) {
	if handle.index < 0 || handle.index >= len(world.rigid_bodies) {
		return nil, false
	}
	return &world.rigid_bodies[handle.index], true
}

// physics_rigid_world_point converts a local point to world space.
physics_rigid_world_point :: proc(body: Rigid_Body, local: Vec2) -> Vec2 {
	return body.position + vec_rotate(local, body.rotation)
}

// physics_rigid_local_point converts a world point to local space.
physics_rigid_local_point :: proc(body: Rigid_Body, world: Vec2) -> Vec2 {
	return vec_rotate(world - body.position, -body.rotation)
}

@(private)
_rigid_wake_body :: proc(body: ^Rigid_Body) {
	if body.kind == .Static {
		return
	}
	body.sleeping = false
	body.sleep_time = 0
}

// physics_rigid_wake wakes a sleeping body. Call it after you change a body
// directly instead of through an apply procedure.
physics_rigid_wake :: proc(world: ^Physics_World, handle: Rigid_Body_Handle) -> bool {
	body, found := physics_rigid_get(world, handle)
	if !found {
		return false
	}
	_rigid_wake_body(body)
	return true
}

// physics_rigid_apply_impulse adds an impulse at a world point. It wakes the
// body.
physics_rigid_apply_impulse :: proc(body: ^Rigid_Body, impulse: Vec2, world_point: Vec2) {
	if body.kind == .Static {
		return
	}
	_rigid_wake_body(body)
	body.velocity += impulse * body.inverse_mass
	body.angular_velocity +=
		body.inverse_inertia * _rigid_cross(world_point - body.position, impulse)
}

// physics_rigid_apply_angular_impulse adds an angular impulse. It wakes the
// body.
physics_rigid_apply_angular_impulse :: proc(body: ^Rigid_Body, impulse: f32) {
	if body.kind == .Static {
		return
	}
	_rigid_wake_body(body)
	body.angular_velocity += impulse * body.inverse_inertia
}

// physics_rigid_apply_torque adds torque for delta_time seconds.
physics_rigid_apply_torque :: proc(body: ^Rigid_Body, torque: f32, delta_time: f32) {
	physics_rigid_apply_angular_impulse(body, torque * delta_time)
}

// physics_joint_add_revolute joins two bodies at a world point. The bodies may
// rotate around the point. The joint also turns off collision between the pair.
physics_joint_add_revolute :: proc(
	world: ^Physics_World,
	body_a: Rigid_Body_Handle,
	body_b: Rigid_Body_Handle,
	world_anchor: Vec2,
) -> bool {
	a, found_a := physics_rigid_get(world, body_a)
	b, found_b := physics_rigid_get(world, body_b)
	if !found_a || !found_b {
		return false
	}
	append(
		&world.rigid_joints,
		Rigid_Joint {
			kind = .Revolute,
			body_a = body_a,
			body_b = body_b,
			local_anchor_a = physics_rigid_local_point(a^, world_anchor),
			local_anchor_b = physics_rigid_local_point(b^, world_anchor),
		},
	)
	return true
}

// physics_joint_add_slider keeps the body_b anchor on a line through the body_a
// anchor along world_axis, and adds a spring along that line. The travel is
// clamped softly to min_offset and max_offset. The wheel may still rotate.
physics_joint_add_slider :: proc(
	world: ^Physics_World,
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
	a, found_a := physics_rigid_get(world, body_a)
	b, found_b := physics_rigid_get(world, body_b)
	if !found_a || !found_b {
		return false
	}
	axis := vec_normalize(world_axis)
	if vec_length(axis) <= 0.0001 {
		return false
	}
	append(
		&world.rigid_joints,
		Rigid_Joint {
			kind = .Slider,
			body_a = body_a,
			body_b = body_b,
			local_anchor_a = physics_rigid_local_point(a^, world_anchor_a),
			local_anchor_b = physics_rigid_local_point(b^, world_anchor_b),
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

// physics_joint_add_soft_rigid keeps one soft particle at the local_anchor of a
// rigid body. Both sides share the correction by inverse mass. The joint runs
// inside every substep and wipes its error in a few iterations. It returns
// false for a stale body handle or a particle index outside the soft body.
@(require_results)
physics_joint_add_soft_rigid :: proc(
	world: ^Physics_World,
	soft_handle: Soft_Body_Handle,
	particle_index: int,
	rigid_handle: Rigid_Body_Handle,
	local_anchor: Vec2,
) -> (
	handle: Soft_Rigid_Joint_Handle,
	ok: bool,
) {
	soft, found_soft := physics_soft_get(world, soft_handle)
	if !found_soft || particle_index < 0 || particle_index >= soft.particle_count {
		return SOFT_RIGID_JOINT_HANDLE_NONE, false
	}
	if _, found_rigid := physics_rigid_get(world, rigid_handle); !found_rigid {
		return SOFT_RIGID_JOINT_HANDLE_NONE, false
	}
	handle = Soft_Rigid_Joint_Handle {
		index = len(world.soft_rigid_joints),
	}
	append(
		&world.soft_rigid_joints,
		Soft_Rigid_Joint {
			soft_body = soft_handle,
			particle_index = particle_index,
			rigid_body = rigid_handle,
			local_anchor = local_anchor,
		},
	)
	return handle, true
}

// physics_joint_remove_soft_rigid stops a soft-to-rigid joint. It returns false
// for an unknown or already removed handle. Call it between steps, never inside
// physics_world_step.
physics_joint_remove_soft_rigid :: proc(
	world: ^Physics_World,
	handle: Soft_Rigid_Joint_Handle,
) -> bool {
	assert(
		!world.stepping,
		"physics_joint_remove_soft_rigid: remove a joint between steps, not inside physics_world_step",
	)
	if handle.index < 0 || handle.index >= len(world.soft_rigid_joints) {
		return false
	}
	joint := &world.soft_rigid_joints[handle.index]
	if joint.removed {
		return false
	}
	joint.removed = true
	return true
}

// physics_collide_soft_rigid resolves soft particles against rigid circles
// and polygons. It is a two-way, sequential coupling: the particle and a
// dynamic body share the position correction and the impulse. Chain bodies are
// skipped because the XPBD solver owns its terrain collision. Call it after
// physics_world_step.
@(private)
physics_collide_soft_rigid :: proc(world: ^Physics_World, friction: f32 = 0.2) {
	for &particle in world.particles {
		if particle.inverse_mass <= 0 {
			continue
		}
		for &body in world.rigid_bodies {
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
			soft_body_index := particle.body_index
			if soft_body_index >= 0 && world.soft_bodies[soft_body_index].sleeping {
				if !_rigid_body_is_moving(world, &body) {
					continue
				}
				_soft_body_wake(world, soft_body_index)
			} else if body.kind == .Dynamic && body.sleeping {
				if soft_body_index >= 0 && !_soft_body_is_moving(world, soft_body_index) {
					continue
				}
				_rigid_wake_body(&body)
			}

			r := contact_point - body.position
			inverse_mass_body: f32
			inverse_inertia_body: f32
			if body.kind == .Dynamic {
				inverse_mass_body = body.inverse_mass
				inverse_inertia_body = body.inverse_inertia
			}
			cross_normal := _rigid_cross(r, normal)
			body_weight := inverse_mass_body + inverse_inertia_body * cross_normal * cross_normal
			weight := particle.inverse_mass + body_weight
			if weight <= 0 {
				continue
			}

			// Share the overlap correction by inverse mass. A static body
			// leaves the whole correction to the particle.
			correction := penetration / weight
			particle.position += normal * (correction * particle.inverse_mass)
			if body.kind == .Dynamic {
				body.position -= normal * (correction * inverse_mass_body)
				body.rotation -= inverse_inertia_body * cross_normal * correction
			}

			// Cancel the approach velocity and share the impulse.
			body_velocity := Vec2{}
			if body.kind == .Dynamic {
				body_velocity = _rigid_point_velocity(body, r)
			}
			relative := particle.velocity - body_velocity
			normal_velocity := vec_dot(relative, normal)
			if normal_velocity < 0 {
				impulse := -normal_velocity / weight
				vector := normal * impulse
				particle.velocity += vector * particle.inverse_mass
				if body.kind == .Dynamic {
					body.velocity -= vector * inverse_mass_body
					body.angular_velocity -= inverse_inertia_body * _rigid_cross(r, vector)
				}
			}

			// Viscous friction, also shared.
			tangent := Vec2{-normal.y, normal.x}
			body_velocity = Vec2{}
			if body.kind == .Dynamic {
				body_velocity = _rigid_point_velocity(body, r)
			}
			relative = particle.velocity - body_velocity
			tangent_velocity := vec_dot(relative, tangent)
			if abs(tangent_velocity) <= 1e-4 {
				continue
			}
			cross_tangent := _rigid_cross(r, tangent)
			body_tangent_weight :=
				inverse_mass_body + inverse_inertia_body * cross_tangent * cross_tangent
			tangent_weight := particle.inverse_mass + body_tangent_weight
			if tangent_weight <= 0 {
				continue
			}
			impulse := -tangent_velocity / tangent_weight * clamp(friction, 0, 1)
			vector := tangent * impulse
			particle.velocity += vector * particle.inverse_mass
			if body.kind == .Dynamic {
				body.velocity -= vector * inverse_mass_body
				body.angular_velocity -= inverse_inertia_body * _rigid_cross(r, vector)
			}
		}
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
_rigid_bodies_joined :: proc(world: ^Physics_World, a, b: Rigid_Body_Handle) -> bool {
	for joint in world.rigid_joints {
		if (joint.body_a.index == a.index && joint.body_b.index == b.index) ||
		   (joint.body_a.index == b.index && joint.body_b.index == a.index) {
			return true
		}
	}
	return false
}

@(private)
_rigid_body_bounding_radius :: proc(body: Rigid_Body) -> f32 {
	switch body.shape.kind {
	case .Circle:
		return body.shape.radius
	case .Polygon:
		radius: f32
		for point in body.shape.points {
			radius = max(radius, vec_length(point))
		}
		return radius
	case .Chain:
		return 0
	}
	return 0
}

@(private)
_rigid_ensure_hash :: proc(world: ^Physics_World, count: int) {
	if count <= world.rigid_hash_capacity {
		return
	}
	if world.rigid_hash_capacity > 0 {
		spatial_hash_destroy(&world.rigid_spatial_hash)
	}
	capacity := max(count, 32)
	spatial_hash_init(
		&world.rigid_spatial_hash,
		world.rigid_hash_cell_size,
		capacity,
		world.allocator,
	)
	world.rigid_hash_capacity = capacity
}

// _rigid_prepare_broad_phase fills the dynamic body hash and returns the
// largest dynamic bounding radius.
// _RIGID_STATIC_LARGE_RADIUS is the bounding radius above which a static body
// is checked linearly instead of through the static hash.
@(private)
_RIGID_STATIC_LARGE_RADIUS :: 256

@(private)
_Rigid_Sweep_Box :: struct {
	index: int,
	min_x: f32,
	max_x: f32,
	min_y: f32,
	max_y: f32,
}

@(private)
_rigid_sweep_box :: proc(body: Rigid_Body, index: int) -> _Rigid_Sweep_Box {
	radius := _rigid_body_bounding_radius(body)
	return {
		index = index,
		min_x = body.position.x - radius,
		max_x = body.position.x + radius,
		min_y = body.position.y - radius,
		max_y = body.position.y + radius,
	}
}

@(private)
_rigid_prepare_large_sweep :: proc(world: ^Physics_World) {
	boxes := &world.rigid_large_boxes
	clear(boxes)
	for static_index in world.rigid_large_statics {
		body := &world.rigid_bodies[static_index]
		append(boxes, _rigid_sweep_box(body^, static_index))
	}
	sort.quick_sort_proc(boxes[:], proc(left, right: _Rigid_Sweep_Box) -> int {
		if left.min_x < right.min_x {
			return -1
		}
		if left.min_x > right.min_x {
			return 1
		}
		return 0
	})

	dynamics := &world.rigid_dynamic_boxes
	clear(dynamics)
	for &body, index in world.rigid_bodies {
		if body.kind != .Dynamic || body.shape.kind == .Chain {
			continue
		}
		if body.sleeping {
			continue
		}
		append(dynamics, _rigid_sweep_box(body, index))
	}
	sort.quick_sort_proc(dynamics[:], proc(left, right: _Rigid_Sweep_Box) -> int {
		if left.min_x < right.min_x {
			return -1
		}
		if left.min_x > right.min_x {
			return 1
		}
		return 0
	})
}

@(private)
_rigid_large_static_contacts :: proc(world: ^Physics_World, delta_time: f32) {
	boxes := &world.rigid_large_boxes
	dynamics := &world.rigid_dynamic_boxes
	if len(boxes) == 0 || len(dynamics) == 0 {
		return
	}
	active := &world.rigid_sweep_active
	clear(active)
	cursor := 0
	for dynamic_box in dynamics {
		for cursor < len(boxes) && boxes[cursor].min_x <= dynamic_box.max_x {
			append(active, cursor)
			cursor += 1
		}
		index := 0
		for index < len(active) {
			box := boxes[active[index]]
			if box.max_x < dynamic_box.min_x {
				unordered_remove(active, index)
			} else {
				index += 1
			}
		}
		dynamic_body := &world.rigid_bodies[dynamic_box.index]
		for box_index in active {
			box := boxes[box_index]
			if box.min_x > dynamic_box.max_x || box.max_x < dynamic_box.min_x {
				continue
			}
			if box.min_y > dynamic_box.max_y || box.max_y < dynamic_box.min_y {
				continue
			}
			static_body := &world.rigid_bodies[box.index]
			if _rigid_bodies_joined(world, static_body.handle, dynamic_body.handle) {
				continue
			}
			_rigid_pair_contacts(world, static_body, dynamic_body, delta_time)
		}
	}
}

@(private)
_rigid_ensure_static_hash :: proc(world: ^Physics_World, count: int) {
	if count <= world.rigid_static_hash_capacity {
		return
	}
	if world.rigid_static_hash_capacity > 0 {
		spatial_hash_destroy(&world.rigid_static_hash)
	}
	capacity := max(count, 32)
	spatial_hash_init(
		&world.rigid_static_hash,
		world.rigid_static_hash_cell_size,
		capacity,
		world.allocator,
	)
	world.rigid_static_hash_capacity = capacity
}

// _rigid_prepare_static_broad_phase builds the small static hash and the large
// static list. It returns the largest small static radius.
@(private)
_rigid_prepare_static_broad_phase :: proc(world: ^Physics_World) -> f32 {
	small_count := 0
	maximum_small_radius: f32
	for &body in world.rigid_bodies {
		if body.kind != .Static || body.shape.kind == .Chain {
			continue
		}
		radius := _rigid_body_bounding_radius(body)
		if radius > _RIGID_STATIC_LARGE_RADIUS {
			continue
		}
		small_count += 1
		maximum_small_radius = max(maximum_small_radius, radius)
	}

	_rigid_ensure_static_hash(world, small_count)
	if world.rigid_static_hash_capacity > 0 {
		spatial_hash_clear(&world.rigid_static_hash)
	}
	clear(&world.rigid_large_statics)
	for &body, index in world.rigid_bodies {
		if body.kind != .Static || body.shape.kind == .Chain {
			continue
		}
		radius := _rigid_body_bounding_radius(body)
		if radius > _RIGID_STATIC_LARGE_RADIUS {
			append(&world.rigid_large_statics, index)
			continue
		}
		if !spatial_hash_insert(&world.rigid_static_hash, body.position, index) {
			break
		}
	}
	return maximum_small_radius
}

@(private)
_rigid_prepare_broad_phase :: proc(world: ^Physics_World) -> f32 {
	count := 0
	maximum_radius: f32
	for &body in world.rigid_bodies {
		if body.kind != .Dynamic || body.shape.kind == .Chain {
			continue
		}
		count += 1
		maximum_radius = max(maximum_radius, _rigid_body_bounding_radius(body))
	}
	_rigid_ensure_hash(world, count)
	if count == 0 {
		return 0
	}
	spatial_hash_clear(&world.rigid_spatial_hash)
	for &body, index in world.rigid_bodies {
		if body.kind != .Dynamic || body.shape.kind == .Chain {
			continue
		}
		if !spatial_hash_insert(&world.rigid_spatial_hash, body.position, index) {
			break
		}
	}
	return maximum_radius
}

@(private)
_rigid_world_generate_contacts :: proc(world: ^Physics_World, delta_time: f32) {
	maximum_dynamic_radius := _rigid_prepare_broad_phase(world)

	maximum_small_static_radius := _rigid_prepare_static_broad_phase(world)

	// Static against dynamic first, so ground contacts keep their order. Large
	// statics sweep against the sorted dynamic boxes; small statics use the
	// static hash.
	_rigid_prepare_large_sweep(world)
	_rigid_large_static_contacts(world, delta_time)

	if maximum_small_static_radius > 0 {
		for &dynamic_body in world.rigid_bodies {
			if dynamic_body.kind != .Dynamic || dynamic_body.shape.kind == .Chain {
				continue
			}
			if dynamic_body.sleeping {
				continue
			}
			dynamic_radius := _rigid_body_bounding_radius(dynamic_body)
			extent := dynamic_radius + maximum_small_static_radius
			clear(&world.rigid_static_contact_scratch)
			query := Rect {
				dynamic_body.position.x - extent,
				dynamic_body.position.y - extent,
				extent * 2,
				extent * 2,
			}
			spatial_hash_query(
				&world.rigid_static_hash,
				query,
				&world.rigid_static_contact_scratch,
			)
			for static_index in world.rigid_static_contact_scratch {
				static_body := &world.rigid_bodies[static_index]
				static_radius := _rigid_body_bounding_radius(static_body^)
				reach := static_radius + dynamic_radius
				if vec_length_squared(dynamic_body.position - static_body.position) >
				   reach * reach {
					continue
				}
				if _rigid_bodies_joined(world, static_body.handle, dynamic_body.handle) {
					continue
				}
				_rigid_pair_contacts(world, static_body, &dynamic_body, delta_time)
			}
		}
	}

	// Dynamic against dynamic through the spatial hash.
	if maximum_dynamic_radius > 0 {
		for &a, a_index in world.rigid_bodies {
			if a.kind != .Dynamic || a.shape.kind == .Chain {
				continue
			}
			radius_a := _rigid_body_bounding_radius(a)
			extent := radius_a + maximum_dynamic_radius
			clear(&world.rigid_contact_scratch)
			query := Rect{a.position.x - extent, a.position.y - extent, extent * 2, extent * 2}
			spatial_hash_query(&world.rigid_spatial_hash, query, &world.rigid_contact_scratch)
			for b_index in world.rigid_contact_scratch {
				if b_index <= a_index {
					continue
				}
				b := &world.rigid_bodies[b_index]
				if b.kind != .Dynamic || b.shape.kind == .Chain {
					continue
				}
				radius_b := _rigid_body_bounding_radius(b^)
				reach := radius_a + radius_b
				if vec_length_squared(b.position - a.position) > reach * reach {
					continue
				}
				if _rigid_bodies_joined(world, a.handle, b.handle) {
					continue
				}
				if a.sleeping && b.sleeping {
					continue
				}
				if a.sleeping && _rigid_body_is_moving(world, b) {
					_rigid_wake_body(&a)
				}
				if b.sleeping && _rigid_body_is_moving(world, &a) {
					_rigid_wake_body(b)
				}
				_rigid_pair_contacts(world, &a, b, delta_time)
			}
		}
	}

	for &chain in world.rigid_bodies {
		if chain.shape.kind != .Chain {
			continue
		}
		for &moving_body in world.rigid_bodies {
			if moving_body.kind != .Dynamic || moving_body.shape.kind == .Chain {
				continue
			}
			if moving_body.sleeping {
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
_rigid_pair_contacts :: proc(world: ^Physics_World, a, b: ^Rigid_Body, delta_time: f32) {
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
_rigid_polygon_polygon_contacts :: proc(
	world: ^Physics_World,
	a, b: ^Rigid_Body,
	delta_time: f32,
) {
	points_a: [PHYSICS_RIGID_MAX_POLYGON_POINTS]Vec2
	points_b: [PHYSICS_RIGID_MAX_POLYGON_POINTS]Vec2
	for point, index in a.shape.points {
		points_a[index] = physics_rigid_world_point(a^, point)
	}
	for point, index in b.shape.points {
		points_b[index] = physics_rigid_world_point(b^, point)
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
	local_center := physics_rigid_local_point(polygon_body, center)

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
		world_point := physics_rigid_world_point(polygon_body, closest_point)
		return world_normal, world_point, radius - max_distance, true
	}

	world_closest := physics_rigid_world_point(polygon_body, closest_point)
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
_RIGID_CHAIN_POINT_RADIUS :: 1.0

@(private)
_rigid_chain_circle_contacts :: proc(
	world: ^Physics_World,
	chain: ^Rigid_Body,
	body: ^Rigid_Body,
	delta_time: f32,
) {
	points := chain.shape.points
	segment_count := len(points) - 1
	if chain.shape.closed {
		segment_count = len(points)
	}
	for index in 0 ..< segment_count {
		p := points[index]
		q := points[(index + 1) % len(points)]
		closest := _rigid_closest_point_on_segment(body^.position, p, q)
		delta := body^.position - closest
		distance := vec_length(delta)
		if distance > body^.shape.radius {
			continue
		}
		segment := q - p
		up := vec_normalize(Vec2{segment.y, -segment.x})
		if chain.shape.closed {
			normal := up
			if distance > 1e-5 {
				normal = delta / distance
			} else if vec_dot(delta, up) < 0 {
				normal = -up
			}
			depth := body^.shape.radius - distance
			_rigid_add_contact(world, body, nil, normal, closest, depth, delta_time)
			continue
		}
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
	world: ^Physics_World,
	chain: ^Rigid_Body,
	body: ^Rigid_Body,
	delta_time: f32,
) {
	points := chain.shape.points
	segment_count := len(points) - 1
	if chain.shape.closed {
		segment_count = len(points)
	}
	for local in body.shape.points {
		vertex := physics_rigid_world_point(body^, local)
		for index in 0 ..< segment_count {
			p := points[index]
			q := points[(index + 1) % len(points)]
			if chain.shape.closed {
				closest := _rigid_closest_point_on_segment(vertex, p, q)
				delta := vertex - closest
				distance := vec_length(delta)
				if distance > _RIGID_CHAIN_POINT_RADIUS {
					continue
				}
				normal: Vec2
				if distance > 1e-5 {
					normal = delta / distance
				} else {
					normal = body.position - closest
					normal_length := vec_length(normal)
					if normal_length > 1e-5 {
						normal /= normal_length
					} else {
						normal = vec_normalize(Vec2{q.y - p.y, p.x - q.x})
					}
				}
				depth := _RIGID_CHAIN_POINT_RADIUS - distance
				_rigid_add_contact(world, body, nil, normal, vertex, depth, delta_time)
				continue
			}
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
	world: ^Physics_World,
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

	append(
		&world.rigid_contacts,
		Rigid_Contact {
			body_a = body_a.handle,
			body_b = body_b != nil ? body_b.handle : RIGID_BODY_HANDLE_NONE,
			normal = contact_normal,
			point = point,
			penetration = depth,
			friction = body_b != nil ? math.sqrt(body_a.friction * body_b.friction) : body_a.friction,
		},
	)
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
_rigid_apply_joint_springs :: proc(world: ^Physics_World, delta_time: f32) {
	for &joint in world.rigid_joints {
		if joint.kind != .Slider {
			continue
		}
		if _rigid_joint_dormant(world, &joint) {
			continue
		}
		a, found_a := physics_rigid_get(world, joint.body_a)
		b, found_b := physics_rigid_get(world, joint.body_b)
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
		debug_assert_finite(body.position.x, "rigid body position.x")
		debug_assert_finite(body.position.y, "rigid body position.y")
		debug_assert_finite(body.velocity.x, "rigid body velocity.x")
		debug_assert_finite(body.velocity.y, "rigid body velocity.y")
		debug_assert_finite(body.angular_velocity, "rigid body angular_velocity")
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
	points_a: [PHYSICS_RIGID_MAX_POLYGON_POINTS]Vec2
	points_b: [PHYSICS_RIGID_MAX_POLYGON_POINTS]Vec2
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

// _SOFT_RIGID_JOINT_WAKE_DISTANCE is the joint error in pixels that wakes a
// sleeping body. A smaller error means the pair is at rest.
@(private)
_SOFT_RIGID_JOINT_WAKE_DISTANCE :: 2.0

// _rigid_wake_soft_rigid_joints wakes the sleeping side of a soft-to-rigid
// joint when the joint is stretched. A resting pair can sleep together.
@(private)
_rigid_wake_soft_rigid_joints :: proc(world: ^Physics_World) {
	for &joint in world.soft_rigid_joints {
		if joint.removed {
			continue
		}
		soft, found_soft := physics_soft_get(world, joint.soft_body)
		rigid, found_rigid := physics_rigid_get(world, joint.rigid_body)
		if !found_soft || !found_rigid {
			continue
		}
		if joint.particle_index < 0 || joint.particle_index >= soft.particle_count {
			continue
		}
		if soft.sleeping == rigid.sleeping {
			continue
		}
		particle := world.particles[soft.particle_start + joint.particle_index].position
		anchor := physics_rigid_world_point(rigid^, joint.local_anchor)
		if vec_distance(particle, anchor) <= _SOFT_RIGID_JOINT_WAKE_DISTANCE {
			continue
		}
		if soft.sleeping {
			_soft_body_wake(world, world.particles[soft.particle_start].body_index)
		}
		if rigid.sleeping {
			_rigid_wake_body(rigid)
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

// _rigid_xpbd_solve runs rigid joints, soft-to-rigid joints, and contacts for
// one substep.
_rigid_xpbd_solve :: proc(world: ^Physics_World, _substep_time: f32) {
	_rigid_wake_jointed_bodies(world)
	_rigid_wake_soft_rigid_joints(world)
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
		for &joint in world.soft_rigid_joints {
			_rigid_xpbd_solve_soft_rigid(world, &joint)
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

// _rigid_xpbd_solve_soft_rigid pulls one soft particle to the world anchor of a
// rigid body. Both sides share the correction by inverse mass and inertia.
@(private)
_rigid_xpbd_solve_soft_rigid :: proc(world: ^Physics_World, joint: ^Soft_Rigid_Joint) {
	if joint.removed {
		return
	}
	soft, found_soft := physics_soft_get(world, joint.soft_body)
	if !found_soft || joint.particle_index < 0 || joint.particle_index >= soft.particle_count {
		return
	}
	rigid, found_rigid := physics_rigid_get(world, joint.rigid_body)
	if !found_rigid {
		return
	}
	if soft.sleeping && (rigid.kind != .Dynamic || rigid.sleeping) {
		return
	}
	particle := &world.particles[soft.particle_start + joint.particle_index]
	anchor := physics_rigid_world_point(rigid^, joint.local_anchor)
	delta := anchor - particle.position
	distance := vec_length(delta)
	if distance <= 1e-6 {
		return
	}
	normal := delta / distance
	r := anchor - rigid.position
	cross_normal := _rigid_cross(r, normal)
	rigid_weight: f32
	if rigid.kind == .Dynamic {
		rigid_weight = rigid.inverse_mass + rigid.inverse_inertia * cross_normal * cross_normal
	}
	weight := particle.inverse_mass + rigid_weight
	if weight <= 0 {
		return
	}
	correction := distance / weight
	particle.position += normal * (correction * particle.inverse_mass)
	if rigid.kind == .Dynamic {
		rigid.position -= normal * (correction * rigid.inverse_mass)
		rigid.rotation -= rigid.inverse_inertia * cross_normal * correction
	}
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
