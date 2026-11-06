package engine

import "core:math"
import "core:math/rand"

// PARTICLE_MAX_SPAWNS_PER_UPDATE caps how many particles one emitter may spawn
// in one update.
PARTICLE_MAX_SPAWNS_PER_UPDATE :: 64

// Particle is one live particle. Times are in seconds and sizes are in pixels.
Particle :: struct {
	// position is in pixels and velocity is in pixels per second.
	position:     Vec2,
	velocity:     Vec2,
	// acceleration is in pixels per second squared.
	acceleration: Vec2,
	// age and lifetime are in seconds.
	age:          f32,
	lifetime:     f32,
	start_color:  Color,
	end_color:    Color,
	start_size:   Vec2,
	end_size:     Vec2,
	// rotation and spin are in radians and radians per second.
	rotation:     f32,
	spin:         f32,
	tile:         Texture_Atlas_Tile,
}

// Particle_Pool holds up to capacity live particles in one dynamic array.
Particle_Pool :: struct {
	particles: [dynamic]Particle,
	capacity:  int,
}

// Particle_Emitter_Config describes how an emitter spawns particles. Speeds are
// in pixels per second and lifetimes in seconds.
Particle_Emitter_Config :: struct {
	// spawn_rate is particles per second.
	spawn_rate:   f32,
	lifetime_min: f32,
	lifetime_max: f32,
	speed_min:    f32,
	speed_max:    f32,
	// angle and spread are in radians.
	angle:        f32,
	spread:       f32,
	acceleration: Vec2,
	start_color:  Color,
	end_color:    Color,
	start_size:   Vec2,
	end_size:     Vec2,
	// spin_min and spin_max are in radians per second.
	spin_min:     f32,
	spin_max:     f32,
	tile:         Texture_Atlas_Tile,
}

// Particle_Emitter spawns particles from position with its config.
Particle_Emitter :: struct {
	config:            Particle_Emitter_Config,
	position:          Vec2,
	spawn_accumulator: f32,
	rng_state:         rand.Default_Random_State,
}

// particle_pool_init allocates room for capacity particles from allocator. Call
// particle_pool_destroy when done.
particle_pool_init :: proc(
	particle_pool: ^Particle_Pool,
	capacity: int,
	allocator := context.allocator,
) {
	assert(capacity > 0, "particle_pool_init: capacity must be > 0")
	particle_pool.capacity = capacity
	particle_pool.particles = make([dynamic]Particle, 0, capacity, allocator)
}

// particle_pool_destroy frees the particle array and zeroes the pool.
particle_pool_destroy :: proc(particle_pool: ^Particle_Pool) {
	delete(particle_pool.particles)
	particle_pool^ = {}
}

// particle_pool_clear removes every live particle and keeps the capacity.
particle_pool_clear :: proc(particle_pool: ^Particle_Pool) {
	clear(&particle_pool.particles)
}

// particle_pool_len returns the live particle count.
particle_pool_len :: proc(particle_pool: ^Particle_Pool) -> int {
	return len(particle_pool.particles)
}

// particle_pool_capacity returns the maximum particle count.
particle_pool_capacity :: proc(particle_pool: ^Particle_Pool) -> int {
	return particle_pool.capacity
}

// particle_pool_spawn appends one particle. It returns false when the pool is
// full.
particle_pool_spawn :: proc(particle_pool: ^Particle_Pool, particle: Particle) -> bool {
	if len(particle_pool.particles) >= particle_pool.capacity {
		return false
	}
	append(&particle_pool.particles, particle)
	return true
}

// particle_pool_update ages particles, applies velocity and acceleration, and
// removes dead particles. delta_time is in seconds.
particle_pool_update :: proc(particle_pool: ^Particle_Pool, delta_time: f32) {
	if delta_time <= 0 {
		return
	}
	for index := len(particle_pool.particles) - 1; index >= 0; index -= 1 {
		particle := &particle_pool.particles[index]
		particle.age += delta_time
		if particle.age >= particle.lifetime {
			particle_pool.particles[index] =
				particle_pool.particles[len(particle_pool.particles) - 1]
			pop(&particle_pool.particles)
			continue
		}
		particle.velocity += particle.acceleration * delta_time
		particle.position += particle.velocity * delta_time
		particle.rotation += particle.spin * delta_time
	}
}

