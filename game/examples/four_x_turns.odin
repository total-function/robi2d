package game

import "../../engine"

// 4X slice constants. The map, cities, units, and fog use fixed arrays, so a
// turn allocates nothing.
FOUR_X_MAP_WIDTH :: 20
FOUR_X_MAP_HEIGHT :: 20
FOUR_X_TILE_SIZE :: 32
FOUR_X_MAX_CITIES :: 3
FOUR_X_MAX_UNITS :: 12
FOUR_X_MAX_PATH :: FOUR_X_MAP_WIDTH * FOUR_X_MAP_HEIGHT
FOUR_X_VISION_RADIUS :: 3
FOUR_X_CITY_VISION :: 3
FOUR_X_CITY_HP :: 12
FOUR_X_CITY_POP_MAX :: 5
FOUR_X_GROWTH_FOOD :: 3
FOUR_X_SAVE_VERSION :: 2
FOUR_X_SAVE_FILE :: "four_x.json"

// Four_X_Team owns cities and units.
Four_X_Team :: enum {
	Player,
	AI,
}

// Four_X_Terrain is one map tile. Only water blocks movement.
Four_X_Terrain :: enum {
	Grass,
	Forest,
	Hill,
	Water,
}

// Four_X_Unit_Kind is the unit type. Scouts move farther and see more.
Four_X_Unit_Kind :: enum {
	Warrior,
	Scout,
}

// Four_X_Event records the last notable turn event. The zero value means no
// event has happened yet.
Four_X_Event :: enum {
	None,
	Turn_Ended,
}

// Four_X_Unit is one army piece on the map.
Four_X_Unit :: struct {
	kind:      Four_X_Unit_Kind,
	team:      Four_X_Team,
	position:  engine.Tile_Position,
	hp:        int,
	max_hp:    int,
	moves:     int,
	max_moves: int,
	vision:    int,
	attacked:  bool,
}

// Four_X_City is one settlement. Food grows the city and hp lets a unit capture
// it.
Four_X_City :: struct {
	team:       Four_X_Team,
	position:   engine.Tile_Position,
	population: int,
	food:       int,
	hp:         int,
	max_hp:     int,
}

// Four_X_World is the whole 4X state outside rendering and selection.
Four_X_World :: struct {
	terrain:    [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]Four_X_Terrain,
	explored:   [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]bool,
	visible:    [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]bool,
	cities:     [FOUR_X_MAX_CITIES]Four_X_City,
	city_count: int,
	units:      [FOUR_X_MAX_UNITS]Four_X_Unit,
	unit_count: int,
	turn:       int,
	// last_event is the last notable turn event. Version 1 saves have no such
	// field, so they load with .None.
	last_event: Four_X_Event,
}

// Four_X_Target is the result of an AI target search.
Four_X_Target :: struct {
	found:    bool,
	is_city:  bool,
	index:    int,
	position: engine.Tile_Position,
}

// four_x_world_init clears the map and places three cities and four units. The
// map is deterministic and needs no random source.
four_x_world_init :: proc(world: ^Four_X_World) {
	world^ = {}
	world.turn = 1

	for row in 0 ..< FOUR_X_MAP_HEIGHT {
		for col in 0 ..< FOUR_X_MAP_WIDTH {
			noise := (col * 7 + row * 13 + col * row * 3) % 29
			tile := Four_X_Terrain.Grass
			if noise == 0 {
				tile = .Forest
			} else if noise == 1 {
				tile = .Hill
			}
			world.terrain[row][col] = tile
		}
	}
	for row in 9 ..= 11 {
		for col in 8 ..= 10 {
			world.terrain[row][col] = .Water
		}
	}

	world.city_count = 3
	world.cities[0] = {
		team       = .Player,
		position   = {3, 3},
		population = 2,
		hp         = FOUR_X_CITY_HP,
		max_hp     = FOUR_X_CITY_HP,
	}
	world.cities[1] = {
		team       = .Player,
		position   = {3, 16},
		population = 2,
		hp         = FOUR_X_CITY_HP,
		max_hp     = FOUR_X_CITY_HP,
	}
	world.cities[2] = {
		team       = .AI,
		position   = {16, 10},
		population = 2,
		hp         = FOUR_X_CITY_HP,
		max_hp     = FOUR_X_CITY_HP,
	}

	_ = four_x_add_unit(world, .Warrior, .Player, {4, 4})
	_ = four_x_add_unit(world, .Scout, .Player, {2, 3})
	_ = four_x_add_unit(world, .Warrior, .AI, {10, 6})
	_ = four_x_add_unit(world, .Scout, .AI, {12, 8})
	four_x_update_fog(world)
}

