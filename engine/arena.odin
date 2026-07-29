package engine

import "base:runtime"
import "core:mem"

Arena :: union {
	mem.Arena,
	mem.Dynamic_Arena,
}

arena_init_fixed :: proc(arena_fixed: ^mem.Arena, buffer: []byte) {
	mem.arena_init(arena_fixed, buffer)
}

arena_init_growing :: proc(
	arena_growing: ^mem.Dynamic_Arena,
	block_size := mem.DYNAMIC_ARENA_BLOCK_SIZE_DEFAULT,
	allocator := context.allocator,
) {
	mem.dynamic_arena_init(arena_growing, block_size = block_size, block_allocator = allocator)
}

arena_destroy_growing :: proc(arena_growing: ^mem.Dynamic_Arena) {
	mem.dynamic_arena_destroy(arena_growing)
}

arena_reset :: proc(arena: ^Arena) {
	switch v in arena {
	case mem.Arena:
		mem.arena_free_all((^mem.Arena)(arena))
	case mem.Dynamic_Arena:
		mem.dynamic_arena_free_all((^mem.Dynamic_Arena)(arena))
	}
}

arena_allocator :: proc(arena: ^Arena) -> runtime.Allocator {
	switch v in arena {
	case mem.Arena:
		return mem.arena_allocator((^mem.Arena)(arena))
	case mem.Dynamic_Arena:
		return mem.dynamic_arena_allocator((^mem.Dynamic_Arena)(arena))
	case:
		unreachable()
	}
}
