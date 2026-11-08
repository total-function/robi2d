package game

import "../../engine"

// Factory slice constants. The grid is small and fixed, so the rules use plain
// arrays and allocate nothing during a tick.
FACTORY_SIZE :: 16
FACTORY_MAX_ITEMS :: FACTORY_SIZE * FACTORY_SIZE
FACTORY_MINER_PERIOD :: 10
FACTORY_ASSEMBLER_OUTPUT_MAX :: 4
FACTORY_SAVE_VERSION :: 1
FACTORY_SAVE_FILE :: "factory.json"

// Factory_Building is what a grid cell holds.
Factory_Building :: enum {
	None,
	Miner,
	Belt,
	Assembler,
	Chest,
}

// Factory_Direction is the output direction of a miner, belt, or assembler.
Factory_Direction :: enum {
	North,
	East,
	South,
	West,
}

// Factory_Item_Kind is the kind of item that moves on a belt.
Factory_Item_Kind :: enum {
	None,
	Ore,
	Plate,
}

// Factory_Cell holds one grid cell. The counters are part of the saved state,
// so a load resumes a partly filled machine.
Factory_Cell :: struct {
	building:     Factory_Building,
	direction:    Factory_Direction,
	item:         Factory_Item_Kind,
	input_count:  int,
	output_count: int,
	ore_count:    int,
	plate_count:  int,
}

// Factory_Grid is the whole factory state outside rendering and input.
Factory_Grid :: struct {
	cells: [FACTORY_SIZE][FACTORY_SIZE]Factory_Cell,
	tick:  int,
}

// Factory_Move is one belt move collected before the grid applies it.
Factory_Move :: struct {
	from_row: int,
	from_col: int,
	to_row:   int,
	to_col:   int,
	kind:     Factory_Item_Kind,
}

// factory_grid_init clears the grid.
factory_grid_init :: proc(grid: ^Factory_Grid) {
	grid^ = {}
}

// factory_grid_clear_cell removes a building and its contents.
factory_grid_clear_cell :: proc(grid: ^Factory_Grid, row, col: int) {
	if !factory_grid_in_bounds(row, col) {
		return
	}
	grid.cells[row][col] = {}
}

// factory_grid_set places one building and sets its direction. It clears any
// stored item and machine counters in the cell.
factory_grid_set :: proc(
	grid: ^Factory_Grid,
	row, col: int,
	building: Factory_Building,
	direction: Factory_Direction,
) -> bool {
	if !factory_grid_in_bounds(row, col) {
		return false
	}
	grid.cells[row][col] = {
		building  = building,
		direction = direction,
	}
	return true
}

// factory_grid_rotate turns one cell clockwise.
factory_grid_rotate :: proc(grid: ^Factory_Grid, row, col: int) -> bool {
	if !factory_grid_in_bounds(row, col) {
		return false
	}
	cell := &grid.cells[row][col]
	if cell.building == .None || cell.building == .Chest {
		return false
	}
	cell.direction = Factory_Direction((int(cell.direction) + 1) % 4)
	return true
}

// factory_grid_in_bounds reports whether a cell is on the grid.
factory_grid_in_bounds :: proc(row, col: int) -> bool {
	return row >= 0 && row < FACTORY_SIZE && col >= 0 && col < FACTORY_SIZE
}

// factory_grid_direction_delta returns the row and column step for a direction.
factory_grid_direction_delta :: proc(direction: Factory_Direction) -> (row: int, col: int) {
	switch direction {
	case .North:
		return -1, 0
	case .East:
		return 0, 1
	case .South:
		return 1, 0
	case .West:
		return 0, -1
	}
	return 0, 0
}

// factory_grid_init_demo builds the demo line: miner, belts, assembler, belts,
// and a chest. The scene starts with this line so it has something to show.
factory_grid_init_demo :: proc(grid: ^Factory_Grid) {
	factory_grid_init(grid)
	factory_grid_set(grid, 8, 2, .Miner, .East)
	for col in 3 ..= 8 {
		factory_grid_set(grid, 8, col, .Belt, .East)
	}
	factory_grid_set(grid, 8, 9, .Assembler, .East)
	for col in 10 ..= 12 {
		factory_grid_set(grid, 8, col, .Belt, .East)
	}
	factory_grid_set(grid, 8, 13, .Chest, .North)
}

// factory_grid_insert puts one item into a cell. A belt stores it, a chest
// counts it, and an assembler turns two ore into one plate.
factory_grid_insert :: proc(grid: ^Factory_Grid, row, col: int, item: Factory_Item_Kind) -> bool {
	if item == .None || !factory_grid_in_bounds(row, col) {
		return false
	}
	cell := &grid.cells[row][col]
	switch cell.building {
	case .Belt:
		if cell.item != .None {
			return false
		}
		cell.item = item
		return true
	case .Chest:
		if item == .Plate {
			cell.plate_count += 1
		} else {
			cell.ore_count += 1
		}
		return true
	case .Assembler:
		if item != .Ore ||
		   cell.input_count >= 2 ||
		   cell.output_count >= FACTORY_ASSEMBLER_OUTPUT_MAX {
			return false
		}
		cell.input_count += 1
		if cell.input_count == 2 {
			cell.input_count = 0
			cell.output_count += 1
		}
		return true
	case .None, .Miner:
		return false
	}
	return false
}

