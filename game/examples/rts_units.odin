package game

import "../../engine"
import "base:runtime"

// RTS slice constants.
RTS_MAP_WIDTH :: 40
RTS_MAP_HEIGHT :: 30
RTS_TILE_SIZE :: 32
RTS_WORLD_WIDTH :: RTS_MAP_WIDTH * RTS_TILE_SIZE
RTS_WORLD_HEIGHT :: RTS_MAP_HEIGHT * RTS_TILE_SIZE
RTS_MAX_UNITS :: 40
RTS_UNITS_PER_SIDE :: 20
RTS_MAX_PATH :: 256
RTS_UNIT_RADIUS :: 8
RTS_UNIT_SEPARATION :: RTS_UNIT_RADIUS * 2
RTS_UNIT_LANE_SPACING :: 10
RTS_SEPARATION_PASSES :: 4
RTS_UNIT_SPEED :: 90
RTS_ATTACK_RANGE :: 26
RTS_ATTACK_DAMAGE :: 10
RTS_ATTACK_COOLDOWN :: 0.6
RTS_AGGRO_RADIUS :: 140
RTS_WAVE_DELAY :: 12
RTS_WAVE_GAP_ROW :: 6
RTS_WALL_COLUMN :: 20
RTS_MINIMAP_PLAYER_COLOR :: engine.Color{80, 150, 240, 255}
RTS_MINIMAP_ENEMY_COLOR :: engine.Color{220, 90, 80, 255}
RTS_MINIMAP_CAMERA_COLOR :: engine.Color{250, 250, 250, 255}
RTS_MINIMAP_GROUND_COLOR :: engine.Color{48, 78, 56, 255}
RTS_MINIMAP_WALL_COLOR :: engine.Color{110, 92, 72, 255}

// Rts_Terrain is one map tile.
Rts_Terrain :: enum {
	Ground,
	Wall,
}

// Rts_Team is the owner of a unit.
Rts_Team :: enum {
	Player,
	Enemy,
}

// Rts_Order is the current command of a unit.
Rts_Order :: enum {
	None,
	Move,
	Attack,
}

// Rts_Unit is one soldier on the field. Paths use a fixed array so a command
// allocates only inside the path search and frees before it returns.
Rts_Unit :: struct {
	team:            Rts_Team,
	position:        engine.Vec2,
	hp:              int,
	max_hp:          int,
	selected:        bool,
	order:           Rts_Order,
	order_target:    engine.Vec2,
	attack_target:   int,
	attack_cooldown: f32,
	lane_offset:     f32,
	path:            [RTS_MAX_PATH]engine.Tile_Position,
	path_len:        int,
	path_index:      int,
}

// Rts_World owns the map, the units, and the wave state.
Rts_World :: struct {
	tile_map:   engine.World_Map(Rts_Terrain),
	units:      [RTS_MAX_UNITS]Rts_Unit,
	unit_count: int,
	elapsed:    f32,
	wave_timer: f32,
	wave_sent:  bool,
}

// Rts_Flow is one breadth-first field from a set of goal tiles. A group command
// builds one field instead of one A* search per unit.
@(private)
Rts_Flow :: struct {
	distance: [RTS_MAP_WIDTH][RTS_MAP_HEIGHT]int,
	next:     [RTS_MAP_WIDTH][RTS_MAP_HEIGHT]engine.Tile_Position,
}

// rts_world_init creates the map and the starting units. Call
// rts_world_destroy when done.
rts_world_init :: proc(world: ^Rts_World, allocator: runtime.Allocator) {
	world^ = {}
	extent: engine.Tile_Position = {3, 2}
	engine.world_map_init(
		&world.tile_map,
		engine.World_Map_Config(Rts_Terrain) {
			tile_size = RTS_TILE_SIZE,
			layer_count = 1,
			chunk_width = 16,
			chunk_height = 16,
			extent = extent,
			allocator = allocator,
		},
	)
	rts_world_reset(world)
}