// particle_pool_draw draws each live particle from texture_atlas, blending size,
// color, and rotation over its lifetime.
particle_pool_draw :: proc(particle_pool: ^Particle_Pool, texture_atlas: Texture_Atlas) {
	for particle in particle_pool.particles {
		if particle.lifetime <= 0 {
			continue
		}
		life := clamp(particle.age / particle.lifetime, 0, 1)
		size := _particle_size_at(particle.start_size, particle.end_size, life)
		tint := _particle_color_at(particle.start_color, particle.end_color, life)
		destination := rect_create(particle.position - size / 2, size)
		texture_atlas_draw_tile_fit(
			texture_atlas,
			particle.tile,
			destination,
			particle.rotation,
			tint,
		)
	}
}

// particle_emitter_init copies config and seeds the emitter random generator.
particle_emitter_init :: proc(
	emitter: ^Particle_Emitter,
	config: Particle_Emitter_Config,
	seed: u64,
) {
	emitter.config = config
	emitter.spawn_accumulator = 0
	emitter.rng_state = rand.create(seed)
}

// particle_emitter_update spawns particles at config.spawn_rate per second into
// particle_pool.
particle_emitter_update :: proc(
	emitter: ^Particle_Emitter,
	particle_pool: ^Particle_Pool,
	delta_time: f32,
) {
	if delta_time <= 0 || emitter.config.spawn_rate <= 0 {
		return
	}
	emitter.spawn_accumulator += emitter.config.spawn_rate * delta_time
	spawn_count := int(emitter.spawn_accumulator)
	if spawn_count > PARTICLE_MAX_SPAWNS_PER_UPDATE {
		spawn_count = PARTICLE_MAX_SPAWNS_PER_UPDATE
		emitter.spawn_accumulator = 0
	} else {
		emitter.spawn_accumulator -= f32(spawn_count)
	}
	for _ in 0 ..< spawn_count {
		if !_particle_emitter_spawn(emitter, particle_pool) {
			break
		}
	}
}

// particle_emitter_burst spawns count particles at once. It stops early when the
// pool is full.
particle_emitter_burst :: proc(
	emitter: ^Particle_Emitter,
	particle_pool: ^Particle_Pool,
	count: int,
) {
	for _ in 0 ..< count {
		if !_particle_emitter_spawn(emitter, particle_pool) {
			break
		}
	}
}

@(private)
_particle_emitter_spawn :: proc(
	emitter: ^Particle_Emitter,
	particle_pool: ^Particle_Pool,
) -> bool {
	config := emitter.config
	lifetime := rand.float32_range(
		config.lifetime_min,
		config.lifetime_max,
		rand.default_random_generator(&emitter.rng_state),
	)
	if lifetime <= 0 {
		return false
	}
	angle :=
		config.angle +
		rand.float32_range(
			-config.spread / 2,
			config.spread / 2,
			rand.default_random_generator(&emitter.rng_state),
		)
	speed := rand.float32_range(
		config.speed_min,
		config.speed_max,
		rand.default_random_generator(&emitter.rng_state),
	)
	return particle_pool_spawn(
		particle_pool,
		Particle {
			position = emitter.position,
			velocity = {math.cos_f32(angle) * speed, math.sin_f32(angle) * speed},
			acceleration = config.acceleration,
			lifetime = lifetime,
			start_color = config.start_color,
			end_color = config.end_color,
			start_size = config.start_size,
			end_size = config.end_size,
			rotation = rand.float32_range(
				0,
				2 * math.PI,
				rand.default_random_generator(&emitter.rng_state),
			),
			spin = rand.float32_range(
				config.spin_min,
				config.spin_max,
				rand.default_random_generator(&emitter.rng_state),
			),
			tile = config.tile,
		},
	)
}

@(private)
_particle_size_at :: proc(start, end: Vec2, t: f32) -> Vec2 {
	return start + (end - start) * t
}

@(private)
_particle_color_at :: proc(start, end: Color, t: f32) -> Color {
	return {
		u8(clamp(f32(start[0]) + (f32(end[0]) - f32(start[0])) * t, 0, 255)),
		u8(clamp(f32(start[1]) + (f32(end[1]) - f32(start[1])) * t, 0, 255)),
		u8(clamp(f32(start[2]) + (f32(end[2]) - f32(start[2])) * t, 0, 255)),
		u8(clamp(f32(start[3]) + (f32(end[3]) - f32(start[3])) * t, 0, 255)),
	}
}
