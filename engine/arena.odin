package engine

import "base:runtime"
import "core:mem"

// Arena allocates from large blocks and frees everything at once. Reset frees
// all values but keeps the blocks for reuse.
Arena :: mem.Dynamic_Arena

// arena_init creates an arena with block_size bytes per block from allocator.
// Call arena_destroy when done.
arena_init :: proc(
	arena: ^Arena,
	block_size := mem.DYNAMIC_ARENA_BLOCK_SIZE_DEFAULT,
	allocator := context.allocator,
) {
	mem.dynamic_arena_init(arena, block_size = block_size, block_allocator = allocator)
}

// arena_reset frees every allocation in the arena and keeps its blocks.
arena_reset :: proc(arena: ^Arena) {
	mem.dynamic_arena_free_all(arena)
}

// arena_allocator returns a runtime.Allocator backed by arena. It stays valid
// until arena_destroy.
arena_allocator :: proc(arena: ^Arena) -> runtime.Allocator {
	return mem.dynamic_arena_allocator(arena)
}

// Arena_Usage reports the live used bytes and the reserved block capacity of an Arena.
Arena_Usage :: struct {
	used_bytes:     int,
	capacity_bytes: int,
}

// arena_usage returns the live bytes used in in-band blocks and the total
// block capacity reserved by arena.
arena_usage :: proc(arena: ^Arena) -> Arena_Usage {
	used := len(arena.used_blocks) * arena.block_size
	if arena.current_block != nil {
		used += arena.block_size - arena.bytes_left
	}
	blocks := len(arena.used_blocks) + len(arena.unused_blocks)
	if arena.current_block != nil {
		blocks += 1
	}
	return Arena_Usage{used_bytes = used, capacity_bytes = blocks * arena.block_size}
}

// arena_destroy frees every allocation and every block.
arena_destroy :: proc(arena: ^Arena) {
	mem.dynamic_arena_destroy(arena)
}