// rts_world_destroy frees the map.
rts_world_destroy :: proc(world: ^Rts_World) {
	engine.world_map_destroy(&world.tile_map)
	world^ = {}
}

// rts_world_reset rebuilds the map and both starting groups.
rts_world_reset :: proc(world: ^Rts_World) {
	world.unit_count = 0
	world.elapsed = 0
	world.wave_timer = 0
	world.wave_sent = false

	for y in 0 ..< RTS_MAP_HEIGHT {
		for x in 0 ..< RTS_MAP_WIDTH {
			engine.world_map_set(&world.tile_map, {x, y}, .Ground)
		}
	}
	for y in RTS_WAVE_GAP_ROW ..< RTS_MAP_HEIGHT - RTS_WAVE_GAP_ROW {
		engine.world_map_set(&world.tile_map, {RTS_WALL_COLUMN, y}, .Wall)
	}

	for index in 0 ..< RTS_UNITS_PER_SIDE {
		column := index % 2
		row := index / 2
		player_tile := engine.Tile_Position{3 + column * 3, 6 + row}
		enemy_tile := engine.Tile_Position{33 + column * 3, 6 + row}
		_ = rts_world_add_unit(world, .Player, rts_world_tile_center(world, player_tile))
		_ = rts_world_add_unit(world, .Enemy, rts_world_tile_center(world, enemy_tile))
	}
}

// rts_world_add_unit appends one unit and returns its index, or -1 when full.
rts_world_add_unit :: proc(world: ^Rts_World, team: Rts_Team, position: engine.Vec2) -> int {
	if world.unit_count >= RTS_MAX_UNITS {
		return -1
	}
	index := world.unit_count
	world.units[index] = {
		team          = team,
		position      = position,
		hp            = 100,
		max_hp        = 100,
		attack_target = -1,
		lane_offset   = f32(index % 5 - 2) * RTS_UNIT_LANE_SPACING,
	}
	world.unit_count += 1
	return index
}

// rts_world_tile_at converts a world point to a map tile.
rts_world_tile_at :: proc(world: ^Rts_World, position: engine.Vec2) -> engine.Tile_Position {
	return engine.world_map_pixel_vec_to_tile(world.tile_map, position)
}

// rts_world_tile_center returns the world center of a map tile.
rts_world_tile_center :: proc(world: ^Rts_World, tile: engine.Tile_Position) -> engine.Vec2 {
	return(
		engine.world_map_tile_to_pixel_vec(world.tile_map, tile) +
		engine.Vec2{f32(RTS_TILE_SIZE) / 2, f32(RTS_TILE_SIZE) / 2} \
	)
}

// rts_tile_walkable is the pathfinding callback. A wall and an unloaded tile
// are both blocked.
rts_tile_walkable :: proc(
	world_map: ^engine.World_Map(Rts_Terrain),
	position: engine.Tile_Position,
) -> bool {
	tile, found := engine.world_map_get(world_map, position)
	if !found {
		return false
	}
	return tile == .Ground
}

// rts_world_bounds returns the inclusive tile search area.
rts_world_bounds :: proc() -> engine.Path_Bounds {
	return {min = {0, 0}, max = {RTS_MAP_WIDTH - 1, RTS_MAP_HEIGHT - 1}}
}

// rts_world_path_to_tile returns a walkable path, or nil and false. The caller
// owns the returned slice and frees it with `allocator`.
rts_world_path_to_tile :: proc(
	world: ^Rts_World,
	start, goal: engine.Tile_Position,
	allocator := context.allocator,
) -> (
	path: []engine.Tile_Position,
	found: bool,
) {
	return engine.pathfinding_find_path(
		&world.tile_map,
		start,
		goal,
		rts_world_bounds(),
		rts_tile_walkable,
		{allow_diagonal = false, allocator = allocator},
	)
}

