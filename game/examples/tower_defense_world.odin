package game

import "../../engine"
import "base:runtime"

// Tower defense slice constants. Sizes are world pixels and times are seconds.
TD_GRID_SIZE :: 20
TD_TILE_SIZE :: 64
TD_WORLD_SIZE :: TD_GRID_SIZE * TD_TILE_SIZE
TD_ENTRANCE :: engine.Tile_Position{0, TD_GRID_SIZE / 2}
TD_EXIT :: engine.Tile_Position{TD_GRID_SIZE - 1, TD_GRID_SIZE / 2}
TD_MAX_ENEMIES :: 64
TD_MAX_PROJECTILES :: 256
TD_MAX_WAVES :: 10
TD_PEAK_ENEMIES :: 50
TD_START_GOLD :: 160
TD_START_LIVES :: 20
TD_WAVE_SPAWN_INTERVAL :: 0.30
TD_WAVE_BREAK :: 3.0
TD_SAVE_VERSION :: 1
TD_SAVE_FILE :: "tower_defense.json"
TD_ENEMY_SEPARATION :: 12
TD_ENEMY_SEPARATION_PASSES :: 1
TD_SLOW_EFFECT_SECONDS :: 1.5

// Minimap colors.
TD_MINIMAP_GROUND_COLOR :: engine.Color{44, 86, 60, 255}
TD_MINIMAP_WALL_COLOR :: engine.Color{110, 90, 70, 255}
TD_MINIMAP_RAPID_COLOR :: engine.Color{90, 170, 255, 255}
TD_MINIMAP_SLOW_COLOR :: engine.Color{190, 120, 250, 255}
TD_MINIMAP_SPLASH_COLOR :: engine.Color{250, 160, 70, 255}
TD_MINIMAP_ENEMY_COLOR :: engine.Color{230, 80, 70, 255}
TD_MINIMAP_ENTRANCE_COLOR :: engine.Color{90, 220, 120, 255}
TD_MINIMAP_EXIT_COLOR :: engine.Color{250, 220, 80, 255}

// Td_Terrain is one build-grid tile. A tower also sets its tile to Wall, so the
// flow field needs one rule for both walls and towers.
Td_Terrain :: enum {
	Ground,
	Wall,
}

// Td_Build_Mode is the build control the player selected.
Td_Build_Mode :: enum {
	Wall,
	Rapid,
	Slow,
	Splash,
	Erase,
}

// Td_Tower_Kind is the tower placed on a cell.
Td_Tower_Kind :: enum {
	None,
	Rapid,
	Slow,
	Splash,
}

// Td_Build_Result is the outcome of one build or erase action.
Td_Build_Result :: enum {
	Ok,
	Out_Of_Bounds,
	Locked_Tile,
	Occupied,
	Empty,
	No_Gold,
	Blocks_Path,
}

// Td_Enemy_Kind is one enemy type.
Td_Enemy_Kind :: enum {
	Runner,
	Brute,
}

// Td_Tower holds the live state of one tower cell.
Td_Tower :: struct {
	kind:     Td_Tower_Kind,
	cooldown: f32,
	angle:    f32,
}

// Td_Enemy is one enemy from the pool. It follows the shared flow field, so it
// stores no path of its own.
Td_Enemy :: struct {
	handle:     engine.Object_Handle,
	kind:       Td_Enemy_Kind,
	position:   engine.Vec2,
	hp:         f32,
	max_hp:     f32,
	speed:      f32,
	slow_timer: f32,
	gold:       int,
	damage:     int,
}

// Td_Projectile is one homing shot from a tower.
Td_Projectile :: struct {
	handle:      engine.Object_Handle,
	position:    engine.Vec2,
	target:      engine.Object_Handle,
	last_target: engine.Vec2,
	damage:      f32,
	speed:       f32,
	splash:      f32,
	kind:        Td_Tower_Kind,
}

// Td_Target is one spatial hash entry. The position is copied so a tower query
// can pick a target without a pool lookup.
Td_Target :: struct {
	handle:   engine.Object_Handle,
	position: engine.Vec2,
}

// Td_Save is the version 1 save payload.
Td_Save :: struct {
	walls:         [TD_GRID_SIZE][TD_GRID_SIZE]bool,
	towers:        [TD_GRID_SIZE][TD_GRID_SIZE]Td_Tower_Kind,
	wave:          int,
	waves_cleared: int,
	gold:          int,
	lives:         int,
	kills:         int,
}