// four_x_world_reset rebuilds the starting map.
four_x_world_reset :: proc(world: ^Four_X_World) {
	four_x_world_init(world)
}

// four_x_tile_in_bounds reports whether a tile is on the map.
four_x_tile_in_bounds :: proc(tile: engine.Tile_Position) -> bool {
	return tile.x >= 0 && tile.x < FOUR_X_MAP_WIDTH && tile.y >= 0 && tile.y < FOUR_X_MAP_HEIGHT
}

// four_x_terrain_passable reports whether a unit may enter a tile.
four_x_terrain_passable :: proc(world: ^Four_X_World, tile: engine.Tile_Position) -> bool {
	if !four_x_tile_in_bounds(tile) {
		return false
	}
	return world.terrain[tile.y][tile.x] != .Water
}

// four_x_tile_distance returns the Manhattan distance between two tiles.
four_x_tile_distance :: proc(a, b: engine.Tile_Position) -> int {
	return abs(a.x - b.x) + abs(a.y - b.y)
}

// four_x_unit_stats fills the hp, move, and vision values for a unit kind.
// Player units get a bonus so one player unit can beat one AI unit.
@(private)
four_x_unit_stats :: proc(unit: ^Four_X_Unit) {
	switch unit.kind {
	case .Warrior:
		unit.hp = 10
		unit.max_hp = 10
		unit.moves = 2
		unit.max_moves = 2
		unit.vision = 2
	case .Scout:
		unit.hp = 6
		unit.max_hp = 6
		unit.moves = 3
		unit.max_moves = 3
		unit.vision = 4
	}

	if unit.team != .Player {
		return
	}
	switch unit.kind {
	case .Warrior:
		unit.hp += 4
		unit.max_hp += 4
		unit.vision += 1
	case .Scout:
		unit.hp += 3
		unit.max_hp += 3
		unit.moves += 1
		unit.max_moves += 1
		unit.vision += 1
	}
}

// four_x_add_unit appends one unit and returns its index, or -1 when full.
four_x_add_unit :: proc(
	world: ^Four_X_World,
	kind: Four_X_Unit_Kind,
	team: Four_X_Team,
	position: engine.Tile_Position,
) -> int {
	if world.unit_count >= FOUR_X_MAX_UNITS {
		return -1
	}
	index := world.unit_count
	world.units[index] = {
		kind     = kind,
		team     = team,
		position = position,
	}
	four_x_unit_stats(&world.units[index])
	world.unit_count += 1
	return index
}

// four_x_unit_at returns the living unit on a tile, or -1.
four_x_unit_at :: proc(world: ^Four_X_World, tile: engine.Tile_Position) -> int {
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.hp > 0 && unit.position == tile {
			return index
		}
	}
	return -1
}

// four_x_city_at returns the city on a tile, or -1.
four_x_city_at :: proc(world: ^Four_X_World, tile: engine.Tile_Position) -> int {
	for index in 0 ..< world.city_count {
		if world.cities[index].position == tile {
			return index
		}
	}
	return -1
}

// four_x_alive_unit_count returns living units on one team.
four_x_alive_unit_count :: proc(world: ^Four_X_World, team: Four_X_Team) -> int {
	count := 0
	for index in 0 ..< world.unit_count {
		if world.units[index].team == team && world.units[index].hp > 0 {
			count += 1
		}
	}
	return count
}

