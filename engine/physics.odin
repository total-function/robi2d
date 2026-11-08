package engine

import "base:runtime"

// Physics_Terrain describes a game tile grid for soft particle collision. Set
// is_solid to nil to disable it. user_data is passed back to is_solid unchanged.
Physics_Terrain :: struct {
	user_data:       rawptr,
	tile_size:       f32,
	particle_radius: f32,
	friction:        f32,
	is_solid:        proc(user_data: rawptr, tile_x, tile_y: int) -> bool,
}

// Physics_World owns soft bodies, rigid bodies, joints, and contacts. All
// physics state lives here, and physics_world_step advances it.
Physics_World :: struct {
	// Soft body state.
	particles:                    [dynamic]Physics_Particle,
	constraints:                  [dynamic]Physics_Constraint,
	edges:                        [dynamic]Physics_Edge,
	soft_bodies:                  [dynamic]Soft_Body,
	soft_body_slots:              [dynamic]Soft_Body_Slot,
	soft_free_slots:              [dynamic]int,
	// Rigid body state.
	rigid_bodies:                 [dynamic]Rigid_Body,
	rigid_joints:                 [dynamic]Rigid_Joint,
	soft_rigid_joints:            [dynamic]Soft_Rigid_Joint,
	rigid_contacts:               [dynamic]Rigid_Contact,
	// gravity is applied to every particle and rigid body in pixels per second
	// squared.
	gravity:                      Vec2,
	// damping multiplies soft particle velocity after each substep. 1 keeps all
	// speed.
	damping:                      f32,
	substeps:                     int,
	soft_iterations:              int,
	rigid_iterations:             int,
	// contact_scratch holds contact indices for physics_collide_particles.
	soft_contact_scratch:         [dynamic]int,
	// soft_contact_cache keeps the normal and correction for each touching pair.
	soft_contact_cache:           map[u64]_XPBD_Contact,
	// Soft contact settings. The step runs the enabled passes once per fixed
	// step, after the substep loop.
	soft_self_collision:          bool,
	soft_restitution:             f32,
	soft_correction_factor:       f32,
	soft_max_particle_radius:     f32,
	soft_collide_particles:       bool,
	soft_collide_blobs:           bool,
	soft_collide_edges:           bool,
	soft_spatial_hash:            Spatial_Hash(int),
	soft_hash_capacity:           int,
	soft_hash_cell_size:          f32,
	// soft_edge_boxes holds edge AABBs for the self-collision sweep.
	soft_edge_boxes:              [dynamic]_Soft_Edge_Box,
	// Soft sleeping. A body below soft_sleep_speed for soft_sleep_time sleeps
	// until a particle move, contact, coupling, or scene action wakes it.
	soft_sleep_enabled:           bool,
	soft_sleep_speed:             f32,
	soft_sleep_time:              f32,
	soft_island_pairs:            [dynamic][2]int,
	soft_island_parent:           [dynamic]int,
	soft_island_timer:            [dynamic]f32,
	soft_island_speed:            [dynamic]f32,
	soft_island_sleeping:         [dynamic]bool,
	// Rigid broad phase. The hash holds dynamic body centers.
	rigid_spatial_hash:           Spatial_Hash(int),
	rigid_hash_capacity:          int,
	rigid_hash_cell_size:         f32,
	rigid_contact_scratch:        [dynamic]int,
	// Static broad phase. Small statics use a hash; large statics stay linear.
	rigid_static_hash:            Spatial_Hash(int),
	rigid_static_hash_capacity:   int,
	rigid_static_hash_cell_size:  f32,
	rigid_static_contact_scratch: [dynamic]int,
	rigid_large_statics:          [dynamic]int,
	rigid_large_boxes:            [dynamic]_Rigid_Sweep_Box,
	rigid_dynamic_boxes:          [dynamic]_Rigid_Sweep_Box,
	rigid_sweep_active:           [dynamic]int,
	terrain:                      Physics_Terrain,
	// rigid_solver holds private rigid solver state. Do not modify it.
	rigid_solver:                 _Rigid_Physics_World,
	// rigid_enabled lets a scene skip rigid bodies while keeping them for draw.
	rigid_enabled:                bool,
	// Sleeping. A dynamic body below both speed limits for rigid_sleep_time
	// sleeps until an impulse, joint, contact, or coupling wakes it.
	rigid_sleep_enabled:          bool,
	rigid_sleep_linear_speed:     f32,
	rigid_sleep_angular_speed:    f32,
	rigid_sleep_time:             f32,
	// soft_rigid_friction is the viscous friction for soft to rigid contacts.
	soft_rigid_friction:          f32,
	allocator:                    runtime.Allocator,
	// stepping is true inside physics_world_step. Body removal asserts it is false.
	stepping:                     bool,
}