// Td_Tower_Stats holds the fixed rules of one tower type.
Td_Tower_Stats :: struct {
	range:            f32,
	damage:           f32,
	cooldown:         f32,
	projectile_speed: f32,
	splash:           f32,
}

// Td_Enemy_Stats holds the fixed rules of one enemy type.
Td_Enemy_Stats :: struct {
	hp:     f32,
	speed:  f32,
	gold:   int,
	damage: int,
}

// Td_World holds the whole slice state. It reads no input and draws nothing, so
// a headless test can drive it.
Td_World :: struct {
	tile_map:        engine.World_Map(Td_Terrain),
	field:           engine.Path_Flow_Field,
	field_builds:    int,
	enemies:         engine.Object_Pool(Td_Enemy, engine.Object_Handle),
	projectiles:     engine.Object_Pool(Td_Projectile, engine.Object_Handle),
	targets:         engine.Spatial_Hash(Td_Target),
	query:           [dynamic]Td_Target,
	towers:          [TD_GRID_SIZE][TD_GRID_SIZE]Td_Tower,
	selected:        Td_Build_Mode,
	gold:            int,
	lives:           int,
	wave:            int,
	waves_cleared:   int,
	kills:           int,
	spawn_remaining: int,
	spawn_timer:     f32,
	wave_active:     bool,
	wave_break:      f32,
	elapsed:         f32,
	game_over:       bool,
	finished:        bool,
	allocator:       runtime.Allocator,
}

// td_build_cost returns the gold cost of one build mode.
td_build_cost :: proc(mode: Td_Build_Mode) -> int {
	switch mode {
	case .Wall:
		return 6
	case .Rapid:
		return 45
	case .Slow:
		return 75
	case .Splash:
		return 95
	case .Erase:
		return 0
	}
	return 0
}

// td_build_result_text returns a short message for the HUD.
td_build_result_text :: proc(result: Td_Build_Result) -> string {
	switch result {
	case .Ok:
		return "Built."
	case .Out_Of_Bounds:
		return "Click a grid cell."
	case .Locked_Tile:
		return "The entrance and exit stay open."
	case .Occupied:
		return "That cell is taken."
	case .Empty:
		return "Nothing to remove."
	case .No_Gold:
		return "Not enough gold."
	case .Blocks_Path:
		return "That would block the path."
	}
	return ""
}

// td_tower_stats returns the fixed rules of one tower type.
td_tower_stats :: proc(kind: Td_Tower_Kind) -> Td_Tower_Stats {
	switch kind {
	case .None:
		return {}
	case .Rapid:
		return {range = 112, damage = 7, cooldown = 0.15, projectile_speed = 720}
	case .Slow:
		return {range = 270, damage = 34, cooldown = 1.2, projectile_speed = 520}
	case .Splash:
		return {range = 158, damage = 18, cooldown = 0.8, projectile_speed = 480, splash = 52}
	}
	return {}
}

// td_enemy_stats returns the base rules of one enemy type.
td_enemy_stats :: proc(kind: Td_Enemy_Kind) -> Td_Enemy_Stats {
	switch kind {
	case .Runner:
		return {hp = 30, speed = 96, gold = 6, damage = 1}
	case .Brute:
		return {hp = 120, speed = 60, gold = 14, damage = 2}
	}
	return {}
}

// td_enemy_hp returns the hit points for one enemy in a wave.
td_enemy_hp :: proc(kind: Td_Enemy_Kind, wave: int) -> f32 {
	stats := td_enemy_stats(kind)
	scale := f32(max(wave, 1))
	return stats.hp + scale * (kind == .Runner ? 6 : 24)
}

// td_wave_enemy_count returns how many enemies a wave spawns. Wave 10 is the
// fifty-enemy peak.
td_wave_enemy_count :: proc(wave: int) -> int {
	return clamp(10 + wave * 4, 0, TD_PEAK_ENEMIES)
}

// td_wave_bonus returns the gold paid when a wave is cleared.
td_wave_bonus :: proc(wave: int) -> int {
	return 20 + wave * 6
}

