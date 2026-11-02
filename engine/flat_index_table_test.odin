package engine

import "core:testing"

@(test)
flat_index_table_insert_get_remove :: proc(t: ^testing.T) {
	// Given an empty table
	table: Flat_Index_Table
	flat_index_table_init(&table, 16, context.allocator)
	defer flat_index_table_destroy(&table)

	// When inserting one key
	inserted := flat_index_table_insert(&table, 500, 12)
	value, found := flat_index_table_get(&table, 500)

	// Then the value comes back
	testing.expect_value(t, inserted, true)
	testing.expect_value(t, found, true)
	testing.expect_value(t, value, 12)

	// When removing the key
	removed := flat_index_table_remove(&table, 500)
	_, still_found := flat_index_table_get(&table, 500)

	// Then it is gone
	testing.expect_value(t, removed, true)
	testing.expect_value(t, still_found, false)
}

@(test)
flat_index_table_insert_overwrites_existing_key :: proc(t: ^testing.T) {
	// Given a table with one key
	table: Flat_Index_Table
	flat_index_table_init(&table, 8, context.allocator)
	defer flat_index_table_destroy(&table)
	flat_index_table_insert(&table, 9, 1)

	// When inserting the same key with a new value
	inserted := flat_index_table_insert(&table, 9, 2)
	value, found := flat_index_table_get(&table, 9)

	// Then the new value replaces the old one
	testing.expect_value(t, inserted, true)
	testing.expect_value(t, found, true)
	testing.expect_value(t, value, 2)
}

@(test)
flat_index_table_missing_key_is_not_found :: proc(t: ^testing.T) {
	// Given a table with one key
	table: Flat_Index_Table
	flat_index_table_init(&table, 8, context.allocator)
	defer flat_index_table_destroy(&table)
	flat_index_table_insert(&table, 1, 10)

	// When looking up a different key
	value, found := flat_index_table_get(&table, 2)

	// Then the lookup reports not found
	testing.expect_value(t, found, false)
	testing.expect_value(t, value, 0)
}

@(test)
flat_index_table_remove_then_reinsert :: proc(t: ^testing.T) {
	// Given a table with a key that is then removed
	table: Flat_Index_Table
	flat_index_table_init(&table, 8, context.allocator)
	defer flat_index_table_destroy(&table)
	flat_index_table_insert(&table, 42, 100)
	flat_index_table_remove(&table, 42)

	// When inserting the key again with a new value
	inserted := flat_index_table_insert(&table, 42, 200)
	value, found := flat_index_table_get(&table, 42)

	// Then the new value comes back
	testing.expect_value(t, inserted, true)
	testing.expect_value(t, found, true)
	testing.expect_value(t, value, 200)
}

@(test)
flat_index_table_grow_keeps_every_entry :: proc(t: ^testing.T) {
	// Given a table filled near its capacity
	table: Flat_Index_Table
	flat_index_table_init(&table, 64, context.allocator)
	defer flat_index_table_destroy(&table)
	for i in 0 ..< 48 {
		inserted := flat_index_table_insert(&table, u64(i) * 17, i)
		testing.expect(t, inserted, "insert failed before the table was full")
	}

	// When growing the table
	grown := flat_index_table_grow(&table, 256)

	// Then every entry still has its value
	testing.expect_value(t, grown, true)
	for i in 0 ..< 48 {
		value, found := flat_index_table_get(&table, u64(i) * 17)
		testing.expect_value(t, found, true)
		testing.expect_value(t, value, i)
	}
}

@(test)
flat_index_table_remove_keeps_probe_chain_intact :: proc(t: ^testing.T) {
	// Given a table with many entries
	table: Flat_Index_Table
	flat_index_table_init(&table, 128, context.allocator)
	defer flat_index_table_destroy(&table)
	for i in 0 ..< 64 {
		flat_index_table_insert(&table, u64(i), i)
	}

	// When removing every other entry
	for i in 0 ..< 64 {
		if i % 2 == 0 {
			removed := flat_index_table_remove(&table, u64(i))
			testing.expect(t, removed, "remove failed for a present key")
		}
	}

	// Then the remaining entries are still reachable
	for i in 0 ..< 64 {
		value, found := flat_index_table_get(&table, u64(i))
		if i % 2 == 0 {
			testing.expect_value(t, found, false)
		} else {
			testing.expect_value(t, found, true)
			testing.expect_value(t, value, i)
		}
	}
}

@(test)
flat_index_table_clear_keeps_capacity :: proc(t: ^testing.T) {
	// Given a table with entries
	table: Flat_Index_Table
	flat_index_table_init(&table, 16, context.allocator)
	defer flat_index_table_destroy(&table)
	flat_index_table_insert(&table, 1, 1)
	flat_index_table_insert(&table, 2, 2)

	// When clearing the table
	flat_index_table_clear(&table)
	_, found := flat_index_table_get(&table, 1)

	// Then the old keys are gone and new inserts still work
	testing.expect_value(t, found, false)
	testing.expect_value(t, flat_index_table_insert(&table, 3, 3), true)
}

@(test)
flat_index_table_zero_capacity_is_safe :: proc(t: ^testing.T) {
	// Given a table initialized with zero capacity
	table: Flat_Index_Table
	flat_index_table_init(&table, 0, context.allocator)
	defer flat_index_table_destroy(&table)

	// When using the table before growing it
	inserted := flat_index_table_insert(&table, 1, 1)
	_, found := flat_index_table_get(&table, 1)
	removed := flat_index_table_remove(&table, 1)
	flat_index_table_clear(&table)

	// Then the calls are safe and report failure
	testing.expect_value(t, inserted, false)
	testing.expect_value(t, found, false)
	testing.expect_value(t, removed, false)

	// When growing the empty table
	grown := flat_index_table_grow(&table, 8)
	inserted_after_grow := flat_index_table_insert(&table, 1, 5)
	value, found_after_grow := flat_index_table_get(&table, 1)

	// Then the table works
	testing.expect_value(t, grown, true)
	testing.expect_value(t, inserted_after_grow, true)
	testing.expect_value(t, found_after_grow, true)
	testing.expect_value(t, value, 5)
}