// physics_world_init creates an empty world. Call physics_world_destroy when
// done.
physics_world_init :: proc(world: ^Physics_World, allocator := context.allocator) {
	world^ = Physics_World {
		damping                     = 1,
		substeps                    = PHYSICS_DEFAULT_SUBSTEPS,
		soft_iterations             = PHYSICS_DEFAULT_ITERATIONS,
		rigid_iterations            = PHYSICS_RIGID_DEFAULT_ITERATIONS,
		rigid_enabled               = true,
		rigid_sleep_enabled         = true,
		rigid_sleep_linear_speed    = 4,
		rigid_sleep_angular_speed   = 0.2,
		rigid_sleep_time            = 0.5,
		soft_rigid_friction         = 0.2,
		soft_correction_factor      = 1,
		soft_max_particle_radius    = 1,
		soft_collide_particles      = true,
		soft_collide_blobs          = true,
		soft_collide_edges          = true,
		soft_hash_cell_size         = 32,
		soft_sleep_enabled          = true,
		soft_sleep_speed            = 4,
		soft_sleep_time             = 0.5,
		rigid_hash_cell_size        = 64,
		rigid_static_hash_cell_size = 64,
		allocator                   = allocator,
	}
	world.particles = make([dynamic]Physics_Particle, 0, 0, allocator)
	world.constraints = make([dynamic]Physics_Constraint, 0, 0, allocator)
	world.edges = make([dynamic]Physics_Edge, 0, 0, allocator)
	world.soft_bodies = make([dynamic]Soft_Body, 0, 0, allocator)
	world.soft_body_slots = make([dynamic]Soft_Body_Slot, 0, 0, allocator)
	world.soft_free_slots = make([dynamic]int, 0, 0, allocator)
	world.soft_contact_scratch = make([dynamic]int, 0, 64, allocator)
	world.soft_contact_cache = make(map[u64]_XPBD_Contact, allocator)
	world.soft_island_pairs = make([dynamic][2]int, 0, 64, allocator)
	world.soft_island_parent = make([dynamic]int, 0, 0, allocator)
	world.soft_island_timer = make([dynamic]f32, 0, 0, allocator)
	world.soft_island_speed = make([dynamic]f32, 0, 0, allocator)
	world.soft_island_sleeping = make([dynamic]bool, 0, 0, allocator)
	world.soft_edge_boxes = make([dynamic]_Soft_Edge_Box, 0, 0, allocator)
	world.rigid_contact_scratch = make([dynamic]int, 0, 64, allocator)
	world.rigid_static_contact_scratch = make([dynamic]int, 0, 64, allocator)
	world.rigid_large_statics = make([dynamic]int, 0, 8, allocator)
	world.rigid_large_boxes = make([dynamic]_Rigid_Sweep_Box, 0, 0, allocator)
	world.rigid_dynamic_boxes = make([dynamic]_Rigid_Sweep_Box, 0, 0, allocator)
	world.rigid_sweep_active = make([dynamic]int, 0, 0, allocator)
	world.rigid_bodies = make([dynamic]Rigid_Body, 0, 8, allocator)
	world.rigid_joints = make([dynamic]Rigid_Joint, 0, 8, allocator)
	world.soft_rigid_joints = make([dynamic]Soft_Rigid_Joint, 0, 8, allocator)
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
	clear(&world.soft_island_pairs)
	clear(&world.soft_island_parent)
	clear(&world.soft_island_timer)
	clear(&world.soft_island_speed)
	clear(&world.soft_island_sleeping)
	if world.soft_hash_capacity > 0 {
		spatial_hash_clear(&world.soft_spatial_hash)
	}
	clear(&world.soft_edge_boxes)
	if world.rigid_hash_capacity > 0 {
		spatial_hash_clear(&world.rigid_spatial_hash)
	}
	clear(&world.rigid_contact_scratch)
	if world.rigid_static_hash_capacity > 0 {
		spatial_hash_clear(&world.rigid_static_hash)
	}
	clear(&world.rigid_static_contact_scratch)
	clear(&world.rigid_large_statics)
	clear(&world.rigid_large_boxes)
	clear(&world.rigid_dynamic_boxes)
	clear(&world.rigid_sweep_active)
	world.terrain = {}
	clear(&world.rigid_bodies)
	clear(&world.rigid_joints)
	clear(&world.soft_rigid_joints)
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
	delete(world.soft_island_pairs)
	delete(world.soft_island_parent)
	delete(world.soft_island_timer)
	delete(world.soft_island_speed)
	delete(world.soft_island_sleeping)
	if world.soft_hash_capacity > 0 {
		spatial_hash_destroy(&world.soft_spatial_hash)
	}
	delete(world.soft_edge_boxes)
	if world.rigid_hash_capacity > 0 {
		spatial_hash_destroy(&world.rigid_spatial_hash)
	}
	if world.rigid_static_hash_capacity > 0 {
		spatial_hash_destroy(&world.rigid_static_hash)
	}
	delete(world.rigid_contact_scratch)
	delete(world.rigid_static_contact_scratch)
	delete(world.rigid_large_statics)
	delete(world.rigid_large_boxes)
	delete(world.rigid_dynamic_boxes)
	delete(world.rigid_sweep_active)
	delete(world.rigid_bodies)
	delete(world.rigid_joints)
	delete(world.soft_rigid_joints)
	delete(world.rigid_contacts)
	_rigid_xpbd_destroy(&world.rigid_solver)
	world^ = {}
}