// td_world_init creates the map, the pools, and the starting economy. Call
// td_world_destroy when done. allocator serves the map, the pools, the spatial
// hash, and the flow field.
td_world_init :: proc(world: ^Td_World, allocator: runtime.Allocator) {
	world^ = {}
	world.allocator = allocator
	engine.world_map_init(
		&world.tile_map,
		engine.World_Map_Config(Td_Terrain) {
			tile_size = TD_TILE_SIZE,
			layer_count = 1,
			chunk_width = TD_GRID_SIZE,
			chunk_height = TD_GRID_SIZE,
			extent = engine.Tile_Position{1, 1},
			allocator = allocator,
		},
	)
	engine.object_pool_init(&world.enemies, allocator)
	engine.object_pool_init(&world.projectiles, allocator)
	engine.spatial_hash_init(&world.targets, TD_TILE_SIZE, TD_MAX_ENEMIES, allocator)
	world.query = make([dynamic]Td_Target, 0, TD_MAX_ENEMIES, allocator)
	td_world_reset(world)
}

// td_world_destroy frees the map, the pools, the spatial hash, and the field.
td_world_destroy :: proc(world: ^Td_World) {
	engine.pathfinding_flow_field_destroy(&world.field)
	engine.object_pool_destroy(&world.enemies)
	engine.object_pool_destroy(&world.projectiles)
	engine.spatial_hash_destroy(&world.targets)
	delete(world.query)
	world.query = nil
	engine.world_map_destroy(&world.tile_map)
	world^ = {}
}

// td_world_reset clears the maze, the towers, the pools, and the economy.
td_world_reset :: proc(world: ^Td_World) {
	engine.object_pool_clear(&world.enemies)
	engine.object_pool_clear(&world.projectiles)
	engine.spatial_hash_clear(&world.targets)
	clear(&world.query)

	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			engine.world_map_set(&world.tile_map, {x, y}, .Ground)
			world.towers[y][x] = {}
		}
	}

	world.selected = .Rapid
	world.gold = TD_START_GOLD
	world.lives = TD_START_LIVES
	world.wave = 0
	world.waves_cleared = 0
	world.kills = 0
	world.spawn_remaining = 0
	world.spawn_timer = 0
	world.wave_active = false
	world.wave_break = 0
	world.elapsed = 0
	world.game_over = false
	world.finished = false
	td_world_rebuild_field(world)
}

// td_world_bounds returns the inclusive tile search area.
td_world_bounds :: proc() -> engine.Path_Bounds {
	return {min = {0, 0}, max = {TD_GRID_SIZE - 1, TD_GRID_SIZE - 1}}
}

// td_world_tile_in_bounds reports whether a tile is on the build grid.
td_world_tile_in_bounds :: proc(tile: engine.Tile_Position) -> bool {
	return tile.x >= 0 && tile.x < TD_GRID_SIZE && tile.y >= 0 && tile.y < TD_GRID_SIZE
}

// td_tile_walkable is the path callback. A wall tile and a tower tile are both
// blocked.
td_tile_walkable :: proc(
	world_map: ^engine.World_Map(Td_Terrain),
	position: engine.Tile_Position,
) -> bool {
	tile, found := engine.world_map_get(world_map, position)
	return found && tile == .Ground
}

// td_world_tile_center returns the world center of a tile.
td_world_tile_center :: proc(world: ^Td_World, tile: engine.Tile_Position) -> engine.Vec2 {
	return(
		engine.world_map_tile_to_pixel_vec(world.tile_map, tile) +
		engine.Vec2{f32(TD_TILE_SIZE) / 2, f32(TD_TILE_SIZE) / 2} \
	)
}

// td_world_tile_at converts a world point to a tile.
td_world_tile_at :: proc(world: ^Td_World, position: engine.Vec2) -> engine.Tile_Position {
	return engine.world_map_pixel_vec_to_tile(world.tile_map, position)
}

// td_world_rebuild_field rebuilds the one flow field that every enemy follows.
// The goal is the exit, so an enemy anywhere on the grid has a route.
td_world_rebuild_field :: proc(world: ^Td_World) {
	engine.pathfinding_flow_field_destroy(&world.field)
	goals := [1]engine.Tile_Position{TD_EXIT}
	world.field = engine.pathfinding_flow_field_build(
		&world.tile_map,
		goals[:],
		td_world_bounds(),
		td_tile_walkable,
		world.allocator,
	)
	world.field_builds += 1
}

