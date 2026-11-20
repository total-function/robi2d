package game

import "../../engine"
import "base:runtime"
import "core:math"

// Stealth slice constants. The room uses a fixed tile grid and two guards, so a
// fixed step allocates nothing.
STEALTH_TILE_SIZE :: 32
STEALTH_MAP_WIDTH :: 30
STEALTH_MAP_HEIGHT :: 17
STEALTH_WORLD_WIDTH :: STEALTH_MAP_WIDTH * STEALTH_TILE_SIZE
STEALTH_WORLD_HEIGHT :: STEALTH_MAP_HEIGHT * STEALTH_TILE_SIZE
STEALTH_CHUNK_SIZE :: 16
STEALTH_MAX_GUARDS :: 2
STEALTH_PLAYER_RADIUS :: 9
STEALTH_PLAYER_SPEED :: 130
STEALTH_GUARD_RADIUS :: 10
STEALTH_GUARD_SPEED :: 84
STEALTH_VISION_RANGE :: 240
STEALTH_SHADOW_VISION_RANGE :: 112
STEALTH_VISION_HALF_ANGLE :: 0.6
STEALTH_CATCH_RADIUS :: 22
STEALTH_EXIT_RADIUS :: 26
STEALTH_MAX_LIGHTS :: 2
STEALTH_WEST_LIGHT_RADIUS :: 144
STEALTH_EAST_LIGHT_RADIUS :: 156
STEALTH_START_TILE :: engine.Tile_Position{3, 8}
STEALTH_EXIT_TILE :: engine.Tile_Position{27, 8}
STEALTH_WEST_LIGHT_TILE :: engine.Tile_Position{14, 4}
STEALTH_EAST_LIGHT_TILE :: engine.Tile_Position{24, 8}

// Stealth_Tile is one room tile. Only a wall blocks movement and sight.
Stealth_Tile :: enum {
	Floor,
	Wall,
}

// Stealth_Alert_State is the room alert. A guard that sees the player raises
// the alert for the rest of the run.
Stealth_Alert_State :: enum {
	Hidden,
	Alert,
}

// Stealth_Exposure_State reports whether a room light illuminates the player.
Stealth_Exposure_State :: enum {
	Shadow,
	Lit,
}

// Stealth_State is the run result. A reset returns it to Playing.
Stealth_State :: enum {
	Playing,
	Won,
	Lost,
}

// Stealth_Guard is one guard. facing is an angle in radians.
Stealth_Guard :: struct {
	position: engine.Vec2,
	facing:   f32,
	alerted:  bool,
}

// Stealth_Light is a point light with a radius in world pixels.
Stealth_Light :: struct {
	position: engine.Vec2,
	radius:   f32,
}

// Stealth_World is the room state outside rendering. The world owns the
// chunked tile map through allocator.
Stealth_World :: struct {
	tile_map:        engine.World_Map(Stealth_Tile),
	player_position: engine.Vec2,
	guards:          [STEALTH_MAX_GUARDS]Stealth_Guard,
	guard_count:     int,
	exit_position:   engine.Vec2,
	lights:          [STEALTH_MAX_LIGHTS]Stealth_Light,
	light_count:     int,
	exposure:        Stealth_Exposure_State,
	state:           Stealth_State,
	alert:           Stealth_Alert_State,
	elapsed:         f32,
	vision_rays:     int,
	allocator:       runtime.Allocator,
}

// stealth_world_init creates the room tile map and resets the run. Call
// stealth_world_destroy when done.
stealth_world_init :: proc(world: ^Stealth_World, allocator: runtime.Allocator) {
	world^ = {}
	world.allocator = allocator
	extent := engine.Tile_Position {
		(STEALTH_MAP_WIDTH + STEALTH_CHUNK_SIZE - 1) / STEALTH_CHUNK_SIZE,
		(STEALTH_MAP_HEIGHT + STEALTH_CHUNK_SIZE - 1) / STEALTH_CHUNK_SIZE,
	}
	engine.world_map_init(
		&world.tile_map,
		engine.World_Map_Config(Stealth_Tile) {
			tile_size = STEALTH_TILE_SIZE,
			layer_count = 1,
			chunk_width = STEALTH_CHUNK_SIZE,
			chunk_height = STEALTH_CHUNK_SIZE,
			extent = extent,
			allocator = allocator,
		},
	)
	stealth_world_reset(world)
}

// stealth_world_destroy frees the room tile map.
stealth_world_destroy :: proc(world: ^Stealth_World) {
	engine.world_map_destroy(&world.tile_map)
	world^ = {}
}

