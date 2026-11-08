package game

import "../../engine"
import "base:runtime"
import "core:math"

// PLATFORMER_TILE_SIZE is the tile edge in world pixels.
PLATFORMER_TILE_SIZE :: 16
// PLATFORMER_CHUNK_WIDTH and PLATFORMER_CHUNK_HEIGHT are in tiles.
PLATFORMER_CHUNK_WIDTH :: 16
PLATFORMER_CHUNK_HEIGHT :: 16
// PLATFORMER_LAYER_COUNT is the terrain, object, and decoration layer count.
PLATFORMER_LAYER_COUNT :: 3
// The world is a bounded grid of 6 by 3 chunks.
PLATFORMER_WORLD_CHUNKS_X :: 6
PLATFORMER_WORLD_CHUNKS_Y :: 3
PLATFORMER_CHUNK_COUNT :: 18
PLATFORMER_WORLD_EXTENT :: engine.Tile_Position{6, 3}
PLATFORMER_WORLD_TILES_X :: 96
PLATFORMER_WORLD_TILES_Y :: 48
PLATFORMER_WORLD_WIDTH :: f32(PLATFORMER_WORLD_TILES_X * PLATFORMER_TILE_SIZE)
PLATFORMER_WORLD_HEIGHT :: f32(PLATFORMER_WORLD_TILES_Y * PLATFORMER_TILE_SIZE)

// PLATFORMER_GROUND_ROW is the first tile row filled with ground.
PLATFORMER_GROUND_ROW :: 40
// PLATFORMER_PLATFORM_ROW is the row of the one-way platforms.
PLATFORMER_PLATFORM_ROW :: 38
PLATFORMER_START_TILE :: engine.Tile_Position{4, 39}
PLATFORMER_CHECKPOINT_TILE :: engine.Tile_Position{70, 39}
PLATFORMER_EXIT_TILE :: engine.Tile_Position{92, 39}

// PLATFORMER_PLAYER_HALF is the player collision half size in pixels.
PLATFORMER_PLAYER_HALF :: engine.Vec2{5, 7}
PLATFORMER_ENEMY_HALF :: engine.Vec2{5, 6}
PLATFORMER_RUN_SPEED :: 120
PLATFORMER_JUMP_SPEED :: 300
PLATFORMER_GRAVITY :: 900
PLATFORMER_MAX_FALL_SPEED :: 420
PLATFORMER_COYOTE_TIME :: 0.1
PLATFORMER_JUMP_BUFFER_TIME :: 0.1
PLATFORMER_ONE_WAY_TOLERANCE :: 1
PLATFORMER_COLLISION_GAP :: 0.01
PLATFORMER_MAX_ENEMIES :: 32
PLATFORMER_PARTICLE_CAPACITY :: 160
PLATFORMER_DUST_RATE :: 14
PLATFORMER_DUST_SEED :: 0x5eed
PLATFORMER_HOP_SPEED :: 190
PLATFORMER_HOP_PERIOD :: 1.4

// Platformer_Tile is one cell value. A layer gives the value its meaning.
Platformer_Tile :: enum {
	Empty,
	Ground,
	One_Way,
	Coin,
	Door,
	Open_Door,
	Breakable,
	Exit,
	Torch,
	Decor,
}

// PLATFORMER_TILE_COUNT is one past the last tile value.
PLATFORMER_TILE_COUNT :: int(max(Platformer_Tile)) + 1
// PLATFORMER_PLAYER_STATE_COUNT is the number of locomotion states.
PLATFORMER_PLAYER_STATE_COUNT :: int(max(Platformer_Player_State)) + 1

// Platformer_Layer names the three chunk layers.
Platformer_Layer :: enum {
	Terrain,
	Objects,
	Decoration,
}

// Platformer_Player_State is the locomotion animation state.
Platformer_Player_State :: enum {
	Idle,
	Run,
	Jump,
	Fall,
}

// Platformer_Enemy_Kind selects the simple enemy behavior.
Platformer_Enemy_Kind :: enum {
	Walker,
	Hopper,
}

// Platformer_Action names the scene input actions.
Platformer_Action :: enum {
	Move_X,
	Jump,
	Interact,
	Restart,
}