// td_world_exit_reachable reports whether the entrance still reaches the exit.
td_world_exit_reachable :: proc(world: ^Td_World) -> bool {
	_, found := engine.pathfinding_flow_field_distance(world.field, TD_ENTRANCE)
	return found
}

// td_world_tower_at returns the tower on a tile.
td_world_tower_at :: proc(world: ^Td_World, tile: engine.Tile_Position) -> Td_Tower {
	if !td_world_tile_in_bounds(tile) {
		return {}
	}
	return world.towers[tile.y][tile.x]
}

// td_world_build places a wall or a tower, or erases one. It rebuilds the flow
// field and rejects a change that closes the route from the entrance to the
// exit.
td_world_build :: proc(
	world: ^Td_World,
	tile: engine.Tile_Position,
	mode: Td_Build_Mode,
) -> Td_Build_Result {
	if !td_world_tile_in_bounds(tile) {
		return .Out_Of_Bounds
	}
	if tile == TD_ENTRANCE || tile == TD_EXIT {
		return .Locked_Tile
	}

	old_tower := world.towers[tile.y][tile.x]
	old_terrain, _ := engine.world_map_get(&world.tile_map, tile)

	if mode == .Erase {
		if old_tower.kind == .None && old_terrain == .Ground {
			return .Empty
		}
		world.towers[tile.y][tile.x] = {}
		engine.world_map_set(&world.tile_map, tile, .Ground)
		if old_tower.kind != .None {
			world.gold += td_build_cost(_td_tower_build_mode(old_tower.kind)) / 2
		} else {
			world.gold += td_build_cost(.Wall) / 2
		}
		td_world_rebuild_field(world)
		return .Ok
	}

	if old_tower.kind != .None || old_terrain == .Wall {
		return .Occupied
	}
	cost := td_build_cost(mode)
	if world.gold < cost {
		return .No_Gold
	}

	world.gold -= cost
	if mode == .Wall {
		engine.world_map_set(&world.tile_map, tile, .Wall)
	} else {
		world.towers[tile.y][tile.x] = {
			kind = _td_mode_tower_kind(mode),
		}
		engine.world_map_set(&world.tile_map, tile, .Wall)
	}
	td_world_rebuild_field(world)
	if !td_world_exit_reachable(world) {
		world.towers[tile.y][tile.x] = old_tower
		engine.world_map_set(&world.tile_map, tile, old_terrain)
		world.gold += cost
		td_world_rebuild_field(world)
		return .Blocks_Path
	}
	return .Ok
}

// td_world_build_demo_walls builds the fixed snake maze without towers. A path
// test uses it to isolate enemy movement.
td_world_build_demo_walls :: proc(world: ^Td_World) {
	td_world_reset(world)
	wall_columns := [4]int{3, 7, 11, 15}
	for column, index in wall_columns {
		start_row := index % 2 == 0 ? 0 : 5
		end_row := index % 2 == 0 ? 14 : TD_GRID_SIZE - 1
		for y in start_row ..= end_row {
			_td_world_set_cell(world, {column, y}, .Wall, .None)
		}
	}
	td_world_rebuild_field(world)
}

// td_world_build_demo builds a fixed snake maze with all three tower types. It
// gives a scenario and a new player a working setup without a long build phase.
td_world_build_demo :: proc(world: ^Td_World) {
	td_world_build_demo_walls(world)

	rapid := [8]engine.Tile_Position {
		{2, 13},
		{4, 13},
		{6, 8},
		{8, 4},
		{10, 13},
		{12, 8},
		{14, 4},
		{17, 8},
	}
	slow := [4]engine.Tile_Position{{1, 16}, {5, 2}, {9, 16}, {13, 2}}
	splash := [4]engine.Tile_Position{{4, 17}, {8, 2}, {12, 17}, {16, 2}}

	for tile in rapid {
		_td_world_set_cell(world, tile, .Wall, .Rapid)
	}
	for tile in slow {
		_td_world_set_cell(world, tile, .Wall, .Slow)
	}
	for tile in splash {
		_td_world_set_cell(world, tile, .Wall, .Splash)
	}

	td_world_rebuild_field(world)
	world.gold = TD_START_GOLD
}

