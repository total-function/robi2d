package game

import "../../engine"
import "base:runtime"
import "core:math"
import "core:math/rand"

// Bullet heaven slice constants. Sizes are world pixels and times are seconds.
BH_MAX_ENEMIES :: 1024
BH_MAX_PROJECTILES :: 512
BH_MAX_GEMS :: 1024
BH_MAX_PARTICLES :: 2048
BH_TARGET_ENEMIES :: 1000
BH_INITIAL_ENEMIES :: 1000
BH_ENEMY_SPAWN_RATE :: 30
BH_WORLD_HALF_WIDTH :: 640
BH_WORLD_HALF_HEIGHT :: 360
BH_PLAYER_RADIUS :: 12
BH_PLAYER_SPEED :: 260
BH_PLAYER_MAX_HP :: 100
BH_PLAYER_INVULN :: 0.5
BH_FIRE_INTERVAL :: 0.14
BH_PROJECTILE_SPEED :: 620
BH_PROJECTILE_LIFE :: 0.9
BH_PROJECTILE_PIERCE :: 3
BH_ENEMY_RADIUS :: 9
BH_PICKUP_RADIUS :: 34
BH_GEM_ATTRACT_RADIUS :: 190
BH_RUN_SECONDS :: 60

// BH_State is the slice outcome.
BH_State :: enum {
	Playing,
	Upgrade,
	Won,
	Lost,
}

// BH_Upgrade is one upgrade the player can pick.
BH_Upgrade :: enum {
	Damage,
	Fire_Rate,
	Move_Speed,
}

// BH_Enemy is one chaser stored in the enemy pool.
BH_Enemy :: struct {
	handle:   engine.Object_Handle,
	position: engine.Vec2,
	velocity: engine.Vec2,
	hp:       f32,
	radius:   f32,
	phase:    f32,
	speed:    f32,
}

// BH_Projectile is one auto-fire shot stored in the projectile pool.
BH_Projectile :: struct {
	handle:   engine.Object_Handle,
	position: engine.Vec2,
	velocity: engine.Vec2,
	damage:   f32,
	life:     f32,
	pierce:   int,
}

// BH_Gem is one XP drop that moves to the player.
BH_Gem :: struct {
	handle:   engine.Object_Handle,
	position: engine.Vec2,
	velocity: engine.Vec2,
	value:    int,
}

// BH_Particle is a short-lived death effect. It is example-owned, so the slice
// does not need a texture atlas.
BH_Particle :: struct {
	position: engine.Vec2,
	velocity: engine.Vec2,
	age:      f32,
	lifetime: f32,
	color:    engine.Color,
}

// Bullet_Heaven_World holds the whole slice state. It reads no input and draws
// nothing, so a headless test can drive it.
Bullet_Heaven_World :: struct {
	enemies:       engine.Object_Pool(BH_Enemy, engine.Object_Handle),
	projectiles:   engine.Object_Pool(BH_Projectile, engine.Object_Handle),
	gems:          engine.Object_Pool(BH_Gem, engine.Object_Handle),
	hash:          engine.Spatial_Hash(engine.Object_Handle),
	scratch:       [dynamic]engine.Object_Handle,
	query_scratch: [dynamic]engine.Object_Handle,
	particles:     [dynamic]BH_Particle,
	rng:           rand.Default_Random_State,
	alloc:         runtime.Allocator,
	player_pos:    engine.Vec2,
	player_hp:     f32,
	invuln:        f32,
	elapsed:       f32,
	fire_timer:    f32,
	spawn_timer:   f32,
	kills:         int,
	hits:          int,
	pickups:       int,
	xp:            int,
	level:         int,
	damage:        f32,
	fire_rate:     f32,
	move_speed:    f32,
	state:         BH_State,
}

// bh_world_init allocates the pools and the spatial hash. Call
// bh_world_destroy when done.
bh_world_init :: proc(world: ^Bullet_Heaven_World, allocator: runtime.Allocator, seed: u64) {
	world.alloc = allocator
	world.rng = rand.create(seed)
	engine.object_pool_init(&world.enemies, allocator)
	engine.object_pool_init(&world.projectiles, allocator)
	engine.object_pool_init(&world.gems, allocator)
	engine.spatial_hash_init(&world.hash, 48, BH_MAX_ENEMIES, allocator)
	world.scratch = make([dynamic]engine.Object_Handle, 0, 64, allocator)
	world.query_scratch = make([dynamic]engine.Object_Handle, 0, 64, allocator)
	world.particles = make([dynamic]BH_Particle, 0, BH_MAX_PARTICLES, allocator)
	bh_world_reset(world)
}