// Platformer_Input is one fixed-step input sample. The scene latches the
// one-shot flags from input events, then the fixed step consumes them.
Platformer_Input :: struct {
	move_x:           f32,
	jump_pressed:     bool,
	interact_pressed: bool,
}

// Platformer_Player_Animations holds the four locomotion animations.
Platformer_Player_Animations :: struct {
	idle: engine.Texture_Atlas_Animation,
	run:  engine.Texture_Atlas_Animation,
	jump: engine.Texture_Atlas_Animation,
	fall: engine.Texture_Atlas_Animation,
}

// Platformer_Player is the run-and-jump player body.
Platformer_Player :: struct {
	// position is the center in world pixels.
	position:          engine.Vec2,
	// velocity is in world pixels per second.
	velocity:          engine.Vec2,
	facing:            f32,
	on_ground:         bool,
	coyote_timer:      f32,
	jump_buffer_timer: f32,
	state_machine:     engine.Sprite_Animation_State_Machine(Platformer_Player_State),
}

// Platformer_Enemy is one patrolling or hopping enemy.
Platformer_Enemy :: struct {
	kind:      Platformer_Enemy_Kind,
	position:  engine.Vec2,
	velocity:  engine.Vec2,
	home:      engine.Vec2,
	chunk:     engine.Tile_Position,
	active:    bool,
	on_ground: bool,
	hop_timer: f32,
}

// Platformer_Chunk_Tiles holds every layer of one chunk.
Platformer_Chunk_Tiles :: [PLATFORMER_LAYER_COUNT][PLATFORMER_CHUNK_WIDTH *
PLATFORMER_CHUNK_HEIGHT]Platformer_Tile

// Platformer_Chunk_State is the saved copy of one chunk. The scene owns the
// array and writes it from on_chunk_unload.
Platformer_Chunk_State :: struct {
	saved: bool,
	tiles: Platformer_Chunk_Tiles,
}

// Platformer_World owns the map, chunk edit store, player, enemies, and dust.
Platformer_World :: struct {
	world_map:          engine.World_Map(Platformer_Tile),
	// chunks is the edit store, indexed by platformer_chunk_index.
	chunks:             [PLATFORMER_CHUNK_COUNT]Platformer_Chunk_State,
	player:             Platformer_Player,
	player_animations:  Platformer_Player_Animations,
	player_states:      [PLATFORMER_PLAYER_STATE_COUNT]engine.Sprite_Animation_State(
		Platformer_Player_State,
	),
	player_transitions: [12]engine.Sprite_Animation_Transition(Platformer_Player_State),
	// enemies is a fixed pool, so a chunk load allocates nothing.
	enemies:            [PLATFORMER_MAX_ENEMIES]Platformer_Enemy,
	enemy_count:        int,
	particles:          engine.Particle_Pool,
	dust_emitter:       engine.Particle_Emitter,
	dust_tile:          engine.Texture_Atlas_Tile,
	input:              Platformer_Input,
	coins:              int,
	checkpoints:        int,
	has_checkpoint:     bool,
	checkpoint:         engine.Tile_Position,
	finished:           bool,
	blocks_broken:      int,
	doors_opened:       int,
	elapsed:            f32,
}

// platformer_world_init sets up the map, chunk callbacks, player, and dust.
// allocator owns the map lists and the particle pool.
platformer_world_init :: proc(
	world: ^Platformer_World,
	animations: Platformer_Player_Animations,
	allocator: runtime.Allocator,
) {
	world^ = {}
	world.player_animations = animations
	engine.world_map_init(
		&world.world_map,
		engine.World_Map_Config(Platformer_Tile) {
			tile_size = PLATFORMER_TILE_SIZE,
			layer_count = PLATFORMER_LAYER_COUNT,
			chunk_width = PLATFORMER_CHUNK_WIDTH,
			chunk_height = PLATFORMER_CHUNK_HEIGHT,
			extent = PLATFORMER_WORLD_EXTENT,
			allocator = allocator,
		},
	)
	platformer_world_spawn_player(world)
	world.world_map.on_chunk_load = platformer_chunk_load
	world.world_map.on_chunk_unload = platformer_chunk_unload
	world.world_map.chunk_load_data = world
	world.world_map.chunk_unload_data = world
	engine.particle_pool_init(&world.particles, PLATFORMER_PARTICLE_CAPACITY, allocator)
	platformer_world_init_dust(world)
	platformer_world_init_player_animation(world)
}