// rts_world_find_free_goal returns a walkable tile near goal. It scans rings,
// so a group order never sends every unit to the same blocked tile.
rts_world_find_free_goal :: proc(
	world: ^Rts_World,
	goal: engine.Tile_Position,
) -> engine.Tile_Position {
	if rts_tile_walkable(&world.tile_map, goal) {
		return goal
	}
	for radius in 1 ..= 8 {
		for offset_y in -radius ..= radius {
			for offset_x in -radius ..= radius {
				if abs(offset_x) != radius && abs(offset_y) != radius {
					continue
				}
				tile := engine.Tile_Position{goal.x + offset_x, goal.y + offset_y}
				if rts_tile_walkable(&world.tile_map, tile) {
					return tile
				}
			}
		}
	}
	return goal
}

// rts_world_clear_path empties one unit's path.
@(private)
rts_world_clear_path :: proc(unit: ^Rts_Unit) {
	unit.path_len = 0
	unit.path_index = 0
}

// rts_world_tile_in_bounds reports whether a tile is on the map.
@(private)
rts_world_tile_in_bounds :: proc(tile: engine.Tile_Position) -> bool {
	return tile.x >= 0 && tile.x < RTS_MAP_WIDTH && tile.y >= 0 && tile.y < RTS_MAP_HEIGHT
}

// rts_world_build_flow runs one breadth-first search backward from the goal
// tiles. Every walkable tile gets a distance and a next step toward a goal.
@(private)
rts_world_build_flow :: proc(world: ^Rts_World, goals: []engine.Tile_Position) -> Rts_Flow {
	flow: Rts_Flow
	for x in 0 ..< RTS_MAP_WIDTH {
		for y in 0 ..< RTS_MAP_HEIGHT {
			flow.distance[x][y] = -1
		}
	}

	queue: [RTS_MAP_WIDTH * RTS_MAP_HEIGHT]engine.Tile_Position
	head := 0
	tail := 0
	for goal in goals {
		if !rts_world_tile_in_bounds(goal) {
			continue
		}
		if !rts_tile_walkable(&world.tile_map, goal) {
			continue
		}
		if flow.distance[goal.x][goal.y] == 0 {
			continue
		}
		flow.distance[goal.x][goal.y] = 0
		queue[tail] = goal
		tail += 1
	}

	offsets := [4]engine.Tile_Position{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
	for head < tail {
		current := queue[head]
		head += 1
		for offset in offsets {
			neighbor := engine.Tile_Position{current.x + offset.x, current.y + offset.y}
			if !rts_world_tile_in_bounds(neighbor) {
				continue
			}
			if flow.distance[neighbor.x][neighbor.y] >= 0 {
				continue
			}
			if !rts_tile_walkable(&world.tile_map, neighbor) {
				continue
			}
			flow.distance[neighbor.x][neighbor.y] = flow.distance[current.x][current.y] + 1
			flow.next[neighbor.x][neighbor.y] = current
			queue[tail] = neighbor
			tail += 1
		}
	}
	return flow
}

// rts_world_assign_flow_path copies one unit's route from a flow field.
@(private)
rts_world_assign_flow_path :: proc(world: ^Rts_World, unit_index: int, flow: ^Rts_Flow) -> bool {
	unit := &world.units[unit_index]
	start := rts_world_tile_at(world, unit.position)
	if !rts_world_tile_in_bounds(start) || flow.distance[start.x][start.y] < 0 {
		return false
	}

	rts_world_clear_path(unit)
	unit.path[0] = start
	count := 1
	current := start
	for flow.distance[current.x][current.y] > 0 {
		if count >= RTS_MAX_PATH {
			break
		}
		current = flow.next[current.x][current.y]
		unit.path[count] = current
		count += 1
	}
	unit.path_len = count
	unit.path_index = count > 1 ? 1 : count
	return true
}

// rts_world_select_box selects every living player unit in the box. A very
// small box selects the nearest player unit within a short radius.
rts_world_select_box :: proc(world: ^Rts_World, corner_a, corner_b: engine.Vec2) -> int {
	minimum := engine.Vec2{min(corner_a.x, corner_b.x), min(corner_a.y, corner_b.y)}
	maximum := engine.Vec2{max(corner_a.x, corner_b.x), max(corner_a.y, corner_b.y)}
	width := maximum.x - minimum.x
	height := maximum.y - minimum.y

	for index in 0 ..< world.unit_count {
		world.units[index].selected = false
	}

	count := 0
	if width < 8 && height < 8 {
		center := (minimum + maximum) / 2
		best_index := -1
		best_distance: f32 = 24 * 24
		for index in 0 ..< world.unit_count {
			unit := world.units[index]
			if unit.team != .Player || unit.hp <= 0 {
				continue
			}
			distance := engine.vec_length_squared(center - unit.position)
			if distance <= best_distance {
				best_distance = distance
				best_index = index
			}
		}
		if best_index >= 0 {
			world.units[best_index].selected = true
			return 1
		}
		return 0
	}

	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.team != .Player || unit.hp <= 0 {
			continue
		}
		if unit.position.x >= minimum.x &&
		   unit.position.x <= maximum.x &&
		   unit.position.y >= minimum.y &&
		   unit.position.y <= maximum.y {
			unit.selected = true
			count += 1
		}
	}
	return count
}

