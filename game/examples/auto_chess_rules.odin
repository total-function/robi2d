package game

import "core:math/rand"

// Auto chess slice constants.
AC_BOARD_SIZE :: 8
AC_BENCH_SIZE :: 8
AC_MAX_UNITS :: 16
AC_MAX_TICKS :: 2000
AC_TICK_SECONDS :: 0.12
AC_START_GOLD :: 12
AC_UNIT_COST :: 3
AC_REROLL_COST :: 2

// AC_Unit_Kind names the three unit types in the slice.
AC_Unit_Kind :: enum {
	Grunt,
	Archer,
	Tank,
}

// AC_Side is the owner of a unit.
AC_Side :: enum {
	Player,
	Enemy,
}

// AC_Phase is the turn state.
AC_Phase :: enum {
	Buy,
	Battle,
	Result,
}

// AC_Unit is one unit on the board.
AC_Unit :: struct {
	kind:   AC_Unit_Kind,
	side:   AC_Side,
	row:    int,
	col:    int,
	hp:     int,
	max_hp: int,
	alive:  bool,
}

// Auto_Chess_Rules holds the whole slice state outside rendering and input.
Auto_Chess_Rules :: struct {
	units:          [AC_MAX_UNITS]AC_Unit,
	unit_count:     int,
	bench:          [AC_BENCH_SIZE]AC_Unit_Kind,
	bench_count:    int,
	selected_bench: int,
	gold:           int,
	shop:           [3]AC_Unit_Kind,
	shop_sold:      [3]bool,
	phase:          AC_Phase,
	winner:         Maybe(AC_Side),
	ticks:          int,
	tick_timer:     f32,
	seed:           u64,
	rng:            rand.Default_Random_State,
}

// AC_Place_Error explains why a placement failed.
AC_Place_Error :: enum {
	Ok,
	No_Selection,
	Bench_Empty,
	Bad_Cell,
	Occupied,
}

// ac_rules_init starts a new buy phase with a preset opponent.
ac_rules_init :: proc(rules: ^Auto_Chess_Rules, seed: u64) {
	rules^ = {}
	rules.seed = seed
	rules.rng = rand.create(seed)
	rules.gold = AC_START_GOLD
	rules.selected_bench = -1
	rules.phase = .Buy
	rules.winner = nil
	ac_rules_roll_shop(rules)

	// One opponent with three units in the top half.
	ac_rules_add_unit(rules, .Grunt, .Enemy, 1, 3)
	ac_rules_add_unit(rules, .Archer, .Enemy, 0, 4)
	ac_rules_add_unit(rules, .Tank, .Enemy, 1, 2)
}

// ac_unit_stats returns the starting hp and the attack damage of a kind.
ac_unit_stats :: proc(kind: AC_Unit_Kind) -> (hp: int, damage: int, attack_range: int) {
	switch kind {
	case .Grunt:
		return 100, 12, 1
	case .Archer:
		return 70, 16, 3
	case .Tank:
		return 200, 9, 1
	}
	return 100, 10, 1
}

// ac_unit_cost returns the gold price of a kind.
ac_unit_cost :: proc(kind: AC_Unit_Kind) -> int {
	return AC_UNIT_COST
}

// ac_rules_roll_shop fills the three shop slots with random unit kinds.
ac_rules_roll_shop :: proc(rules: ^Auto_Chess_Rules) {
	for index in 0 ..< 3 {
		rules.shop[index] = AC_Unit_Kind(example_rand_int(&rules.rng, 0, 2))
		rules.shop_sold[index] = false
	}
}

// ac_rules_reroll spends gold and rolls a new shop.
ac_rules_reroll :: proc(rules: ^Auto_Chess_Rules) -> bool {
	if rules.phase != .Buy || rules.gold < AC_REROLL_COST {
		return false
	}
	rules.gold -= AC_REROLL_COST
	ac_rules_roll_shop(rules)
	return true
}