// stealth_world_reset rebuilds the room, the player, the guards, and the run
// state. It reuses the tile map and allocates nothing.
stealth_world_reset :: proc(world: ^Stealth_World) {
	_stealth_world_build_layout(world)
	world.player_position = stealth_world_tile_center(STEALTH_START_TILE)
	world.exit_position = stealth_world_tile_center(STEALTH_EXIT_TILE)
	world.light_count = STEALTH_MAX_LIGHTS
	world.lights[0] = {
		position = stealth_world_tile_center(STEALTH_WEST_LIGHT_TILE),
		radius   = STEALTH_WEST_LIGHT_RADIUS,
	}
	world.lights[1] = {
		position = stealth_world_tile_center(STEALTH_EAST_LIGHT_TILE),
		radius   = STEALTH_EAST_LIGHT_RADIUS,
	}
	world.guard_count = STEALTH_MAX_GUARDS
	world.guards[0] = {
		position = stealth_world_tile_center({10, 4}),
		facing   = 0,
	}
	world.guards[1] = {
		position = stealth_world_tile_center({22, 8}),
		facing   = math.PI,
	}
	world.exposure = stealth_world_point_is_lit(world, world.player_position) ? .Lit : .Shadow
	world.state = .Playing
	world.alert = .Hidden
	world.elapsed = 0
	world.vision_rays = 0
}

// stealth_world_tile_center returns the world center of a tile.
stealth_world_tile_center :: proc(position: engine.Tile_Position) -> engine.Vec2 {
	return {
		(f32(position.x) + 0.5) * STEALTH_TILE_SIZE,
		(f32(position.y) + 0.5) * STEALTH_TILE_SIZE,
	}
}

// stealth_world_tile_at returns the tile under a world point.
stealth_world_tile_at :: proc(
	world: ^Stealth_World,
	position: engine.Vec2,
) -> engine.Tile_Position {
	return engine.world_map_pixel_vec_to_tile(world.tile_map, position)
}

// stealth_world_tile_walkable is the movement callback. A wall and an
// unloaded tile are both blocked.
stealth_world_tile_walkable :: proc(
	world_map: ^engine.World_Map(Stealth_Tile),
	position: engine.Tile_Position,
) -> bool {
	tile, found := engine.world_map_get(world_map, position)
	return found && tile == .Floor
}

// stealth_world_tile_blocks_sight is the vision callback. A wall and an
// unloaded tile both block a ray.
stealth_world_tile_blocks_sight :: proc(
	world_map: ^engine.World_Map(Stealth_Tile),
	position: engine.Tile_Position,
) -> bool {
	tile, found := engine.world_map_get(world_map, position)
	return !found || tile == .Wall
}

// stealth_world_point_is_lit reports whether `target` sits inside any room
// light pool with an unblocked line of sight from that light.
stealth_world_point_is_lit :: proc(world: ^Stealth_World, target: engine.Vec2) -> bool {
	for index in 0 ..< world.light_count {
		light := world.lights[index]
		if light.radius <= 0 {
			continue
		}
		to_target := target - light.position
		distance := engine.vec_length(to_target)
		if distance > light.radius {
			continue
		}
		if distance <= 0.001 {
			return true
		}
		ray := engine.Ray {
			origin       = light.position,
			direction    = to_target,
			max_distance = distance,
		}
		hit, _, found := engine.ray_world_map(
			&world.tile_map,
			ray,
			stealth_world_tile_blocks_sight,
		)
		if !found || hit.distance >= distance - 0.001 {
			return true
		}
	}
	return false
}

// stealth_world_vision_range_for_target returns the sight distance for `target`.
// A lit target is visible at STEALTH_VISION_RANGE; a target in shadow is
// visible only within STEALTH_SHADOW_VISION_RANGE.
stealth_world_vision_range_for_target :: proc(world: ^Stealth_World, target: engine.Vec2) -> f32 {
	if stealth_world_point_is_lit(world, target) {
		return STEALTH_VISION_RANGE
	}
	return STEALTH_SHADOW_VISION_RANGE
}

// stealth_world_guard_can_see reports whether guard `index` sees `target`.
// Range (extended by room light) and cone angle are checked first, then a tile
// ray checks the walls.
stealth_world_guard_can_see :: proc(
	world: ^Stealth_World,
	index: int,
	target: engine.Vec2,
) -> bool {
	if index < 0 || index >= world.guard_count {
		return false
	}
	guard := world.guards[index]
	to_target := target - guard.position
	distance := engine.vec_length(to_target)
	vision_range := stealth_world_vision_range_for_target(world, target)
	if distance <= 0 || distance > vision_range {
		return false
	}

	angle := engine.vec_angle(to_target)
	angle_difference := _stealth_world_angle_difference(angle, guard.facing)
	if abs(angle_difference) > STEALTH_VISION_HALF_ANGLE {
		return false
	}

	ray := engine.Ray {
		origin       = guard.position,
		direction    = to_target,
		max_distance = distance,
	}
	hit, _, found := engine.ray_world_map(&world.tile_map, ray, stealth_world_tile_blocks_sight)
	world.vision_rays += 1
	if found && hit.distance < distance - 0.001 {
		return false
	}
	return true
}