@(private)
_td_world_set_cell :: proc(
	world: ^Td_World,
	tile: engine.Tile_Position,
	terrain: Td_Terrain,
	tower: Td_Tower_Kind,
) {
	if !td_world_tile_in_bounds(tile) {
		return
	}
	engine.world_map_set(&world.tile_map, tile, terrain)
	world.towers[tile.y][tile.x] = {
		kind = tower,
	}
}

@(private)
_td_mode_tower_kind :: proc(mode: Td_Build_Mode) -> Td_Tower_Kind {
	switch mode {
	case .Rapid:
		return .Rapid
	case .Slow:
		return .Slow
	case .Splash:
		return .Splash
	case .Wall, .Erase:
		return .None
	}
	return .None
}

@(private)
_td_tower_build_mode :: proc(kind: Td_Tower_Kind) -> Td_Build_Mode {
	switch kind {
	case .Rapid:
		return .Rapid
	case .Slow:
		return .Slow
	case .Splash:
		return .Splash
	case .None:
		return .Wall
	}
	return .Wall
}

// td_world_start_wave starts one wave. A wave that is already running, a game
// that is over, and an out-of-range wave are all rejected.
td_world_start_wave :: proc(world: ^Td_World, wave: int) -> bool {
	if world.wave_active || world.game_over || world.finished {
		return false
	}
	if wave < 1 || wave > TD_MAX_WAVES {
		return false
	}
	world.wave = wave
	world.spawn_remaining = td_wave_enemy_count(wave)
	world.spawn_timer = 0
	world.wave_active = true
	world.wave_break = 0
	return true
}

// td_world_next_wave starts the wave after the current one.
td_world_next_wave :: proc(world: ^Td_World) -> bool {
	return td_world_start_wave(world, max(world.wave + 1, 1))
}

// td_world_spawn_enemy adds one enemy at the entrance. It returns the handle and
// false when the pool is full.
td_world_spawn_enemy :: proc(
	world: ^Td_World,
	kind: Td_Enemy_Kind,
	wave: int,
) -> (
	handle: engine.Object_Handle,
	ok: bool,
) {
	if engine.object_pool_len(world.enemies) >= TD_MAX_ENEMIES {
		return {}, false
	}
	stats := td_enemy_stats(kind)
	spawn := td_world_tile_center(world, TD_ENTRANCE)
	spawn.x -= f32(engine.object_pool_len(world.enemies) % 5)
	enemy := Td_Enemy {
		kind       = kind,
		position   = spawn,
		hp         = td_enemy_hp(kind, wave),
		max_hp     = td_enemy_hp(kind, wave),
		speed      = stats.speed,
		gold       = stats.gold,
		damage     = stats.damage,
		slow_timer = 0,
	}
	added_handle, add_error := engine.object_pool_add(&world.enemies, enemy)
	if add_error != nil {
		return {}, false
	}
	return added_handle, true
}

@(private)
_td_world_spawn_wave_enemy :: proc(world: ^Td_World) {
	kind := world.spawn_remaining % 6 == 0 ? Td_Enemy_Kind.Brute : Td_Enemy_Kind.Runner
	_, _ = td_world_spawn_enemy(world, kind, world.wave)
}

// td_world_damage_enemy subtracts hp and removes a killed enemy. It returns true
// when the hit killed the enemy.
td_world_damage_enemy :: proc(
	world: ^Td_World,
	handle: engine.Object_Handle,
	damage: f32,
) -> bool {
	enemy, found := engine.object_pool_get(&world.enemies, handle)
	if !found {
		return false
	}
	enemy.hp -= damage
	if enemy.hp > 0 {
		return false
	}
	world.kills += 1
	world.gold += enemy.gold
	_, _ = engine.object_pool_remove(&world.enemies, handle)
	return true
}

// td_world_rebuild_targets fills the spatial hash with every live enemy.
td_world_rebuild_targets :: proc(world: ^Td_World) {
	engine.spatial_hash_clear(&world.targets)
	iterator := engine.object_pool_iterator_make(&world.enemies)
	for {
		enemy, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		_ = engine.spatial_hash_insert(
			&world.targets,
			enemy.position,
			Td_Target{handle = handle, position = enemy.position},
		)
	}
}