// bh_world_destroy frees every world array.
bh_world_destroy :: proc(world: ^Bullet_Heaven_World) {
	engine.object_pool_destroy(&world.enemies)
	engine.object_pool_destroy(&world.projectiles)
	engine.object_pool_destroy(&world.gems)
	engine.spatial_hash_destroy(&world.hash)
	delete(world.scratch)
	delete(world.query_scratch)
	delete(world.particles)
	world^ = {}
}

// bh_world_reset returns the world to its starting state.
bh_world_reset :: proc(world: ^Bullet_Heaven_World) {
	engine.object_pool_clear(&world.enemies)
	engine.object_pool_clear(&world.projectiles)
	engine.object_pool_clear(&world.gems)
	clear(&world.particles)
	engine.spatial_hash_clear(&world.hash)
	world.player_pos = {0, 0}
	world.player_hp = BH_PLAYER_MAX_HP
	world.invuln = 0
	world.elapsed = 0
	world.fire_timer = 0
	world.spawn_timer = 0
	world.kills = 0
	world.hits = 0
	world.pickups = 0
	world.xp = 0
	world.level = 1
	world.damage = 20
	world.fire_rate = 1
	world.move_speed = 1
	world.state = .Playing
	bh_world_spawn_enemies(world, BH_INITIAL_ENEMIES)
}

// bh_world_spawn_enemies adds count enemies on a ring outside the screen.
bh_world_spawn_enemies :: proc(world: ^Bullet_Heaven_World, count: int) {
	for _ in 0 ..< count {
		if engine.object_pool_len(world.enemies) >= BH_MAX_ENEMIES {
			return
		}
		angle := example_rand_float(&world.rng, 0, 2 * math.PI)
		radius := example_rand_float(&world.rng, 700, 780)
		position := engine.Vec2{math.cos(angle) * radius, math.sin(angle) * radius}
		hp := 20 + world.elapsed * 0.6
		_, _ = engine.object_pool_add(
			&world.enemies,
			BH_Enemy {
				position = position,
				hp = hp,
				radius = BH_ENEMY_RADIUS,
				phase = example_rand_float(&world.rng, 0, 2 * math.PI),
				speed = example_rand_float(&world.rng, 30, 62),
			},
		)
	}
}

// bh_world_add_enemy adds one enemy at position. It returns false when the pool
// is full.
bh_world_add_enemy :: proc(
	world: ^Bullet_Heaven_World,
	position: engine.Vec2,
	hp: f32,
) -> (
	engine.Object_Handle,
	bool,
) {
	handle, err := engine.object_pool_add(
		&world.enemies,
		BH_Enemy{position = position, hp = hp, radius = BH_ENEMY_RADIUS, speed = 0},
	)
	return handle, err == runtime.Allocator_Error.None
}

// bh_world_add_projectile adds one shot. It returns false when the pool is full.
bh_world_add_projectile :: proc(
	world: ^Bullet_Heaven_World,
	position: engine.Vec2,
	velocity: engine.Vec2,
	damage: f32,
) -> (
	engine.Object_Handle,
	bool,
) {
	handle, err := engine.object_pool_add(
		&world.projectiles,
		BH_Projectile {
			position = position,
			velocity = velocity,
			damage = damage,
			life = BH_PROJECTILE_LIFE,
			pierce = BH_PROJECTILE_PIERCE,
		},
	)
	return handle, err == runtime.Allocator_Error.None
}

// bh_world_damage_enemy applies damage and removes the enemy at zero hp.
// It returns true when the hit killed the enemy.
bh_world_damage_enemy :: proc(
	world: ^Bullet_Heaven_World,
	handle: engine.Object_Handle,
	amount: f32,
) -> bool {
	enemy, found := engine.object_pool_get(&world.enemies, handle)
	if !found {
		return false
	}
	world.hits += 1
	enemy.hp -= amount
	if enemy.hp > 0 {
		return false
	}
	world.kills += 1
	bh_world_spawn_gem(world, enemy.position)
	bh_world_spawn_particles(world, enemy.position)
	_, _ = engine.object_pool_remove(&world.enemies, handle)
	return true
}

// bh_world_spawn_gem drops one XP gem at position.
bh_world_spawn_gem :: proc(world: ^Bullet_Heaven_World, position: engine.Vec2) {
	if engine.object_pool_len(world.gems) >= BH_MAX_GEMS {
		return
	}
	_, _ = engine.object_pool_add(
		&world.gems,
		BH_Gem{position = position, velocity = {0, 0}, value = 1},
	)
}

