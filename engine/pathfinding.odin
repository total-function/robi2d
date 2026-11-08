package engine

import "base:runtime"
import "core:math"

// Path_Bounds is an inclusive tile rectangle to search. The search never leaves
// it.
Path_Bounds :: struct {
	min: Tile_Position,
	max: Tile_Position,
}

// Path_Options controls the search. allow_diagonal also checks diagonal moves;
// max_nodes 0 means no limit.
Path_Options :: struct {
	allow_diagonal: bool,
	max_nodes:      int,
	allocator:      runtime.Allocator,
}

// Path_Flow_Field is one breadth-first field that points every walkable tile at
// the nearest goal tile. A group query builds one field and every member reads
// it, so the group shares one search instead of running one search per member.
//
// The direction and distance slices are allocated once by
// `pathfinding_flow_field_build`. A direction query allocates nothing.
Path_Flow_Field :: struct {
	// origin is the tile at index 0, 0.
	origin:    Tile_Position,
	// width and height are the field size in tiles.
	width:     int,
	height:    int,
	// direction is the next tile toward a goal for a reachable tile, the tile
	// itself for a goal, and the zero position for an unreachable tile.
	direction: []Tile_Position,
	// distance is the step count to the nearest goal, or -1 when unreachable.
	distance:  []int,
	// allocator owns the direction and distance slices.
	allocator: runtime.Allocator,
}