@(private)
_td_world_fire_tower :: proc(world: ^Td_World, tile: engine.Tile_Position, tower: ^Td_Tower) {
	stats := td_tower_stats(tower.kind)
	center := td_world_tile_center(world, tile)
	query_rect := engine.Rect {
		center.x - stats.range,
		center.y - stats.range,
		stats.range * 2,
		stats.range * 2,
	}
	clear(&world.query)
	engine.spatial_hash_query(&world.targets, query_rect, &world.query)

	best_handle: engine.Object_Handle
	best_position: engine.Vec2
	best_distance := stats.range * stats.range
	found := false
	for target in world.query {
		if !engine.object_pool_is_valid(&world.enemies, target.handle) {
			continue
		}
		distance := engine.vec_length_squared(target.position - center)
		if distance <= best_distance {
			best_distance = distance
			best_handle = target.handle
			best_position = target.position
			found = true
		}
	}
	if !found {
		return
	}
	if engine.object_pool_len(world.projectiles) >= TD_MAX_PROJECTILES {
		return
	}

	to := best_position - center
	if engine.vec_length_squared(to) > 0.001 {
		tower.angle = f32(engine.vec_angle(engine.vec_normalize(to)))
	}
	tower.cooldown = stats.cooldown
	_, _ = engine.object_pool_add(
		&world.projectiles,
		Td_Projectile {
			position = center,
			target = best_handle,
			last_target = best_position,
			damage = stats.damage,
			speed = stats.projectile_speed,
			splash = stats.splash,
			kind = tower.kind,
		},
	)
}

@(private)
_td_world_hit_projectile :: proc(world: ^Td_World, projectile: Td_Projectile, point: engine.Vec2) {
	if projectile.kind == .Slow {
		if enemy, found := engine.object_pool_get(&world.enemies, projectile.target); found {
			enemy.slow_timer = max(enemy.slow_timer, TD_SLOW_EFFECT_SECONDS)
		}
	}
	if projectile.splash > 0 {
		query_rect := engine.Rect {
			point.x - projectile.splash,
			point.y - projectile.splash,
			projectile.splash * 2,
			projectile.splash * 2,
		}
		clear(&world.query)
		engine.spatial_hash_query(&world.targets, query_rect, &world.query)
		radius_squared := projectile.splash * projectile.splash
		for target in world.query {
			if engine.vec_length_squared(target.position - point) > radius_squared {
				continue
			}
			_ = td_world_damage_enemy(world, target.handle, projectile.damage)
		}
		return
	}
	_ = td_world_damage_enemy(world, projectile.target, projectile.damage)
}

@(private)
_td_world_update_projectiles :: proc(world: ^Td_World, delta_time: f32) {
	iterator := engine.object_pool_iterator_make(&world.projectiles)
	for {
		projectile, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		if target, target_found := engine.object_pool_get(&world.enemies, projectile.target);
		   target_found {
			projectile.last_target = target.position
		}
		to := projectile.last_target - projectile.position
		distance := engine.vec_length(to)
		step := projectile.speed * delta_time
		if distance <= step || distance <= 0.001 {
			_td_world_hit_projectile(world, projectile^, projectile.last_target)
			_, _ = engine.object_pool_remove(&world.projectiles, handle)
			continue
		}
		projectile.position += to / distance * step
	}
}

@(private)
_td_world_update_enemies :: proc(world: ^Td_World, delta_time: f32) {
	iterator := engine.object_pool_iterator_make(&world.enemies)
	for {
		enemy, handle, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		enemy.slow_timer = max(enemy.slow_timer - delta_time, 0)
		speed := enemy.speed * (enemy.slow_timer > 0 ? 0.6 : 1)

		tile := td_world_tile_at(world, enemy.position)
		if tile == TD_EXIT {
			world.lives -= enemy.damage
			_, _ = engine.object_pool_remove(&world.enemies, handle)
			if world.lives <= 0 {
				world.lives = 0
				world.game_over = true
				world.finished = true
			}
			continue
		}

		direction, found := engine.pathfinding_flow_field_direction(world.field, tile)
		if !found {
			continue
		}
		waypoint := td_world_tile_center(world, direction)
		to := waypoint - enemy.position
		distance := engine.vec_length(to)
		if distance <= speed * delta_time {
			enemy.position = waypoint
		} else if distance > 0.001 {
			enemy.position += to / distance * speed * delta_time
		}
	}

	_td_world_separate_enemies(world)
}