// four_x_city_count returns cities owned by one team.
four_x_city_count :: proc(world: ^Four_X_World, team: Four_X_Team) -> int {
	count := 0
	for index in 0 ..< world.city_count {
		if world.cities[index].team == team {
			count += 1
		}
	}
	return count
}

// four_x_unit_damage returns the attack value of a unit kind for one team.
// Player units hit one point harder than AI units.
@(private)
four_x_unit_damage :: proc(kind: Four_X_Unit_Kind, team: Four_X_Team) -> int {
	damage := 0
	switch kind {
	case .Warrior:
		damage = 4
	case .Scout:
		damage = 2
	}
	if team == .Player {
		damage += 1
	}
	return damage
}

// four_x_find_path fills path with a tile route from start to goal. It returns
// the number of tiles in the route, or 0 when no route exists. Water and city
// tiles are blocked.
four_x_find_path :: proc(
	world: ^Four_X_World,
	start, goal: engine.Tile_Position,
	path: ^[FOUR_X_MAX_PATH]engine.Tile_Position,
) -> int {
	if !four_x_terrain_passable(world, start) || !four_x_terrain_passable(world, goal) {
		return 0
	}

	distance: [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]int
	parent: [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]engine.Tile_Position
	for row in 0 ..< FOUR_X_MAP_HEIGHT {
		for col in 0 ..< FOUR_X_MAP_WIDTH {
			distance[row][col] = -1
		}
	}

	queue: [FOUR_X_MAP_WIDTH * FOUR_X_MAP_HEIGHT]engine.Tile_Position
	head := 0
	tail := 0
	distance[start.y][start.x] = 0
	queue[tail] = start
	tail += 1

	offsets := [4]engine.Tile_Position{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
	for head < tail {
		current := queue[head]
		head += 1
		if current == goal {
			break
		}
		for offset in offsets {
			neighbor := current + offset
			if !four_x_terrain_passable(world, neighbor) {
				continue
			}
			if four_x_city_at(world, neighbor) >= 0 {
				continue
			}
			if distance[neighbor.y][neighbor.x] >= 0 {
				continue
			}
			distance[neighbor.y][neighbor.x] = distance[current.y][current.x] + 1
			parent[neighbor.y][neighbor.x] = current
			queue[tail] = neighbor
			tail += 1
		}
	}

	if distance[goal.y][goal.x] < 0 {
		return 0
	}
	count := distance[goal.y][goal.x] + 1
	if count > FOUR_X_MAX_PATH {
		return 0
	}

	current := goal
	for index := count - 1; index >= 0; index -= 1 {
		path[index] = current
		if current == start {
			break
		}
		current = parent[current.y][current.x]
	}
	return count
}

// four_x_player_move moves one player unit to a reachable empty tile. It returns
// false when the tile is blocked or farther than the unit's moves.
four_x_player_move :: proc(
	world: ^Four_X_World,
	unit_index: int,
	goal: engine.Tile_Position,
) -> bool {
	if unit_index < 0 || unit_index >= world.unit_count {
		return false
	}
	unit := &world.units[unit_index]
	if unit.team != .Player || unit.hp <= 0 || unit.position == goal {
		return false
	}
	if !four_x_terrain_passable(world, goal) {
		return false
	}
	if four_x_city_at(world, goal) >= 0 {
		return false
	}
	if four_x_unit_at(world, goal) >= 0 {
		return false
	}

	path: [FOUR_X_MAX_PATH]engine.Tile_Position
	count := four_x_find_path(world, unit.position, goal, &path)
	if count <= 0 {
		return false
	}
	steps := count - 1
	if steps > unit.moves {
		return false
	}
	unit.position = goal
	unit.moves -= steps
	return true
}

// four_x_attack_unit makes one unit attack an adjacent enemy unit.
four_x_attack_unit :: proc(world: ^Four_X_World, attacker_index, target_index: int) -> bool {
	if attacker_index < 0 || attacker_index >= world.unit_count {
		return false
	}
	if target_index < 0 || target_index >= world.unit_count {
		return false
	}
	attacker := &world.units[attacker_index]
	target := &world.units[target_index]
	if attacker.hp <= 0 || target.hp <= 0 || attacker.team == target.team {
		return false
	}
	if attacker.attacked || four_x_tile_distance(attacker.position, target.position) > 1 {
		return false
	}
	target.hp = max(target.hp - four_x_unit_damage(attacker.kind, attacker.team), 0)
	attacker.attacked = true
	return true
}

// four_x_attack_city makes one unit attack an adjacent enemy city. A city at
// zero hp changes owner and recovers half of its hit points.
four_x_attack_city :: proc(world: ^Four_X_World, attacker_index, city_index: int) -> bool {
	if attacker_index < 0 || attacker_index >= world.unit_count {
		return false
	}
	if city_index < 0 || city_index >= world.city_count {
		return false
	}
	attacker := &world.units[attacker_index]
	city := &world.cities[city_index]
	if attacker.hp <= 0 || attacker.team == city.team {
		return false
	}
	if attacker.attacked || four_x_tile_distance(attacker.position, city.position) > 1 {
		return false
	}
	city.hp = max(city.hp - four_x_unit_damage(attacker.kind, attacker.team), 0)
	attacker.attacked = true
	if city.hp <= 0 {
		city.team = attacker.team
		city.hp = city.max_hp / 2
		city.population = max(city.population - 1, 1)
		city.food = 0
	}
	return true
}

// four_x_player_attack_unit orders one player unit to attack an enemy. If the
// target is not adjacent, the unit walks to a tile next to it first when its
// remaining moves allow the trip.
four_x_player_attack_unit :: proc(
	world: ^Four_X_World,
	attacker_index, target_index: int,
) -> bool {
	if attacker_index < 0 || attacker_index >= world.unit_count {
		return false
	}
	if target_index < 0 || target_index >= world.unit_count {
		return false
	}
	attacker := &world.units[attacker_index]
	target := &world.units[target_index]
	if attacker.team != .Player || target.team == .Player {
		return false
	}
	if attacker.hp <= 0 || target.hp <= 0 || attacker.attacked {
		return false
	}
	if four_x_tile_distance(attacker.position, target.position) <= 1 {
		return four_x_attack_unit(world, attacker_index, target_index)
	}

	path: [FOUR_X_MAX_PATH]engine.Tile_Position
	count := four_x_find_path(world, attacker.position, target.position, &path)
	if count < 2 {
		return false
	}
	steps := count - 2
	if steps > attacker.moves {
		return false
	}
	destination := path[count - 2]
	if four_x_unit_at(world, destination) >= 0 {
		return false
	}
	if four_x_city_at(world, destination) >= 0 {
		return false
	}
	attacker.position = destination
	attacker.moves -= steps
	return four_x_attack_unit(world, attacker_index, target_index)
}

// four_x_player_attack_city orders one player unit to attack an enemy city. If
// the unit is not adjacent, it moves to the nearest reachable tile beside the
// city first.
four_x_player_attack_city :: proc(world: ^Four_X_World, attacker_index, city_index: int) -> bool {
	if attacker_index < 0 || attacker_index >= world.unit_count {
		return false
	}
	if city_index < 0 || city_index >= world.city_count {
		return false
	}
	attacker := &world.units[attacker_index]
	city := &world.cities[city_index]
	if attacker.team != .Player || city.team == .Player {
		return false
	}
	if attacker.hp <= 0 || attacker.attacked {
		return false
	}
	if four_x_tile_distance(attacker.position, city.position) <= 1 {
		return four_x_attack_city(world, attacker_index, city_index)
	}

	offsets := [4]engine.Tile_Position{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
	best_steps := FOUR_X_MAX_PATH + 1
	best_destination: engine.Tile_Position
	found := false
	for offset in offsets {
		destination := city.position + offset
		if !four_x_terrain_passable(world, destination) {
			continue
		}
		if four_x_city_at(world, destination) >= 0 {
			continue
		}
		if four_x_unit_at(world, destination) >= 0 {
			continue
		}
		path: [FOUR_X_MAX_PATH]engine.Tile_Position
		count := four_x_find_path(world, attacker.position, destination, &path)
		if count <= 0 {
			continue
		}
		steps := count - 1
		if steps > attacker.moves {
			continue
		}
		if !found || steps < best_steps {
			found = true
			best_steps = steps
			best_destination = destination
		}
	}
	if !found {
		return false
	}
	attacker.position = best_destination
	attacker.moves -= best_steps
	return four_x_attack_city(world, attacker_index, city_index)
}

// four_x_reveal marks every tile within radius of a point as visible.
@(private)
four_x_reveal :: proc(world: ^Four_X_World, center: engine.Tile_Position, radius: int) {
	radius_squared := radius * radius
	min_row := max(center.y - radius, 0)
	max_row := min(center.y + radius, FOUR_X_MAP_HEIGHT - 1)
	min_col := max(center.x - radius, 0)
	max_col := min(center.x + radius, FOUR_X_MAP_WIDTH - 1)
	for row in min_row ..= max_row {
		for col in min_col ..= max_col {
			delta_x := col - center.x
			delta_y := row - center.y
			if delta_x * delta_x + delta_y * delta_y <= radius_squared {
				world.visible[row][col] = true
			}
		}
	}
}

// four_x_update_fog rebuilds visible tiles from player units and cities, then
// keeps every tile that has ever been seen in explored.
four_x_update_fog :: proc(world: ^Four_X_World) {
	for row in 0 ..< FOUR_X_MAP_HEIGHT {
		for col in 0 ..< FOUR_X_MAP_WIDTH {
			world.visible[row][col] = false
		}
	}
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.team == .Player && unit.hp > 0 {
			four_x_reveal(world, unit.position, unit.vision)
		}
	}
	for index in 0 ..< world.city_count {
		city := world.cities[index]
		if city.team == .Player {
			four_x_reveal(world, city.position, FOUR_X_CITY_VISION)
		}
	}
	for row in 0 ..< FOUR_X_MAP_HEIGHT {
		for col in 0 ..< FOUR_X_MAP_WIDTH {
			if world.visible[row][col] {
				world.explored[row][col] = true
			}
		}
	}
}

// four_x_visible_count returns how many tiles the player sees now.
four_x_visible_count :: proc(world: ^Four_X_World) -> int {
	count := 0
	for row in 0 ..< FOUR_X_MAP_HEIGHT {
		for col in 0 ..< FOUR_X_MAP_WIDTH {
			if world.visible[row][col] {
				count += 1
			}
		}
	}
	return count
}

// four_x_explored_count returns how many tiles the player has seen.
four_x_explored_count :: proc(world: ^Four_X_World) -> int {
	count := 0
	for row in 0 ..< FOUR_X_MAP_HEIGHT {
		for col in 0 ..< FOUR_X_MAP_WIDTH {
			if world.explored[row][col] {
				count += 1
			}
		}
	}
	return count
}

// four_x_ai_pick_target finds the nearest player unit or city. A unit wins a
// tie, because a unit is the more urgent threat.
four_x_ai_pick_target :: proc(
	world: ^Four_X_World,
	position: engine.Tile_Position,
) -> Four_X_Target {
	best := Four_X_Target{}
	best_distance := 1 << 30

	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.team != .Player || unit.hp <= 0 {
			continue
		}
		distance := four_x_tile_distance(position, unit.position)
		if distance < best_distance {
			best_distance = distance
			best = {
				found    = true,
				is_city  = false,
				index    = index,
				position = unit.position,
			}
		}
	}
	for index in 0 ..< world.city_count {
		city := world.cities[index]
		if city.team != .Player {
			continue
		}
		distance := four_x_tile_distance(position, city.position)
		if distance < best_distance {
			best_distance = distance
			best = {
				found    = true,
				is_city  = true,
				index    = index,
				position = city.position,
			}
		}
	}
	return best
}

