#+build !js
package engine

import "core:math/rand"
import "core:testing"

@(test)
rand_float_same_seed_repeats :: proc(t: ^testing.T) {
	// Given two generators with the same seed
	first_state := rand.create(42)
	second_state := rand.create(42)
	first := rand.default_random_generator(&first_state)
	second := rand.default_random_generator(&second_state)

	// When each generator draws the same number of values
	first_values: [8]f32
	second_values: [8]f32
	for i in 0 ..< len(first_values) {
		first_values[i] = rand_float(&first, -10, 10)
		second_values[i] = rand_float(&second, -10, 10)
	}

	// Then the sequences match
	testing.expect_value(t, first_values, second_values)
}

@(test)
rand_float_stays_in_range :: proc(t: ^testing.T) {
	// Given a seeded generator
	state := rand.create(7)
	gen := rand.default_random_generator(&state)

	// When drawing many values from a custom range
	for _ in 0 ..< 200 {
		value := rand_float(&gen, -3, 7)

		// Then each value is inside the half-open range
		testing.expect(t, value >= -3, "value is below the range")
		testing.expect(t, value < 7, "value is at or above the upper bound")
	}
}

@(test)
rand_int_same_seed_repeats_and_stays_in_range :: proc(t: ^testing.T) {
	// Given two generators with the same seed
	first_state := rand.create(99)
	second_state := rand.create(99)
	first := rand.default_random_generator(&first_state)
	second := rand.default_random_generator(&second_state)

	// When drawing integers from an inclusive range
	for _ in 0 ..< 200 {
		first_value := rand_int(&first, -5, 5)
		second_value := rand_int(&second, -5, 5)

		// Then the sequence matches and each value is inside the range
		testing.expect_value(t, first_value, second_value)
		testing.expect(t, first_value >= -5, "value is below the range")
		testing.expect(t, first_value <= 5, "value is above the range")
	}
}

@(test)
rand_int_equal_bounds_returns_the_bound :: proc(t: ^testing.T) {
	// Given a seeded generator
	state := rand.create(3)
	gen := rand.default_random_generator(&state)

	// When the bounds are equal
	value := rand_int(&gen, 4, 4)

	// Then the bound comes back
	testing.expect_value(t, value, 4)
}

@(test)
rand_shuffle_keeps_every_element :: proc(t: ^testing.T) {
	// Given a seeded generator and a slice of distinct values
	state := rand.create(11)
	gen := rand.default_random_generator(&state)
	values := []int{1, 2, 3, 4, 5, 6}

	// When the slice is shuffled
	rand_shuffle(&gen, values)

	// Then every value from the original slice still appears once
	seen: [7]bool
	for value in values {
		testing.expect(t, value >= 1 && value <= 6, "shuffle produced a new value")
		seen[value] = true
	}
	for value in 1 ..= 6 {
		testing.expect(t, seen[value], "shuffle dropped an element")
	}
}

@(test)
rand_shuffle_empty_slice_is_safe :: proc(t: ^testing.T) {
	// Given a seeded generator and an empty slice
	state := rand.create(5)
	gen := rand.default_random_generator(&state)
	values: []int

	// When the slice is shuffled
	rand_shuffle(&gen, values)

	// Then it is still empty
	testing.expect_value(t, len(values), 0)
}