// bh_world_spawn_particles adds a few death particles.
bh_world_spawn_particles :: proc(world: ^Bullet_Heaven_World, position: engine.Vec2) {
	for _ in 0 ..< 4 {
		if len(world.particles) >= BH_MAX_PARTICLES {
			return
		}
		angle := example_rand_float(&world.rng, 0, 2 * math.PI)
		speed := example_rand_float(&world.rng, 40, 180)
		append(
			&world.particles,
			BH_Particle {
				position = position,
				velocity = {math.cos(angle) * speed, math.sin(angle) * speed},
				lifetime = example_rand_float(&world.rng, 0.25, 0.5),
				color = engine.COLOR_ORANGE,
			},
		)
	}
}

// bh_world_choose_upgrade applies one upgrade and resumes play.
bh_world_choose_upgrade :: proc(world: ^Bullet_Heaven_World, upgrade: BH_Upgrade) {
	switch upgrade {
	case .Damage:
		world.damage += 8
	case .Fire_Rate:
		world.fire_rate += 0.25
	case .Move_Speed:
		world.move_speed += 0.12
	}
	world.state = .Playing
}

// bh_world_update advances one frame. It returns early outside the playing
// state, so the upgrade panel freezes the slice.
bh_world_update :: proc(world: ^Bullet_Heaven_World, delta_time: f32) {
	if delta_time <= 0 || world.state != .Playing {
		return
	}
	dt := min(delta_time, 0.05)
	world.elapsed += dt
	world.invuln = max(world.invuln - dt, 0)

	world.spawn_timer += dt
	spawn_budget := int(world.spawn_timer * BH_ENEMY_SPAWN_RATE)
	if spawn_budget > 0 {
		world.spawn_timer -= f32(spawn_budget) / BH_ENEMY_SPAWN_RATE
		missing := BH_TARGET_ENEMIES - int(engine.object_pool_len(world.enemies))
		bh_world_spawn_enemies(world, min(spawn_budget, missing))
	}

	bh_world_move_enemies(world, dt)
	bh_world_rebuild_hash(world)
	bh_world_autofire(world, dt)
	bh_world_move_projectiles(world, dt)
	bh_world_move_gems(world, dt)
	bh_world_update_particles(world, dt)

	if world.elapsed >= BH_RUN_SECONDS {
		world.state = .Won
	}
}

// bh_world_move_player moves the player by direction and clamps it to the
// arena. direction is a unit vector or zero.
bh_world_move_player :: proc(
	world: ^Bullet_Heaven_World,
	direction: engine.Vec2,
	delta_time: f32,
) {
	if world.state != .Playing {
		return
	}
	world.player_pos += direction * BH_PLAYER_SPEED * world.move_speed * delta_time
	world.player_pos.x = clamp(world.player_pos.x, -BH_WORLD_HALF_WIDTH, BH_WORLD_HALF_WIDTH)
	world.player_pos.y = clamp(world.player_pos.y, -BH_WORLD_HALF_HEIGHT, BH_WORLD_HALF_HEIGHT)
}

@(private)
bh_world_move_enemies :: proc(world: ^Bullet_Heaven_World, delta_time: f32) {
	for handle in bh_world_enemy_handles(world) {
		enemy, found := engine.object_pool_get(&world.enemies, handle)
		if !found {
			continue
		}
		to_player := world.player_pos - enemy.position
		distance := engine.vec_length(to_player)
		direction := distance > 0.01 ? to_player / distance : engine.Vec2{1, 0}
		orbit := engine.Vec2 {
			math.cos(enemy.phase + world.elapsed) * 0.35,
			math.sin(enemy.phase + world.elapsed) * 0.35,
		}
		enemy.velocity = (direction + orbit) * enemy.speed
		enemy.position += enemy.velocity * delta_time

		if distance < enemy.radius + BH_PLAYER_RADIUS {
			if world.invuln <= 0 {
				world.player_hp -= 6
				world.invuln = BH_PLAYER_INVULN
				if world.player_hp <= 0 {
					world.player_hp = 0
					world.state = .Lost
				}
			}
			enemy.position = world.player_pos - direction * (enemy.radius + BH_PLAYER_RADIUS)
		}
	}
}

// bh_world_enemy_handles copies every live enemy handle into the scratch list.
// The caller may remove enemies after the loop.
@(private)
bh_world_enemy_handles :: proc(world: ^Bullet_Heaven_World) -> []engine.Object_Handle {
	clear(&world.scratch)
	iterator := engine.object_pool_iterator_make(&world.enemies)
	for {
		_, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		append(&world.scratch, handle)
	}
	return world.scratch[:]
}

@(private)
bh_world_rebuild_hash :: proc(world: ^Bullet_Heaven_World) {
	engine.spatial_hash_clear(&world.hash)
	for handle in bh_world_enemy_handles(world) {
		enemy, found := engine.object_pool_get(&world.enemies, handle)
		if found {
			engine.spatial_hash_insert(&world.hash, enemy.position, handle)
		}
	}
}

