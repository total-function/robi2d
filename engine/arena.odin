package engine

import "base:runtime"
import "core:mem"

Arena :: mem.Dynamic_Arena

arena_init :: proc(
	arena: ^Arena,
	block_size := mem.DYNAMIC_ARENA_BLOCK_SIZE_DEFAULT,
	allocator := context.allocator,
) {
	mem.dynamic_arena_init(arena, block_size = block_size, block_allocator = allocator)
}

arena_reset :: proc(arena: ^Arena) {
	mem.dynamic_arena_free_all(arena)
}

arena_allocator :: proc(arena: ^Arena) -> runtime.Allocator {
	return mem.dynamic_arena_allocator(arena)
}

arena_destroy :: proc(arena: ^Arena) {
	mem.dynamic_arena_destroy(arena)
}