// four_x_ai_step_toward moves one AI unit one tile closer to a target. It skips
// water, cities, and occupied tiles.
@(private)
four_x_ai_step_toward :: proc(
	world: ^Four_X_World,
	unit_index: int,
	target: engine.Tile_Position,
) -> bool {
	unit := &world.units[unit_index]
	best_distance := four_x_tile_distance(unit.position, target)
	best_tile := unit.position
	found := false

	offsets := [4]engine.Tile_Position{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
	for offset in offsets {
		neighbor := unit.position + offset
		if !four_x_terrain_passable(world, neighbor) {
			continue
		}
		if four_x_city_at(world, neighbor) >= 0 {
			continue
		}
		if four_x_unit_at(world, neighbor) >= 0 {
			continue
		}
		distance := four_x_tile_distance(neighbor, target)
		if distance < best_distance {
			best_distance = distance
			best_tile = neighbor
			found = true
		}
	}
	if found {
		unit.position = best_tile
	}
	return found
}

// four_x_attack_target sends one unit's attack at an AI target.
@(private)
four_x_attack_target :: proc(
	world: ^Four_X_World,
	unit_index: int,
	target: Four_X_Target,
) -> bool {
	if target.is_city {
		return four_x_attack_city(world, unit_index, target.index)
	}
	return four_x_attack_unit(world, unit_index, target.index)
}

// four_x_run_ai moves every AI unit toward the nearest player target and attacks
// when it arrives.
four_x_run_ai :: proc(world: ^Four_X_World) {
	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.team != .AI || unit.hp <= 0 {
			continue
		}
		target := four_x_ai_pick_target(world, unit.position)
		if !target.found {
			continue
		}
		if four_x_tile_distance(unit.position, target.position) <= 1 {
			_ = four_x_attack_target(world, index, target)
			continue
		}
		for _ in 0 ..< unit.moves {
			if four_x_tile_distance(unit.position, target.position) <= 1 {
				break
			}
			if !four_x_ai_step_toward(world, index, target.position) {
				break
			}
		}
		if four_x_tile_distance(unit.position, target.position) <= 1 {
			_ = four_x_attack_target(world, index, target)
		}
	}
}