// platformer_world_destroy frees the map, particle pool, and chunk lists.
platformer_world_destroy :: proc(world: ^Platformer_World) {
	engine.world_map_destroy(&world.world_map)
	engine.particle_pool_destroy(&world.particles)
}

// platformer_world_reset restores the start state and clears every edit. It
// keeps the loaded chunks, so a restart does not grow the scene arena.
platformer_world_reset :: proc(world: ^Platformer_World) {
	animations := world.player_animations
	dust_tile := world.dust_tile
	world.chunks = {}
	for entry in world.world_map.chunks {
		platformer_chunk_paint_base(world, entry.position)
	}
	world.player = {}
	world.enemies = {}
	world.enemy_count = 0
	world.input = {}
	world.coins = 0
	world.checkpoints = 0
	world.has_checkpoint = false
	world.checkpoint = {}
	world.finished = false
	world.blocks_broken = 0
	world.doors_opened = 0
	world.elapsed = 0
	world.player_animations = animations
	world.dust_tile = dust_tile
	platformer_world_spawn_player(world)
	engine.particle_pool_clear(&world.particles)
	platformer_world_init_dust(world)
	platformer_world_init_player_animation(world)
}

// platformer_world_set_particle_tile sets the atlas tile used by dust.
platformer_world_set_particle_tile :: proc(
	world: ^Platformer_World,
	tile: engine.Texture_Atlas_Tile,
) {
	world.dust_tile = tile
	world.dust_emitter.config.tile = tile
}

// platformer_world_tile_is_solid reports whether a tile blocks movement.
platformer_world_tile_is_solid :: proc(tile: Platformer_Tile) -> bool {
	switch tile {
	case .Ground, .Door, .Breakable:
		return true
	case .Empty, .One_Way, .Coin, .Open_Door, .Exit, .Torch, .Decor:
		return false
	}
	return false
}

// platformer_world_tile_center returns the center of a tile in world pixels.
platformer_world_tile_center :: proc(
	world: ^Platformer_World,
	tile_position: engine.Tile_Position,
) -> engine.Vec2 {
	size := f32(world.world_map.tile_size)
	return {(f32(tile_position.x) + 0.5) * size, (f32(tile_position.y) + 0.5) * size}
}

// platformer_world_player_rect returns the player collision rectangle.
platformer_world_player_rect :: proc(world: ^Platformer_World) -> engine.Rect {
	return engine.rect_from_center_size(
		world.player.position,
		{PLATFORMER_PLAYER_HALF.x * 2, PLATFORMER_PLAYER_HALF.y * 2},
	)
}

// platformer_world_get reads one tile from one layer.
platformer_world_get :: proc(
	world: ^Platformer_World,
	tile_position: engine.Tile_Position,
	layer: Platformer_Layer,
) -> (
	tile: Platformer_Tile,
	found: bool,
) {
	return engine.world_map_get(&world.world_map, tile_position, int(layer))
}

// platformer_world_set writes one tile in one layer.
platformer_world_set :: proc(
	world: ^Platformer_World,
	tile_position: engine.Tile_Position,
	tile: Platformer_Tile,
	layer: Platformer_Layer,
) -> bool {
	return engine.world_map_set(&world.world_map, tile_position, tile, int(layer))
}

// platformer_world_step runs one fixed step. It consumes the one-shot input
// flags after use.
platformer_world_step :: proc(world: ^Platformer_World, input: Platformer_Input, delta_time: f32) {
	if delta_time <= 0 {
		return
	}
	world.elapsed += delta_time
	_platformer_world_player_step(world, input, delta_time)
	if input.interact_pressed {
		platformer_world_interact(world)
	}
	platformer_world_collect(world)
	platformer_world_enemies_update(world, delta_time)
	engine.particle_pool_update(&world.particles, delta_time)
	world.input.jump_pressed = false
	world.input.interact_pressed = false
}