// factory_grid_push_output tries to move one cell's output into the cell it
// faces. A miner has no stored output, so only an assembler calls this.
factory_grid_push_output :: proc(grid: ^Factory_Grid, row, col: int) -> bool {
	cell := &grid.cells[row][col]
	if cell.building != .Assembler || cell.output_count <= 0 {
		return false
	}
	row_delta, col_delta := factory_grid_direction_delta(cell.direction)
	if factory_grid_insert(grid, row + row_delta, col + col_delta, .Plate) {
		cell.output_count -= 1
		return true
	}
	return false
}

// factory_grid_tick advances the factory by one fixed tick. The order is
// miners, assemblers, then belts. Belt moves use a snapshot, so two items never
// swap cells and the result does not depend on map memory layout.
factory_grid_tick :: proc(grid: ^Factory_Grid) {
	grid.tick += 1

	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			cell := &grid.cells[row][col]
			if cell.building != .Miner || grid.tick % FACTORY_MINER_PERIOD != 0 {
				continue
			}
			row_delta, col_delta := factory_grid_direction_delta(cell.direction)
			_ = factory_grid_insert(grid, row + row_delta, col + col_delta, .Ore)
		}
	}

	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			_ = factory_grid_push_output(grid, row, col)
		}
	}

	occupied: [FACTORY_SIZE][FACTORY_SIZE]bool
	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			occupied[row][col] = grid.cells[row][col].item != .None
		}
	}

	claimed: [FACTORY_SIZE][FACTORY_SIZE]bool
	moves: [FACTORY_MAX_ITEMS]Factory_Move
	move_count := 0
	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			cell := &grid.cells[row][col]
			if cell.building != .Belt || cell.item == .None {
				continue
			}
			row_delta, col_delta := factory_grid_direction_delta(cell.direction)
			to_row := row + row_delta
			to_col := col + col_delta
			if !factory_grid_in_bounds(to_row, to_col) {
				continue
			}
			if occupied[to_row][to_col] || claimed[to_row][to_col] {
				continue
			}

			kind := cell.item
			target := &grid.cells[to_row][to_col]
			switch target.building {
			case .Belt:
				claimed[to_row][to_col] = true
				moves[move_count] = {
					from_row = row,
					from_col = col,
					to_row   = to_row,
					to_col   = to_col,
					kind     = kind,
				}
				move_count += 1
			case .Chest:
				if kind == .Plate {
					target.plate_count += 1
				} else {
					target.ore_count += 1
				}
				cell.item = .None
			case .Assembler:
				if kind == .Ore &&
				   target.input_count < 2 &&
				   target.output_count < FACTORY_ASSEMBLER_OUTPUT_MAX {
					target.input_count += 1
					cell.item = .None
					if target.input_count == 2 {
						target.input_count = 0
						target.output_count += 1
					}
				}
			case .None, .Miner:
			}
		}
	}

	for move in moves[:move_count] {
		grid.cells[move.from_row][move.from_col].item = .None
		grid.cells[move.to_row][move.to_col].item = move.kind
	}
}

// factory_grid_item_count returns how many items sit on belts.
factory_grid_item_count :: proc(grid: ^Factory_Grid) -> int {
	count := 0
	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			if grid.cells[row][col].item != .None {
				count += 1
			}
		}
	}
	return count
}

// factory_grid_building_count returns how many cells hold one building kind.
factory_grid_building_count :: proc(grid: ^Factory_Grid, building: Factory_Building) -> int {
	count := 0
	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			if grid.cells[row][col].building == building {
				count += 1
			}
		}
	}
	return count
}

// factory_grid_chest_total returns how many items every chest has collected.
factory_grid_chest_total :: proc(grid: ^Factory_Grid) -> int {
	total := 0
	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			cell := grid.cells[row][col]
			if cell.building == .Chest {
				total += cell.ore_count + cell.plate_count
			}
		}
	}
	return total
}

// factory_grid_save writes the grid under the app save root.
factory_grid_save :: proc(grid: ^Factory_Grid) -> engine.Save_Error {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, FACTORY_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, grid^, FACTORY_SAVE_VERSION)
}

// factory_grid_load reads a saved grid. A failed read leaves the current grid
// unchanged.
factory_grid_load :: proc(grid: ^Factory_Grid) -> (saved_version: u32, err: engine.Save_Error) {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, FACTORY_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return 0, path_error
	}
	loaded: Factory_Grid
	saved_version, err = engine.save_read_file(path, &loaded, FACTORY_SAVE_VERSION)
	if engine.save_error_ok(err) {
		grid^ = loaded
	}
	return saved_version, err
}