// four_x_grow_cities adds food, grows population, and heals cities each turn.
four_x_grow_cities :: proc(world: ^Four_X_World) {
	for index in 0 ..< world.city_count {
		city := &world.cities[index]
		if city.population < FOUR_X_CITY_POP_MAX {
			city.food += 2
			if city.food >= FOUR_X_GROWTH_FOOD {
				city.food -= FOUR_X_GROWTH_FOOD
				city.population += 1
			}
		} else {
			city.food = 0
		}
		city.hp = min(city.hp + 1, city.max_hp)
	}
}

// four_x_end_turn runs the AI, grows cities, advances the turn, and refreshes
// fog. Every unit regains its moves and attack for the new turn.
four_x_end_turn :: proc(world: ^Four_X_World) {
	four_x_run_ai(world)
	four_x_grow_cities(world)
	world.turn += 1
	world.last_event = .Turn_Ended
	for index in 0 ..< world.unit_count {
		unit := &world.units[index]
		if unit.hp > 0 {
			unit.moves = unit.max_moves
			unit.attacked = false
		}
	}
	four_x_update_fog(world)
}

// four_x_world_migrate upgrades a world loaded from an older save version.
// Version 1 has no last_event field, so it keeps the zero value, .None.
four_x_world_migrate :: proc(world: ^Four_X_World, saved_version: u32) {
	if saved_version < 2 {
		world.last_event = .None
	}
}

// four_x_world_save writes the world under the app save root.
four_x_world_save :: proc(world: ^Four_X_World) -> engine.Save_Error {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, FOUR_X_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, world^, FOUR_X_SAVE_VERSION)
}

// four_x_world_load reads a saved world. A failed read leaves the current world
// unchanged.
four_x_world_load :: proc(world: ^Four_X_World) -> (saved_version: u32, err: engine.Save_Error) {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, FOUR_X_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return 0, path_error
	}
	loaded: Four_X_World
	saved_version, err = engine.save_read_file(path, &loaded, FOUR_X_SAVE_VERSION)
	if engine.save_error_ok(err) {
		four_x_world_migrate(&loaded, saved_version)
		world^ = loaded
	}
	return saved_version, err
}