@(private)
bh_world_autofire :: proc(world: ^Bullet_Heaven_World, delta_time: f32) {
	world.fire_timer -= delta_time
	if world.fire_timer > 0 {
		return
	}
	world.fire_timer = BH_FIRE_INTERVAL / world.fire_rate

	query_rect := engine.Rect{world.player_pos.x - 420, world.player_pos.y - 420, 840, 840}
	clear(&world.query_scratch)
	engine.spatial_hash_query(&world.hash, query_rect, &world.query_scratch)
	nearest: engine.Object_Handle
	nearest_distance: f32 = 1e9
	for handle in world.query_scratch {
		enemy, found := engine.object_pool_get(&world.enemies, handle)
		if !found {
			continue
		}
		distance := engine.vec_distance(enemy.position, world.player_pos)
		if distance < nearest_distance {
			nearest_distance = distance
			nearest = handle
		}
	}
	if nearest_distance >= 1e9 {
		return
	}
	enemy, found := engine.object_pool_get(&world.enemies, nearest)
	if !found {
		return
	}
	direction := engine.vec_normalize(enemy.position - world.player_pos)
	bh_world_add_projectile(world, world.player_pos, direction * BH_PROJECTILE_SPEED, world.damage)
}

@(private)
bh_world_move_projectiles :: proc(world: ^Bullet_Heaven_World, delta_time: f32) {
	handles := make([dynamic]engine.Object_Handle, 0, 64, context.temp_allocator)
	iterator := engine.object_pool_iterator_make(&world.projectiles)
	for {
		_, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		append(&handles, handle)
	}

	for handle in handles {
		projectile, found := engine.object_pool_get(&world.projectiles, handle)
		if !found {
			continue
		}
		projectile.position += projectile.velocity * delta_time
		projectile.life -= delta_time
		if projectile.life <= 0 {
			_, _ = engine.object_pool_remove(&world.projectiles, handle)
			continue
		}

		hit_rect := engine.Rect{projectile.position.x - 18, projectile.position.y - 18, 36, 36}
		clear(&world.query_scratch)
		engine.spatial_hash_query(&world.hash, hit_rect, &world.query_scratch)
		for enemy_handle in world.query_scratch {
			enemy, enemy_found := engine.object_pool_get(&world.enemies, enemy_handle)
			if !enemy_found {
				continue
			}
			if engine.vec_distance(enemy.position, projectile.position) > enemy.radius + 5 {
				continue
			}
			bh_world_damage_enemy(world, enemy_handle, projectile.damage)
			projectile.pierce -= 1
			if projectile.pierce <= 0 {
				_, _ = engine.object_pool_remove(&world.projectiles, handle)
				break
			}
		}
	}
}

@(private)
bh_world_move_gems :: proc(world: ^Bullet_Heaven_World, delta_time: f32) {
	handles := make([dynamic]engine.Object_Handle, 0, 64, context.temp_allocator)
	iterator := engine.object_pool_iterator_make(&world.gems)
	for {
		_, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		append(&handles, handle)
	}

	for handle in handles {
		gem, found := engine.object_pool_get(&world.gems, handle)
		if !found {
			continue
		}
		to_player := world.player_pos - gem.position
		distance := engine.vec_length(to_player)
		if distance < BH_PICKUP_RADIUS {
			world.xp += gem.value
			world.pickups += 1
			_, _ = engine.object_pool_remove(&world.gems, handle)
			if world.xp >= bh_world_xp_next(world.level) {
				world.xp -= bh_world_xp_next(world.level)
				world.level += 1
				world.state = .Upgrade
			}
			continue
		}
		if distance < BH_GEM_ATTRACT_RADIUS {
			gem.velocity = engine.vec_normalize(to_player) * 420
		} else {
			gem.velocity *= 0.9
		}
		gem.position += gem.velocity * delta_time
	}
}

// bh_world_xp_next returns the XP needed for the next level.
bh_world_xp_next :: proc(level: int) -> int {
	return 8 + level * 6
}

@(private)
bh_world_update_particles :: proc(world: ^Bullet_Heaven_World, delta_time: f32) {
	for index := len(world.particles) - 1; index >= 0; index -= 1 {
		particle := &world.particles[index]
		particle.age += delta_time
		if particle.age >= particle.lifetime {
			world.particles[index] = world.particles[len(world.particles) - 1]
			pop(&world.particles)
			continue
		}
		particle.position += particle.velocity * delta_time
		particle.velocity *= 0.94
	}
}