// platformer_world_interact opens a nearby door or breaks a nearby block. It
// returns true when it changed a tile.
platformer_world_interact :: proc(world: ^Platformer_World) -> (changed: bool) {
	player_tile := engine.world_map_pixel_vec_to_tile(world.world_map, world.player.position)
	for offset_y in -1 ..= 1 {
		for offset_x in -1 ..= 1 {
			position := engine.Tile_Position{player_tile.x + offset_x, player_tile.y + offset_y}
			tile, found := platformer_world_get(world, position, .Objects)
			if !found {
				continue
			}
			if tile == .Door {
				platformer_world_set(world, position, .Open_Door, .Objects)
				world.doors_opened += 1
				_platformer_world_burst(world, platformer_world_tile_center(world, position), 4)
				return true
			}
			if tile == .Breakable {
				platformer_world_set(world, position, .Empty, .Objects)
				world.blocks_broken += 1
				_platformer_world_burst(world, platformer_world_tile_center(world, position), 6)
				return true
			}
		}
	}
	return false
}

// platformer_world_collect takes coins, the checkpoint, and the exit in the
// player rectangle.
platformer_world_collect :: proc(world: ^Platformer_World) {
	player_rect := platformer_world_player_rect(world)
	min_tile, max_tile := _platformer_world_body_tile_range(
		world,
		world.player.position,
		PLATFORMER_PLAYER_HALF,
	)
	for tile_y in min_tile.y ..= max_tile.y {
		for tile_x in min_tile.x ..= max_tile.x {
			position := engine.Tile_Position{tile_x, tile_y}
			tile, found := platformer_world_get(world, position, .Objects)
			if !found || tile != .Coin {
				continue
			}
			if !engine.rect_is_overlapping(
				player_rect,
				engine.world_map_tile_rect(world.world_map, position),
			) {
				continue
			}
			platformer_world_set(world, position, .Empty, .Objects)
			world.coins += 1
			_platformer_world_burst(world, platformer_world_tile_center(world, position), 4)
		}
	}

	checkpoint_rect := engine.world_map_tile_rect(world.world_map, PLATFORMER_CHECKPOINT_TILE)
	if !world.has_checkpoint && engine.rect_is_overlapping(player_rect, checkpoint_rect) {
		world.has_checkpoint = true
		world.checkpoint = PLATFORMER_CHECKPOINT_TILE
		world.checkpoints += 1
		_platformer_world_burst(world, platformer_world_tile_center(world, world.checkpoint), 8)
	}

	if world.finished {
		return
	}
	_, exit_found := platformer_world_get(world, PLATFORMER_EXIT_TILE, .Objects)
	if exit_found &&
	   engine.rect_is_overlapping(
		   player_rect,
		   engine.world_map_tile_rect(world.world_map, PLATFORMER_EXIT_TILE),
	   ) {
		world.finished = true
	}
}

// platformer_world_enemies_update advances every active enemy.
platformer_world_enemies_update :: proc(world: ^Platformer_World, delta_time: f32) {
	for index in 0 ..< len(world.enemies) {
		enemy := &world.enemies[index]
		if !enemy.active {
			continue
		}
		switch enemy.kind {
		case .Walker:
			_platformer_world_walker_update(world, enemy, delta_time)
		case .Hopper:
			_platformer_world_hopper_update(world, enemy, delta_time)
		}
	}
}

// platformer_world_active_enemy_count returns the live enemy count.
platformer_world_active_enemy_count :: proc(world: ^Platformer_World) -> int {
	return world.enemy_count
}

// platformer_world_animation_state returns the current player state.
platformer_world_animation_state :: proc(world: ^Platformer_World) -> Platformer_Player_State {
	return engine.sprite_animation_state_machine_current(&world.player.state_machine)
}

// platformer_world_init_player_animation builds the locomotion state machine.
platformer_world_init_player_animation :: proc(world: ^Platformer_World) {
	world.player_states[0] = {
		id        = .Idle,
		animation = world.player_animations.idle,
		looping   = true,
		speed     = 1,
	}
	world.player_states[1] = {
		id        = .Run,
		animation = world.player_animations.run,
		looping   = true,
		speed     = 1,
	}
	world.player_states[2] = {
		id        = .Jump,
		animation = world.player_animations.jump,
		looping   = false,
		speed     = 1,
	}
	world.player_states[3] = {
		id        = .Fall,
		animation = world.player_animations.fall,
		looping   = true,
		speed     = 1,
	}
	transition_index := 0
	for from in Platformer_Player_State {
		for to in Platformer_Player_State {
			if from == to {
				continue
			}
			world.player_transitions[transition_index] = {
				from = from,
				to   = to,
			}
			transition_index += 1
		}
	}
	engine.sprite_animation_state_machine_init(
		&world.player.state_machine,
		world.player_states[:],
		world.player_transitions[:],
		.Idle,
	)
}