@(private)
_td_world_position_walkable :: proc(world: ^Td_World, position: engine.Vec2) -> bool {
	tile := td_world_tile_at(world, position)
	return td_world_tile_in_bounds(tile) && td_tile_walkable(&world.tile_map, tile)
}

@(private)
_td_world_separate_enemies :: proc(world: ^Td_World) {
	minimum := f32(TD_ENEMY_SEPARATION)
	for _ in 0 ..< TD_ENEMY_SEPARATION_PASSES {
		handles: [TD_MAX_ENEMIES]engine.Object_Handle
		count := 0
		iterator := engine.object_pool_iterator_make(&world.enemies)
		for {
			_, handle, ok := engine.object_pool_iterate(&iterator)
			if !ok {
				break
			}
			if count < TD_MAX_ENEMIES {
				handles[count] = handle
				count += 1
			}
		}

		for index_a in 0 ..< count {
			a, a_found := engine.object_pool_get(&world.enemies, handles[index_a])
			if !a_found {
				continue
			}
			for index_b in index_a + 1 ..< count {
				b, b_found := engine.object_pool_get(&world.enemies, handles[index_b])
				if !b_found {
					continue
				}
				delta := b.position - a.position
				distance_squared := engine.vec_length_squared(delta)
				if distance_squared >= minimum * minimum {
					continue
				}
				direction: engine.Vec2
				distance: f32
				if distance_squared > 0.0001 {
					distance = engine.vec_length(delta)
					direction = delta / distance
				} else {
					direction = {1, 0}
					distance = 0
				}
				push := direction * ((minimum - distance) / 2)
				candidate_a := a.position - push
				candidate_b := b.position + push
				if _td_world_position_walkable(world, candidate_a) {
					a.position = candidate_a
				}
				if _td_world_position_walkable(world, candidate_b) {
					b.position = candidate_b
				}
			}
		}
	}
}

@(private)
_td_world_check_wave_end :: proc(world: ^Td_World) {
	if !world.wave_active {
		return
	}
	if world.spawn_remaining > 0 || engine.object_pool_len(world.enemies) > 0 {
		return
	}
	world.wave_active = false
	world.waves_cleared = max(world.waves_cleared, world.wave)
	world.gold += td_wave_bonus(world.wave)
	if world.wave >= TD_MAX_WAVES {
		world.finished = true
	} else {
		world.wave_break = TD_WAVE_BREAK
	}
}

// td_world_tower_count returns how many towers are on the grid.
td_world_tower_count :: proc(world: ^Td_World) -> int {
	count := 0
	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			if world.towers[y][x].kind != .None {
				count += 1
			}
		}
	}
	return count
}

// td_world_step runs one fixed step: spawn, target, fire, move, damage, and
// wave state. It allocates nothing after init.
td_world_step :: proc(world: ^Td_World, delta_time: f32) {
	if delta_time <= 0 || world.game_over || world.finished {
		return
	}
	world.elapsed += delta_time

	if world.wave_active {
		world.spawn_timer -= delta_time
		for world.spawn_remaining > 0 && world.spawn_timer <= 0 {
			_td_world_spawn_wave_enemy(world)
			world.spawn_remaining -= 1
			world.spawn_timer += TD_WAVE_SPAWN_INTERVAL
		}
	} else if world.wave_break > 0 {
		world.wave_break -= delta_time
		if world.wave_break <= 0 {
			_ = td_world_next_wave(world)
		}
	}

	td_world_rebuild_targets(world)

	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			tower := &world.towers[y][x]
			if tower.kind == .None {
				continue
			}
			tower.cooldown = max(tower.cooldown - delta_time, 0)
			if tower.cooldown > 0 {
				continue
			}
			_td_world_fire_tower(world, {x, y}, tower)
		}
	}

	_td_world_update_projectiles(world, delta_time)
	_td_world_update_enemies(world, delta_time)
	_td_world_check_wave_end(world)
}