// rts_world_selected_count returns how many living player units are selected.
rts_world_selected_count :: proc(world: ^Rts_World) -> int {
	count := 0
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.team == .Player && unit.hp > 0 && unit.selected {
			count += 1
		}
	}
	return count
}

// rts_world_command_move sends every selected unit to a spot near target. It
// returns the number of units that received a path. One flow field serves the
// whole group, so a 20-unit order costs one map search, not 20.
rts_world_command_move :: proc(world: ^Rts_World, target: engine.Vec2) -> int {
	selected := rts_world_selected_count(world)
	if selected == 0 {
		return 0
	}
	center_tile := rts_world_tile_at(world, target)
	columns := 4
	rows := (selected + columns - 1) / columns
	goals: [RTS_UNITS_PER_SIDE]engine.Tile_Position
	goal_count := 0
	slot := 0
	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.team != .Player || unit.hp <= 0 || !unit.selected {
			continue
		}
		row := slot / columns
		column := slot % columns
		goal := engine.Tile_Position {
			center_tile.x + column - (columns - 1) / 2,
			center_tile.y + row - (rows - 1) / 2,
		}
		goals[goal_count] = rts_world_find_free_goal(world, goal)
		goal_count += 1
		unit.order = .Move
		unit.order_target = target
		unit.attack_target = -1
		slot += 1
	}

	flow := rts_world_build_flow(world, goals[:goal_count])
	assigned := 0
	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.team != .Player || unit.hp <= 0 || !unit.selected {
			continue
		}
		if rts_world_assign_flow_path(world, index, &flow) {
			assigned += 1
		} else {
			rts_world_clear_path(unit)
			unit.order = .None
		}
	}
	return assigned
}

// rts_world_command_attack orders every selected unit to attack one enemy.
rts_world_command_attack :: proc(world: ^Rts_World, target_index: int) -> int {
	if target_index < 0 || target_index >= world.unit_count {
		return 0
	}
	target := world.units[target_index]
	if target.hp <= 0 || target.team != .Enemy {
		return 0
	}
	goal := rts_world_find_free_goal(world, rts_world_tile_at(world, target.position))
	goals: [1]engine.Tile_Position
	goals[0] = goal
	flow := rts_world_build_flow(world, goals[:])

	assigned := 0
	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.team != .Player || unit.hp <= 0 || !unit.selected {
			continue
		}
		unit.order = .Attack
		unit.attack_target = target_index
		if !rts_world_assign_flow_path(world, index, &flow) {
			rts_world_clear_path(unit)
		}
		assigned += 1
	}
	return assigned
}