// platformer_world_init_dust starts the dust emitter with no spawn rate. The
// player step calls the emitter only while it runs on the ground.
platformer_world_init_dust :: proc(world: ^Platformer_World) {
	engine.particle_emitter_init(
		&world.dust_emitter,
		engine.Particle_Emitter_Config {
			spawn_rate = PLATFORMER_DUST_RATE,
			lifetime_min = 0.16,
			lifetime_max = 0.34,
			speed_min = 8,
			speed_max = 34,
			angle = -math.PI / 2,
			spread = math.PI,
			acceleration = {0, 90},
			start_color = {206, 184, 144, 190},
			end_color = {206, 184, 144, 0},
			start_size = {4, 4},
			end_size = {1, 1},
			spin_min = -5,
			spin_max = 5,
			tile = world.dust_tile,
		},
		PLATFORMER_DUST_SEED,
	)
}

// platformer_world_spawn_player places the player on the start tile.
platformer_world_spawn_player :: proc(world: ^Platformer_World) {
	world.player = Platformer_Player {
		position = platformer_world_tile_center(world, PLATFORMER_START_TILE),
		facing   = 1,
	}
}

@(private)
_platformer_world_player_step :: proc(
	world: ^Platformer_World,
	input: Platformer_Input,
	delta_time: f32,
) {
	player := &world.player
	if input.jump_pressed {
		player.jump_buffer_timer = PLATFORMER_JUMP_BUFFER_TIME
	}
	player.jump_buffer_timer = max(player.jump_buffer_timer - delta_time, 0)

	if player.on_ground {
		player.coyote_timer = PLATFORMER_COYOTE_TIME
	} else {
		player.coyote_timer = max(player.coyote_timer - delta_time, 0)
	}

	move_x := clamp(input.move_x, -1, 1)
	player.velocity.x = move_x * PLATFORMER_RUN_SPEED
	if move_x < 0 {
		player.facing = -1
	} else if move_x > 0 {
		player.facing = 1
	}

	if player.jump_buffer_timer > 0 && (player.on_ground || player.coyote_timer > 0) {
		player.velocity.y = -PLATFORMER_JUMP_SPEED
		player.on_ground = false
		player.coyote_timer = 0
		player.jump_buffer_timer = 0
		_platformer_world_burst(
			world,
			{player.position.x, player.position.y + PLATFORMER_PLAYER_HALF.y},
			5,
		)
	}

	was_on_ground := player.on_ground
	if player.velocity.x != 0 {
		_platformer_world_move_body_x(
			world,
			&player.position,
			&player.velocity,
			PLATFORMER_PLAYER_HALF,
			player.velocity.x * delta_time,
		)
	}

	player.velocity.y += PLATFORMER_GRAVITY * delta_time
	player.velocity.y = min(player.velocity.y, PLATFORMER_MAX_FALL_SPEED)
	player.on_ground = false
	if player.velocity.y != 0 {
		moving_down := player.velocity.y > 0
		vertical_hit := _platformer_world_move_body_y(
			world,
			&player.position,
			&player.velocity,
			PLATFORMER_PLAYER_HALF,
			player.velocity.y * delta_time,
			true,
		)
		if vertical_hit && moving_down {
			player.on_ground = true
		}
	}

	if !was_on_ground && player.on_ground {
		_platformer_world_burst(
			world,
			{player.position.x, player.position.y + PLATFORMER_PLAYER_HALF.y},
			7,
		)
	}
	if player.on_ground && abs(player.velocity.x) > 1 {
		world.dust_emitter.position = {
			player.position.x,
			player.position.y + PLATFORMER_PLAYER_HALF.y,
		}
		engine.particle_emitter_update(&world.dust_emitter, &world.particles, delta_time)
	}

	_platformer_world_player_animation_update(world, delta_time)
}