// td_world_save_state copies the maze, the towers, and the wave economy into the
// version 1 payload.
td_world_save_state :: proc(world: ^Td_World) -> Td_Save {
	save := Td_Save {
		wave          = world.wave,
		waves_cleared = world.waves_cleared,
		gold          = world.gold,
		lives         = world.lives,
		kills         = world.kills,
	}
	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			tile, found := engine.world_map_get(&world.tile_map, {x, y})
			save.walls[y][x] = found && tile == .Wall
			save.towers[y][x] = world.towers[y][x].kind
		}
	}
	return save
}

// td_world_load_state replaces the maze, the towers, and the wave economy from
// a saved payload. It rebuilds the flow field and clears the live pools.
td_world_load_state :: proc(world: ^Td_World, save: Td_Save) {
	engine.object_pool_clear(&world.enemies)
	engine.object_pool_clear(&world.projectiles)
	engine.spatial_hash_clear(&world.targets)
	clear(&world.query)

	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			tower := save.towers[y][x]
			blocked := save.walls[y][x] || tower != .None
			engine.world_map_set(&world.tile_map, {x, y}, blocked ? .Wall : .Ground)
			world.towers[y][x] = {
				kind = tower,
			}
		}
	}
	engine.world_map_set(&world.tile_map, TD_ENTRANCE, .Ground)
	engine.world_map_set(&world.tile_map, TD_EXIT, .Ground)

	world.wave = save.wave
	world.waves_cleared = save.waves_cleared
	world.gold = save.gold
	world.lives = save.lives
	world.kills = save.kills
	world.spawn_remaining = 0
	world.spawn_timer = 0
	world.wave_active = false
	world.wave_break = 0
	world.game_over = false
	world.finished = save.waves_cleared >= TD_MAX_WAVES
	td_world_rebuild_field(world)
}

// td_world_save writes the maze, the towers, and the wave to the app save root.
td_world_save :: proc(world: ^Td_World) -> engine.Save_Error {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, TD_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, td_world_save_state(world), TD_SAVE_VERSION)
}

// td_world_load reads the saved maze, towers, and wave. A failed read leaves the
// world unchanged.
td_world_load :: proc(world: ^Td_World) -> (saved_version: u32, err: engine.Save_Error) {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, TD_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return 0, path_error
	}
	loaded: Td_Save
	saved_version, err = engine.save_read_file(path, &loaded, TD_SAVE_VERSION)
	if engine.save_error_ok(err) {
		td_world_load_state(world, loaded)
	}
	return saved_version, err
}

// td_minimap_terrain_color paints one minimap pixel from the build grid.
@(private)
td_minimap_terrain_color :: proc(tile: Td_Terrain) -> engine.Color {
	return tile == .Wall ? TD_MINIMAP_WALL_COLOR : TD_MINIMAP_GROUND_COLOR
}

// td_world_fill_minimap paints the maze, the towers, the entrance, the exit, and
// the enemies into a minimap. The camera rectangle is drawn by `ui_minimap`.
td_world_fill_minimap :: proc(world: ^Td_World, minimap: ^engine.Minimap) {
	engine.minimap_build(
		minimap,
		&world.tile_map,
		engine.Minimap_Options(Td_Terrain) {
			origin = {0, 0},
			fog = engine.COLOR_BLACK,
			layers = []engine.Minimap_Layer(Td_Terrain) {
				{layer = 0, color_for = td_minimap_terrain_color},
			},
		},
	)

	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			tower := world.towers[y][x]
			switch tower.kind {
			case .None:
			case .Rapid:
				engine.minimap_set_marker(minimap, {x, y}, TD_MINIMAP_RAPID_COLOR, 0)
			case .Slow:
				engine.minimap_set_marker(minimap, {x, y}, TD_MINIMAP_SLOW_COLOR, 0)
			case .Splash:
				engine.minimap_set_marker(minimap, {x, y}, TD_MINIMAP_SPLASH_COLOR, 0)
			}
		}
	}

	engine.minimap_set_marker(minimap, TD_ENTRANCE, TD_MINIMAP_ENTRANCE_COLOR, 0)
	engine.minimap_set_marker(minimap, TD_EXIT, TD_MINIMAP_EXIT_COLOR, 0)

	iterator := engine.object_pool_iterator_make(&world.enemies)
	for {
		enemy, _, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		tile := td_world_tile_at(world, enemy.position)
		engine.minimap_set_marker(minimap, tile, TD_MINIMAP_ENEMY_COLOR, 0)
	}
}