// ac_rules_buy moves one shop offer to the bench. It fails when the slot is
// sold, the bench is full, or there is not enough gold.
ac_rules_buy :: proc(rules: ^Auto_Chess_Rules, shop_index: int) -> bool {
	if rules.phase != .Buy || shop_index < 0 || shop_index >= 3 {
		return false
	}
	if rules.shop_sold[shop_index] || rules.bench_count >= AC_BENCH_SIZE {
		return false
	}
	cost := ac_unit_cost(rules.shop[shop_index])
	if rules.gold < cost {
		return false
	}
	rules.gold -= cost
	rules.bench[rules.bench_count] = rules.shop[shop_index]
	rules.bench_count += 1
	rules.shop_sold[shop_index] = true
	return true
}

// ac_rules_place puts the selected bench unit on a free player cell in the
// bottom half of the board.
ac_rules_place :: proc(rules: ^Auto_Chess_Rules, row, col: int) -> AC_Place_Error {
	if rules.phase != .Buy {
		return .Bad_Cell
	}
	if rules.selected_bench < 0 || rules.selected_bench >= rules.bench_count {
		return .No_Selection
	}
	if rules.bench_count <= 0 {
		return .Bench_Empty
	}
	if row < AC_BOARD_SIZE / 2 || row >= AC_BOARD_SIZE || col < 0 || col >= AC_BOARD_SIZE {
		return .Bad_Cell
	}
	if ac_rules_unit_at(rules, row, col) >= 0 {
		return .Occupied
	}
	if rules.unit_count >= AC_MAX_UNITS {
		return .Bad_Cell
	}

	kind := rules.bench[rules.selected_bench]
	for index in rules.selected_bench ..< rules.bench_count - 1 {
		rules.bench[index] = rules.bench[index + 1]
	}
	rules.bench_count -= 1
	rules.selected_bench = -1
	ac_rules_add_unit(rules, kind, .Player, row, col)
	return .Ok
}

// ac_rules_add_unit appends one full-health unit.
ac_rules_add_unit :: proc(
	rules: ^Auto_Chess_Rules,
	kind: AC_Unit_Kind,
	side: AC_Side,
	row, col: int,
) -> bool {
	if rules.unit_count >= AC_MAX_UNITS {
		return false
	}
	hp, _, _ := ac_unit_stats(kind)
	rules.units[rules.unit_count] = {
		kind   = kind,
		side   = side,
		row    = row,
		col    = col,
		hp     = hp,
		max_hp = hp,
		alive  = true,
	}
	rules.unit_count += 1
	return true
}

// ac_rules_unit_at returns the unit index on a cell, or -1.
ac_rules_unit_at :: proc(rules: ^Auto_Chess_Rules, row, col: int) -> int {
	for index in 0 ..< rules.unit_count {
		unit := rules.units[index]
		if unit.alive && unit.row == row && unit.col == col {
			return index
		}
	}
	return -1
}

// ac_rules_start_battle restores every unit and starts the deterministic
// battle from the stored seed.
ac_rules_start_battle :: proc(rules: ^Auto_Chess_Rules) {
	if rules.phase != .Buy {
		return
	}
	if ac_rules_alive_count(rules, .Player) == 0 || ac_rules_alive_count(rules, .Enemy) == 0 {
		return
	}
	rules.rng = rand.create(rules.seed)
	for index in 0 ..< rules.unit_count {
		rules.units[index].hp = rules.units[index].max_hp
		rules.units[index].alive = true
	}
	rules.phase = .Battle
	rules.winner = nil
	rules.ticks = 0
	rules.tick_timer = 0
}

// ac_rules_step advances the battle clock and runs one tick when it is due.
ac_rules_step :: proc(rules: ^Auto_Chess_Rules, delta_time: f32) {
	if rules.phase != .Battle || delta_time <= 0 {
		return
	}
	rules.tick_timer += delta_time
	for rules.tick_timer >= AC_TICK_SECONDS && rules.phase == .Battle {
		rules.tick_timer -= AC_TICK_SECONDS
		ac_rules_tick(rules)
	}
}

// ac_rules_resolve runs ticks until the battle ends. A test and the scene use
// the same tick function, so the result matches either way.
ac_rules_resolve :: proc(rules: ^Auto_Chess_Rules) {
	for rules.phase == .Battle && rules.ticks < AC_MAX_TICKS {
		ac_rules_tick(rules)
	}
	if rules.phase == .Battle {
		rules.phase = .Result
		rules.winner = nil
	}
}