// rts_world_order_attack makes one unit chase one target. The combat step uses
// it for automatic target acquisition. The target is close, so the unit closes
// the distance directly and does not run a path search.
@(private)
rts_world_order_attack :: proc(world: ^Rts_World, unit_index, target_index: int) {
	unit := &world.units[unit_index]
	unit.order = .Attack
	unit.attack_target = target_index
	rts_world_clear_path(unit)
}

// rts_world_send_wave sends every living enemy toward the player rally point.
// A second call does nothing.
rts_world_send_wave :: proc(world: ^Rts_World) -> int {
	if world.wave_sent {
		return 0
	}
	world.wave_sent = true
	center := engine.Tile_Position{8, 11}
	enemies := 0
	goals: [RTS_UNITS_PER_SIDE]engine.Tile_Position
	goal_count := 0
	slot := 0
	columns := 4
	for index in 0 ..< world.unit_count {
		if world.units[index].team == .Enemy && world.units[index].hp > 0 {
			enemies += 1
		}
	}
	rows := max((enemies + columns - 1) / columns, 1)
	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.team != .Enemy || unit.hp <= 0 {
			continue
		}
		row := slot / columns
		column := slot % columns
		goal := engine.Tile_Position {
			center.x + column - (columns - 1) / 2,
			center.y + row - (rows - 1) / 2,
		}
		goals[goal_count] = rts_world_find_free_goal(world, goal)
		goal_count += 1
		unit.order = .Move
		unit.order_target = rts_world_tile_center(world, center)
		unit.attack_target = -1
		slot += 1
	}

	flow := rts_world_build_flow(world, goals[:goal_count])
	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.team != .Enemy || unit.hp <= 0 {
			continue
		}
		if !rts_world_assign_flow_path(world, index, &flow) {
			rts_world_clear_path(unit)
			unit.order = .None
		}
	}
	return enemies
}

// rts_world_lane_waypoint shifts a path waypoint to one side for this unit. The
// shift creates parallel lanes, so a group does not walk one exact line. A
// shift that lands on a wall falls back to the path tile.
@(private)
rts_world_lane_waypoint :: proc(
	world: ^Rts_World,
	unit: ^Rts_Unit,
	waypoint: engine.Vec2,
) -> engine.Vec2 {
	if unit.lane_offset == 0 {
		return waypoint
	}
	direction: engine.Vec2
	if unit.path_index > 0 {
		previous := rts_world_tile_center(world, unit.path[unit.path_index - 1])
		segment := waypoint - previous
		if engine.vec_length_squared(segment) <= 0.001 {
			return waypoint
		}
		direction = engine.vec_normalize(segment)
	} else {
		to := waypoint - unit.position
		if engine.vec_length_squared(to) <= 0.001 {
			return waypoint
		}
		direction = engine.vec_normalize(to)
	}
	perpendicular := engine.Vec2{-direction.y, direction.x}
	target := waypoint + perpendicular * unit.lane_offset
	if !rts_world_position_walkable(world, target) {
		return waypoint
	}
	midpoint := (unit.position + target) / 2
	if !rts_world_position_walkable(world, midpoint) {
		return waypoint
	}
	return target
}

// rts_world_follow_path moves one unit along its path. It returns true while a
// path remains.
@(private)
rts_world_follow_path :: proc(world: ^Rts_World, unit: ^Rts_Unit, delta_time: f32) -> bool {
	if unit.path_len == 0 || unit.path_index >= unit.path_len {
		return false
	}
	waypoint := rts_world_tile_center(world, unit.path[unit.path_index])
	waypoint = rts_world_lane_waypoint(world, unit, waypoint)
	to := waypoint - unit.position
	distance := engine.vec_length(to)
	step := RTS_UNIT_SPEED * delta_time
	if distance <= step {
		unit.position = waypoint
		unit.path_index += 1
		return unit.path_index < unit.path_len
	}
	unit.position += to / distance * step
	return true
}

