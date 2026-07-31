package engine

import "base:runtime"
import hm "core:container/handle_map"

Object_Handle :: hm.Handle32
Object_Pool :: hm.Dynamic_Handle_Map
Object_Pool_Iterator :: hm.Dynamic_Handle_Map_Iterator

object_pool_init :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	allocator: runtime.Allocator,
) {
	hm.dynamic_init(object_pool, allocator)
}

object_pool_destroy :: proc(object_pool: ^Object_Pool($Object, Object_Handle)) {
	hm.dynamic_destroy(object_pool)
}

object_pool_add :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object: Object,
) -> (
	object_handle: Object_Handle,
	err: runtime.Allocator_Error,
) {
	return hm.dynamic_add(object_pool, object)
}

object_pool_remove :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object_handle: Object_Handle,
) -> (
	found: bool,
	err: runtime.Allocator_Error,
) {
	return hm.dynamic_remove(object_pool, object_handle)
}

object_pool_clear :: proc(object_pool: ^Object_Pool($Object, Object_Handle)) {
	hm.dynamic_clear(object_pool)
}

object_pool_is_valid :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object_handle: Object_Handle,
) -> bool {
	return hm.dynamic_is_valid(object_pool, object_handle)
}

object_pool_get :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object_handle: Object_Handle,
) -> (
	object: ^Object,
	found: bool,
) {
	return hm.dynamic_get(object_pool, object_handle)
}

object_pool_len :: proc(object_pool: Object_Pool($Object, Object_Handle)) -> uint {
	return hm.dynamic_len(object_pool)
}

object_pool_cap :: proc(object_pool: Object_Pool($Object, Object_Handle)) -> uint {
	return hm.dynamic_cap(object_pool)
}

object_pool_iterator_make :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
) -> Object_Pool_Iterator(Object_Pool(Object, Object_Handle)) {
	return hm.dynamic_iterator_make(object_pool)
}

object_pool_iterate :: proc(
	object_pool: ^Object_Pool_Iterator(Object_Pool($Object, Object_Handle)),
) -> (
	object: ^Object,
	object_handle: Object_Handle,
	ok: bool,
) {
	return hm.dynamic_iterate(object_pool)
}