@(private)
_platformer_world_player_animation_update :: proc(world: ^Platformer_World, delta_time: f32) {
	machine := &world.player.state_machine
	target := Platformer_Player_State.Idle
	if !world.player.on_ground {
		target = world.player.velocity.y < 0 ? .Jump : .Fall
	} else if abs(world.player.velocity.x) > 1 {
		target = .Run
	}
	engine.sprite_animation_state_machine_clear_events(machine)
	if engine.sprite_animation_state_machine_current(machine) != target {
		engine.sprite_animation_state_machine_transition(machine, target)
	}
	engine.sprite_animation_state_machine_update(machine, delta_time)
}

@(private)
_platformer_world_move_body_x :: proc(
	world: ^Platformer_World,
	position: ^engine.Vec2,
	velocity: ^engine.Vec2,
	half: engine.Vec2,
	amount: f32,
) -> (
	hit: bool,
) {
	if amount == 0 {
		return false
	}
	position.x += amount
	position.x = clamp(position.x, half.x, PLATFORMER_WORLD_WIDTH - half.x)
	if position.x <= half.x || position.x >= PLATFORMER_WORLD_WIDTH - half.x {
		velocity.x = 0
		return true
	}

	min_tile, max_tile := _platformer_world_body_tile_range(world, position^, half)
	limit := amount > 0 ? PLATFORMER_WORLD_WIDTH : f32(0)
	for tile_y in min_tile.y ..= max_tile.y {
		for tile_x in min_tile.x ..= max_tile.x {
			if !_platformer_world_position_is_solid(world, {tile_x, tile_y}) {
				continue
			}
			if amount > 0 {
				limit = min(
					limit,
					f32(tile_x * PLATFORMER_TILE_SIZE) - half.x - PLATFORMER_COLLISION_GAP,
				)
			} else {
				limit = max(
					limit,
					f32((tile_x + 1) * PLATFORMER_TILE_SIZE) + half.x + PLATFORMER_COLLISION_GAP,
				)
			}
			hit = true
		}
	}
	if hit {
		position.x = limit
		velocity.x = 0
	}
	return hit
}

@(private)
_platformer_world_move_body_y :: proc(
	world: ^Platformer_World,
	position: ^engine.Vec2,
	velocity: ^engine.Vec2,
	half: engine.Vec2,
	amount: f32,
	break_blocks: bool,
) -> (
	hit: bool,
) {
	if amount == 0 {
		return false
	}
	previous_bottom := position.y + half.y
	position.y += amount
	position.y = clamp(position.y, half.y, PLATFORMER_WORLD_HEIGHT - half.y)
	if position.y <= half.y || position.y >= PLATFORMER_WORLD_HEIGHT - half.y {
		velocity.y = 0
		return true
	}

	min_tile, max_tile := _platformer_world_body_tile_range(world, position^, half)
	limit := amount > 0 ? PLATFORMER_WORLD_HEIGHT : f32(0)
	for tile_y in min_tile.y ..= max_tile.y {
		for tile_x in min_tile.x ..= max_tile.x {
			position_tile := engine.Tile_Position{tile_x, tile_y}
			solid := false
			tile, found := platformer_world_get(world, position_tile, .Terrain)
			if found {
				if tile == .One_Way {
					if amount > 0 {
						tile_top := f32(tile_y * PLATFORMER_TILE_SIZE)
						solid = previous_bottom <= tile_top + PLATFORMER_ONE_WAY_TOLERANCE
					}
				} else if platformer_world_tile_is_solid(tile) {
					solid = true
				}
			}
			object, object_found := platformer_world_get(world, position_tile, .Objects)
			if object_found {
				if object == .Breakable && amount < 0 && break_blocks {
					platformer_world_set(world, position_tile, .Empty, .Objects)
					world.blocks_broken += 1
					_platformer_world_burst(
						world,
						platformer_world_tile_center(world, position_tile),
						6,
					)
					solid = false
				} else if platformer_world_tile_is_solid(object) {
					solid = true
				}
			}
			if !solid {
				continue
			}
			if amount > 0 {
				limit = min(limit, f32(tile_y * PLATFORMER_TILE_SIZE) - half.y)
			} else {
				limit = max(limit, f32((tile_y + 1) * PLATFORMER_TILE_SIZE) + half.y)
			}
			hit = true
		}
	}
	if hit {
		position.y = limit
		velocity.y = 0
	}
	return hit
}

