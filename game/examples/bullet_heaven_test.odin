#+build !js
package game

import "../../engine"
import "core:fmt"
import "core:testing"
import "core:time"

@(test)
bullet_heaven_hits_and_deaths_spawn_bounded_particles :: proc(t: ^testing.T) {
	// Given a scene particle pool and a world with one enemy
	scene: Bullet_Heaven_Scene_Data
	bh_scene_particles_init(&scene, context.allocator)
	defer bh_scene_particles_destroy(&scene)
	bh_world_init(&scene.world, context.allocator, 11)
	defer bh_world_destroy(&scene.world)
	engine.object_pool_clear(&scene.world.enemies)
	engine.object_pool_clear(&scene.world.gems)

	handle, added := bh_world_add_enemy(&scene.world, {120, 40}, 10)
	testing.expect(t, added, "the test enemy must spawn")

	// When a partial hit records one hit event
	testing.expect(
		t,
		!bh_world_damage_enemy(&scene.world, handle, 4),
		"a partial hit keeps the enemy",
	)
	bh_scene_particles_emit(&scene)
	hit_count := engine.particle_pool_len(&scene.particle_pool)
	testing.expectf(t, hit_count > 0, "a hit must spawn particles: %d", hit_count)

	// When the lethal hit records a death event
	testing.expect(t, bh_world_damage_enemy(&scene.world, handle, 8), "a lethal hit kills")
	bh_scene_particles_emit(&scene)
	death_count := engine.particle_pool_len(&scene.particle_pool)
	testing.expectf(
		t,
		death_count > hit_count,
		"a death must spawn more particles: %d -> %d",
		hit_count,
		death_count,
	)

	// When many deaths record events at once
	for _ in 0 ..< BH_MAX_PARTICLES {
		enemy, spawned := bh_world_add_enemy(&scene.world, {0, 0}, 1)
		if !spawned {
			break
		}
		_ = bh_world_damage_enemy(&scene.world, enemy, 4)
		bh_scene_particles_emit(&scene)
	}

	// Then the pool never passes its capacity
	testing.expect_value(t, engine.particle_pool_capacity(&scene.particle_pool), BH_MAX_PARTICLES)
	testing.expectf(
		t,
		engine.particle_pool_len(&scene.particle_pool) <= BH_MAX_PARTICLES,
		"pool count: %d",
		engine.particle_pool_len(&scene.particle_pool),
	)
	testing.expect(
		t,
		engine.particle_pool_len(&scene.particle_pool) > 0,
		"the pool must hold particles",
	)

	// When one frame advances the pool
	engine.particle_pool_update(&scene.particle_pool, 1.0 / 60.0)

	// Then every particle sits at a finite position
	for particle in scene.particle_pool.particles {
		testing.expectf(
			t,
			particle.position.x == particle.position.x && abs(particle.position.x) < 1e6,
			"particle x is finite: %v",
			particle.position.x,
		)
		testing.expectf(
			t,
			particle.position.y == particle.position.y && abs(particle.position.y) < 1e6,
			"particle y is finite: %v",
			particle.position.y,
		)
	}

	// A full pool update stays a single linear pass. Print the cost, do not gate
	// on it, because hardware varies.
	engine.particle_pool_clear(&scene.particle_pool)
	for _ in 0 ..< BH_MAX_PARTICLES {
		_ = engine.particle_pool_spawn(
			&scene.particle_pool,
			engine.Particle {
				velocity = {20, 0},
				lifetime = 10,
				start_size = {3, 3},
				end_size = {1, 1},
			},
		)
	}
	steps := 100
	start := time.tick_now()
	for _ in 0 ..< steps {
		engine.particle_pool_update(&scene.particle_pool, 1.0 / 60.0)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(steps)
	fmt.printfln(
		"bullet_heaven particle update: %.4f ms for %d particles",
		average_ms,
		BH_MAX_PARTICLES,
	)
}