// stealth_world_step advances the player, the light exposure, the guard vision,
// the alerts, and the guard chase by delta_time seconds. move is a direction in
// the range -1 to 1 on each axis.
stealth_world_step :: proc(world: ^Stealth_World, move: engine.Vec2, delta_time: f32) {
	if world.state != .Playing || delta_time <= 0 {
		return
	}

	world.elapsed += delta_time
	_stealth_world_move_player(world, move, delta_time)
	world.exposure = stealth_world_point_is_lit(world, world.player_position) ? .Lit : .Shadow

	if engine.vec_distance(world.player_position, world.exit_position) <= STEALTH_EXIT_RADIUS {
		world.state = .Won
		return
	}

	_stealth_world_update_vision(world)
	_stealth_world_move_guards(world, delta_time)

	for index in 0 ..< world.guard_count {
		if engine.vec_distance(world.guards[index].position, world.player_position) <=
		   STEALTH_CATCH_RADIUS {
			world.state = .Lost
			return
		}
	}
}

// stealth_world_set_tile writes one tile. The test helpers use it to build a
// small controlled room.
@(private)
stealth_world_set_tile :: proc(
	world: ^Stealth_World,
	position: engine.Tile_Position,
	tile: Stealth_Tile,
) {
	_ = engine.world_map_set(&world.tile_map, position, tile)
}

@(private)
stealth_world_fill :: proc(world: ^Stealth_World, tile: Stealth_Tile) {
	for row in 0 ..< STEALTH_MAP_HEIGHT {
		for column in 0 ..< STEALTH_MAP_WIDTH {
			stealth_world_set_tile(world, {column, row}, tile)
		}
	}
}

@(private)
_stealth_world_build_layout :: proc(world: ^Stealth_World) {
	stealth_world_fill(world, .Floor)
	for column in 0 ..< STEALTH_MAP_WIDTH {
		stealth_world_set_tile(world, {column, 0}, .Wall)
		stealth_world_set_tile(world, {column, STEALTH_MAP_HEIGHT - 1}, .Wall)
	}
	for row in 0 ..< STEALTH_MAP_HEIGHT {
		stealth_world_set_tile(world, {0, row}, .Wall)
		stealth_world_set_tile(world, {STEALTH_MAP_WIDTH - 1, row}, .Wall)
	}
	for row in 2 ..= 12 {
		stealth_world_set_tile(world, {18, row}, .Wall)
	}
	stealth_world_set_tile(world, {14, 11}, .Wall)
}

@(private)
stealth_world_position_blocked :: proc(
	world: ^Stealth_World,
	position: engine.Vec2,
	radius: f32,
) -> bool {
	corners := [4]engine.Vec2 {
		{position.x - radius, position.y - radius},
		{position.x + radius, position.y - radius},
		{position.x + radius, position.y + radius},
		{position.x - radius, position.y + radius},
	}
	for corner in corners {
		tile := engine.world_map_pixel_vec_to_tile(world.tile_map, corner)
		if !stealth_world_tile_walkable(&world.tile_map, tile) {
			return true
		}
	}
	return false
}

@(private)
_stealth_world_move_with_collision :: proc(
	world: ^Stealth_World,
	position: ^engine.Vec2,
	move: engine.Vec2,
	speed: f32,
	delta_time: f32,
	radius: f32,
) {
	direction := move
	length := engine.vec_length(direction)
	if length <= 0 {
		return
	}
	if length > 1 {
		direction /= length
	}
	step := direction * speed * delta_time

	candidate := position^
	candidate.x += step.x
	if !stealth_world_position_blocked(world, candidate, radius) {
		position^ = candidate
	}

	candidate = position^
	candidate.y += step.y
	if !stealth_world_position_blocked(world, candidate, radius) {
		position^ = candidate
	}
}

@(private)
_stealth_world_move_player :: proc(world: ^Stealth_World, move: engine.Vec2, delta_time: f32) {
	_stealth_world_move_with_collision(
		world,
		&world.player_position,
		move,
		STEALTH_PLAYER_SPEED,
		delta_time,
		STEALTH_PLAYER_RADIUS,
	)
}

@(private)
_stealth_world_update_vision :: proc(world: ^Stealth_World) {
	world.vision_rays = 0
	alerted := false
	for index in 0 ..< world.guard_count {
		guard := &world.guards[index]
		if stealth_world_guard_can_see(world, index, world.player_position) {
			guard.alerted = true
		}
		if guard.alerted {
			alerted = true
		}
	}
	if alerted {
		world.alert = .Alert
	}
}

@(private)
_stealth_world_move_guards :: proc(world: ^Stealth_World, delta_time: f32) {
	for index in 0 ..< world.guard_count {
		guard := &world.guards[index]
		if !guard.alerted {
			continue
		}
		to_player := world.player_position - guard.position
		distance := engine.vec_length(to_player)
		if distance <= STEALTH_CATCH_RADIUS {
			continue
		}
		_stealth_world_move_with_collision(
			world,
			&guard.position,
			to_player / distance,
			STEALTH_GUARD_SPEED,
			delta_time,
			STEALTH_GUARD_RADIUS,
		)
	}
}

@(private)
_stealth_world_angle_difference :: proc(a, b: f32) -> f32 {
	return math.atan2_f32(math.sin_f32(a - b), math.cos_f32(a - b))
}