// rts_world_nearest_enemy returns the closest living enemy within radius, or -1.
@(private)
rts_world_nearest_enemy :: proc(world: ^Rts_World, unit_index: int, radius: f32) -> int {
	unit := world.units[unit_index]
	best := -1
	best_distance := radius * radius
	for index in 0 ..< world.unit_count {
		other := world.units[index]
		if other.team == unit.team || other.hp <= 0 {
			continue
		}
		distance := engine.vec_length_squared(other.position - unit.position)
		if distance <= best_distance {
			best_distance = distance
			best = index
		}
	}
	return best
}

// rts_world_kill clears the dead unit's order and selection.
@(private)
rts_world_kill :: proc(unit: ^Rts_Unit) {
	unit.hp = 0
	unit.selected = false
	unit.order = .None
	unit.attack_target = -1
	rts_world_clear_path(unit)
}

// rts_world_position_walkable reports whether a world point is on a walkable
// tile. Separation uses it so a push cannot move a unit into the wall.
@(private)
rts_world_position_walkable :: proc(world: ^Rts_World, position: engine.Vec2) -> bool {
	tile := rts_world_tile_at(world, position)
	return rts_world_tile_in_bounds(tile) && rts_tile_walkable(&world.tile_map, tile)
}

// rts_world_separate_units pushes overlapping units apart. A few relaxation
// passes keep a moving group from sharing one path cell.
@(private)
rts_world_separate_units :: proc(world: ^Rts_World) {
	minimum := f32(RTS_UNIT_SEPARATION)
	for _ in 0 ..< RTS_SEPARATION_PASSES {
		for index_a in 0 ..< world.unit_count {
			a := &world.units[index_a]
			if a.hp <= 0 {
				continue
			}
			for index_b in index_a + 1 ..< world.unit_count {
				b := &world.units[index_b]
				if b.hp <= 0 {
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
					distance = 0
					offset := engine.Vec2{f32(index_a % 3) - 1, f32(index_b % 3) - 1}
					if engine.vec_length_squared(offset) < 0.1 {
						offset = {1, 0}
					}
					direction = engine.vec_normalize(offset)
				}

				push := direction * ((minimum - distance) / 2)
				candidate_a := a.position - push
				candidate_b := b.position + push
				a_ok := rts_world_position_walkable(world, candidate_a)
				b_ok := rts_world_position_walkable(world, candidate_b)
				if a_ok {
					a.position = candidate_a
				}
				if b_ok {
					b.position = candidate_b
				}
				if a_ok && !b_ok {
					full_a := a.position - push
					if rts_world_position_walkable(world, full_a) {
						a.position = full_a
					}
				} else if !a_ok && b_ok {
					full_b := b.position + push
					if rts_world_position_walkable(world, full_b) {
						b.position = full_b
					}
				}
			}
		}
	}
}