// pathfinding_flow_field_build runs one four-way breadth-first search backward
// from the goal tiles and fills a field over bounds. It returns a zero field
// when bounds is empty or an allocation fails. The caller owns the field and
// frees it with `pathfinding_flow_field_destroy`.
pathfinding_flow_field_build :: proc(
	world_map: ^World_Map($Tile),
	goals: []Tile_Position,
	bounds: Path_Bounds,
	is_walkable: proc(world_map: ^World_Map(Tile), position: Tile_Position) -> bool,
	allocator := context.allocator,
) -> Path_Flow_Field {
	width := bounds.max.x - bounds.min.x + 1
	height := bounds.max.y - bounds.min.y + 1
	if width <= 0 || height <= 0 {
		return {}
	}
	alloc := allocator
	if alloc.procedure == nil {
		alloc = context.allocator
	}

	node_count := width * height
	field := Path_Flow_Field {
		origin    = bounds.min,
		width     = width,
		height    = height,
		direction = make([]Tile_Position, node_count, alloc),
		distance  = make([]int, node_count, alloc),
		allocator = alloc,
	}
	queue := make([]Tile_Position, node_count, alloc)
	if field.direction == nil || field.distance == nil || queue == nil {
		delete(queue, alloc)
		pathfinding_flow_field_destroy(&field)
		return {}
	}
	defer delete(queue, alloc)

	for &distance in field.distance {
		distance = -1
	}

	head := 0
	tail := 0
	for goal in goals {
		if !_pathfinding_in_bounds(goal, bounds) {
			continue
		}
		index := _pathfinding_flow_field_index(field, goal)
		if field.distance[index] >= 0 {
			continue
		}
		if !is_walkable(world_map, goal) {
			continue
		}
		field.distance[index] = 0
		field.direction[index] = goal
		queue[tail] = goal
		tail += 1
	}

	offsets := [4]Tile_Position{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
	for head < tail {
		current := queue[head]
		head += 1
		current_index := _pathfinding_flow_field_index(field, current)
		for offset in offsets {
			neighbor := Tile_Position{current.x + offset.x, current.y + offset.y}
			if !_pathfinding_in_bounds(neighbor, bounds) {
				continue
			}
			neighbor_index := _pathfinding_flow_field_index(field, neighbor)
			if field.distance[neighbor_index] >= 0 {
				continue
			}
			if !is_walkable(world_map, neighbor) {
				continue
			}
			field.distance[neighbor_index] = field.distance[current_index] + 1
			field.direction[neighbor_index] = current
			queue[tail] = neighbor
			tail += 1
		}
	}
	return field
}

// pathfinding_flow_field_direction returns the next tile toward a goal. It
// returns false for a tile outside the field or an unreachable tile. A goal
// tile returns itself.
pathfinding_flow_field_direction :: proc(
	field: Path_Flow_Field,
	position: Tile_Position,
) -> (
	direction: Tile_Position,
	found: bool,
) {
	index, inside := _pathfinding_flow_field_index_safe(field, position)
	if !inside || field.distance[index] < 0 {
		return {}, false
	}
	return field.direction[index], true
}

// pathfinding_flow_field_distance returns the step count to the nearest goal.
// It returns false for a tile outside the field or an unreachable tile.
pathfinding_flow_field_distance :: proc(
	field: Path_Flow_Field,
	position: Tile_Position,
) -> (
	distance: int,
	found: bool,
) {
	index, inside := _pathfinding_flow_field_index_safe(field, position)
	if !inside || field.distance[index] < 0 {
		return 0, false
	}
	return field.distance[index], true
}

// pathfinding_flow_field_destroy frees the field slices. A zero field is safe.
pathfinding_flow_field_destroy :: proc(field: ^Path_Flow_Field) {
	delete(field.direction, field.allocator)
	delete(field.distance, field.allocator)
	field^ = {}
}

// pathfinding_find_path runs A* over tiles in bounds. It returns a tile path
// from start to goal, or nil and false. The caller owns path and frees it with
// options.allocator. is_walkable decides each tile.
pathfinding_find_path :: proc(
	world_map: ^World_Map($Tile),
	start: Tile_Position,
	goal: Tile_Position,
	bounds: Path_Bounds,
	is_walkable: proc(world_map: ^World_Map(Tile), position: Tile_Position) -> bool,
	options := Path_Options{allow_diagonal = true},
) -> (
	path: []Tile_Position,
	found: bool,
) {
	width := bounds.max.x - bounds.min.x + 1
	height := bounds.max.y - bounds.min.y + 1
	if width <= 0 || height <= 0 {
		return nil, false
	}
	node_count := width * height
	allocator := options.allocator
	if allocator.procedure == nil {
		allocator = context.allocator
	}

	if !_pathfinding_in_bounds(start, bounds) || !_pathfinding_in_bounds(goal, bounds) {
		return nil, false
	}

	walkable := make([]bool, node_count, allocator)
	defer delete(walkable, allocator)
	for y in bounds.min.y ..= bounds.max.y {
		for x in bounds.min.x ..= bounds.max.x {
			position := Tile_Position{x, y}
			walkable[_pathfinding_index(position, bounds, width)] = is_walkable(
				world_map,
				position,
			)
		}
	}

	start_index := _pathfinding_index(start, bounds, width)
	goal_index := _pathfinding_index(goal, bounds, width)
	if !walkable[start_index] || !walkable[goal_index] {
		return nil, false
	}

	g_score := make([]f32, node_count, allocator)
	defer delete(g_score, allocator)
	f_score := make([]f32, node_count, allocator)
	defer delete(f_score, allocator)
	came_from := make([]int, node_count, allocator)
	defer delete(came_from, allocator)
	closed := make([]bool, node_count, allocator)
	defer delete(closed, allocator)
	for index in 0 ..< node_count {
		g_score[index] = 1e30
		f_score[index] = 1e30
		came_from[index] = -1
	}

	open: [dynamic]int
	open = make([dynamic]int, 0, node_count, allocator)
	defer delete(open)

	g_score[start_index] = 0
	f_score[start_index] = _pathfinding_heuristic(start, goal, options.allow_diagonal)
	_pathfinding_heap_push(&open, start_index, f_score)

	visited := 0
	for len(open) > 0 {
		current := _pathfinding_heap_pop(&open, f_score)
		if closed[current] {
			continue
		}
		closed[current] = true
		visited += 1
		if current == goal_index {
			break
		}
		if options.max_nodes > 0 && visited >= options.max_nodes {
			break
		}

		current_tile := _pathfinding_tile(current, bounds, width)
		offsets := [8]Tile_Position {
			{1, 0},
			{-1, 0},
			{0, 1},
			{0, -1},
			{1, 1},
			{1, -1},
			{-1, 1},
			{-1, -1},
		}
		offset_count := 4
		if options.allow_diagonal {
			offset_count = 8
		}
		for offset in offsets[:offset_count] {
			neighbor := current_tile + offset
			if !_pathfinding_in_bounds(neighbor, bounds) {
				continue
			}
			neighbor_index := _pathfinding_index(neighbor, bounds, width)
			if !walkable[neighbor_index] || closed[neighbor_index] {
				continue
			}
			if offset.x != 0 && offset.y != 0 {
				axis_x := _pathfinding_index(
					{current_tile.x + offset.x, current_tile.y},
					bounds,
					width,
				)
				axis_y := _pathfinding_index(
					{current_tile.x, current_tile.y + offset.y},
					bounds,
					width,
				)
				if !walkable[axis_x] || !walkable[axis_y] {
					continue
				}
			}

			step_cost: f32 = 1
			if offset.x != 0 && offset.y != 0 {
				step_cost = math.sqrt_f32(2)
			}
			tentative_g := g_score[current] + step_cost
			if tentative_g >= g_score[neighbor_index] {
				continue
			}
			came_from[neighbor_index] = current
			g_score[neighbor_index] = tentative_g
			f_score[neighbor_index] =
				tentative_g + _pathfinding_heuristic(neighbor, goal, options.allow_diagonal)
			_pathfinding_heap_push(&open, neighbor_index, f_score)
		}
	}

	if came_from[goal_index] < 0 && start_index != goal_index {
		return nil, false
	}

	path_length := 1
	current := goal_index
	for current != start_index {
		current = came_from[current]
		if current < 0 {
			return nil, false
		}
		path_length += 1
	}
	path = make([]Tile_Position, path_length, allocator)
	current = goal_index
	for index := path_length - 1; index >= 0; index -= 1 {
		path[index] = _pathfinding_tile(current, bounds, width)
		if current == start_index {
			break
		}
		current = came_from[current]
	}
	return path, true
}

@(private)
_pathfinding_in_bounds :: proc(position: Tile_Position, bounds: Path_Bounds) -> bool {
	return(
		position.x >= bounds.min.x &&
		position.x <= bounds.max.x &&
		position.y >= bounds.min.y &&
		position.y <= bounds.max.y \
	)
}

@(private)
_pathfinding_index :: proc(position: Tile_Position, bounds: Path_Bounds, width: int) -> int {
	return (position.y - bounds.min.y) * width + (position.x - bounds.min.x)
}

@(private)
_pathfinding_tile :: proc(index: int, bounds: Path_Bounds, width: int) -> Tile_Position {
	return {bounds.min.x + index % width, bounds.min.y + index / width}
}

@(private)
_pathfinding_flow_field_index :: proc(field: Path_Flow_Field, position: Tile_Position) -> int {
	return (position.y - field.origin.y) * field.width + (position.x - field.origin.x)
}

@(private)
_pathfinding_flow_field_index_safe :: proc(
	field: Path_Flow_Field,
	position: Tile_Position,
) -> (
	index: int,
	inside: bool,
) {
	x := position.x - field.origin.x
	y := position.y - field.origin.y
	if field.width <= 0 ||
	   field.height <= 0 ||
	   x < 0 ||
	   x >= field.width ||
	   y < 0 ||
	   y >= field.height {
		return 0, false
	}
	return y * field.width + x, true
}

@(private)
_pathfinding_heuristic :: proc(from, to: Tile_Position, allow_diagonal: bool) -> f32 {
	delta_x := abs(from.x - to.x)
	delta_y := abs(from.y - to.y)
	if allow_diagonal {
		minimum := min(delta_x, delta_y)
		maximum := max(delta_x, delta_y)
		return f32(maximum) + (math.sqrt_f32(2) - 1) * f32(minimum)
	}
	return f32(delta_x + delta_y)
}

@(private)
_pathfinding_heap_push :: proc(heap: ^[dynamic]int, node: int, f_score: []f32) {
	append(heap, node)
	index := len(heap) - 1
	for index > 0 {
		parent := (index - 1) / 2
		if f_score[heap[parent]] <= f_score[heap[index]] {
			break
		}
		heap[parent], heap[index] = heap[index], heap[parent]
		index = parent
	}
}

@(private)
_pathfinding_heap_pop :: proc(heap: ^[dynamic]int, f_score: []f32) -> int {
	result := heap[0]
	last := pop(heap)
	if len(heap) == 0 {
		return result
	}
	heap[0] = last
	index := 0
	for {
		left := index * 2 + 1
		right := left + 1
		smallest := index
		if left < len(heap) && f_score[heap[left]] < f_score[heap[smallest]] {
			smallest = left
		}
		if right < len(heap) && f_score[heap[right]] < f_score[heap[smallest]] {
			smallest = right
		}
		if smallest == index {
			break
		}
		heap[index], heap[smallest] = heap[smallest], heap[index]
		index = smallest
	}
	return result
}
