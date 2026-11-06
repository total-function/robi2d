#+build !js
package engine

import "core:testing"

@(private)
_particle_test_config :: proc() -> Particle_Emitter_Config {
	return {
		spawn_rate = 0,
		lifetime_min = 1,
		lifetime_max = 1,
		speed_min = 10,
		speed_max = 10,
		angle = 0,
		spread = 0,
		start_color = COLOR_WHITE,
		end_color = COLOR_WHITE,
		start_size = {1, 1},
		end_size = {1, 1},
	}
}

@(private)
_particle_test_spawn :: proc(
	particle_pool: ^Particle_Pool,
	position: Vec2,
	velocity: Vec2,
	lifetime: f32,
) -> bool {
	return particle_pool_spawn(
		particle_pool,
		Particle {
			position = position,
			velocity = velocity,
			lifetime = lifetime,
			start_color = COLOR_WHITE,
			end_color = COLOR_WHITE,
			start_size = {1, 1},
			end_size = {1, 1},
		},
	)
}

@(test)
particle_pool_spawn_respects_capacity :: proc(t: ^testing.T) {
	// Given
	particle_pool: Particle_Pool
	particle_pool_init(&particle_pool, 2)
	defer particle_pool_destroy(&particle_pool)

	// When
	first := _particle_test_spawn(&particle_pool, {}, {}, 1)
	second := _particle_test_spawn(&particle_pool, {}, {}, 1)
	third := _particle_test_spawn(&particle_pool, {}, {}, 1)

	// Then
	testing.expect_value(t, first, true)
	testing.expect_value(t, second, true)
	testing.expect_value(t, third, false)
	testing.expect_value(t, particle_pool_len(&particle_pool), 2)
}

@(test)
particle_pool_update_advances_particles :: proc(t: ^testing.T) {
	// Given
	particle_pool: Particle_Pool
	particle_pool_init(&particle_pool, 4)
	defer particle_pool_destroy(&particle_pool)
	_particle_test_spawn(&particle_pool, {}, {10, 0}, 1)

	// When
	particle_pool_update(&particle_pool, 0.5)

	// Then
	testing.expectf(
		t,
		abs(particle_pool.particles[0].position.x - 5) < 0.001,
		"position x was %v",
		particle_pool.particles[0].position.x,
	)
	testing.expectf(t, abs(particle_pool.particles[0].age - 0.5) < 0.001, "age was wrong")
}

@(test)
particle_pool_update_removes_dead_particles :: proc(t: ^testing.T) {
	// Given
	particle_pool: Particle_Pool
	particle_pool_init(&particle_pool, 4)
	defer particle_pool_destroy(&particle_pool)
	_particle_test_spawn(&particle_pool, {}, {}, 1)
	_particle_test_spawn(&particle_pool, {5, 0}, {}, 10)

	// When
	particle_pool_update(&particle_pool, 1.1)

	// Then
	testing.expect_value(t, particle_pool_len(&particle_pool), 1)
	testing.expect_value(t, particle_pool.particles[0].lifetime, f32(10))
}

@(test)
particle_pool_update_accepts_a_non_positive_delta :: proc(t: ^testing.T) {
	// Given
	particle_pool: Particle_Pool
	particle_pool_init(&particle_pool, 1)
	defer particle_pool_destroy(&particle_pool)
	_particle_test_spawn(&particle_pool, {}, {}, 1)

	// When
	particle_pool_update(&particle_pool, 0)

	// Then
	testing.expect_value(t, particle_pool.particles[0].age, f32(0))
}

@(test)
particle_emitter_rate_spawns_particles :: proc(t: ^testing.T) {
	// Given
	particle_pool: Particle_Pool
	particle_pool_init(&particle_pool, 32)
	defer particle_pool_destroy(&particle_pool)
	config := _particle_test_config()
	config.spawn_rate = 10
	emitter: Particle_Emitter
	particle_emitter_init(&emitter, config, 1)

	// When
	particle_emitter_update(&emitter, &particle_pool, 0.5)

	// Then
	testing.expect_value(t, particle_pool_len(&particle_pool), 5)
}

@(test)
particle_emitter_burst_spawns_a_count :: proc(t: ^testing.T) {
	// Given
	particle_pool: Particle_Pool
	particle_pool_init(&particle_pool, 32)
	defer particle_pool_destroy(&particle_pool)
	emitter: Particle_Emitter
	particle_emitter_init(&emitter, _particle_test_config(), 1)

	// When
	particle_emitter_burst(&emitter, &particle_pool, 5)

	// Then
	testing.expect_value(t, particle_pool_len(&particle_pool), 5)
}

@(test)
particle_emitter_burst_stops_at_capacity :: proc(t: ^testing.T) {
	// Given
	particle_pool: Particle_Pool
	particle_pool_init(&particle_pool, 2)
	defer particle_pool_destroy(&particle_pool)
	emitter: Particle_Emitter
	particle_emitter_init(&emitter, _particle_test_config(), 1)

	// When
	particle_emitter_burst(&emitter, &particle_pool, 5)

	// Then
	testing.expect_value(t, particle_pool_len(&particle_pool), 2)
}

@(test)
particle_emitter_uses_a_deterministic_seed :: proc(t: ^testing.T) {
	// Given
	first_pool: Particle_Pool
	particle_pool_init(&first_pool, 4)
	defer particle_pool_destroy(&first_pool)
	second_pool: Particle_Pool
	particle_pool_init(&second_pool, 4)
	defer particle_pool_destroy(&second_pool)
	config := _particle_test_config()
	config.spread = 2
	config.speed_min = 10
	config.speed_max = 20
	first_emitter: Particle_Emitter
	particle_emitter_init(&first_emitter, config, 42)
	second_emitter: Particle_Emitter
	particle_emitter_init(&second_emitter, config, 42)

	// When
	particle_emitter_burst(&first_emitter, &first_pool, 1)
	particle_emitter_burst(&second_emitter, &second_pool, 1)

	// Then
	testing.expect_value(t, first_pool.particles[0].velocity, second_pool.particles[0].velocity)
	testing.expect_value(t, first_pool.particles[0].lifetime, second_pool.particles[0].lifetime)
	testing.expect_value(t, first_pool.particles[0].rotation, second_pool.particles[0].rotation)
}

@(test)
particle_color_and_size_interpolate_over_life :: proc(t: ^testing.T) {
	// Given
	start_color := Color{0, 0, 0, 255}
	end_color := Color{255, 255, 255, 255}

	// When
	color := _particle_color_at(start_color, end_color, 0.5)
	size := _particle_size_at({0, 0}, {10, 20}, 0.5)

	// Then
	testing.expect_value(t, color, Color{127, 127, 127, 255})
	testing.expect_value(t, size, Vec2{5, 10})
}