@(private)
_platformer_world_body_tile_range :: proc(
	world: ^Platformer_World,
	position: engine.Vec2,
	half: engine.Vec2,
) -> (
	min_tile: engine.Tile_Position,
	max_tile: engine.Tile_Position,
) {
	left := position.x - half.x
	top := position.y - half.y
	right := position.x + half.x - PLATFORMER_COLLISION_GAP
	bottom := position.y + half.y - PLATFORMER_COLLISION_GAP
	min_tile = engine.world_map_pixel_vec_to_tile(world.world_map, {left, top})
	max_tile = engine.world_map_pixel_vec_to_tile(world.world_map, {right, bottom})
	return min_tile, max_tile
}

@(private)
_platformer_world_position_is_solid :: proc(
	world: ^Platformer_World,
	position: engine.Tile_Position,
) -> bool {
	tile, found := platformer_world_get(world, position, .Terrain)
	if found && platformer_world_tile_is_solid(tile) {
		return true
	}
	object, object_found := platformer_world_get(world, position, .Objects)
	if object_found && platformer_world_tile_is_solid(object) {
		return true
	}
	return false
}

@(private)
_platformer_world_burst :: proc(world: ^Platformer_World, position: engine.Vec2, count: int) {
	world.dust_emitter.position = position
	engine.particle_emitter_burst(&world.dust_emitter, &world.particles, count)
}

@(private)
_platformer_world_walker_update :: proc(
	world: ^Platformer_World,
	enemy: ^Platformer_Enemy,
	delta_time: f32,
) {
	enemy.velocity.y += PLATFORMER_GRAVITY * delta_time
	enemy.velocity.y = min(enemy.velocity.y, PLATFORMER_MAX_FALL_SPEED)
	enemy.on_ground = false
	if enemy.velocity.x == 0 {
		enemy.velocity.x = 28
	}
	if _platformer_world_move_body_x(
		world,
		&enemy.position,
		&enemy.velocity,
		PLATFORMER_ENEMY_HALF,
		enemy.velocity.x * delta_time,
	) {
		enemy.velocity.x = -enemy.velocity.x
	}
	moving_down := enemy.velocity.y > 0
	if _platformer_world_move_body_y(
		   world,
		   &enemy.position,
		   &enemy.velocity,
		   PLATFORMER_ENEMY_HALF,
		   enemy.velocity.y * delta_time,
		   false,
	   ) &&
	   moving_down {
		enemy.on_ground = true
	}
	if enemy.on_ground {
		ahead_x :=
			enemy.position.x + (enemy.velocity.x > 0 ? 1 : -1) * (PLATFORMER_ENEMY_HALF.x + 3)
		below := engine.Vec2{ahead_x, enemy.position.y + PLATFORMER_ENEMY_HALF.y + 4}
		below_tile := engine.world_map_pixel_vec_to_tile(world.world_map, below)
		if !_platformer_world_position_is_solid(world, below_tile) {
			enemy.velocity.x = -enemy.velocity.x
		}
	}
}

@(private)
_platformer_world_hopper_update :: proc(
	world: ^Platformer_World,
	enemy: ^Platformer_Enemy,
	delta_time: f32,
) {
	if enemy.on_ground {
		enemy.hop_timer -= delta_time
		if enemy.hop_timer <= 0 {
			enemy.velocity.y = -PLATFORMER_HOP_SPEED
			enemy.on_ground = false
			enemy.hop_timer = PLATFORMER_HOP_PERIOD
		}
	}
	enemy.velocity.y += PLATFORMER_GRAVITY * delta_time
	enemy.velocity.y = min(enemy.velocity.y, PLATFORMER_MAX_FALL_SPEED)
	enemy.on_ground = false
	moving_down := enemy.velocity.y > 0
	if _platformer_world_move_body_y(
		   world,
		   &enemy.position,
		   &enemy.velocity,
		   PLATFORMER_ENEMY_HALF,
		   enemy.velocity.y * delta_time,
		   false,
	   ) &&
	   moving_down {
		enemy.on_ground = true
	}
}
