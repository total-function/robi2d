package engine

import "base:runtime"
import hm "core:container/handle_map"

Object_Handle :: hm.Handle32
Object_Pool :: hm.Dynamic_Handle_Map
Object_Pool_Iterator :: hm.Dynamic_Handle_Map_Iterator

object_pool_init :: hm.dynamic_init
object_pool_destroy :: hm.dynamic_destroy

object_pool_add :: hm.dynamic_add
object_pool_remove :: hm.dynamic_remove

object_pool_is_valid :: hm.dynamic_is_valid
object_pool_get :: hm.dynamic_get
object_pool_len :: hm.dynamic_len
object_pool_cap :: hm.dynamic_cap

object_pool_iterator_make :: hm.dynamic_iterator_make
object_pool_iterate :: hm.dynamic_iterate