// physics_world_step advances the simulation by delta_time seconds. Soft and
// rigid bodies share one substep loop, and soft-to-rigid contacts are solved
// inside each substep. Soft body and terrain contacts run once after the loop.
// A zero or negative delta time is ignored.
physics_world_step :: proc(world: ^Physics_World, delta_time: f32) {
	if !(delta_time > 0) {
		return
	}
	assert(world.substeps > 0, "physics_world_step: substeps must be > 0")
	assert(world.soft_iterations > 0, "physics_world_step: soft_iterations must be > 0")

	if world.rigid_enabled {
		_rigid_sweep_fast_bodies(world, delta_time)
	}
	substeps := _physics_substep_count(world, delta_time)
	substep_time := delta_time / f32(substeps)
	world.stepping = true
	defer world.stepping = false
	_physics_soft_prepare(world)

	for _ in 0 ..< substeps {
		_physics_soft_predict(world, substep_time)
		if world.rigid_enabled {
			_rigid_xpbd_predict(world, substep_time)
		}

		_physics_soft_solve(world, substep_time)
		if world.rigid_enabled {
			_rigid_xpbd_solve(world, substep_time)
		}

		_physics_soft_recover(world, substep_time)
		if world.rigid_enabled {
			_rigid_xpbd_recover(world, substep_time)
			physics_collide_soft_rigid(world, world.soft_rigid_friction)
		}
	}

	_physics_soft_contacts(world)
	_physics_soft_update_sleep(world, delta_time)
}
