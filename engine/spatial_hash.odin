package engine

import "base:runtime"
import "core:math"

// Spatial_Hash_Cell is a grid cell index.
Spatial_Hash_Cell :: struct {
	x: int,
	y: int,
}

// A fixed-capacity spatial hash. Insert positions, then query a rectangle for
// nearby items. The bucket table and item arrays are allocated once at init.
Spatial_Hash :: struct($Item: typeid) {
	cell_size: f32,
	buckets:   []int,
	next:      []int,
	items:     [dynamic]Item,
	positions: []Vec2,
	cells:     []Spatial_Hash_Cell,
	allocator: runtime.Allocator,
}

// spatial_hash_init allocates room for capacity items with cell_size pixels per
// cell. Call spatial_hash_destroy when done.
spatial_hash_init :: proc(
	spatial_hash: ^Spatial_Hash($Item),
	cell_size: f32,
	capacity: int,
	allocator := context.allocator,
) {
	assert(cell_size > 0, "spatial_hash_init: cell_size must be > 0")
	assert(capacity > 0, "spatial_hash_init: capacity must be > 0")

	bucket_count := 1
	for bucket_count < capacity * 2 {
		bucket_count *= 2
	}

	spatial_hash.cell_size = cell_size
	spatial_hash.buckets = make([]int, bucket_count, allocator)
	for &bucket in spatial_hash.buckets {
		bucket = -1
	}
	spatial_hash.next = make([]int, capacity, allocator)
	spatial_hash.items = make([dynamic]Item, 0, capacity, allocator)
	spatial_hash.positions = make([]Vec2, capacity, allocator)
	spatial_hash.cells = make([]Spatial_Hash_Cell, capacity, allocator)
	spatial_hash.allocator = allocator
}

// spatial_hash_destroy frees the bucket and item arrays and zeroes the hash.
spatial_hash_destroy :: proc(spatial_hash: ^Spatial_Hash($Item)) {
	delete(spatial_hash.buckets, spatial_hash.allocator)
	delete(spatial_hash.next, spatial_hash.allocator)
	delete(spatial_hash.items)
	delete(spatial_hash.positions, spatial_hash.allocator)
	delete(spatial_hash.cells, spatial_hash.allocator)
	spatial_hash^ = {}
}

// spatial_hash_clear removes every item but keeps the allocated arrays.
spatial_hash_clear :: proc(spatial_hash: ^Spatial_Hash($Item)) {
	for &bucket in spatial_hash.buckets {
		bucket = -1
	}
	clear(&spatial_hash.items)
}

// spatial_hash_insert stores item at position in pixels. It returns false when
// capacity is full.
spatial_hash_insert :: proc(
	spatial_hash: ^Spatial_Hash($Item),
	position: Vec2,
	item: Item,
) -> bool {
	if len(spatial_hash.items) >= len(spatial_hash.next) {
		return false
	}

	cell := _spatial_hash_cell(spatial_hash^, position)
	index := len(spatial_hash.items)
	append(&spatial_hash.items, item)
	spatial_hash.positions[index] = position
	spatial_hash.cells[index] = cell
	bucket_index := _spatial_hash_bucket_index(cell, len(spatial_hash.buckets))
	spatial_hash.next[index] = spatial_hash.buckets[bucket_index]
	spatial_hash.buckets[bucket_index] = index
	return true
}

// spatial_hash_query appends every item inside rect to out. out is not cleared
// first.
spatial_hash_query :: proc(spatial_hash: ^Spatial_Hash($Item), rect: Rect, out: ^[dynamic]Item) {
	if rect.w < 0 || rect.h < 0 {
		return
	}

	cell_min := _spatial_hash_cell(spatial_hash^, {rect.x, rect.y})
	cell_max := _spatial_hash_cell(spatial_hash^, {rect.x + rect.w, rect.y + rect.h})
	for cell_y in cell_min.y ..= cell_max.y {
		for cell_x in cell_min.x ..= cell_max.x {
			cell := Spatial_Hash_Cell{cell_x, cell_y}
			bucket_index := _spatial_hash_bucket_index(cell, len(spatial_hash.buckets))
			index := spatial_hash.buckets[bucket_index]
			for index >= 0 {
				position := spatial_hash.positions[index]
				if spatial_hash.cells[index] == cell &&
				   position.x >= rect.x &&
				   position.x <= rect.x + rect.w &&
				   position.y >= rect.y &&
				   position.y <= rect.y + rect.h {
					append(out, spatial_hash.items[index])
				}
				index = spatial_hash.next[index]
			}
		}
	}
}

@(private)
_spatial_hash_cell :: proc(
	spatial_hash: Spatial_Hash($Item),
	position: Vec2,
) -> Spatial_Hash_Cell {
	return {
		int(math.floor(position.x / spatial_hash.cell_size)),
		int(math.floor(position.y / spatial_hash.cell_size)),
	}
}

@(private)
_spatial_hash_bucket_index :: proc(cell: Spatial_Hash_Cell, bucket_count: int) -> int {
	hash := u32(cell.x) * 73856093 ~ u32(cell.y) * 19349663
	return int(hash & u32(bucket_count - 1))
}
