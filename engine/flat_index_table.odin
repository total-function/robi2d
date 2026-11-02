package engine

import "base:runtime"

// A Flat_Index_Table maps a u64 key to an int value with open addressing. The
// table uses linear probing and keeps no tombstones: remove shifts later
// entries back into the hole. All storage comes from the allocator passed to
// flat_index_table_init, so the table never reads `context.allocator`.
//
// Build the table once with a known capacity for read-mostly lookups. Insert
// returns false when every slot is full. Call flat_index_table_grow before a
// batch of inserts when the size is not known up front.
Flat_Index_Table :: struct {
	slots:     []_Flat_Index_Slot,
	count:     int,
	allocator: runtime.Allocator,
}

@(private)
_Flat_Index_Slot :: struct {
	key:   u64,
	value: int,
	used:  bool,
}

// flat_index_table_init initializes an empty table. `capacity` is rounded up to
// a power of two. A capacity of zero is valid and leaves the table unable to
// hold entries until flat_index_table_grow is called. `allocator` serves all
// storage; call flat_index_table_destroy when the table is no longer needed.
flat_index_table_init :: proc(
	table: ^Flat_Index_Table,
	capacity: int,
	allocator: runtime.Allocator,
) {
	table^ = {
		allocator = allocator,
	}
	if capacity <= 0 {
		return
	}
	table.slots = make([]_Flat_Index_Slot, _flat_index_table_round_capacity(capacity), allocator)
}

// flat_index_table_insert adds a key and value, or overwrites the value when
// the key is already present. It returns false when the table is full. The
// table never grows on its own.
flat_index_table_insert :: proc(table: ^Flat_Index_Table, key: u64, value: int) -> bool {
	return _flat_index_table_place(table, key, value)
}

// flat_index_table_get returns the value for `key`. `found` is false when the
// key is absent.
flat_index_table_get :: proc(table: ^Flat_Index_Table, key: u64) -> (value: int, found: bool) {
	index, present := _flat_index_table_find(table, key)
	if !present {
		return 0, false
	}
	return table.slots[index].value, true
}

// flat_index_table_remove removes `key` and shifts later entries back into the
// hole. It returns false when the key is absent.
flat_index_table_remove :: proc(table: ^Flat_Index_Table, key: u64) -> bool {
	index, found := _flat_index_table_find(table, key)
	if !found {
		return false
	}
	table.count -= 1
	_flat_index_table_shift_back(table, index)
	return true
}

// flat_index_table_grow rehashes the table into a new block with at least
// `new_capacity` slots, then frees the old block with `delete`. The same
// allocator from init serves the new block. An arena allocator makes the free a
// no-op, so the caller picks the lifetime. It returns false for a zero or
// negative capacity, a capacity below the entry count, or a failed allocation.
flat_index_table_grow :: proc(table: ^Flat_Index_Table, new_capacity: int) -> bool {
	if new_capacity <= 0 || new_capacity < table.count {
		return false
	}
	slot_capacity := _flat_index_table_round_capacity(new_capacity)
	old_slots := table.slots
	new_slots := make([]_Flat_Index_Slot, slot_capacity, table.allocator)
	if new_slots == nil {
		return false
	}

	table.slots = new_slots
	table.count = 0
	for slot in old_slots {
		if slot.used {
			assert(
				_flat_index_table_place(table, slot.key, slot.value),
				"flat_index_table_grow: rehash must keep every entry",
			)
		}
	}
	if old_slots != nil {
		delete(old_slots, table.allocator)
	}
	return true
}

// flat_index_table_clear removes every entry and keeps the allocated capacity.
flat_index_table_clear :: proc(table: ^Flat_Index_Table) {
	for &slot in table.slots {
		slot = {}
	}
	table.count = 0
}

// flat_index_table_destroy frees the table storage. The table is empty after the
// call.
flat_index_table_destroy :: proc(table: ^Flat_Index_Table) {
	if table.slots != nil {
		delete(table.slots, table.allocator)
	}
	table^ = {}
}

@(private)
_flat_index_table_round_capacity :: proc(capacity: int) -> int {
	slot_capacity := 1
	for slot_capacity < capacity {
		slot_capacity <<= 1
	}
	return slot_capacity
}

@(private)
_flat_index_table_hash :: proc(key: u64) -> u64 {
	value := key
	value = value ~ (value >> 33)
	value *= 0xff51afd7ed558ccd
	value = value ~ (value >> 33)
	value *= 0xc4ceb9fe1a85ec53
	value = value ~ (value >> 33)
	return value
}

@(private)
_flat_index_table_find :: proc(table: ^Flat_Index_Table, key: u64) -> (index: int, found: bool) {
	slot_count := len(table.slots)
	if slot_count == 0 {
		return -1, false
	}
	mask := slot_count - 1
	index = int(_flat_index_table_hash(key) & u64(mask))
	for _ in 0 ..< slot_count {
		slot := table.slots[index]
		if !slot.used {
			return -1, false
		}
		if slot.key == key {
			return index, true
		}
		index = (index + 1) & mask
	}
	return -1, false
}

@(private)
_flat_index_table_place :: proc(table: ^Flat_Index_Table, key: u64, value: int) -> bool {
	slot_count := len(table.slots)
	if slot_count == 0 {
		return false
	}
	mask := slot_count - 1
	index := int(_flat_index_table_hash(key) & u64(mask))
	for _ in 0 ..< slot_count {
		slot := &table.slots[index]
		if !slot.used {
			slot^ = {
				key   = key,
				value = value,
				used  = true,
			}
			table.count += 1
			return true
		}
		if slot.key == key {
			slot.value = value
			return true
		}
		index = (index + 1) & mask
	}
	return false
}

@(private)
_flat_index_table_shift_back :: proc(table: ^Flat_Index_Table, hole: int) {
	slot_count := len(table.slots)
	mask := slot_count - 1
	hole_index := hole
	scan := hole
	for {
		scan = (scan + 1) & mask
		if !table.slots[scan].used {
			break
		}
		home := int(_flat_index_table_hash(table.slots[scan].key) & u64(mask))
		if !_flat_index_table_between(home, hole_index, scan) {
			table.slots[hole_index] = table.slots[scan]
			hole_index = scan
		}
	}
	table.slots[hole_index] = {}
}

@(private)
_flat_index_table_between :: proc(value, start, end: int) -> bool {
	if start <= end {
		return value > start && value <= end
	}
	return value > start || value <= end
}