// ac_rules_tick runs one deterministic combat round. Units act in slot order.
ac_rules_tick :: proc(rules: ^Auto_Chess_Rules) {
	rules.ticks += 1
	for index in 0 ..< rules.unit_count {
		unit := &rules.units[index]
		if !unit.alive {
			continue
		}
		target := ac_rules_nearest_enemy(rules, unit^)
		if target < 0 {
			continue
		}
		enemy := rules.units[target]
		distance := max(abs(unit.row - enemy.row), abs(unit.col - enemy.col))
		_, damage, attack_range := ac_unit_stats(unit.kind)
		if distance <= attack_range {
			roll := example_rand_int(&rules.rng, 0, 4)
			ac_rules_damage(rules, target, damage + roll)
			continue
		}
		ac_rules_move_toward(rules, index, enemy)
	}

	player_alive := ac_rules_alive_count(rules, .Player)
	enemy_alive := ac_rules_alive_count(rules, .Enemy)
	if player_alive == 0 || enemy_alive == 0 {
		rules.phase = .Result
		if player_alive > 0 && enemy_alive == 0 {
			rules.winner = .Player
		} else if enemy_alive > 0 && player_alive == 0 {
			rules.winner = .Enemy
		} else {
			rules.winner = nil
		}
	}
}

// ac_rules_alive_count returns the living units on one side.
ac_rules_alive_count :: proc(rules: ^Auto_Chess_Rules, side: AC_Side) -> int {
	count := 0
	for unit in rules.units[:rules.unit_count] {
		if unit.alive && unit.side == side {
			count += 1
		}
	}
	return count
}

// ac_rules_nearest_enemy returns the closest enemy slot, or -1.
ac_rules_nearest_enemy :: proc(rules: ^Auto_Chess_Rules, unit: AC_Unit) -> int {
	best := -1
	best_distance := 1 << 30
	for index in 0 ..< rules.unit_count {
		other := rules.units[index]
		if !other.alive || other.side == unit.side {
			continue
		}
		distance := max(abs(unit.row - other.row), abs(unit.col - other.col))
		if distance < best_distance {
			best_distance = distance
			best = index
		}
	}
	return best
}

// ac_rules_damage applies damage and marks the unit dead at zero hp.
ac_rules_damage :: proc(rules: ^Auto_Chess_Rules, target: int, amount: int) {
	unit := &rules.units[target]
	unit.hp -= amount
	if unit.hp <= 0 {
		unit.hp = 0
		unit.alive = false
	}
}

// ac_rules_move_toward moves one unit one cell toward the target. It prefers
// the larger axis and tries the other when the first cell is taken.
ac_rules_move_toward :: proc(rules: ^Auto_Chess_Rules, index: int, target: AC_Unit) {
	unit := &rules.units[index]
	row_delta := target.row - unit.row
	col_delta := target.col - unit.col
	row_step := row_delta == 0 ? 0 : (row_delta > 0 ? 1 : -1)
	col_step := col_delta == 0 ? 0 : (col_delta > 0 ? 1 : -1)

	first_row, first_col := unit.row, unit.col
	if abs(row_delta) >= abs(col_delta) {
		first_row += row_step
	} else {
		first_col += col_step
	}
	if ac_rules_cell_free(rules, first_row, first_col) {
		unit.row = first_row
		unit.col = first_col
		return
	}

	second_row, second_col := unit.row, unit.col
	if abs(row_delta) >= abs(col_delta) {
		second_col += col_step
	} else {
		second_row += row_step
	}
	if ac_rules_cell_free(rules, second_row, second_col) {
		unit.row = second_row
		unit.col = second_col
	}
}

// ac_rules_cell_free reports whether a cell is inside the board and empty.
ac_rules_cell_free :: proc(rules: ^Auto_Chess_Rules, row, col: int) -> bool {
	if row < 0 || row >= AC_BOARD_SIZE || col < 0 || col >= AC_BOARD_SIZE {
		return false
	}
	return ac_rules_unit_at(rules, row, col) < 0
}
