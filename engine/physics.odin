package engine

import "base:runtime"

// Physics_World owns soft bodies, rigid bodies, joints, and contacts. All
// physics state lives here, and physics_world_step advances it.
Physics_World :: struct {
	// Soft body state.
	particles:            [dynamic]Physics_Particle,
	constraints:          [dynamic]Physics_Constraint,
	edges:                [dynamic]Physics_Edge,
	soft_bodies:          [dynamic]Soft_Body,
	soft_body_slots:      [dynamic]Soft_Body_Slot,
	soft_free_slots:      [dynamic]int,
	// Rigid body state.
	rigid_bodies:         [dynamic]Rigid_Body,
	rigid_joints:         [dynamic]Rigid_Joint,
	rigid_contacts:       [dynamic]Rigid_Contact,
	// gravity is applied to every particle and rigid body in pixels per second
	// squared.
	gravity:              Vec2,
	// damping multiplies soft particle velocity after each substep. 1 keeps all
	// speed.
	damping:              f32,
	substeps:             int,
	soft_iterations:      int,
	rigid_iterations:     int,
	// contact_scratch holds contact indices for physics_collide_particles.
	soft_contact_scratch: [dynamic]int,
	// soft_contact_cache keeps the normal and correction for each touching pair.
	soft_contact_cache:   map[u64]_XPBD_Contact,
	// rigid_solver holds private rigid solver state. Do not modify it.
	rigid_solver:         _Rigid_Physics_World,
	// rigid_enabled lets a scene skip rigid bodies while keeping them for draw.
	rigid_enabled:        bool,
	allocator:            runtime.Allocator,
	// stepping is true inside physics_world_step. Body removal asserts it is false.
	stepping:             bool,
}

// physics_world_init creates an empty world. Call physics_world_destroy when
// done.
physics_world_init :: proc(world: ^Physics_World, allocator := context.allocator) {
	world^ = Physics_World {
		damping          = 1,
		substeps         = PHYSICS_DEFAULT_SUBSTEPS,
		soft_iterations  = PHYSICS_DEFAULT_ITERATIONS,
		rigid_iterations = PHYSICS_RIGID_DEFAULT_ITERATIONS,
		rigid_enabled    = true,
		allocator        = allocator,
	}
	world.particles = make([dynamic]Physics_Particle, 0, 0, allocator)
	world.constraints = make([dynamic]Physics_Constraint, 0, 0, allocator)
	world.edges = make([dynamic]Physics_Edge, 0, 0, allocator)
	world.soft_bodies = make([dynamic]Soft_Body, 0, 0, allocator)
	world.soft_body_slots = make([dynamic]Soft_Body_Slot, 0, 0, allocator)
	world.soft_free_slots = make([dynamic]int, 0, 0, allocator)
	world.soft_contact_scratch = make([dynamic]int, 0, 64, allocator)
	world.soft_contact_cache = make(map[u64]_XPBD_Contact, allocator)
	world.rigid_bodies = make([dynamic]Rigid_Body, 0, 8, allocator)
	world.rigid_joints = make([dynamic]Rigid_Joint, 0, 8, allocator)
	world.rigid_contacts = make([dynamic]Rigid_Contact, 0, 32, allocator)
	_rigid_xpbd_init(&world.rigid_solver, allocator)
}

// physics_world_clear removes every soft and rigid body, joint, and contact but
// keeps the allocated storage.
physics_world_clear :: proc(world: ^Physics_World) {
	for body in world.rigid_bodies {
		delete(body.shape.points, world.allocator)
	}
	clear(&world.particles)
	clear(&world.constraints)
	clear(&world.edges)
	clear(&world.soft_bodies)
	clear(&world.soft_body_slots)
	clear(&world.soft_free_slots)
	clear(&world.soft_contact_scratch)
	clear(&world.soft_contact_cache)
	clear(&world.rigid_bodies)
	clear(&world.rigid_joints)
	clear(&world.rigid_contacts)
	_rigid_xpbd_clear(&world.rigid_solver)
}

// physics_world_destroy frees every array and rigid shape, then zeroes the
// world.
physics_world_destroy :: proc(world: ^Physics_World) {
	physics_world_clear(world)
	delete(world.particles)
	delete(world.constraints)
	delete(world.edges)
	delete(world.soft_bodies)
	delete(world.soft_body_slots)
	delete(world.soft_free_slots)
	delete(world.soft_contact_scratch)
	delete(world.soft_contact_cache)
	delete(world.rigid_bodies)
	delete(world.rigid_joints)
	delete(world.rigid_contacts)
	_rigid_xpbd_destroy(&world.rigid_solver)
	world^ = {}
}

// physics_world_step advances the simulation by delta_time seconds. It steps
// soft constraints, rigid bodies, and the soft-to-rigid coupling in one call.
// A zero or negative delta time is ignored.
physics_world_step :: proc(world: ^Physics_World, delta_time: f32) {
	if !(delta_time > 0) {
		return
	}
	_physics_soft_step(world, delta_time)
	if world.rigid_enabled {
		_rigid_xpbd_step(world, delta_time)
	}
}
