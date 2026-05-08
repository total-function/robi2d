package engine

import "base:runtime"
import hm "core:container/handle_map"

Object_Handle :: hm.Handle32
Object_Pool :: hm.Dynamic_Handle_Map
Object_Pool_Iterator :: hm.Dynamic_Handle_Map_Iterator

Object :: struct($Object_Type: typeid) {
	handle: Object_Handle,
	data: Object_Type,
}

object_pool_init :: proc(
	object_pool: ^Object_Pool(Object($Object_Type), Object_Handle),
	allocator: runtime.Allocator,
) {
	hm.dynamic_init(object_pool, context.allocator)
}

object_pool_destroy :: proc(object_pool: ^Object_Pool(Object($Object_Type), Object_Handle)) {
	hm.dynamic_destroy(object_pool)
}

object_pool_add :: proc(
	object_pool: ^Object_Pool(Object($Object_Type), Object_Handle),
	object: Object(Object_Type),
) -> Object_Handle {
	object_handle, err := hm.dynamic_add(object_pool, object)
	if err != .None {
		logger_errorf("object_pool_add failure: %v!", err)
	}

	return object_handle
}

object_pool_remove :: proc(
	object_pool: ^Object_Pool(Object($Object_Type), Object_Handle),
	object_handle: Object_Handle,
) {
	found, err := hm.dynamic_remove(object_pool, object_handle)
	if err != .None {
		logger_errorf("object_pool_remove failure: %v!", err)
	}
}

object_pool_is_valid :: proc(
	object_pool: ^Object_Pool(Object($Object_Type), Object_Handle),
	object_handle: Object_Handle,
) -> bool {
	return hm.dynamic_is_valid(object_pool, object_handle)
}

object_pool_get :: proc(
	object_pool: ^Object_Pool(Object($Object_Type), Object_Handle),
	object_handle: Object_Handle,
) -> (
	^Object(Object_Type),
	bool,
) {
	return hm.dynamic_get(object_pool, object_handle)
}

object_pool_len :: proc(object_pool: Object_Pool(Object($Object_Type), Object_Handle)) -> uint {
	return hm.dynamic_len(object_pool)
}

object_pool_cap :: proc(object_pool: Object_Pool(Object($Object_Type), Object_Handle)) -> uint {
	return hm.dynamic_cap(object_pool)
}

object_pool_iterator_make :: proc(
	object_pool: Object_Pool(Object($Object_Type), Object_Handle),
) -> Object_Pool_Iterator(Object(Object_Type)) {
	return hm.dynamic_iterator_make(bullet_pool)
}

object_pool_iterate :: proc(object_pool_itertor: ^Object_Pool_Iterator(Object($Object_Type))) {
	return hm.dynamic_iterate(&object_pool_itertor)
}
