package engine

import "base:runtime"
import hm "core:container/handle_map"

// Object_Handle identifies one object in an Object_Pool. A handle becomes invalid after remove.
Object_Handle :: hm.Handle32
// Object_Pool stores objects and hands out a handle for each one.
// Object must be a struct with a `handle: Object_Handle` field.
//
// Use:
//
//	Bullet :: struct {
//		handle:   engine.Object_Handle,
//		position: engine.Vec2,
//	}
//	Bullet_Pool :: engine.Object_Pool(Bullet, engine.Object_Handle)
//
//	pool: Bullet_Pool
//	engine.object_pool_init(&pool, context.allocator)
//	defer engine.object_pool_destroy(&pool)
//	bullet_handle, err := engine.object_pool_add(&pool, Bullet{position = {0, 0}})
//	if err == .None {
//		bullet, found := engine.object_pool_get(&pool, bullet_handle)
//		if found {
//			bullet.position = {10, 20}
//		}
//	}
Object_Pool :: hm.Dynamic_Handle_Map
// Object_Pool_Iterator walks the live objects in an Object_Pool.
// Create one with object_pool_iterator_make.
Object_Pool_Iterator :: hm.Dynamic_Handle_Map_Iterator

// object_pool_init initializes an empty pool that stores Object values.
// allocator serves the pool storage. Call object_pool_destroy when done.
object_pool_init :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	allocator: runtime.Allocator,
) {
	hm.dynamic_init(object_pool, allocator)
}

// object_pool_destroy frees the storage for Object values.
// It does not run any cleanup on the objects.
object_pool_destroy :: proc(object_pool: ^Object_Pool($Object, Object_Handle)) {
	hm.dynamic_destroy(object_pool)
}

// object_pool_add adds a copy of object and returns its new handle.
// It overwrites object.handle and reuses a free slot when one exists.
// err is set when the pool cannot allocate storage.
@(require_results)
object_pool_add :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object: Object,
) -> (
	object_handle: Object_Handle,
	err: runtime.Allocator_Error,
) {
	return hm.dynamic_add(object_pool, object)
}

// object_pool_remove removes the Object for object_handle and marks its slot free.
// It returns found = false for a stale or unknown handle.
// err is set when the free list cannot grow.
@(require_results)
object_pool_remove :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object_handle: Object_Handle,
) -> (
	found: bool,
	err: runtime.Allocator_Error,
) {
	return hm.dynamic_remove(object_pool, object_handle)
}

// object_pool_clear removes all Object values and invalidates every handle.
// It keeps the allocated capacity.
object_pool_clear :: proc(object_pool: ^Object_Pool($Object, Object_Handle)) {
	hm.dynamic_clear(object_pool)
}

// object_pool_is_valid reports whether object_handle refers to a live Object.
object_pool_is_valid :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object_handle: Object_Handle,
) -> bool {
	return hm.dynamic_is_valid(object_pool, object_handle)
}

// object_pool_get returns a pointer to the live Object for object_handle.
// It returns nil, false for a stale or unknown handle.
// The pointer stays valid until the pool grows or the object is removed.
object_pool_get :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
	object_handle: Object_Handle,
) -> (
	object: ^Object,
	found: bool,
) {
	return hm.dynamic_get(object_pool, object_handle)
}

// object_pool_len returns the number of live Object values.
object_pool_len :: proc(object_pool: Object_Pool($Object, Object_Handle)) -> uint {
	return hm.dynamic_len(object_pool)
}

// object_pool_cap returns how many Object slots the pool can hold before it grows.
object_pool_cap :: proc(object_pool: Object_Pool($Object, Object_Handle)) -> uint {
	return hm.dynamic_cap(object_pool)
}

// object_pool_iterator_make creates an iterator over the live Object values.
object_pool_iterator_make :: proc(
	object_pool: ^Object_Pool($Object, Object_Handle),
) -> Object_Pool_Iterator(Object_Pool(Object, Object_Handle)) {
	return hm.dynamic_iterator_make(object_pool)
}

// object_pool_iterate returns the next live Object and its handle.
// It returns ok = false after the last object and skips free slots.
object_pool_iterate :: proc(
	object_pool: ^Object_Pool_Iterator(Object_Pool($Object, Object_Handle)),
) -> (
	object: ^Object,
	object_handle: Object_Handle,
	ok: bool,
) {
	return hm.dynamic_iterate(object_pool)
}