// rts_world_step runs one fixed step: cooldowns, orders, movement, and combat.
rts_world_step :: proc(world: ^Rts_World, delta_time: f32) {
	if delta_time <= 0 {
		return
	}
	world.elapsed += delta_time
	world.wave_timer += delta_time

	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.hp <= 0 {
			continue
		}
		unit.attack_cooldown = max(unit.attack_cooldown - delta_time, 0)

		switch unit.order {
		case .None:
			target := rts_world_nearest_enemy(world, index, RTS_AGGRO_RADIUS)
			if target >= 0 {
				rts_world_order_attack(world, index, target)
			}
		case .Move:
			if !rts_world_follow_path(world, unit, delta_time) {
				unit.order = .None
				rts_world_clear_path(unit)
			}
		case .Attack:
			target_index := unit.attack_target
			if target_index < 0 ||
			   target_index >= world.unit_count ||
			   world.units[target_index].hp <= 0 {
				unit.order = .None
				unit.attack_target = -1
				rts_world_clear_path(unit)
				continue
			}
			target := &world.units[target_index]
			distance := engine.vec_distance(unit.position, target.position)
			if distance <= RTS_ATTACK_RANGE + RTS_UNIT_RADIUS * 2 {
				if unit.attack_cooldown <= 0 {
					target.hp -= RTS_ATTACK_DAMAGE
					unit.attack_cooldown = RTS_ATTACK_COOLDOWN
					if target.hp <= 0 {
						rts_world_kill(target)
					}
				}
				continue
			}
			if unit.path_len > 0 {
				_ = rts_world_follow_path(world, unit, delta_time)
			} else {
				to := target.position - unit.position
				distance_to_target := engine.vec_length(to)
				if distance_to_target > 0 {
					unit.position += to / distance_to_target * RTS_UNIT_SPEED * delta_time
				}
			}
		}
	}

	rts_world_separate_units(world)
}

// rts_world_alive_count returns living units on one team.
rts_world_alive_count :: proc(world: ^Rts_World, team: Rts_Team) -> int {
	count := 0
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.team == team && unit.hp > 0 {
			count += 1
		}
	}
	return count
}

// rts_minimap_terrain_color paints one minimap pixel.
@(private)
rts_minimap_terrain_color :: proc(tile: Rts_Terrain) -> engine.Color {
	if tile == .Wall {
		return RTS_MINIMAP_WALL_COLOR
	}
	return RTS_MINIMAP_GROUND_COLOR
}

// rts_world_fill_minimap paints terrain, unit markers, and the camera rectangle
// into a minimap. It does not touch the texture, so a test can call it with a
// plain pixel buffer.
rts_world_fill_minimap :: proc(world: ^Rts_World, minimap: ^engine.Minimap, view: engine.Rect) {
	engine.minimap_build(
		minimap,
		&world.tile_map,
		engine.Minimap_Options(Rts_Terrain) {
			origin = {0, 0},
			fog = engine.COLOR_BLACK,
			layers = []engine.Minimap_Layer(Rts_Terrain) {
				{layer = 0, color_for = rts_minimap_terrain_color},
			},
		},
	)

	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.hp <= 0 {
			continue
		}
		tile := rts_world_tile_at(world, unit.position)
		color := unit.team == .Player ? RTS_MINIMAP_PLAYER_COLOR : RTS_MINIMAP_ENEMY_COLOR
		engine.minimap_set_marker(minimap, tile, color, 0)
	}

	if view.w <= 0 || view.h <= 0 {
		return
	}
	minimum := engine.world_map_pixel_vec_to_tile(world.tile_map, {view.x, view.y})
	maximum := engine.world_map_pixel_vec_to_tile(
		world.tile_map,
		{view.x + view.w - 1, view.y + view.h - 1},
	)
	min_x := clamp(minimum.x, 0, RTS_MAP_WIDTH - 1)
	min_y := clamp(minimum.y, 0, RTS_MAP_HEIGHT - 1)
	max_x := clamp(maximum.x, 0, RTS_MAP_WIDTH - 1)
	max_y := clamp(maximum.y, 0, RTS_MAP_HEIGHT - 1)
	for x in min_x ..= max_x {
		engine.minimap_set_pixel(minimap, x, min_y, RTS_MINIMAP_CAMERA_COLOR)
		engine.minimap_set_pixel(minimap, x, max_y, RTS_MINIMAP_CAMERA_COLOR)
	}
	for y in min_y ..= max_y {
		engine.minimap_set_pixel(minimap, min_x, y, RTS_MINIMAP_CAMERA_COLOR)
		engine.minimap_set_pixel(minimap, max_x, y, RTS_MINIMAP_CAMERA_COLOR)
	}
}
